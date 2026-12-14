package com.local.todobirthday

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

/**
 * 桌面卡片引导页。
 *
 * 真机上（尤其 realme / OPPO）requestPinAppWidget 常常「返回成功但什么都不弹」，
 * 用户点了尺寸以后毫无反馈，就会觉得「不知道怎么产生组件」。
 * 所以点尺寸先进这一页：先把卡片按真实尺寸渲染出来给他看，再给三步手动添加的路径。
 */
class WidgetGuideActivity : Activity() {

    companion object {
        const val ACTION_PIN_RESULT = "com.local.todobirthday.PIN_RESULT"
    }


    private lateinit var previewHost: FrameLayout
    private lateinit var chipRow: LinearLayout
    private lateinit var hint: TextView
    private var size = "small"

    private val pinReceiver = object : android.content.BroadcastReceiver() {
        override fun onReceive(context: android.content.Context?, intent: android.content.Intent?) {
            val id = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1) ?: -1
            logPin("callback id=$id")
            if (id != -1) {
                hint.visibility = View.VISIBLE
                hint.text = "已经放到桌面上了，回桌面就能看到这张卡片。"
            }
        }
    }

    /** 真机排查用：把 pin 的真实结果写进应用私有文件，`run-as ... cat files/pin.log` 能看。 */
    private fun logPin(msg: String) {
        runCatching {
            java.io.File(filesDir, "pin.log").appendText("${System.currentTimeMillis()} $msg\n")
        }
    }

    private val night by lazy { Store.load().optJSONObject("settings")?.optString("appTheme") != "day" }

    private fun color(light: String, dark: String): Int = Color.parseColor(if (night) dark else light)

    private val palette by lazy { CardTheme(this, if (night) "ocean" else "day") }
    private val paper get() = palette.background
    private val ink get() = palette.ink
    private val ink2 get() = palette.secondary
    private val ink3 get() = palette.secondary
    private val terra get() = palette.accent
    private val terraInk get() = color("#FFFFFF", "#182140")
    private val card get() = color("#FFFFFF", "#222E53")
    private val line get() = color("#CADFE8", "#435076")

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        size = intent?.getStringExtra("size")?.takeIf { it in listOf("wide", "large", "month") } ?: "small"
        Store.init(this)
        window.applyCardBars(paper, night)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(paper)
            setPadding(dp(14), dp(14), dp(14), dp(10))
        }

        // 顶栏
        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        top.addView(TextView(this).apply {
            text = "桌面卡片"
            setTextColor(ink)
            textSize = 17f
            setTypeface(typeface, Typeface.BOLD)
            letterSpacing = 0.02f
        }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        top.addView(TextView(this).apply {
            text = "关闭"
            setTextColor(ink2)
            textSize = 13f
            setPadding(dp(12), dp(6), dp(4), dp(6))
            setOnClickListener { finish() }
        })
        root.addView(top, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        val scroll = ScrollView(this).apply { isFillViewport = true }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(0, dp(10), 0, dp(4))
        }
        scroll.addView(body, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT))
        root.addView(scroll, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f))

        body.addView(TextView(this).apply {
            text = "点桌面卡片的鱼或 ◐ 切换配色，循环回到全局主题"
            setTextColor(ink3)
            textSize = 11f
            letterSpacing = 0.06f
        })

        // 预览舞台
        previewHost = FrameLayout(this).apply {
            setPadding(dp(6), dp(14), dp(6), dp(14))
            minimumHeight = dp(200)
            background = GradientDrawable().apply {
                cornerRadius = dp(22).toFloat()
                setColor(color("#D2EAF2", "#0E1630"))
            }
        }
        body.addView(previewHost, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(10) })

        // 尺寸切换
        chipRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        body.addView(chipRow, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(12) })
        buildChips()

        // 三步
        body.addView(TextView(this).apply {
            text = "怎么放到桌面"
            setTextColor(ink)
            textSize = 14f
            setTypeface(typeface, Typeface.BOLD)
        }, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(20) })

        val steps = listOf(
            "点下面的按钮，系统会问要不要「添加到主屏幕」",
            "弹出来就点「添加」，卡片直接落在桌面上",
            "没弹出来也别急——国产系统经常吞掉这个弹窗，用右边的浮窗卡片一样能在桌面看到"
        )
        steps.forEachIndexed { index, text ->
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.TOP
            }
            row.addView(TextView(this).apply {
                this.text = (index + 1).toString()
                setTextColor(terra)
                textSize = 11f
                gravity = Gravity.CENTER
                setTypeface(typeface, Typeface.BOLD)
                background = GradientDrawable().apply {
                    cornerRadius = dp(11).toFloat()
                    setColor(color("#D9EFF4", "#273659"))
                }
            }, LinearLayout.LayoutParams(dp(22), dp(22)).apply { topMargin = dp(1) })
            row.addView(TextView(this).apply {
                this.text = text
                setTextColor(ink2)
                textSize = 12.5f
                setLineSpacing(dp(2).toFloat(), 1f)
            }, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply { leftMargin = dp(10) })
            body.addView(row, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { topMargin = dp(10) })
        }

        hint = TextView(this).apply {
            text = ""
            setTextColor(ink3)
            textSize = 11.5f
            setLineSpacing(dp(2).toFloat(), 1f)
            visibility = View.GONE
        }
        body.addView(hint, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(14) })

        // 底部动作
        val actions = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        actions.addView(TextView(this).apply {
            text = "一键放进桌面"
            setTextColor(terraInk)
            textSize = 13f
            gravity = Gravity.CENTER
            setTypeface(typeface, Typeface.BOLD)
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(terra)
            }
            setOnClickListener { pin() }
        }, LinearLayout.LayoutParams(0, dp(46), 1f))
        actions.addView(TextView(this).apply {
            text = "浮窗卡片"
            setTextColor(ink2)
            textSize = 13f
            gravity = Gravity.CENTER
            setTypeface(typeface, Typeface.BOLD)
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), line)
                setColor(Color.TRANSPARENT)
            }
            setOnClickListener { useOverlay() }
        }, LinearLayout.LayoutParams(0, dp(46), 1f).apply { leftMargin = dp(10) })
        root.addView(actions, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(8) })

        setContentView(root)
        window.decorView.post { window.applyCardBars(paper, night) }
        renderPreview()
        applyInsets(root)
        val filter = android.content.IntentFilter(ACTION_PIN_RESULT)
        runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(pinReceiver, filter, android.content.Context.RECEIVER_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(pinReceiver, filter)
            }
        }
    }

    /** Android 15+ 强制 edge-to-edge，这里自己让出状态栏，别把标题压在系统栏下面。 */
    private fun applyInsets(root: View) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            runCatching { window.setDecorFitsSystemWindows(false) }
        }
        val baseTop = dp(14)
        val baseBottom = dp(10)
        val update = { insets: android.view.WindowInsets? ->
            if (insets != null) {
                val bars = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R)
                    insets.getInsets(android.view.WindowInsets.Type.systemBars() or android.view.WindowInsets.Type.displayCutout())
                else null
                val top = baseTop + (bars?.top ?: 0)
                val bottom = baseBottom + (bars?.bottom ?: 0)
                if (root.paddingTop != top || root.paddingBottom != bottom) {
                    root.setPadding(dp(14), top, dp(14), bottom)
                }
            }
        }
        root.setOnApplyWindowInsetsListener { _, insets -> update(insets); insets }
        root.post { update(root.rootWindowInsets) }
    }

    override fun onResume() {
        super.onResume()
        OverlayService.setAppForeground(true)
    }

    override fun onPause() {
        super.onPause()
        OverlayService.setAppForeground(false)
    }

    override fun onDestroy() {
        runCatching { unregisterReceiver(pinReceiver) }
        super.onDestroy()
    }

    private fun buildChips() {
        chipRow.removeAllViews()
        listOf("small" to "小卡", "wide" to "横条", "large" to "概览", "month" to "月历").forEach { (key, label) ->
            val active = key == size
            chipRow.addView(TextView(this).apply {
                text = label
                textSize = 12f
                gravity = Gravity.CENTER
                setPadding(dp(14), dp(8), dp(14), dp(8))
                setTextColor(if (active) terraInk else ink2)
                setTypeface(typeface, if (active) Typeface.BOLD else Typeface.NORMAL)
                background = GradientDrawable().apply {
                    cornerRadius = dp(20).toFloat()
                    if (active) setColor(terra) else { setStroke(dp(1), line); setColor(Color.TRANSPARENT) }
                }
                setOnClickListener {
                    if (size != key) {
                        size = key
                        buildChips()
                        renderPreview()
                    }
                }
            }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.WRAP_CONTENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
                rightMargin = dp(8)
            })
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        renderPreview()
    }

    private fun renderPreview() {
        previewHost.removeAllViews()
        val views = CalendarWidget.preview(this, size)
        val applied = views.apply(this, FrameLayout(this))
        val (width, height) = CalendarWidget.previewSize(this, size)
        previewHost.addView(applied, FrameLayout.LayoutParams(width, height).apply { gravity = Gravity.CENTER })
    }

    private fun pin() {
        val manager = getSystemService(AppWidgetManager::class.java)
        val cls = when (size) {
            "wide" -> WideWidget::class.java
            "large" -> LargeWidget::class.java
            "month" -> MonthWidget::class.java
            else -> SmallWidget::class.java
        }
        val name = ComponentName(this, cls)
        val before = runCatching { manager?.getAppWidgetIds(name)?.size ?: 0 }.getOrDefault(0)
        val callback = android.app.PendingIntent.getBroadcast(
            this, 0,
            android.content.Intent(ACTION_PIN_RESULT).setPackage(packageName),
            android.app.PendingIntent.FLAG_UPDATE_CURRENT or android.app.PendingIntent.FLAG_IMMUTABLE
        )
        val requested = runCatching {
            manager != null && manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(name, null, callback)
        }.onFailure { logPin("throw ${it.message}") }.getOrDefault(false)
        logPin("pin size=$size requested=$requested supported=${manager?.isRequestPinAppWidgetSupported}")

        hint.visibility = View.VISIBLE
        if (!requested) {
            hint.text = "这台手机的系统不支持一键添加，按上面三步手动放就行，30 秒的事。"
            return
        }
        hint.text = "正在打开系统的添加窗口…"
        // 关键：系统的「添加卡片」对话框属于桌面进程，它只会浮在桌面那一层上。
        // 我们全屏盖在前面时它会被压在底下，所以请求发出后把自己退到后台。
        window.decorView.postDelayed({
            runCatching { moveTaskToBack(true) }
        }, 350)
        // 真机（realme / OPPO 等）经常「返回成功但什么都不弹」，两秒半后自己核对一下。
        android.os.Handler(mainLooper).postDelayed({
            val after = runCatching { manager?.getAppWidgetIds(name)?.size ?: 0 }.getOrDefault(0)
            if (after > before) {
                hint.text = "放好了，回桌面就能看到这张卡片。"
            } else if (OverlayService.canDraw(this)) {
                hint.text = "系统把添加窗口吞了（这台 realme 就是这样）。点右边「浮窗卡片」，一样能在桌面看到，还能随便拖。"
            } else {
                hint.text = "系统把添加窗口吞了（这台 realme 就是这样）。点右边「浮窗卡片」，允许一次悬浮窗就行。"
            }
        }, 2600)
    }

    /** 系统桌面不收第三方卡片的机器上，用悬浮窗在桌面浮一张自己画的卡。 */
    private fun useOverlay() {
        if (!OverlayService.canDraw(this)) {
            Toast.makeText(this, "先在列表里打开「菜鱼日历小助手」的开关，回来再点一次", Toast.LENGTH_LONG).show()
            runCatching {
                startActivity(
                    Intent(
                        android.provider.Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                        android.net.Uri.parse("package:$packageName")
                    )
                )
            }
            return
        }
        OverlayService.turnOn(this)
        Toast.makeText(this, "浮窗卡片打开了，回桌面看看", Toast.LENGTH_SHORT).show()
        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK
        })
    }
}
