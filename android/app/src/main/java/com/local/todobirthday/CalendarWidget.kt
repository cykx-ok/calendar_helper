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
 * 桌面小组件：小（2×2）、宽（4×2）、大（4×4）、月历，共用同一套排版语言
 * —— 衬线大数字、陶土色细线、留白。
 *
 * 生日与纪念日合并成「特殊节点」，按距今天数升序排列，天越近越靠上；
 * 数量由设置 cardSpecialCount 控制（0 = 全部），超出卡片容量的部分折叠成一行「还有 N 个」。
 */
object CalendarWidget {

    private const val MAX_TODO_ROWS = 4
    private const val BIRTHDAY_DOT = 0xFFE8836B.toInt()
    private const val EVENT_DOT = 0xFF5FB3A1.toInt()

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

    /** 一个「特殊节点」：生日或纪念日，标题 + 距今天数的说明。 */
    internal data class Special(val kind: String, val title: String, val detail: String, val order: Int) {
        val isBirthday: Boolean get() = kind == "birthday"
        fun render(): String = if (title.isEmpty()) detail else "$title · $detail"
    }

    /** 卡片上的一行：todoId 为空表示这一行是生日/纪念日，没有勾选圈。 */
    private data class Row(val text: String, val todoId: String?, val kind: String) {
        val isSpecial: Boolean get() = kind != "todo"
    }

    internal data class Snapshot(
        val theme: CardTheme,
        val showTodos: Boolean,
        val showBirthdays: Boolean,
        val showEvents: Boolean,
        val privacy: Boolean,
        val marks: Set<LocalDate>,
        val birthdayMarks: Set<LocalDate>,
        val eventMarks: Set<LocalDate>,
        val day: String,
        val monthLine: String,
        val monthShort: String,
        val weekday: String,
        val lunar: String,
        val todos: List<Pair<String, String>>, // 文案 to id
        val specials: List<Special>,
        val specialCap: Int,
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
        val rawCap = settings.optInt("cardSpecialCount", 2)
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
        val birthdayMarks = mutableSetOf<LocalDate>()
        val eventMarks = mutableSetOf<LocalDate>()
        if (month && !privacy) {
            todos.mapNotNullTo(marks) { Logic.parseDue(it.optString("due"))?.date }
            for (item in birthdayItems) birthdayMarks.addAll(Logic.occurrences(item, today.withDayOfMonth(1)))
            for (item in eventItems) eventMarks.addAll(Logic.occurrences(item, today.withDayOfMonth(1)))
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
        // 生日 + 纪念日 → 特殊节点，按距今天数升序；同天生日优先。
        val specials = ArrayList<Special>()
        if (!privacy) {
            for (item in birthdayItems) {
                val days = item.optInt("nextDays", -1)
                val name = item.optString("name")
                if (days < 0 || name.isEmpty()) continue
                val age = item.optInt("nextAge", 0)
                val title = if (age > 0) "$name $age 岁" else name
                val detail = if (days == 0) "今天生日" else "$days 天后生日"
                specials.add(Special("birthday", title, detail, days))
            }
            for (item in eventItems) {
                val title = item.optString("title")
                if (title.isEmpty()) continue
                val days = item.optInt("nextDays", -1)
                val since = item.optInt("sinceDays", 0)
                val elapsed = item.optInt("elapsedDays", 0)
                val detail = when {
                    days == 0 -> "就是今天"
                    days > 0 -> "还有 $days 天"
                    since > 0 -> "已经 $since 天"
                    elapsed > 0 -> "已经 $elapsed 天"
                    else -> ""
                }
                if (detail.isEmpty()) continue
                // 今天正好是纪念日的日子：排到最前面，比「还有 366 天」更该被看见
                val anniversaryToday = runCatching {
                    val base = java.time.LocalDate.parse(item.optString("date").take(10), Logic.DAY)
                    base.month == today.month && base.dayOfMonth == today.dayOfMonth && since > 0
                }.getOrDefault(false)
                val order = when {
                    anniversaryToday || days == 0 -> 0
                    days > 0 -> days
                    else -> 100000
                }
                val text = if (anniversaryToday && since > 0) "今天 · 已经 $since 天" else detail
                specials.add(Special("event", title, text, order))
            }
            specials.sortWith(compareBy({ it.order }, { if (it.isBirthday) 0 else 1 }, { it.title }))
        }
        val lateItems = todos.filter { it.optString("tone") == "late" }
        return Snapshot(
            theme = CardTheme(context, overrideTheme ?: settings.optString("cardTheme", "ocean"), settings.optString("cardMaterial")),
            showTodos = showTodos,
            showBirthdays = showBirthdays,
            showEvents = showEvents,
            privacy = privacy,
            marks = marks,
            birthdayMarks = birthdayMarks,
            eventMarks = eventMarks,
            day = today.dayOfMonth.toString(),
            monthLine = "${today.year} 年 · ${today.monthValue} 月",
            monthShort = "${today.monthValue} 月",
            weekday = arrayOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")[today.dayOfWeek.value - 1],
            lunar = if (!settings.optBoolean("cardLunar", true)) "" else runCatching { "农历 " + Lunar.label(today) }.getOrDefault(""),
            todos = open,
            specials = specials,
            specialCap = if (rawCap <= 0) Int.MAX_VALUE else rawCap.coerceIn(1, 6),
            birthdays = birthdays.take(3),
            events = events.take(3),
            eventsShort = eventsShort.take(3),
            openCount = todos.size,
            lateCount = lateItems.size,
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

    /** 特殊节点与待办混排：特殊节点在前（按距离今天排序），待办补足剩余行。 */
    private fun layoutRows(s: Snapshot, slots: Int): Pair<List<Row>, Int> {
        if (s.privacy) return emptyList<Row>() to 0
        val shown = minOf(s.specials.size, s.specialCap, slots)
        val rows = ArrayList<Row>(slots)
        s.specials.take(shown).forEach { rows.add(Row(it.render(), null, it.kind)) }
        if (s.showTodos) {
            for (item in s.todos) {
                if (rows.size >= slots) break
                rows.add(Row(item.first, item.second, "todo"))
            }
        }
        return rows to shown
    }

    /** 折叠行文案：卡片放不下的生日/纪念日收成一句话，点一下进 app 看全部。 */
    private fun overflowLine(s: Snapshot, shown: Int): String {
        if (s.privacy) return "内容已隐藏"
        val rest = s.specials.size - shown
        if (rest <= 0) return ""
        return "共 ${s.specials.size} 个 · 还有 $rest 个"
    }

    private fun small(context: Context, s: Snapshot = snapshot(context)): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_small)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_summary, summaryLine(s))
        views.show(R.id.w_summary, s.showTodos)
        val nearest = if (s.privacy) null else s.specials.firstOrNull()
        views.setTextViewText(R.id.w_line, nextLine(s))
        if (nearest != null) {
            views.setTextColor(R.id.w_line, if (nearest.isBirthday) s.theme.accent else s.theme.secondary)
        }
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
        val (rows, shown) = layoutRows(s, 3)
        bindMixed(context, views, s, rows, 3,
            intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3),
            intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3),
            intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3))
        val overflow = overflowLine(s, shown)
        views.setTextViewText(R.id.w_footer, if (overflow.isNotEmpty()) overflow else footerLine(s))
        views.show(R.id.w_footer, true)
        if (overflow.isNotEmpty()) {
            views.setTextColor(R.id.w_footer, s.theme.accent)
            views.setOnClickPendingIntent(R.id.w_footer, openApp(context))
        } else {
            views.setTextColor(R.id.w_footer, s.theme.secondary)
            views.setOnClickPendingIntent(R.id.w_footer, null)
        }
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
        val (rows, shown) = layoutRows(s, 5)
        bindMixed(context, views, s, rows, 5,
            intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5, R.id.w_row6),
            intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5, R.id.w_ck6),
            intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3, R.id.w_line4, R.id.w_line5, R.id.w_line6))
        // 生日与纪念日已经混排进上面的行，旧的并排两组不再出现。
        views.show(R.id.w_birthday_group, false)
        views.show(R.id.w_event_group, false)
        views.show(R.id.w_separator, false)
        val overflow = overflowLine(s, shown)
        views.setTextViewText(R.id.w_footer, if (overflow.isNotEmpty()) overflow else "本周 · 完成 ${s.weekDone} · 新增 ${s.weekAdded}")
        views.show(R.id.w_footer, true)
        if (overflow.isNotEmpty()) {
            views.setTextColor(R.id.w_footer, s.theme.accent)
            views.setOnClickPendingIntent(R.id.w_footer, openApp(context))
        } else {
            views.setTextColor(R.id.w_footer, s.theme.secondary)
            views.setOnClickPendingIntent(R.id.w_footer, null)
        }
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
            val date = today.withDayOfMonth(day)
            val dots = ArrayList<Int>(3)
            if (date in state.marks) dots.add(state.theme.accent)
            if (date in state.birthdayMarks) dots.add(BIRTHDAY_DOT)
            if (date in state.eventMarks) dots.add(EVENT_DOT)
            paint.color = state.theme.accent
            if (active) canvas.drawCircle(center, baseline - 10f, 25f, paint)
            dots.forEachIndexed { dot, color ->
                paint.color = if (active && color == state.theme.accent) state.theme.background or android.graphics.Color.BLACK else color
                canvas.drawCircle(center + (dot - (dots.size - 1) / 2f) * 10f, baseline + 20f, 4f, paint)
            }
            paint.color = if (active) state.theme.background or android.graphics.Color.BLACK else state.theme.ink
            canvas.drawText(day.toString(), center, baseline, paint)
        }
        views.setImageViewBitmap(R.id.w_grid, grid)
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addTodo(context))
        return views
    }

    private fun bindMixed(
        context: Context,
        views: RemoteViews,
        s: Snapshot,
        rows: List<Row>,
        slots: Int,
        rowIds: IntArray,
        checkIds: IntArray,
        lineIds: IntArray,
    ) {
        for (i in rowIds.indices.take(slots)) {
            val row = rows.getOrNull(i)
            if (row == null) {
                views.setViewVisibility(rowIds[i], View.GONE)
                views.setViewVisibility(checkIds[i], View.GONE)
                views.setViewVisibility(lineIds[i], View.GONE)
                continue
            }
            views.setViewVisibility(rowIds[i], View.VISIBLE)
            views.setTextViewText(rowIds[i], row.text)
            if (row.isSpecial) {
                views.setViewVisibility(checkIds[i], View.GONE)
                views.setOnClickPendingIntent(checkIds[i], null)
                views.setTextColor(rowIds[i], if (row.kind == "birthday") s.theme.accent else s.theme.secondary)
            } else {
                s.theme.bindRow(views, rowIds[i], checkIds[i])
                views.setViewVisibility(checkIds[i], View.VISIBLE)
                views.setTextColor(rowIds[i], s.theme.ink)
                val id = row.todoId
                views.setOnClickPendingIntent(checkIds[i], if (id.isNullOrEmpty()) null else complete(context, id))
            }
            views.setViewVisibility(lineIds[i], View.VISIBLE)
        }
        for (i in slots until rowIds.size) {
            views.setViewVisibility(rowIds[i], View.GONE)
            views.setViewVisibility(checkIds[i], View.GONE)
            views.setViewVisibility(lineIds[i], View.GONE)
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
        s.privacy -> "内容已隐藏"
        s.specials.isNotEmpty() -> s.specials.first().render()
        s.todos.isNotEmpty() -> s.todos.first().first
        else -> ""
    }

    private fun footerLine(s: Snapshot): String = when {
        s.privacy -> "内容已隐藏"
        s.specials.isNotEmpty() -> "共 ${s.specials.size} 个特殊节点"
        s.todos.isNotEmpty() -> "本周 · 完成 ${s.weekDone} · 新增 ${s.weekAdded}"
        else -> ""
    }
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