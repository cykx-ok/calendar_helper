package com.local.todobirthday

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.util.Log
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.net.Uri
import android.view.View
import android.os.Bundle
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.LocalDate

/**
 * 桌面小组件：小（2×2）、宽（4×2）、大（4×4）三种，共用同一套排版语言
 * —— 衬线大数字、陶土色细线、留白。
 */
object CalendarWidget {

    private const val MAX_TODO_ROWS = 4

    fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        for (cls in listOf(SmallWidget::class.java, WideWidget::class.java, LargeWidget::class.java, MonthWidget::class.java)) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isEmpty()) continue
            for (id in ids) update(context, manager, id, cls)
        }
    }

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int, cls: Class<*>) {
        val override = context.getSharedPreferences("widgetThemes", 0).getString(widgetId.toString(), null)
        val state = snapshot(context, override, cls == MonthWidget::class.java)
        val views = when (cls) {
            SmallWidget::class.java -> small(context, state)
            WideWidget::class.java -> wide(context, state)
            MonthWidget::class.java -> month(context, state)
            else -> large(context, state)
        }
        val cycle = Intent(context, cls).setAction(ThemeWidget.CYCLE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        views.setOnClickPendingIntent(R.id.w_theme, PendingIntent.getBroadcast(context, widgetId, cycle,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        views.setContentDescription(R.id.w_theme, if (override == null) "跟随全局，点按切换主题" else "独立主题，点按切换，循环恢复全局")
        runCatching { manager.updateAppWidget(widgetId, views) }
            .onFailure { Log.w("CalendarHelper", "widget update $cls#$widgetId failed: ${it.message}") }
    }

    private fun openApp(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun addTodo(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("focusInput", true)
        }
        return PendingIntent.getActivity(context, 7, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun complete(context: Context, id: String): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_COMPLETE
            putExtra("id", id)
            data = Uri.parse("calendarwidget://todo/$id")
        }
        return PendingIntent.getBroadcast(context, id.hashCode(), intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    internal data class Snapshot(
        val theme: CardTheme,
        val showTodos: Boolean,
        val showBirthdays: Boolean,
        val showEvents: Boolean,
        val privacy: Boolean,
        val marks: Set<LocalDate>,
        val day: String,
        val monthLine: String,
        val monthShort: String,
        val weekday: String,
        val lunar: String,
        val todos: List<Pair<String, String>>, // 文案 to id
        val birthdays: List<String>,
        val events: List<String>,
        val eventsShort: List<String>,
        val openCount: Int,
        val lateCount: Int,
        val weekDone: Int,
        val weekAdded: Int,
        val lateIds: Set<String> = emptySet(),
    )

    internal fun snapshot(context: Context, overrideTheme: String? = null, month: Boolean = false): Snapshot {
        Store.init(context)
        val today = LocalDate.now()
        val data = runCatching { Store.load() }.getOrDefault(org.json.JSONObject())
        val state = runCatching {
            Logic.buildState(data, "", Store.revision).optJSONObject("state")
        }.getOrNull() ?: JSONObject()
        val settings = data.optJSONObject("settings") ?: Store.defaultSettings()
        val showTodos = settings.optBoolean("cardTodos", true)
        val showBirthdays = settings.optBoolean("cardBirthdays", true)
        val showEvents = settings.optBoolean("cardEvents", true)
        val privacy = settings.optBoolean("cardPrivacy")
        val birthdayItems = if (showBirthdays) Logic.objects(state.optJSONArray("birthdays")) else emptyList()
        val eventItems = if (showEvents) Logic.objects(state.optJSONArray("events")) else emptyList()
        val weekAgo = java.time.Instant.now().minusSeconds(7 * 86400).toString()
        val rawTodos = Logic.objects(data.optJSONArray("todos"))
        val weekDone = rawTodos.count { (it.optString("doneAt")).let { at -> at.isNotEmpty() && at >= weekAgo } }
        val weekAdded = rawTodos.count { todo ->
            todo.optBoolean("auto", false).not() && todo.optString("createdAt").let { at -> at.isNotEmpty() && at >= weekAgo }
        }
        val todos = Logic.objects(state.optJSONArray("todos")).filter { showTodos && !it.optBoolean("done", false) }
        val marks = mutableSetOf<LocalDate>()
        if (month && !privacy) {
            todos.mapNotNullTo(marks) { Logic.parseDue(it.optString("due"))?.date }
            for (item in birthdayItems + eventItems) marks.addAll(Logic.occurrences(item, today.withDayOfMonth(1)))
        }
        val open = if (privacy) emptyList() else todos.take(MAX_TODO_ROWS + 2).map { todo ->
            val text = todo.optString("title")
            val side = todo.optString("label")
            (if (side.isEmpty()) text else "$text · $side") to todo.optString("id")
        }
        val birthdays = if (privacy) emptyList() else birthdayItems.map { item ->
            val days = item.optInt("nextDays", -1)
            val age = item.optInt("nextAge", 0)
            val name = item.optString("name")
            val suffix = when {
                days == 0 -> "今天生日"
                days > 0 -> "还有 $days 天"
                else -> ""
            }
            name + (if (age > 0) " $age 岁" else "") + (if (suffix.isNotEmpty()) " · $suffix" else "")
        }
        val events = if (privacy) emptyList() else eventItems.map { item ->
            val days = item.optInt("nextDays", -1)
            val elapsed = item.optInt("elapsedDays", 0)
            val since = item.optInt("sinceDays", 0)
            val title = item.optString("title")
            when {
                days == 0 -> "$title · 就是今天"
                since > 0 && days > 0 -> "$title · 已经 $since 天 · 还有 $days 天"
                days > 0 -> "$title · 还有 $days 天"
                elapsed > 0 -> "$title · 已经 $elapsed 天"
                else -> title
            }
        }
        val eventsShort = if (privacy) emptyList() else eventItems.map { item ->
            val days = item.optInt("nextDays", -1)
            val since = item.optInt("sinceDays", 0)
            val title = item.optString("title")
            when {
                days == 0 -> "$title · 就是今天"
                since > 0 -> "$title · 已经 $since 天"
                days > 0 -> "$title · 还有 $days 天"
                else -> title
            }
        }
        val lateItems = todos.filter { it.optString("tone") == "late" }
        val late = lateItems.size
        return Snapshot(
            theme = CardTheme(context, overrideTheme ?: settings.optString("cardTheme", "ocean"), settings.optString("cardMaterial")),
            showTodos = showTodos,
            showBirthdays = showBirthdays,
            showEvents = showEvents,
            privacy = privacy,
            marks = marks,
            day = today.dayOfMonth.toString(),
            monthLine = "${today.year} 年 · ${today.monthValue} 月",
            monthShort = "${today.monthValue} 月",
            weekday = arrayOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")[today.dayOfWeek.value - 1],
            lunar = if (!settings.optBoolean("cardLunar", true)) "" else runCatching { "农历 " + Lunar.label(today) }.getOrDefault(""),
            todos = open,
            birthdays = birthdays.take(3),
            events = events.take(3),
            eventsShort = eventsShort.take(3),
            openCount = todos.size,
            lateCount = late,
            weekDone = weekDone,
            weekAdded = weekAdded,
            lateIds = lateItems.map { it.optString("id") }.toSet(),
        )
    }

    /** 给引导页用的真实卡片（同一份 layout，看到的就是桌面上会看到的）。 */
    fun preview(context: Context, size: String): RemoteViews = when (size) {
        "month" -> month(context, snapshot(context, month = true))
        "wide" -> wide(context)
        "large" -> large(context)
        else -> small(context)
    }

    fun previewSize(context: Context, size: String): Pair<Int, Int> {
        val density = context.resources.displayMetrics.density
        fun dp(value: Int) = (value * density).toInt()
        return when (size) {
            "small" -> dp(168) to dp(168)
            "wide" -> dp(320) to dp(150)
            "large", "month" -> dp(320) to dp(320)
            else -> error("Unknown widget size")
        }
    }

    private fun small(context: Context, s: Snapshot = snapshot(context)): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_small)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_summary, summaryLine(s))
        views.show(R.id.w_summary, s.showTodos)
        views.setTextViewText(R.id.w_line, nextLine(s))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun wide(context: Context, s: Snapshot = snapshot(context)): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_wide)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        bindRows(context, views, intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3), intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3), intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3), s)
        views.setTextViewText(R.id.w_footer, footerLine(s))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun large(context: Context, s: Snapshot = snapshot(context)): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_large)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthLine} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_summary, summaryLine(s))
        views.show(R.id.w_summary, s.showTodos)
        bindRows(context, views, intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5, R.id.w_row6), intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5, R.id.w_ck6), intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3, R.id.w_line4, R.id.w_line5, R.id.w_line6), s)
        views.show(R.id.w_birthday_group, s.showBirthdays && !s.privacy)
        views.show(R.id.w_event_group, s.showEvents && !s.privacy)
        views.show(R.id.w_separator, (s.showEvents || s.showBirthdays) && !s.privacy)
        views.show(R.id.w_footer, s.showTodos)
        views.setTextViewText(R.id.w_birthday_title, "生日")
        views.setTextViewText(R.id.w_birthday, if (s.birthdays.isEmpty()) "还没有记录" else s.birthdays.joinToString("\n"))
        views.setTextViewText(R.id.w_event_title, "纪念日")
        views.setTextViewText(R.id.w_event, if (s.eventsShort.isEmpty()) "还没有记录" else s.eventsShort.joinToString("\n"))
        views.setTextViewText(R.id.w_footer, "本周 · 完成 ${s.weekDone} · 新增 ${s.weekAdded}")
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun month(context: Context, state: Snapshot): RemoteViews {
        val views = state.theme.views(context, R.layout.widget_month)
        val today = LocalDate.now()
        views.setTextViewText(R.id.w_month, state.monthLine)
        views.setTextViewText(R.id.w_lunar, state.lunar)
        views.show(R.id.w_lunar, state.lunar.isNotEmpty())
        val grid = Bitmap.createBitmap(588, 462, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(grid)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER }
        val offset = today.withDayOfMonth(1).dayOfWeek.value - 1
        paint.textSize = 23f
        paint.color = state.theme.secondary
        "一二三四五六日".forEachIndexed { index, label -> canvas.drawText(label.toString(), index * 84f + 42f, 34f, paint) }
        paint.textSize = 29f
        for (day in 1..today.lengthOfMonth()) {
            val index = offset + day - 1
            val center = index % 7 * 84f + 42f
            val baseline = index / 7 * 68f + 86f
            val active = day == today.dayOfMonth
            paint.color = state.theme.accent
            if (active) canvas.drawCircle(center, baseline - 10f, 25f, paint)
            if (today.withDayOfMonth(day) in state.marks) canvas.drawCircle(center, baseline + 20f, 4f, paint)
            paint.color = if (active) state.theme.background or android.graphics.Color.BLACK else state.theme.ink
            canvas.drawText(day.toString(), center, baseline, paint)
        }
        views.setImageViewBitmap(R.id.w_grid, grid)
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun bindRows(
        context: Context,
        views: RemoteViews,
        rowIds: IntArray,
        checkIds: IntArray,
        lineIds: IntArray,
        s: Snapshot,
    ) {
        for (i in rowIds.indices) {
            s.theme.bindRow(views, rowIds[i], checkIds[i])
            val item = s.todos.getOrNull(i)
            if (item == null) {
                views.setTextViewText(rowIds[i], if (i == 0) summaryLine(s) else "")
                views.show(lineIds[i], i == 0 && s.showTodos && rowIds.size == 3)
                views.show(checkIds[i], false)
                views.setOnClickPendingIntent(checkIds[i], null)
            } else {
                views.setViewVisibility(lineIds[i], android.view.View.VISIBLE)
                views.setTextViewText(rowIds[i], item.first)
                views.setViewVisibility(rowIds[i], android.view.View.VISIBLE)
                views.setViewVisibility(checkIds[i], android.view.View.VISIBLE)
                views.setOnClickPendingIntent(checkIds[i], complete(context, item.second))
            }
        }
    }

    private fun RemoteViews.show(id: Int, visible: Boolean) {
        setViewVisibility(id, if (visible) View.VISIBLE else View.GONE)
    }

    internal fun summaryLine(s: Snapshot): String = when {
        !s.showTodos -> ""
        s.openCount == 0 -> "今天没有要办的事"
        s.lateCount > 0 -> "${s.openCount} 项待办 · ${s.lateCount} 项逾期"
        else -> "${s.openCount} 项待办"
    }

    internal fun nextLine(s: Snapshot): String = when {
        s.eventsShort.isNotEmpty() && s.birthdays.isNotEmpty() -> s.eventsShort.first() + "\n" + s.birthdays.first()
        s.eventsShort.isNotEmpty() -> s.eventsShort.first()
        s.birthdays.isNotEmpty() -> s.birthdays.first()
        s.todos.isNotEmpty() -> s.todos.first().first
        s.privacy -> "内容已隐藏"
        else -> ""
    }

    private fun footerLine(s: Snapshot): String =
        if (s.privacy) "内容已隐藏" else s.birthdays.firstOrNull() ?: s.events.firstOrNull().orEmpty()
}

abstract class ThemeWidget : AppWidgetProvider() {
    companion object { const val CYCLE = "com.local.todobirthday.CYCLE_THEME" }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != CYCLE) return super.onReceive(context, intent)
        val manager = AppWidgetManager.getInstance(context)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        if (id !in manager.getAppWidgetIds(ComponentName(context, javaClass))) return
        Store.init(context)
        val prefs = context.getSharedPreferences("widgetThemes", 0)
        val global = Store.load().optJSONObject("settings")?.optString("cardTheme", "ocean")
        val choices = CardTheme.names.filterNot { it == global }
        val current = prefs.getString(id.toString(), null)
        val next = choices.getOrNull(choices.indexOfFirst { it == current } + 1)
        prefs.edit().putString(id.toString(), next).apply()
        CalendarWidget.update(context, manager, id, javaClass)
        android.widget.Toast.makeText(context, if (next == null) "已恢复全局主题" else "仅此组件切换主题", android.widget.Toast.LENGTH_SHORT).show()
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val editor = context.getSharedPreferences("widgetThemes", 0).edit()
        ids.forEach { editor.remove(it.toString()) }
        editor.apply()
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { CalendarWidget.update(context, manager, it, javaClass) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) {
        CalendarWidget.update(context, manager, id, javaClass)
    }
}

class SmallWidget : ThemeWidget()
class WideWidget : ThemeWidget()
class LargeWidget : ThemeWidget()
class MonthWidget : ThemeWidget()
