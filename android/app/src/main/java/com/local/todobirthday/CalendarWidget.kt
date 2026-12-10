package com.local.todobirthday

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.util.Log
import android.content.Intent
import android.net.Uri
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
        for (cls in listOf(SmallWidget::class.java, WideWidget::class.java, LargeWidget::class.java)) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isEmpty()) continue
            for (id in ids) update(context, manager, id, cls)
        }
    }

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int, cls: Class<*>) {
        val views = when (cls) {
            SmallWidget::class.java -> small(context)
            WideWidget::class.java -> wide(context)
            else -> large(context)
        }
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

    internal fun snapshot(context: Context): Snapshot {
        val today = LocalDate.now()
        val data = runCatching { Store.load() }.getOrDefault(org.json.JSONObject())
        val state = runCatching {
            Logic.buildState(data, "", Store.revision).optJSONObject("state")
        }.getOrNull() ?: JSONObject()
        val weekAgo = java.time.Instant.now().minusSeconds(7 * 86400).toString()
        val rawTodos = Logic.objects(data.optJSONArray("todos"))
        val weekDone = rawTodos.count { (it.optString("doneAt")).let { at -> at.isNotEmpty() && at >= weekAgo } }
        val weekAdded = rawTodos.count { todo ->
            todo.optBoolean("auto", false).not() && todo.optString("createdAt").let { at -> at.isNotEmpty() && at >= weekAgo }
        }
        val todos = Logic.objects(state.optJSONArray("todos")).filter { !it.optBoolean("done", false) }
        val open = todos.take(MAX_TODO_ROWS + 2).map { todo ->
            val text = todo.optString("title")
            val side = todo.optString("label")
            (if (side.isEmpty()) text else "$text · $side") to todo.optString("id")
        }
        val birthdays = Logic.objects(state.optJSONArray("birthdays")).map { item ->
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
        val events = Logic.objects(state.optJSONArray("events")).map { item ->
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
        val eventsShort = Logic.objects(state.optJSONArray("events")).map { item ->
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
            day = today.dayOfMonth.toString(),
            monthLine = "${today.year} 年 · ${today.monthValue} 月",
            monthShort = "${today.monthValue} 月",
            weekday = arrayOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")[today.dayOfWeek.value - 1],
            lunar = runCatching { "农历 " + Lunar.label(today) }.getOrDefault(""),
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
        "wide" -> wide(context)
        "large" -> large(context)
        else -> small(context)
    }

    private fun small(context: Context): RemoteViews {
        val s = snapshot(context)
        val views = RemoteViews(context.packageName, R.layout.widget_small)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.setTextViewText(R.id.w_summary, summaryLine(s))
        views.setTextViewText(R.id.w_line, nextLine(s))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun wide(context: Context): RemoteViews {
        val s = snapshot(context)
        val views = RemoteViews(context.packageName, R.layout.widget_wide)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        bindRows(context, views, intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3), intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3), intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3), s)
        views.setTextViewText(R.id.w_footer, footerLine(s))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun large(context: Context): RemoteViews {
        val s = snapshot(context)
        val views = RemoteViews(context.packageName, R.layout.widget_large)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthLine} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.setTextViewText(R.id.w_summary, summaryLine(s))
        bindRows(context, views, intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5, R.id.w_row6), intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5, R.id.w_ck6), intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3, R.id.w_line4, R.id.w_line5, R.id.w_line6), s)
        views.setTextViewText(R.id.w_birthday_title, "生日")
        views.setTextViewText(R.id.w_birthday, if (s.birthdays.isEmpty()) "还没有记录" else s.birthdays.joinToString("\n"))
        views.setTextViewText(R.id.w_event_title, "纪念日")
        views.setTextViewText(R.id.w_event, if (s.eventsShort.isEmpty()) "还没有记录" else s.eventsShort.joinToString("\n"))
        views.setTextViewText(R.id.w_footer, "本周 · 完成 ${s.weekDone} · 新增 ${s.weekAdded}")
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
            val item = s.todos.getOrNull(i)
            if (item == null) {
                views.setTextViewText(rowIds[i], if (i == 0) "今天没有要办的事" else "")
                views.setViewVisibility(lineIds[i], if (i == 0) android.view.View.VISIBLE else android.view.View.GONE)
            } else {
                views.setViewVisibility(lineIds[i], android.view.View.VISIBLE)
                views.setTextViewText(rowIds[i], item.first)
                views.setViewVisibility(rowIds[i], android.view.View.VISIBLE)
                views.setViewVisibility(checkIds[i], android.view.View.VISIBLE)
                views.setOnClickPendingIntent(checkIds[i], complete(context, item.second))
            }
        }
    }

    private fun summaryLine(s: Snapshot): String = when {
        s.openCount == 0 -> "今天没有要办的事"
        s.lateCount > 0 -> "${s.openCount} 项待办 · ${s.lateCount} 项逾期"
        else -> "${s.openCount} 项待办"
    }

    private fun nextLine(s: Snapshot): String = when {
        s.eventsShort.isNotEmpty() && s.birthdays.isNotEmpty() -> s.eventsShort.first() + "\n" + s.birthdays.first()
        s.eventsShort.isNotEmpty() -> s.eventsShort.first()
        s.birthdays.isNotEmpty() -> s.birthdays.first()
        s.todos.isNotEmpty() -> s.todos.first().first
        else -> "点一下，记一件事"
    }

    private fun footerLine(s: Snapshot): String =
        s.birthdays.firstOrNull() ?: s.events.firstOrNull() ?: "点一下，记一件事"
}

class SmallWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { CalendarWidget.update(context, manager, it, SmallWidget::class.java) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) {
        CalendarWidget.update(context, manager, id, SmallWidget::class.java)
    }
}

class WideWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { CalendarWidget.update(context, manager, it, WideWidget::class.java) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) {
        CalendarWidget.update(context, manager, id, WideWidget::class.java)
    }
}

class LargeWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { CalendarWidget.update(context, manager, it, LargeWidget::class.java) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) {
        CalendarWidget.update(context, manager, id, LargeWidget::class.java)
    }
}
