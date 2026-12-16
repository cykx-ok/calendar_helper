package com.local.todobirthday

import android.app.Activity
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.GestureDetector
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView

/**
 * 卡片选择器：横向翻页挑「这张卡讲什么」。
 *
 * 五个内容：汇总 / 待办 / 生日 / 纪念日 / 月历。
 * 每一页都是真卡片（和桌面上同一份 layout），翻页即预览，不用先加再删。
 */
class CardPicker(
    private val activity: Activity,
    private val sizes: List<String>,
    private var size: String,
    private var content: CardContent,
) {

    companion object {
        /** 从引导页点「放进桌面」时，配置页接着用这个内容，不用再选一遍。 */
        var pending: CardContent? = null
        val CONTENTS = listOf(CardContent.ALL, CardContent.TODO, CardContent.BIRTHDAY, CardContent.EVENT)
    }

    private val night by lazy { Store.load().optJSONObject("settings")?.optString("appTheme") != "day" }
    private val palette by lazy { CardTheme(activity, if (night) "ocean" else "day") }
    private val ink get() = palette.ink
    private val ink2 get() = palette.secondary
    private val accent get() = palette.accent
    private val line get() = palette.line
    private val accentInk get() = Color.parseColor(if (night) "#182140" else "#FFFFFF")

    var onConfirm: ((String, CardContent) -> Unit)? = null
    var onChange: ((String, CardContent) -> Unit)? = null
    val view: LinearLayout

    private val stage: FrameLayout
    private val title: TextView
    private val hint: TextView
    private val dots: LinearLayout
    private val sizeRow: LinearLayout
    private var index = 0
    private var pages: List<CardContent> = emptyList()
    private val gesture by lazy { GestureDetector(activity, object : GestureDetector.SimpleOnGestureListener() {
        override fun onDown(e: MotionEvent): Boolean = true

        override fun onFling(e1: MotionEvent?, e2: MotionEvent, vx: Float, vy: Float): Boolean {
            if (e1 == null) return false
            val dx = e2.x - e1.x
            if (kotlin.math.abs(dx) < 48f || kotlin.math.abs(vx) < 120f) return false
            if (dx < 0) go(index + 1) else go(index - 1)
            return true
        }
    }) }

    init {
        pages = pageList()
        index = pages.indexOf(content).takeIf { it >= 0 } ?: 0
        content = pages.getOrElse(0) { CardContent.ALL }

        view = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(16), dp(8), dp(16), dp(8))
        }

        title = TextView(activity).apply {
            setTextColor(ink)
            textSize = 19f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        view.addView(title, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(4) })

        hint = TextView(activity).apply {
            setTextColor(ink2)
            textSize = 12f
            setLineSpacing(dp(2).toFloat(), 1f)
        }
        view.addView(hint, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(6) })

        // 卡片舞台：两侧箭头 + 中间真卡
        val stageRow = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val arrowL = arrow("‹")
        val arrowR = arrow("›")
        stage = FrameLayout(activity).apply {
            setPadding(dp(4), dp(10), dp(4), dp(10))
            background = GradientDrawable().apply {
                cornerRadius = dp(22).toFloat()
                setColor(if (night) Color.parseColor("#0E1630") else Color.parseColor("#D2EAF2"))
            }
            setOnTouchListener { v, event ->
                // 预览卡上的 PendingIntent 不能真点开应用，整块区域只用来翻页。
                gesture.onTouchEvent(event)
                if (event.actionMasked == MotionEvent.ACTION_DOWN) v.isPressed = true
                if (event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL) v.isPressed = false
                true
            }
        }
        arrowL.setOnClickListener { go(index - 1) }
        arrowR.setOnClickListener { go(index + 1) }
        stageRow.addView(arrowL, LinearLayout.LayoutParams(dp(24), dp(48)))
        stageRow.addView(stage, LinearLayout.LayoutParams(0, -2, 1f))
        stageRow.addView(arrowR, LinearLayout.LayoutParams(dp(24), dp(48)))
        view.addView(stageRow, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })

        dots = LinearLayout(activity).apply { gravity = Gravity.CENTER }
        view.addView(dots, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(6) })

        sizeRow = LinearLayout(activity).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        view.addView(sizeRow, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(12) })

        val confirm = TextView(activity).apply {
            text = if (sizes.size > 1) "放进桌面" else "就用这张"
            setTextColor(accentInk)
            textSize = 14f
            gravity = Gravity.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            background = GradientDrawable().apply {
                cornerRadius = dp(13).toFloat()
                setColor(accent)
            }
            setOnClickListener { onConfirm?.invoke(size, content) }
        }
        view.addView(confirm, LinearLayout.LayoutParams(-1, dp(48)).apply { topMargin = dp(14) })

        render()
    }

    private fun pageList(): List<CardContent> = if (size == "month") listOf(CardContent.ALL) else CONTENTS

    private fun arrow(label: String) = TextView(activity).apply {
        text = label
        setTextColor(ink2)
        textSize = 22f
        gravity = Gravity.CENTER
        alpha = 0.55f
    }

    private fun dp(v: Int): Int = (v * activity.resources.displayMetrics.density).toInt()

    /** 预览是「看到的样子」，不是「能点的卡片」：把所有点击都摘掉，翻页手势才不会被吞。 */
    private fun stripClicks(view: android.view.View) {
        view.isClickable = false
        view.isLongClickable = false
        view.setOnClickListener(null)
        if (view is android.view.ViewGroup) {
            for (i in 0 until view.childCount) stripClicks(view.getChildAt(i))
        }
    }

    private fun go(target: Int) {
        if (pages.isEmpty()) return
        val next = (target + pages.size) % pages.size
        if (next == index) return
        index = next
        content = pages[index]
        render()
    }

    fun select(content: CardContent) {
        val at = pages.indexOf(content)
        if (at >= 0 && at != index) {
            index = at
            this.content = content
            render()
        }
    }

    private fun render() {
        if (size == "month") {
            title.text = "月历"
            hint.text = "整月一格一格，待办、生日、纪念日照颜色点出来"
        } else {
            title.text = content.title
            hint.text = content.hint
        }
        stage.removeAllViews()
        val views = if (size == "month") CalendarWidget.preview(activity, "month") else CalendarWidget.preview(activity, size, content)
        val applied = views.apply(activity, FrameLayout(activity))
        stripClicks(applied)
        val (w, h) = CalendarWidget.previewSize(activity, size)
        // 大卡在手机上要缩一点，别把按钮顶出屏幕
        val scale = if (size == "large" || size == "month" || size == "focus") 0.92f else 1f
        stage.addView(applied, FrameLayout.LayoutParams((w * scale).toInt(), (h * scale).toInt()).apply { gravity = Gravity.CENTER })

        dots.removeAllViews()
        if (pages.size > 1) {
            pages.forEachIndexed { i, _ ->
                dots.addView(View(activity).apply {
                    background = GradientDrawable().apply {
                        shape = GradientDrawable.OVAL
                        setColor(if (i == index) accent else line)
                    }
                }, LinearLayout.LayoutParams(dp(if (i == index) 8 else 6), dp(if (i == index) 8 else 6)).apply {
                    leftMargin = dp(3)
                    rightMargin = dp(3)
                })
            }
        }
        buildSizes()
        onChange?.invoke(size, content)
    }

    private fun buildSizes() {
        sizeRow.removeAllViews()
        if (sizes.size <= 1) return
        listOf("small" to "小卡", "wide" to "横条", "large" to "概览", "focus" to "大数字", "month" to "月历").forEach { (key, label) ->
            if (key !in sizes) return@forEach
            val active = key == size
            sizeRow.addView(TextView(activity).apply {
                text = label
                textSize = 12f
                gravity = Gravity.CENTER
                setPadding(dp(14), dp(8), dp(14), dp(8))
                setTextColor(if (active) accentInk else ink2)
                typeface = Typeface.create(Typeface.DEFAULT, if (active) Typeface.BOLD else Typeface.NORMAL)
                background = GradientDrawable().apply {
                    cornerRadius = dp(20).toFloat()
                    if (active) setColor(accent) else { setStroke(dp(1), line); setColor(Color.TRANSPARENT) }
                }
                setOnClickListener {
                    if (size != key) {
                        size = key
                        pages = pageList()
                        index = if (key == "month") 0 else pages.indexOf(content).coerceAtLeast(0)
                        content = pages.getOrElse(index) { CardContent.ALL }
                        render()
                    }
                }
            }, LinearLayout.LayoutParams(-2, -2).apply {
                rightMargin = dp(8)
            })
        }
    }
}
