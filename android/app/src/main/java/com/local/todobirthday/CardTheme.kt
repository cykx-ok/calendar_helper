package com.local.todobirthday

import android.content.Context
import android.widget.RemoteViews

internal class CardTheme(context: Context, name: String?, material: String = "solid") {
    companion object {
        val names = listOf("ocean", "day", "system", "light", "dark", "sage", "dusk")
    }
    val ocean = name == "ocean"
    private val opacity = when (material) {
        "glass" -> 185
        "frost" -> 224
        else -> 255
    }
    private val colors = when (name) {
        "ocean" -> Palette(R.drawable.widget_ocean, R.color.ocean_bg, R.color.ocean_ink, R.color.ocean_ink2, R.color.ocean_accent, R.color.ocean_line)
        "day" -> Palette(R.drawable.widget_day, R.color.day_bg, R.color.day_ink, R.color.day_ink2, R.color.day_accent, R.color.day_line)
        "light" -> Palette(R.drawable.widget_light, R.color.light_bg, R.color.light_ink, R.color.light_ink2, R.color.light_accent, R.color.light_line)
        "dark" -> Palette(R.drawable.widget_dark, R.color.dark_bg, R.color.dark_ink, R.color.dark_ink2, R.color.dark_accent, R.color.dark_line)
        "sage" -> Palette(R.drawable.widget_sage, R.color.sage_bg, R.color.sage_ink, R.color.sage_ink2, R.color.sage_accent, R.color.sage_line)
        "dusk" -> Palette(R.drawable.widget_dusk, R.color.dusk_bg, R.color.dusk_ink, R.color.dusk_ink2, R.color.dusk_accent, R.color.dusk_line)
        else -> Palette(R.drawable.widget_bg, R.color.widget_bg, R.color.widget_ink, R.color.widget_ink2, R.color.widget_accent, R.color.widget_line)
    }
    private class Palette(val drawable: Int, val bg: Int, val ink: Int, val secondary: Int, val accent: Int, val line: Int)

    val background = (context.getColor(colors.bg) and 0xffffff) or (opacity shl 24)
    val ink = context.getColor(colors.ink)
    val secondary = context.getColor(colors.secondary)
    val accent = context.getColor(colors.accent)
    val line = context.getColor(colors.line)

    fun bindRow(views: RemoteViews, row: Int, check: Int) {
        if (colors.drawable == R.drawable.widget_bg) return
        views.setTextColor(row, ink)
        views.setTextColor(check, secondary)
    }

    fun views(context: Context, layout: Int): RemoteViews {
        val fixedLayout = when (layout) {
            R.layout.widget_month -> R.layout.widget_month_fixed
            R.layout.widget_small -> R.layout.widget_small_fixed
            R.layout.widget_wide -> R.layout.widget_wide_fixed
            else -> R.layout.widget_large_fixed
        }
        val system = colors.drawable == R.drawable.widget_bg
        val views = RemoteViews(context.packageName, if (system) layout else fixedLayout)
        views.setImageViewResource(R.id.w_background, colors.drawable)
        views.setInt(R.id.w_background, "setImageAlpha", opacity)
        views.setTextViewText(R.id.w_theme, if (ocean) "🐟" else "◐")
        if (system) return views
        views.setTextColor(R.id.w_theme, accent)
        views.setTextColor(R.id.w_add, accent)
        if (layout == R.layout.widget_month) {
            views.setTextColor(R.id.w_month, ink)
            views.setTextColor(R.id.w_lunar, secondary)
            return views
        }
        views.setTextColor(R.id.w_day, ink)
        views.setTextColor(R.id.w_month, secondary)
        views.setTextColor(R.id.w_lunar, secondary)
        views.setTextColor(R.id.w_label, accent)
        if (layout != R.layout.widget_small) {
            views.setInt(R.id.w_divider, "setBackgroundColor", line)
            views.setTextColor(R.id.w_footer, secondary)
            views.setTextColor(R.id.w_footer_left, secondary)
        }
        views.setTextColor(R.id.w_empty, secondary)
        val rows = if (layout == R.layout.widget_large) 5 else if (layout == R.layout.widget_wide) 3 else 2
        val rowIds = intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5)
        val checkIds = intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5)
        val sideIds = intArrayOf(R.id.w_side1, R.id.w_side2, R.id.w_side3, R.id.w_side4, R.id.w_side5)
        for (i in 0 until rows) {
            views.setTextColor(rowIds[i], ink)
            views.setTextColor(checkIds[i], secondary)
            views.setTextColor(sideIds[i], secondary)
        }
        return views
    }
}