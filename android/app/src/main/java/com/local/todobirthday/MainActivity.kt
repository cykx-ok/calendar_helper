package com.local.todobirthday

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlarmManager
import android.app.AlertDialog
import android.app.WallpaperManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.app.DatePickerDialog
import android.app.TimePickerDialog
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Base64
import android.view.View
import android.view.WindowInsetsController
import android.webkit.JavascriptInterface
import android.webkit.WebChromeClient
import android.webkit.WebSettings
import android.webkit.JsResult
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.Toast
import android.util.Log
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.time.LocalDate
import kotlin.concurrent.thread

/**
 * 全量 UI 直接复用 macOS 版那一份 ui.html（同一套设计、同一套交互），
 * 原生层只负责数据、提醒与系统能力，两层通过和 Mac 版一样的 {action, payload} 协议通信。
 */
class MainActivity : Activity() {

    private lateinit var web: WebView
    private lateinit var shell: android.widget.FrameLayout
    private val main = Handler(Looper.getMainLooper())
    private var highlight = ""
    private var pendingExport = false
    private var pendingImport = false
    private var focusInput = false
    private var pageReady = false
    /** 页面还没加载完时，把最后一次 state 缓存下来，加载完立刻补发，避免首屏空白。 */
    private var pendingState: String? = null

    /** 连续操作（勾选、删除、改设置）合并成一次排程，不再每点一下就重排几百个闹钟。 */
    private val rescheduleTask = Runnable {
        thread { runCatching { Reminders.reschedule(this) } }
    }

    private val refreshReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) = pushState()
    }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.init(this)
        Reminders.ensureChannels(this)

        web = WebView(this)
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            allowFileAccess = true
            cacheMode = WebSettings.LOAD_NO_CACHE
            textZoom = 100
        }
        web.webViewClient = WebViewClient()
        web.webChromeClient = object : WebChromeClient() {
            override fun onJsAlert(view: WebView?, url: String?, message: String?, result: JsResult?): Boolean {
                AlertDialog.Builder(this@MainActivity)
                    .setMessage(message)
                    .setPositiveButton("好") { _, _ -> result?.confirm() }
                    .setOnCancelListener { result?.cancel() }
                    .show()
                return true
            }

            override fun onJsConfirm(view: WebView?, url: String?, message: String?, result: JsResult?): Boolean {
                AlertDialog.Builder(this@MainActivity)
                    .setMessage(message)
                    .setPositiveButton("确定") { _, _ -> result?.confirm() }
                    .setNegativeButton("取消") { _, _ -> result?.cancel() }
                    .setOnCancelListener { result?.cancel() }
                    .show()
                return true
            }

            override fun onConsoleMessage(message: android.webkit.ConsoleMessage?): Boolean {
                if (message != null) Log.i("CalendarHelper-js", "${message.message()} @${message.lineNumber()}")
                return true
            }
        }
        web.addJavascriptInterface(Bridge(), "AndroidApi")
        // WebView 自己 setPadding 在真机上不挪内容，套一层容器，用容器内边距让出状态栏。
        shell = android.widget.FrameLayout(this)
        shell.addView(web, android.widget.FrameLayout.LayoutParams(
            android.widget.FrameLayout.LayoutParams.MATCH_PARENT,
            android.widget.FrameLayout.LayoutParams.MATCH_PARENT
        ))
        setContentView(shell)

        highlight = intent?.getStringExtra("highlight") ?: ""
        focusInput = intent?.getBooleanExtra("focusInput", false) == true
        // 从外部带着 openGuide 进来，直接打开卡片引导页（自测与截屏用，也可以在快捷方式里用）。
        intent?.getStringExtra("openGuide")?.let { size ->
            main.postDelayed({
                startActivity(Intent(this, WidgetGuideActivity::class.java).putExtra("size", size))
            }, 60)
        }
        intent?.getStringExtra("openGallery")?.let { mode ->
            val page = intent.getIntExtra("galleryPage", 0)
            main.postDelayed({
                startActivity(Intent(this, CardGalleryActivity::class.java)
                    .putExtra("openGallery", mode).putExtra("galleryPage", page))
            }, 60)
        }
        WebView.setWebContentsDebuggingEnabled(true)
        web.loadUrl("file:///android_asset/ui.html")

        applyInsets()
        applyBarColors()
        web.webViewClient = object : WebViewClient() {
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                pageReady = true
                pendingState?.let { cached ->
                    pendingState = null
                    main.post { web.evaluateJavascript("window.__bridgeReply($cached)", null) }
                }
                if (focusInput) {
                    focusInput = false
                    main.postDelayed({ web.evaluateJavascript("window.__focusInput && window.__focusInput()", null) }, 260)
                }
            }
        }
        askNotificationPermission()
        thread {
            Reminders.reschedule(this)
            Reminders.catchUp(this)
            Reminders.refreshOngoing(this)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        highlight = intent.getStringExtra("highlight") ?: ""
        intent.getStringExtra("openGuide")?.let { size ->
            startActivity(Intent(this, WidgetGuideActivity::class.java).putExtra("size", size))
        }
        intent.getStringExtra("openGallery")?.let { mode ->
            startActivity(Intent(this, CardGalleryActivity::class.java)
                .putExtra("openGallery", mode).putExtra("galleryPage", intent.getIntExtra("galleryPage", 0)))
        }
        if (intent.getBooleanExtra("focusInput", false)) {
            web.evaluateJavascript("window.__focusInput && window.__focusInput()", null)
        }
        pushState()
        CalendarWidget.refreshAll(this)
        Reminders.refreshOngoing(this)
        OverlayService.refresh(this)
        CardWallpaperService.refresh()
    }

    override fun onResume() {
        super.onResume()
        // 浮窗卡片（桌面那张）被系统回收过就顺手拉起来
        if (OverlayService.isOn(this) && OverlayService.canDraw(this)) OverlayService.turnOn(this)
        OverlayService.setAppForeground(true)
        val filter = IntentFilter(ReminderReceiver.ACTION_REFRESH)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(refreshReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(refreshReceiver, filter)
        }
        pushState()
        applyInsetPadding(web.rootWindowInsets)
        thread { Reminders.refreshOngoing(this) }
    }

    override fun onPause() {
        super.onPause()
        OverlayService.setAppForeground(false)
        runCatching { unregisterReceiver(refreshReceiver) }
    }

    /** 状态栏/导航栏跟网页底色走；系统切深色时不重建 Activity（manifest 拦了 uiMode），这里手动跟上。 */
    private fun applyBarColors() {
        val night = Store.load().optJSONObject("settings")?.optString("appTheme") != "day"
        val paper = getColor(if (night) R.color.ocean_bg else R.color.day_bg)
        shell.setBackgroundColor(paper)
        web.setBackgroundColor(paper)
        window.applyCardBars(paper, night)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        applyBarColors()
    }

    /**
     * Android 15 起强制 edge-to-edge，状态栏会直接压在网页上（真机首屏就是这样被盖住的）。
     * 这里把系统栏 / 刘海 / 输入法的 inset 换算成 WebView 的内边距。
     * 部分机型首次不会把 insets 分发给 WebView，所以除了回调，布局完成、回前台时都再量一次。
     */
    private fun applyInsets() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            runCatching { window.setDecorFitsSystemWindows(false) }
        }
        web.setOnApplyWindowInsetsListener { _, insets ->
            applyInsetPadding(insets)
            insets
        }
        // 装饰视图一定能收到系统栏变化，WebView 在真机上不一定，两处都挂。
        window.decorView.setOnApplyWindowInsetsListener { _, insets ->
            applyInsetPadding(insets)
            insets
        }
        web.viewTreeObserver.addOnGlobalLayoutListener { applyInsetPadding(web.rootWindowInsets) }
        web.requestApplyInsets()
        web.post { applyInsetPadding(web.rootWindowInsets) }
        web.postDelayed({ applyInsetPadding(web.rootWindowInsets) }, 400)
    }

    private fun applyInsetPadding(insets: android.view.WindowInsets?) {
        if (insets == null) return
        val top: Int
        val bottom: Int
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bars = insets.getInsets(
                android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout()
            )
            val ime = insets.getInsets(android.view.WindowInsets.Type.ime()).bottom
            top = bars.top
            bottom = maxOf(bars.bottom, ime)
        } else {
            @Suppress("DEPRECATION")
            top = insets.systemWindowInsetTop
            @Suppress("DEPRECATION")
            bottom = insets.systemWindowInsetBottom
        }
        if (!::shell.isInitialized) return
        if (shell.paddingTop != top || shell.paddingBottom != bottom) {
            shell.setPadding(0, top, 0, bottom)
            runCatching { runOnUiThread { applyBarColors() } }
            Log.i("CalendarHelper", "insets top=$top bottom=$bottom")
        }
    }

    private fun askNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 21)
        }
    }

    private fun pushState() {
        if (!::web.isInitialized) return
        val json = stateJson()
        if (!pageReady) {
            pendingState = json.toString()
            return
        }
        main.post { web.evaluateJavascript("window.__bridgeReply($json)", null) }
        if (highlight.isNotEmpty()) highlight = ""
    }

    private fun stateJson(): JSONObject {
        val json = Logic.buildState(Store.load(), highlight, Store.revision)
        val state = json.optJSONObject("state") ?: JSONObject()
        state.put("android", JSONObject().apply {
            put("notifications", notificationGranted())
            put("exactAlarm", exactAlarmGranted())
            put("version", runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull() ?: "")
            put("overlay", OverlayService.isOn(this@MainActivity))
            put("overlayGranted", OverlayService.canDraw(this@MainActivity))
            put("overlayScope", OverlayService.scope(this@MainActivity))
            put("usageGranted", OverlayService.hasUsageAccess(this@MainActivity))
            put("wallpaper", CardWallpaperService.isActive(this@MainActivity))
            put("wallpaperWide", getSharedPreferences(CardWallpaperService.PREFS, 0)
                .getBoolean(CardWallpaperService.KEY_WIDE, false))
        })
        json.put("state", state)
        return json
    }

    private fun reply(result: JSONObject) {
        if (!pageReady) {
            if (result.has("state")) pendingState = result.toString()
            return
        }
        main.post { if (pageReady) web.evaluateJavascript("window.__bridgeReply($result)", null) }
    }

    private fun replyError(message: String) {
        reply(JSONObject().put("ok", false).put("error", message))
    }

    private fun replyState() {
        reply(stateJson())
        highlight = ""
    }

    // ---------------------------------------------------------------- bridge

    inner class Bridge {
        @JavascriptInterface
        fun post(raw: String) {
            main.post { handle(raw) }
        }
    }

    private fun handle(raw: String) {
        val message = runCatching { JSONObject(raw) }.getOrNull() ?: return
        val action = message.optString("action")
        val payload = message.optJSONObject("payload") ?: JSONObject()
        if (action == "previewCard") {
            previewCard(payload.optString("size"), payload.optInt("requestId"))
            return
        }
        if (action == "exportData") { startExport(); return }
        if (action == "importData") { startImport(); return }
        if (action == "closeWindow") { moveTaskToBack(true); return }
        if (action == "pickDate") { showDatePicker(payload.optString("value"), payload.optString("field", "date")); return }
        if (action == "pickTime") { showTimePicker(payload.optString("value"), payload.optString("field", "time")); return }
        if (action == "requestNotificationPermission") { openNotificationSettings(); replyState(); return }
        if (action == "requestExactAlarm") { openExactAlarmSettings(); replyState(); return }
        if (action == "pinWidget") {
            pinWidget(payload.optString("size"))
            return
        }
        if (action == "openWidgetGuide") {
            startActivity(
                Intent(this, WidgetGuideActivity::class.java)
                    .putExtra("size", payload.optString("size"))
            )
            reply(JSONObject().put("ok", true))
            return
        }
        if (action == "overlayState") {
            reply(
                JSONObject().put("ok", true).put("on", OverlayService.isOn(this))
                    .put("granted", OverlayService.canDraw(this))
            )
            return
        }
        if (action == "overlayToggle") {
            val want = payload.optBoolean("on")
            if (want && !OverlayService.canDraw(this)) {
                runCatching {
                    startActivity(
                        Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName"))
                    )
                }
                reply(JSONObject().put("ok", false).put("needPermission", true).put("on", false))
                return
            }
            if (want) OverlayService.turnOn(this) else OverlayService.turnOff(this)
            reply(JSONObject().put("ok", true).put("on", OverlayService.isOn(this)))
            return
        }
        if (action == "overlayScope") {
            val want = if (payload.optString("scope") == OverlayService.SCOPE_DESKTOP)
                OverlayService.SCOPE_DESKTOP else OverlayService.SCOPE_TOP
            if (want == OverlayService.SCOPE_DESKTOP && !OverlayService.hasUsageAccess(this)) {
                runCatching { startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)) }
                replyState()
                toast("先给一次「使用情况访问」权限，它才知道你什么时候在桌面")
                return
            }
            OverlayService.setScope(this, want)
            replyState()
            return
        }
        if (action == "overlayRefresh") {
            OverlayService.refresh(this)
            reply(JSONObject().put("ok", true))
            return
        }
        if (action == "wallpaperSet") {
            val want = payload.optBoolean("on")
            if (want) {
                val intent = Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER).putExtra(
                    WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT,
                    CardWallpaperService.component(this)
                )
                val ok = runCatching { startActivity(intent) }.isSuccess
                if (!ok) {
                    // 有些 ROM 只认「壁纸 → 动态壁纸」这条路
                    runCatching {
                        startActivity(Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER))
                    }
                }
                reply(JSONObject().put("ok", true).put("pick", true))
                return
            }
            // 关掉 = 换回一张普通壁纸，交给系统壁纸选择器
            runCatching {
                startActivity(Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER))
            }
            reply(JSONObject().put("ok", true).put("pick", true).put("off", true))
            return
        }
        if (action == "wallpaperPreview") {
            val metrics = resources.displayMetrics
            val wide = payload.optBoolean("wide", false)
            val w = payload.optInt("w", metrics.widthPixels).takeIf { it > 200 } ?: metrics.widthPixels
            val h = payload.optInt("h", metrics.heightPixels).takeIf { it > 200 } ?: metrics.heightPixels
            thread {
                val file = CardPainter(this).renderPreview(w, h, wide)
                reply(
                    JSONObject().put("ok", file != null)
                        .put("path", file?.absolutePath ?: "")
                )
            }
            return
        }
        if (action == "wallpaperSize") {
            val wide = payload.optString("size") == "wide"
            getSharedPreferences(CardWallpaperService.PREFS, 0).edit()
                .putBoolean(CardWallpaperService.KEY_WIDE, wide).apply()
            CardWallpaperService.refresh()
            replyState()
            return
        }
        if (action == "testNotification") {
            Reminders.post(this, "测试通知", "到点就会这样提醒你", "", "test:${System.currentTimeMillis()}")
            replyState()
            return
        }

        if (action == "sync") {
            if (Store.revision > 0 && payload.optInt("rev", -1) == Store.revision) {
                reply(JSONObject().put("ok", true).put("unchanged", true))
                return
            }
            replyState()
            return
        }

        val started = System.currentTimeMillis()
        val (_, error) = Store.mutate { data -> Actions.apply(data, action, payload) }
        if (error != null) {
            replyError(error)
            return
        }
        if (action == "updateSettings" && payload.has("appTheme")) applyBarColors()
        replyState()
        main.removeCallbacks(rescheduleTask)
        main.postDelayed(rescheduleTask, 800)
        CalendarWidget.refreshAll(this)
        OverlayService.refresh(this)
        Reminders.refreshOngoing(this)
        Log.i("CalendarHelper", "action $action 完成于 ${System.currentTimeMillis() - started}ms")
    }

    private fun previewCard(size: String, requestId: Int) {
        fun deliver(image: String) {
            if (!isDestroyed && !isFinishing) {
                web.evaluateJavascript("window.__cardPreview && window.__cardPreview($requestId, '$image')", null)
            }
        }
        val bitmap = runCatching {
            val (width, height) = CalendarWidget.previewSize(this, size)
            val view = CalendarWidget.preview(this, size).apply(this, FrameLayout(this))
            view.measure(
                View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY)
            )
            view.layout(0, 0, width, height)
            Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also { view.draw(Canvas(it)) }
        }.getOrElse { return deliver("") }
        thread {
            val image = runCatching {
                val bytes = ByteArrayOutputStream()
                check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes))
                "data:image/png;base64," + Base64.encodeToString(bytes.toByteArray(), Base64.NO_WRAP)
            }.getOrDefault("")
            bitmap.recycle()
            main.post { deliver(image) }
        }
    }

    private fun pinWidget(size: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            reply(JSONObject().put("ok", false).put("error", "这个系统不支持一键添加，长按桌面手动添加"))
            return
        }
        val cls = when (size) {
            "wide" -> WideWidget::class.java
            "large" -> LargeWidget::class.java
            "month" -> MonthWidget::class.java
            "focus" -> FocusWidget::class.java
            else -> SmallWidget::class.java
        }
        val manager = getSystemService(AppWidgetManager::class.java)
        Log.i("CalendarHelper", "pinWidget $size supported=${manager?.isRequestPinAppWidgetSupported}")
        if (manager == null || !manager.isRequestPinAppWidgetSupported) {
            reply(JSONObject().put("ok", false).put("error", "桌面不支持一键添加，长按桌面手动添加"))
            return
        }
        manager.requestPinAppWidget(ComponentName(this, cls), null, null)
        reply(JSONObject().put("ok", true).put("state", Logic.buildState(Store.load(), "", Store.revision).optJSONObject("state")))
    }

    // ------------------------------------------------------- export / import

    private fun startExport() {
        pendingExport = true
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, "菜鱼日历小助手-${LocalDate.now()}.json")
        }
        startActivityForResult(intent, 31)
    }

    private fun startImport() {
        pendingImport = true
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
        }
        startActivityForResult(intent, 32)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val uri: Uri? = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            pendingExport = false
            pendingImport = false
            replyState()
            return
        }
        when (requestCode) {
            31 -> if (pendingExport) {
                pendingExport = false
                runCatching {
                    contentResolver.openOutputStream(uri)?.use { out ->
                        out.write(Store.load().toString(2).toByteArray(Charsets.UTF_8))
                    }
                }.onSuccess { toast("已导出") }.onFailure { toast("导出失败：${it.message}") }
                replyState()
            }
            32 -> if (pendingImport) {
                pendingImport = false
                val text = runCatching {
                    contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
                }.getOrNull()
                val parsed = runCatching { text?.let { JSONObject(it) } }.getOrNull()
                if (parsed == null || (parsed.optJSONArray("todos") == null &&
                        parsed.optJSONArray("birthdays") == null && parsed.optJSONArray("events") == null)
                ) {
                    toast("这个文件不是菜鱼日历小助手的备份")
                    replyError("这个文件里没有待办、生日或纪念日")
                    return
                }
                val backup = File(Store.dir(), "backups").apply { mkdirs() }
                runCatching {
                    Store.dataFile().copyTo(File(backup, "data-before-import-${System.currentTimeMillis()}.json"))
                }
                Store.save(parsed)
                thread { Reminders.reschedule(this) }
                toast("已导入")
                replyState()
            }
        }
    }

    // ------------------------------------------------------------ android 能力

    private fun toast(text: String) = Toast.makeText(this, text, Toast.LENGTH_SHORT).show()

    /** 安卓的网页 date 输入框是空白框，直接用系统选择器，结果回填到页面里那两个隐藏 input。 */
    private fun showDatePicker(value: String, field: String) {
        val base = runCatching { LocalDate.parse(value) }.getOrNull() ?: LocalDate.now()
        DatePickerDialog(this, { _, year, month, day ->
            val text = String.format("%04d-%02d-%02d", year, month + 1, day)
            web.evaluateJavascript("window.__pickerResult('$field','$text')", null)
        }, base.year, base.monthValue - 1, base.dayOfMonth).show()
    }

    private fun showTimePicker(value: String, field: String) {
        val parts = value.split(":")
        val hour = parts.getOrNull(0)?.toIntOrNull() ?: 9
        val minute = parts.getOrNull(1)?.toIntOrNull() ?: 0
        TimePickerDialog(this, { _, h, m ->
            val text = String.format("%02d:%02d", h, m)
            web.evaluateJavascript("window.__pickerResult('$field','$text')", null)
        }, hour, minute, true).show()
    }

    private fun openNotificationSettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 21)
            return
        }
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        runCatching { startActivity(intent) }.onFailure { toast("请在系统设置里打开通知") }
    }

    private fun openExactAlarmSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) { toast("这个系统版本不需要额外授权"); return }
        val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
            data = Uri.parse("package:$packageName")
        }
        runCatching { startActivity(intent) }.onFailure { toast("请在系统设置里允许闹钟和提醒") }
    }

    fun notificationGranted(): Boolean = Reminders.canPostNotifications(this)

    fun exactAlarmGranted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val manager = getSystemService(AlarmManager::class.java)
        return manager?.canScheduleExactAlarms() ?: false
    }
}

@Suppress("DEPRECATION")
internal fun android.view.Window.applyCardBars(paper: Int, night: Boolean) {
    statusBarColor = paper
    navigationBarColor = paper
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
        val light = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
        // 窗口还没挂上 decor 时取不到 controller，先跳过，等视图挂好再调一次
        runCatching { insetsController }?.getOrNull()?.setSystemBarsAppearance(if (night) 0 else light, light)
    } else {
        val light = View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
        val flags = decorView.systemUiVisibility
        decorView.systemUiVisibility = if (night) flags and light.inv() else flags or light
    }
}
