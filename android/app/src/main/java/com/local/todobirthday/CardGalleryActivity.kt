package com.local.todobirthday

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * 卡片总览：把四种内容、四种尺寸一次性铺开。
 *
 * 用来讲清「这套卡到底有几种」，也是截图与文档的来源。
 * 不进主界面，只有带 openGallery 进来时才出现。
 */
class CardGalleryActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.init(this)
        Store.load()
        val night = Store.load().optJSONObject("settings")?.optString("appTheme") != "day"
        val paper = Color.parseColor(if (night) "#0E1630" else "#F5F0E8")
        val ink = Color.parseColor(if (night) "#F6F7FF" else "#252320")
        val ink2 = Color.parseColor(if (night) "#C5CBEA" else "#706B65")

        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(paper)
            setPadding(dp(20), dp(24), dp(20), dp(24))
        }
        val scroll = ScrollView(this).apply { addView(body) }
        setContentView(scroll)

        val mode = intent?.getStringExtra("openGallery") ?: ""
        val page = intent?.getIntExtra("galleryPage", 0) ?: 0
        if (mode == "single-small" || mode == "single-wide") {
            val size = if (mode.endsWith("small")) "small" else "wide"
            heading(body, if (size == "small") "小卡 2×2" else "横条 4×2", ink)
            sub(body, if (size == "small") "只有两行，放在边角刚好" else "左边日期，右边三行；放不下点底部翻页", ink2)
            val row = LinearLayout(this).apply { gravity = Gravity.CENTER_HORIZONTAL }
            body.addView(row, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(18) })
            row.addView(cell(size, CardContent.ALL, "", 1f, page), LinearLayout.LayoutParams(-2, -2))
            return
        }
        if (mode.startsWith("single-")) {
            val content = when (mode.removePrefix("single-")) {
                "todo" -> CardContent.TODO
                "birthday" -> CardContent.BIRTHDAY
                "event" -> CardContent.EVENT
                else -> CardContent.ALL
            }
            heading(body, content.title, ink)
            sub(body, content.hint, ink2)
            val row = LinearLayout(this).apply { gravity = Gravity.CENTER_HORIZONTAL }
            body.addView(row, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(18) })
            row.addView(cell("large", content, content.title, 1f, page), LinearLayout.LayoutParams(-2, -2))
            return
        }
        if (mode == "month") {
            heading(body, "月历 4×4", ink)
            sub(body, "整月一格一格，待办、生日、纪念日照颜色点出来。", ink2)
            val row = LinearLayout(this).apply { gravity = Gravity.CENTER }
            body.addView(row, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(16) })
            row.addView(cell("month", CardContent.ALL, "月历 4×4"), LinearLayout.LayoutParams(-2, -2))
            return
        }
        heading(body, "一张卡，只讲一件事", ink)
        sub(body, "汇总、待办、生日、纪念日四种内容，小卡到月历四种尺寸 —— 桌面上想看到什么，就挑哪一张。", ink2)

        label(body, "内容 · 概览卡 4×4", ink2, 22)
        val grid = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        body.addView(grid, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })
        listOf(
            CardContent.ALL to "汇总",
            CardContent.TODO to "待办",
            CardContent.BIRTHDAY to "生日",
            CardContent.EVENT to "纪念日"
        ).chunked(2).forEach { pair ->
            val row = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            pair.forEach { (content, name) ->
                row.addView(cell("large", content, name), LinearLayout.LayoutParams(0, -2, 1f).apply { rightMargin = dp(8) })
            }
            grid.addView(row, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(10) })
        }

        label(body, "尺寸 · 汇总卡", ink2, 24)
        val sizesRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        body.addView(sizesRow, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(8) })
        listOf("small" to "小卡 2×2", "wide" to "横条 4×2").forEach { (size, name) ->
            sizesRow.addView(cell(size, CardContent.ALL, name), LinearLayout.LayoutParams(0, -2, 1f).apply { rightMargin = dp(8) })
        }
        val monthRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        body.addView(monthRow, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(14) })
        monthRow.addView(cell("month", CardContent.ALL, "月历 4×4"), LinearLayout.LayoutParams(-2, -2))
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun heading(parent: LinearLayout, text: String, color: Int) {
        parent.addView(TextView(this).apply {
            this.text = text
            setTextColor(color)
            textSize = 21f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        })
    }

    private fun sub(parent: LinearLayout, text: String, color: Int) {
        parent.addView(TextView(this).apply {
            this.text = text
            setTextColor(color)
            textSize = 12.5f
            setLineSpacing(dp(3).toFloat(), 1f)
            setPadding(0, dp(8), 0, 0)
        })
    }

    private fun label(parent: LinearLayout, text: String, color: Int, top: Int) {
        parent.addView(TextView(this).apply {
            this.text = text
            setTextColor(color)
            textSize = 10f
            letterSpacing = 0.14f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }, LinearLayout.LayoutParams(-1, -2).apply { topMargin = dp(top) })
    }

    private fun cell(size: String, content: CardContent, name: String, forced: Float? = null, page: Int = 0): View {
        val stack = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }
        val (w, h) = CalendarWidget.previewSize(this, size)
        val scale = forced ?: when (size) {
            "month" -> 0.62f
            "large" -> 0.44f
            "wide" -> 0.60f
            else -> 0.80f
        }
        val frame = FrameLayout(this).apply { clipChildren = false }
        val views = CalendarWidget.preview(this, size, content, page)
        val applied = views.apply(this, FrameLayout(this))
        // 先把卡片按真实 dp 画成位图，再整体缩放；直接缩放 View 会被外框裁掉底部几行。
        applied.measure(
            View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY)
        )
        applied.layout(0, 0, w, h)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        applied.draw(Canvas(bitmap))
        frame.addView(android.widget.ImageView(this).apply {
            setImageBitmap(bitmap)
            scaleType = android.widget.ImageView.ScaleType.FIT_CENTER
        }, FrameLayout.LayoutParams((w * scale).toInt(), (h * scale).toInt()).apply { gravity = Gravity.CENTER })
        frame.addView(View(this).apply {
            background = GradientDrawable().apply {
                cornerRadius = (16 * scale * 4f).toFloat()
                setStroke(dp(1), Color.parseColor("#22FFFFFF"))
            }
        }, FrameLayout.LayoutParams((w * scale).toInt(), (h * scale).toInt()).apply { gravity = Gravity.CENTER })
        stack.addView(frame, LinearLayout.LayoutParams((w * scale).toInt(), (h * scale).toInt()))
        stack.addView(TextView(this).apply {
            text = name
            setTextColor(Color.parseColor(if (size == "month") "#C5CBEA" else "#C5CBEA"))
            textSize = 11f
            gravity = Gravity.CENTER
            setPadding(0, dp(6), 0, 0)
        }, LinearLayout.LayoutParams(-1, -2))
        return stack
    }
}