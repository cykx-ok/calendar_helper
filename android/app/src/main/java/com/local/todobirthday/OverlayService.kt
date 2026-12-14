package com.local.todobirthday

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import java.time.LocalDate

/**
 * 桌面浮窗卡片。
 *
 * 背景：这台 realme（ColorOS）的系统桌面把第三方 AppWidget 的入口关掉了——
 * requestPinAppWidget 会返回 true，系统也真的拉起了 launcher 的 AddItemActivity，
 * 但那个 Activity 在 15 毫秒内自己 finish()，卡片中心里也一个第三方卡片都不收。
 * 所以给一个不依赖桌面白名单的形态：用悬浮窗在桌面上浮一张自己画的卡片。
 * 位置随便拖，数据跟 app 同一份，点一下进 app，长按关掉。
 */
class OverlayService : Service() {

    companion object {
        private const val PREFS = "overlay"
        private const val KEY_ON = "on"
        private const val KEY_X = "x"
        private const val KEY_Y = "y"
        private const val KEY_SCOPE = "scope"

        /** top = 总在最前（会盖在别的应用上）；desktop = 总在最后（只在桌面出现） */
        const val SCOPE_TOP = "top"
        const val SCOPE_DESKTOP = "desktop"
        private const val CHANNEL = "overlay"
        private const val NOTIF_ID = 7302

        fun isOn(context: Context): Boolean =
            context.getSharedPreferences(PREFS, 0).getBoolean(KEY_ON, false)

        fun scope(context: Context): String =
            context.getSharedPreferences(PREFS, 0).getString(KEY_SCOPE, SCOPE_TOP) ?: SCOPE_TOP

        fun setScope(context: Context, value: String) {
            context.getSharedPreferences(PREFS, 0).edit().putString(KEY_SCOPE, value).apply()
            instance?.applyVisibility()
        }

        /** 「总在最后」要判断前台是不是桌面，靠系统的使用情况统计。 */
        fun hasUsageAccess(context: Context): Boolean = runCatching {
            val appOps = context.getSystemService(android.app.AppOpsManager::class.java)
            if (Build.VERSION.SDK_INT >= 29) {
                appOps.unsafeCheckOpNoThrow(
                    android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                    android.os.Process.myUid(), context.packageName
                ) == android.app.AppOpsManager.MODE_ALLOWED
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(
                    android.app.AppOpsManager.OPSTR_GET_USAGE_STATS,
                    android.os.Process.myUid(), context.packageName
                ) == android.app.AppOpsManager.MODE_ALLOWED
            }
        }.getOrDefault(false)

        fun canDraw(context: Context): Boolean =
            Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(context)

        fun turnOn(context: Context) {
            context.getSharedPreferences(PREFS, 0).edit().putBoolean(KEY_ON, true).apply()
            val intent = Intent(context, OverlayService::class.java)
            runCatching {
                if (Build.VERSION.SDK_INT >= 26) context.startForegroundService(intent)
                else context.startService(intent)
            }
        }

        fun turnOff(context: Context) {
            context.getSharedPreferences(PREFS, 0).edit().putBoolean(KEY_ON, false).apply()
            runCatching { context.stopService(Intent(context, OverlayService::class.java)) }
        }

        /** app 自己在前台时把卡片收起来，别挡自己的界面。 */
        fun setAppForeground(visible: Boolean) {
            appVisible = visible
            instance?.applyVisibility()
        }

        private var appVisible = false

        /** 数据一变就刷新卡片内容（app 里勾完事马上能看到）。 */
        fun refresh(context: Context) {
            if (!isOn(context)) return
            instance?.let { it.update() }
        }

        private var instance: OverlayService? = null
    }

    private lateinit var wm: WindowManager
    private var root: FrameLayout? = null
    private var params: WindowManager.LayoutParams? = null
    private var tvTop: TextView? = null
    private var tvDay: TextView? = null
    private var tvMonth: TextView? = null
    private var tvSummary: TextView? = null
    private var tvNext: TextView? = null
    private val handler = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            update()
            handler.postDelayed(this, 30_000)
        }
    }

    private val density: Float get() = resources.displayMetrics.density

    /** 「总在最后」模式下，桌面前台就显示，别的应用一上来就收起。 */
    private val frontPoll = object : Runnable {
        override fun run() {
            applyVisibility()
            handler.postDelayed(this, 1000)
        }
    }

    private fun scopeValue(): String = getSharedPreferences(PREFS, 0).getString(KEY_SCOPE, SCOPE_TOP) ?: SCOPE_TOP

    @Volatile private var homePackage: String? = null
    @Volatile private var homeStamp = 0L

    /**
     * 桌面那个应用的包名。
     * 注意别用 queryIntentActivities，Settings 里的 FallbackHome 也声明了 HOME，会一起被查出来；
     * 只认系统当前真正选中的那个。
     */
    private fun launcherPackage(): String? {
        val now = System.currentTimeMillis()
        homePackage?.let { if (now - homeStamp < 60_000) return it }
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        val resolved = runCatching {
            if (Build.VERSION.SDK_INT >= 33) {
                packageManager.resolveActivity(
                    home,
                    android.content.pm.PackageManager.ResolveInfoFlags.of(
                        android.content.pm.PackageManager.MATCH_DEFAULT_ONLY.toLong()
                    )
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.resolveActivity(home, android.content.pm.PackageManager.MATCH_DEFAULT_ONLY)
            }
        }.getOrNull()
        val name = resolved?.activityInfo?.packageName
        if (name != null) {
            homePackage = name
            homeStamp = now
        }
        return name
    }

    /** 当前在最前面的应用包名。取不到就返回 null（这时按「显示」处理，别把卡片弄没了）。 */
    private fun topPackage(): String? = runCatching {
        val manager = getSystemService(android.app.usage.UsageStatsManager::class.java) ?: return null
        val end = System.currentTimeMillis()
        val events = manager.queryEvents(end - 15_000, end)
        val event = android.app.usage.UsageEvents.Event()
        var latest: String? = null
        var latestTime = 0L
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            val foreground = event.eventType == android.app.usage.UsageEvents.Event.MOVE_TO_FOREGROUND ||
                event.eventType == android.app.usage.UsageEvents.Event.ACTIVITY_RESUMED
            if (foreground && event.timeStamp >= latestTime) {
                latestTime = event.timeStamp
                latest = event.packageName
            }
        }
        latest
    }.getOrNull()
    private fun dp(value: Float): Int = (value * density).toInt()

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        wm = getSystemService(WINDOW_SERVICE) as WindowManager
        startForeground(NOTIF_ID, buildNotification())
        show()
        handler.post(tick)
        handler.post(frontPoll)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int = START_STICKY

    override fun onDestroy() {
        instance = null
        handler.removeCallbacks(tick)
        handler.removeCallbacks(frontPoll)
        runCatching { root?.let { wm.removeView(it) } }
        root = null
        super.onDestroy()
    }

    private fun buildNotification(): Notification {
        if (Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(NotificationManager::class.java)
            if (nm.getNotificationChannel(CHANNEL) == null) {
                val channel = NotificationChannel(CHANNEL, "桌面浮窗卡片", NotificationManager.IMPORTANCE_MIN)
                channel.setShowBadge(false)
                channel.setSound(null, null)
                nm.createNotificationChannel(channel)
            }
        }
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, CHANNEL)
        else @Suppress("DEPRECATION") Notification.Builder(this)
        return builder
            .setContentTitle("桌面浮窗卡片开着")
            .setContentText("桌面上那张日历卡；长按卡片可关掉")
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        update()
    }

    private lateinit var applyTheme: (CardTheme) -> Unit

    private fun show() {
        if (root != null) return
        val box = FrameLayout(this)
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                cornerRadius = dp(20f).toFloat()
            }
            setPadding(dp(15f), dp(13f), dp(15f), dp(13f))
            elevation = dp(10f).toFloat()
        }

        val head = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        tvTop = text(11f).apply { text = "·" }
        head.addView(tvTop, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        val spacer = TextView(this).apply {
            text = "×"
            textSize = 13f
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
            }
        }
        head.addView(spacer, LinearLayout.LayoutParams(dp(22f), dp(22f)))

        val dayRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.BOTTOM
        }
        tvDay = text(42f).apply {
            typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
            includeFontPadding = false
            text = "1"
        }
        dayRow.addView(tvDay)
        tvMonth = text(10f)
        val monthParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { leftMargin = dp(5f); bottomMargin = dp(7f) }
        dayRow.addView(tvMonth, monthParams)

        val line = View(this)
        val lineParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(0.7f))
            .apply { topMargin = dp(7f); bottomMargin = dp(7f) }

        tvSummary = text(11f)
        tvNext = text(10f).apply {
            text = ""
            maxLines = 1
            val p = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(3f) }
            layoutParams = p
        }

        card.addView(head, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
        card.addView(dayRow, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(1f) })
        card.addView(line, lineParams)
        card.addView(tvSummary)
        card.addView(tvNext)
        applyTheme = { palette ->
            (card.background as GradientDrawable).apply {
                setColor(palette.background)
                setStroke(dp(0.7f), palette.line)
            }
            (spacer.background as GradientDrawable).setColor(palette.line)
            spacer.setTextColor(palette.secondary)
            line.setBackgroundColor(palette.line)
            tvDay?.setTextColor(palette.ink)
            tvTop?.setTextColor(palette.secondary)
            tvMonth?.setTextColor(palette.secondary)
            tvNext?.setTextColor(palette.secondary)
            tvSummary?.setTextColor(palette.accent)
        }

        box.addView(card, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT))
        spacer.setOnClickListener { stopEverything() }

        val prefs = getSharedPreferences(PREFS, 0)
        val metrics = resources.displayMetrics
        val p = WindowManager.LayoutParams(
            dp(158f),
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = prefs.getInt(KEY_X, metrics.widthPixels - dp(170f))
            y = prefs.getInt(KEY_Y, dp(96f))
        }
        params = p

        attachGestures(card, box)
        runCatching { wm.addView(box, p) }
        root = box
        applyVisibility()
        update()
    }

    private fun attachGestures(card: View, box: View) {
        var downX = 0f
        var downY = 0f
        var startX = 0
        var startY = 0
        var dragging = false

        val detector = android.view.GestureDetector(this, object : android.view.GestureDetector.SimpleOnGestureListener() {
            override fun onDown(e: MotionEvent): Boolean = true
            override fun onSingleTapUp(e: MotionEvent): Boolean {
                openApp()
                return true
            }
        })

        card.setOnTouchListener { _, event ->
            val p = params ?: return@setOnTouchListener false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    startX = p.x
                    startY = p.y
                    dragging = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (Math.abs(dx) > dp(5f) || Math.abs(dy) > dp(5f)) dragging = true
                    if (dragging) {
                        p.x = startX + dx.toInt()
                        p.y = startY + dy.toInt()
                        runCatching { wm.updateViewLayout(box, p) }
                    }
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (dragging) {
                        val metrics = resources.displayMetrics
                        // 别让卡片拖到状态栏上面、也别压在底部 dock/导航条下面
                        p.x = p.x.coerceIn(dp(4f), metrics.widthPixels - dp(150f))
                        p.y = p.y.coerceIn(dp(8f), metrics.heightPixels - dp(230f))
                        runCatching { wm.updateViewLayout(box, p) }
                        getSharedPreferences(PREFS, 0).edit().putInt(KEY_X, p.x).putInt(KEY_Y, p.y).apply()
                    }
                }
            }
            detector.onTouchEvent(event)
            true
        }
    }

    private fun openApp() {
        startActivity(
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        )
    }

    private fun applyVisibility() {
        val view = root ?: return
        val onHome = if (scopeValue() == SCOPE_DESKTOP) {
            val top = topPackage()
            top == null || top == launcherPackage() || top == packageName
        } else {
            true
        }
        view.visibility = if (appVisible || !onHome) View.GONE else View.VISIBLE
    }

    private fun stopEverything() {
        getSharedPreferences(PREFS, 0).edit().putBoolean(KEY_ON, false).apply()
        stopSelf()
    }

    private fun text(size: Float): TextView = TextView(this).apply {
        textSize = size
        includeFontPadding = false
    }

    private fun update() {
        if (root == null) return
        val today = LocalDate.now()
        val week = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[today.dayOfWeek.value - 1]
        val s = runCatching { CalendarWidget.snapshot(this) }.getOrNull()
        val lunar = s?.lunar.orEmpty().removePrefix("农历 ")
        tvTop?.text = (if (s?.theme?.ocean == true) "🐟 " else "") + if (lunar.isBlank()) week else "$week · $lunar"
        tvDay?.text = today.dayOfMonth.toString()
        tvMonth?.text = "${today.monthValue} 月"

        applyTheme(s?.theme ?: CardTheme(this, null))
        if (s == null) {
            tvSummary?.text = "点一下，记一件事"
            tvNext?.text = ""
            return
        }
        tvSummary?.text = CalendarWidget.summaryLine(s)
        tvSummary?.visibility = if (s.showTodos) View.VISIBLE else View.GONE
        tvNext?.text = s.todos.firstOrNull()?.first ?: CalendarWidget.nextLine(s).substringBefore('\n')
    }
}
