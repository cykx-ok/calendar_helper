package com.local.todobirthday

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * 添加卡片时的第一页：先选「这张卡讲什么」。
 *
 * 系统桌面长按 → 小组件 → 拖到桌面，会先进到这里；在应用里点「放进桌面」也会进来，
 * 并且自动停在刚才预览的那一页。选完点「就用这张」，卡片才真正落下。
 */
class WidgetConfigureActivity : Activity() {

    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        Store.init(this)
        widgetId = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        val provider = intent?.component?.className.orEmpty()
        val size = when {
            provider.endsWith("SmallWidget") -> "small"
            provider.endsWith("WideWidget") -> "wide"
            provider.endsWith("LargeWidget") -> "large"
            provider.endsWith("MonthWidget") -> "month"
            else -> "wide"
        }
        val night = Store.load().optJSONObject("settings")?.optString("appTheme") != "day"
        val paper = if (night) Color.parseColor("#0E1630") else Color.parseColor("#F5F0E8")
        val ink = if (night) Color.parseColor("#F6F7FF") else Color.parseColor("#252320")
        val ink2 = if (night) Color.parseColor("#C5CBEA") else Color.parseColor("#706B65")
        window.applyCardBars(paper, night)

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(paper)
        }
        val top = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            setPadding(dp(16), dp(10), dp(12), dp(0))
        }
        top.addView(TextView(this).apply {
            text = "桌面卡片"
            setTextColor(ink)
            textSize = 16f
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            letterSpacing = 0.02f
        }, LinearLayout.LayoutParams(0, -2, 1f))
        top.addView(TextView(this).apply {
            text = "取消"
            setTextColor(ink2)
            textSize = 13f
            setPadding(dp(12), dp(6), dp(4), dp(6))
            setOnClickListener { finish() }
        })
        root.addView(top, LinearLayout.LayoutParams(-1, -2))

        val scroll = ScrollView(this)
        val initial = CardPicker.pending ?: CalendarWidget.contentOf(this, widgetId)
        val picker = CardPicker(this, listOf(size), size, initial)
        picker.onConfirm = { pickedSize, pickedContent ->
            CalendarWidget.setContent(this, widgetId, pickedContent)
            CardPicker.pending = null
            val manager = AppWidgetManager.getInstance(this)
            CalendarWidget.update(this, manager, widgetId, CalendarWidget.sizeClass(pickedSize))
            setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
            finish()
        }
        scroll.addView(picker.view)
        root.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        setContentView(root)
        window.decorView.post { window.applyCardBars(paper, night) }
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()
}