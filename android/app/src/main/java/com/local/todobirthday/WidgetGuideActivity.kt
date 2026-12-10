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

    private lateinit var previewHost: FrameLayout
    private lateinit var chipRow: LinearLayout
    private lateinit var hint: TextView
    private var size = "small"

    private val night: Boolean
        get() = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES

    private fun color(light: String, dark: String): Int = Color.parseColor(if (night) dark else light)

    private val paper get() = color("#F5F0E8", "#161210")
    private val ink get() = color("#221E19", "#F2ECE3")
    private val ink2 get() = color("#6E6455", "#B3A693")
    private val ink3 get() = color("#A1937F", "#7E7263")
    private val terra get() = color("#B4562F", "#D4845A")
    private val terraInk get() = color("#FFF8F1", "#241B13")
    private val card get() = color("#FFFCF7", "#221D18")
    private val line get() = color("#E6DED2", "#3A322A")

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        size = intent?.getStringExtra("size") ?: "small"
        Store.init(this)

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
            text = "这就是它在桌面上的样子"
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
                setColor(color("#EFE7DA", "#1D1915"))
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
            "回到桌面，长按空白处 2 秒，等图标开始晃",
            "点底部「卡片」（其他手机叫「小组件」）",
            "找到「日历小帮手」，选好尺寸拖到桌面上"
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
                    setColor(color("#F1E4D8", "#2A211B"))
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
            text = "去桌面"
            setTextColor(ink2)
            textSize = 13f
            gravity = Gravity.CENTER
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setStroke(dp(1), line)
                setColor(Color.TRANSPARENT)
            }
            setOnClickListener {
                startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                })
            }
        }, LinearLayout.LayoutParams(0, dp(46), 1f).apply { leftMargin = dp(10) })
        root.addView(actions, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply { topMargin = dp(8) })

        setContentView(root)
        renderPreview()
        applyInsets(root)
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

    private fun buildChips() {
        chipRow.removeAllViews()
        listOf("small" to "2×2 小卡", "wide" to "4×2 横条", "large" to "4×4 大板").forEach { (key, label) ->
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

    private fun renderPreview() {
        previewHost.removeAllViews()
        val views = CalendarWidget.preview(this, size)
        val applied = views.apply(this, FrameLayout(this))
        val width: Int
        val height: Int
        when (size) {
            "wide" -> { width = dp(320); height = dp(150) }
            "large" -> { width = dp(320); height = dp(320) }
            else -> { width = dp(168); height = dp(168) }
        }
        previewHost.addView(applied, FrameLayout.LayoutParams(width, height).apply { gravity = Gravity.CENTER })
    }

    private fun pin() {
        val manager = getSystemService(AppWidgetManager::class.java)
        val cls = when (size) {
            "wide" -> WideWidget::class.java
            "large" -> LargeWidget::class.java
            else -> SmallWidget::class.java
        }
        val name = ComponentName(this, cls)
        val before = runCatching { manager?.getAppWidgetIds(name)?.size ?: 0 }.getOrDefault(0)
        val requested = runCatching {
            manager != null && manager.isRequestPinAppWidgetSupported &&
                manager.requestPinAppWidget(name, null, null)
        }.getOrDefault(false)

        hint.visibility = View.VISIBLE
        if (!requested) {
            hint.text = "这台手机的系统不支持一键添加，按上面三步手动放就行，30 秒的事。"
            return
        }
        hint.text = "已经向系统发出请求，正在等它弹「添加到主屏幕」…"
        // 真机（realme / OPPO 等）经常「返回成功但什么都不弹」，两秒半后自己核对一下。
        android.os.Handler(mainLooper).postDelayed({
            val after = runCatching { manager?.getAppWidgetIds(name)?.size ?: 0 }.getOrDefault(0)
            hint.text = if (after > before) {
                "放好了，回桌面就能看到这张卡片。"
            } else {
                "系统没有弹窗，说明这台手机不响应一键添加。按上面三步手动放：长按桌面空白处 →「卡片」→ 找到「日历小帮手」。"
            }
        }, 2600)
    }
}
