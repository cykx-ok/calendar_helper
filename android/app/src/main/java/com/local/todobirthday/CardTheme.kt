package com.local.todobirthday

import android.content.Context
import android.graphics.Color
import android.widget.RemoteViews

internal class CardTheme(context: Context, val name: String?, material: String = "solid") {
    companion object {
        val names = listOf("ocean", "day", "system", "light", "dark", "sage", "dusk")
        fun label(name: String?) = when (name) {
            "ocean" -> "深海"
            "day" -> "日间"
            "light" -> "浅色"
            "dark" -> "深色"
            "sage" -> "青苔"
            "dusk" -> "暮紫"
            else -> "跟随系统"
        }
    }
    val ocean = name == "ocean"
    private val opacity = when (material) {
        "glass" -> 234
        "frost" -> 246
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
    private val dark = Color.luminance(context.getColor(colors.bg)) < 0.35f
    val warning = if (dark) 0xFFFFBF8E.toInt() else 0xFF9B4025.toInt()
    val surface = if (dark) 0x157A9EE4 else 0x12096F80
    val selection = if (dark) 0x3083EDDA else 0x26096F80

    fun marker(kind: String) = when (kind) {
        "birthday" -> warning
        "event" -> if (dark) 0xFFC6B8FD.toInt() else 0xFF624A9C.toInt()
        else -> accent
    }

    fun views(context: Context, layout: Int): RemoteViews {
        val views = RemoteViews(context.packageName, layout)
        views.setImageViewResource(R.id.w_background, colors.drawable)
        views.setInt(R.id.w_background, "setImageAlpha", opacity)
        views.setImageViewResource(R.id.w_theme, if (dark) R.drawable.widget_fish_night else R.drawable.widget_fish_day)
        views.setTextColor(R.id.w_add, accent)
        views.setTextColor(R.id.w_prev, accent)
        views.setTextColor(R.id.w_next, accent)
        if (layout == R.layout.widget_month) {
            views.setTextColor(R.id.w_month, ink)
            return views
        }
        if (layout == R.layout.widget_focus) {
            views.setTextColor(R.id.w_focus_label, accent)
            views.setTextColor(R.id.w_focus_prefix, secondary)
            views.setTextColor(R.id.w_focus_number, ink)
            views.setTextColor(R.id.w_focus_unit, secondary)
            views.setTextColor(R.id.w_focus_title, ink)
            views.setTextColor(R.id.w_focus_date, secondary)
            views.setTextColor(R.id.w_focus_index, secondary)
            views.setTextColor(R.id.w_focus_cycle, accent)
            return views
        }
        views.setTextColor(R.id.w_day, ink)
        views.setTextColor(R.id.w_month, secondary)
        views.setTextColor(R.id.w_lunar, secondary)
        views.setTextColor(R.id.w_label, accent)
        if (layout != R.layout.widget_small) {
            views.setInt(R.id.w_divider, "setBackgroundColor", line)
        }
        views.setTextColor(R.id.w_footer, secondary)
        views.setTextColor(R.id.w_empty, secondary)
        return views
    }
}
