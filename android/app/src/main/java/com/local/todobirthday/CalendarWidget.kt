package com.local.todobirthday

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.LocalDate

/**
 * 桌面卡片的内容类型。
 *
 * 以前一张卡什么都塞：日期、生日、纪念日、待办挤在一起，用户看不出重点。
 * 3.2 拆成四页，每张卡只讲一件事：
 * 汇总（日期 + 最近的生日纪念日 + 待办）、待办、生日、纪念日。
 * 月历仍是独立的组件，因为它是另一种排版，不是「内容过滤」。
 */
enum class CardContent(val key: String, val title: String, val hint: String) {
    ALL("all", "汇总", "日期、最近的生日纪念日和今天的待办，一屏看全"),
    TODO("todo", "待办", "只列待办，点〇就能勾掉"),
    BIRTHDAY("birthday", "生日", "最近的生日，谁几岁、还有几天"),
    EVENT("event", "纪念日", "在一起多久、还有多久到纪念日");

    companion object {
        fun of(key: String?): CardContent = entries.firstOrNull { it.key == key } ?: ALL
    }
}

/**
 * 桌面小组件：小（2×2）、宽（4×2）、大（4×4）、月历，共用同一套排版语言
 * —— 衬线大数字、陶土色细线、留白。
 *
 * 每张卡片的内容类型单独保存（widgetContent 里按 widgetId 存），
 * 标题一行小字标签说明「这张卡在讲什么」，右侧对齐天数，扫一眼就知道重点。
 */
object CalendarWidget {

    private const val BIRTHDAY_DOT = 0xFFE8836B.toInt()
    private const val EVENT_DOT = 0xFF5FB3A1.toInt()
    const val PREFS_CONTENT = "widgetContent"

    private val sizeClasses = listOf(SmallWidget::class.java, WideWidget::class.java, LargeWidget::class.java, MonthWidget::class.java)

    fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        for (cls in sizeClasses) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isEmpty()) continue
            for (id in ids) update(context, manager, id, cls)
        }
    }

    fun contentOf(context: Context, widgetId: Int): CardContent =
        CardContent.of(context.getSharedPreferences(PREFS_CONTENT, 0).getString(widgetId.toString(), null))

    fun setContent(context: Context, widgetId: Int, content: CardContent) {
        context.getSharedPreferences(PREFS_CONTENT, 0).edit().putString(widgetId.toString(), content.key).apply()
    }

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int, cls: Class<*>) {
        val preset = (cls as? ThemeWidget)?.preset
        val override = context.getSharedPreferences("widgetThemes", 0).getString(widgetId.toString(), null)
        val content = context.getSharedPreferences(PREFS_CONTENT, 0).getString(widgetId.toString(), null)?.let { runCatching { CardContent.valueOf(it) }.getOrNull() } ?: preset
        val state = snapshot(context, override, cls == MonthWidget::class.java, content)
        val views = when (cls) {
            SmallWidget::class.java -> small(context, state, content ?: CardContent.ALL, widgetId, cls)
            WideWidget::class.java, SummaryWidget::class.java, TodoWidget::class.java,
            BirthdayWidget::class.java, EventWidget::class.java -> wide(context, state, content ?: CardContent.ALL, widgetId, cls)
            MonthWidget::class.java -> month(context, state)
            else -> large(context, state, content ?: CardContent.ALL, widgetId, cls)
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

    private fun addNew(context: Context, content: CardContent): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            when (content) {
                CardContent.TODO, CardContent.ALL -> putExtra("focusInput", true)
                CardContent.BIRTHDAY -> putExtra("openTab", "birthday")
                CardContent.EVENT -> putExtra("openTab", "event")
            }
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
    internal data class Special(val kind: String, val title: String, val detail: String, val order: Int, val side: String = "", val date: String = "") {
        val isBirthday: Boolean get() = kind == "birthday"
        fun render(): String = if (title.isEmpty()) detail else "$title · $detail"
    }

    /** 卡片上的一行：左边标题，右边天数；todoId 为空表示这一行没有勾选圈。 */
    internal data class Row(val title: String, val side: String, val todoId: String?, val kind: String, val late: Boolean = false, val date: String = "") {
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
        val birthdayTotal: Int = 0,
        val eventTotal: Int = 0,
        val todoRows: List<Row> = emptyList(),
    )

    /** 右侧日期列：今年写 12/24，跨年补上年份；没日期就空着。 */
    private fun compactDate(raw: String, today: LocalDate): String = runCatching {
        val date = LocalDate.parse(raw.take(10), Logic.DAY)
        if (date.year == today.year) "${date.monthValue}/${date.dayOfMonth}"
        else "${date.year}/${date.monthValue}/${date.dayOfMonth}"
    }.getOrDefault("")

    internal fun snapshot(context: Context, overrideTheme: String? = null, month: Boolean = false, content: CardContent? = null): Snapshot {
        Store.init(context)
        val today = LocalDate.now()
        val data = runCatching { Store.load() }.getOrDefault(JSONObject())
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
        val open = if (privacy) emptyList() else todos.take(8).map { todo ->
            val text = todo.optString("title")
            val side = todo.optString("label")
            (if (side.isEmpty()) text else "$text · $side") to todo.optString("id")
        }
        // 待办行：左标题、右日期/逾期提示，比原来「标题 · 标签」一行更像清单。
        val todoRows = if (privacy) emptyList() else todos.take(20).map { todo ->
            val due = runCatching { Logic.parseDue(todo.optString("due")) }.getOrNull()
            val late = todo.optString("tone") == "late"
            val date = due?.let { compactDate(it.date.toString(), today) } ?: ""
            val side = when {
                due == null -> todo.optString("label")
                late -> "逾期 ${due.date.until(today).days} 天"
                due.date == today -> "今天"
                due.date == today.plusDays(1) -> "明天"
                else -> "${today.until(due.date).days} 天后"
            }
            Row(todo.optString("title"), side, todo.optString("id"), "todo", late, date)
        }
        val birthdays = if (privacy) emptyList() else birthdayItems.map { item ->
            val days = item.optInt("nextDays", -1)
            val name = item.optString("name")
            name + (if (item.optInt("nextAge", 0) > 0) " ${item.optInt("nextAge", 0)} 岁" else "")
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
                val side = when {
                    days == 0 -> "今天"
                    days == 1 -> "明天"
                    else -> "$days 天"
                }
                val detail = if (days == 0) "今天生日" else "$days 天后生日"
                specials.add(Special("birthday", title, detail, days, side, compactDate(item.optString("next"), today)))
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
                    val base = LocalDate.parse(item.optString("date").take(10), Logic.DAY)
                    base.month == today.month && base.dayOfMonth == today.dayOfMonth && since > 0
                }.getOrDefault(false)
                val order = when {
                    anniversaryToday || days == 0 -> 0
                    days > 0 -> days
                    else -> 100000
                }
                val side = when {
                    anniversaryToday || days == 0 -> "今天"
                    days > 0 && days <= 365 -> "$days 天后"
                    days > 0 -> "${days / 30} 个月后"
                    since > 0 -> "已 $since 天"
                    elapsed > 0 -> "已 $elapsed 天"
                    else -> ""
                }
                val text = if (anniversaryToday && since > 0) "今天 · 已经 $since 天" else detail
                val whenDate = if (days >= 0) compactDate(item.optString("next"), today) else compactDate(item.optString("date"), today)
                specials.add(Special("event", title, text, order, side, whenDate))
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
            monthLine = "${today.year} 年 ${today.monthValue} 月",
            monthShort = "${today.monthValue} 月",
            weekday = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[today.dayOfWeek.value - 1],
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
            birthdayTotal = birthdayItems.size,
            eventTotal = eventItems.size,
            todoRows = todoRows,
        )
    }

    /** 给引导页与配置页用的真实卡片（同一份 layout，看到的就是桌面上会看到的）。 */
    fun preview(context: Context, size: String, content: CardContent = CardContent.ALL, page: Int = 0): RemoteViews {
        // 预览用固定假 id，方便把「第二页」也画出来做文档截图。
        val fakeId = -2
        context.getSharedPreferences("widgetPages", 0).edit().putInt(fakeId.toString(), page).apply()
        return when (size) {
            "month" -> month(context, snapshot(context, month = true))
            "wide" -> wide(context, snapshot(context, content = content), content, fakeId)
            "large" -> large(context, snapshot(context, content = content), content, fakeId)
            else -> small(context, snapshot(context, content = content), content, fakeId)
        }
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

    fun sizeClass(size: String): Class<*> = when (size) {
        "wide" -> WideWidget::class.java
        "large" -> LargeWidget::class.java
        "month" -> MonthWidget::class.java
        else -> SmallWidget::class.java
    }

    /** 这张卡要显示的**全部**行；分页在 bind 那一层切窗口，不再丢掉后面的内容。 */
    private fun rowsFor(s: Snapshot, content: CardContent): Pair<List<Row>, Int> {
        if (s.privacy) return emptyList<Row>() to 0
        val rows = ArrayList<Row>()
        var shownSpecials = 0
        fun special(row: Special) = Row(row.title, row.side, null, row.kind, false, row.date)
        when (content) {
            CardContent.TODO -> s.todoRows.forEach { rows.add(it) }
            CardContent.BIRTHDAY -> s.specials.filter { it.isBirthday }.forEach { rows.add(special(it)); shownSpecials++ }
            CardContent.EVENT -> s.specials.filterNot { it.isBirthday }.forEach { rows.add(special(it)); shownSpecials++ }
            CardContent.ALL -> {
                s.specials.forEach { rows.add(special(it)); shownSpecials++ }
                if (s.showTodos) rows.addAll(s.todoRows)
            }
        }
        return rows to shownSpecials
    }

    /** 卡片顶部那行小字标签：一眼看出这张卡在讲什么。 */
    internal fun labelLine(s: Snapshot, content: CardContent): String {
        if (s.privacy) return "内容已隐藏"
        return when (content) {
            CardContent.TODO -> if (s.openCount == 0) "待办 · 空" else "待办 · ${s.openCount} 项" + (if (s.lateCount > 0) " · 逾期 ${s.lateCount}" else "")
            CardContent.BIRTHDAY -> "生日 · ${s.birthdayTotal} 位"
            CardContent.EVENT -> "纪念日 · ${s.eventTotal} 个"
            CardContent.ALL ->
                "生日 ${s.birthdayTotal} · 纪念日 ${s.eventTotal} · 待办 ${s.openCount}"
        }
    }

    private fun emptyLine(content: CardContent): String = when (content) {
        CardContent.TODO -> "没有待办，点 ＋ 添加"
        CardContent.BIRTHDAY -> "还没有记生日，点 ＋ 添加"
        CardContent.EVENT -> "还没有记纪念日，点 ＋ 添加"
        CardContent.ALL -> "今天没有安排，点 ＋ 添加"
    }

    private fun footerLine(s: Snapshot, content: CardContent, shown: Int): String {
        if (s.privacy) return ""
        return when (content) {
            CardContent.TODO -> when {
                s.lateCount > 0 && s.weekDone > 0 -> "其中 ${s.lateCount} 项逾期 · 本周完成 ${s.weekDone}"
                s.lateCount > 0 -> "其中 ${s.lateCount} 项逾期"
                s.weekAdded > 0 -> "本周完成 ${s.weekDone} · 新增 ${s.weekAdded}"
                else -> "全部 ${s.openCount} 项 · 按日期排好"
            }
            CardContent.BIRTHDAY -> {
                val rest = s.birthdayTotal - shown
                if (rest > 0) "共 ${s.birthdayTotal} 位 · 还有 $rest 位" else ""
            }
            CardContent.EVENT -> {
                val rest = s.eventTotal - shown
                if (rest > 0) "共 ${s.eventTotal} 个 · 还有 $rest 个" else ""
            }
            CardContent.ALL -> {
                val rest = s.specials.size - shown
                when {
                    rest > 0 -> "共 ${s.specials.size} 个特殊节点 · 还有 $rest 个"
                    s.specials.isNotEmpty() -> "本周完成 ${s.weekDone} · 新增 ${s.weekAdded}"
                    else -> "本周完成 ${s.weekDone} · 新增 ${s.weekAdded}"
                }
            }
        }
    }

    // 一张卡放不下就翻页：页号按组件 id 存，点底部那行翻到下一页，到底回第一页。
    private const val PAGES = "widgetPages"

    private fun pageOf(context: Context, widgetId: Int, pages: Int): Int {
        val saved = context.getSharedPreferences(PAGES, 0).getInt(widgetId.toString(), 0)
        return if (pages <= 0) 0 else saved % pages
    }

    private fun setPage(context: Context, widgetId: Int, page: Int) {
        context.getSharedPreferences(PAGES, 0).edit().putInt(widgetId.toString(), page).apply()
    }

    private fun pageIntent(context: Context, cls: Class<*>, widgetId: Int): PendingIntent {
        val intent = Intent(context, cls).setAction(ThemeWidget.NEXT_PAGE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        return PendingIntent.getBroadcast(context, widgetId * 16 + 3, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** 把整份行切成当前页那几行，并算好「1–3 / 7」这行字。 */
    private fun window(context: Context, widgetId: Int, rows: List<Row>, slots: Int): Triple<List<Row>, Int, String> {
        val total = rows.size
        val pages = if (total == 0) 1 else (total + slots - 1) / slots
        val page = pageOf(context, widgetId, pages)
        val start = page * slots
        val slice = rows.drop(start).take(slots)
        val hint = if (page == pages - 1) "点这回到第一页" else "点这翻下一页"
        val label = if (pages > 1) "${start + 1}–${minOf(start + slots, total)} / $total · $hint" else ""
        return Triple(slice, pages, label)
    }

    private fun small(context: Context, s: Snapshot, content: CardContent, widgetId: Int = -1, cls: Class<*>? = null): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_small)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_label, labelLine(s, content))
        val (allRows, _) = rowsFor(s, content)
        val rows = allRows.take(2)
        bindRows(context, views, s,
            intArrayOf(R.id.w_row1, R.id.w_row2),
            intArrayOf(R.id.w_ck1, R.id.w_ck2),
            intArrayOf(R.id.w_line1, R.id.w_line2),
            intArrayOf(R.id.w_side1, R.id.w_side2),
            rows,
            twoLine = false)
        views.show(R.id.w_empty, rows.isEmpty() && !s.privacy)
        if (rows.isEmpty() && !s.privacy) views.setTextViewText(R.id.w_empty, emptyLine(content))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addNew(context, content))
        return views
    }

    private fun wide(context: Context, s: Snapshot, content: CardContent, widgetId: Int = -1, cls: Class<*>? = null): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_wide)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthShort} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_label, labelLine(s, content))
        val (allRows, shown) = rowsFor(s, content)
        val (rows, pages, range) = window(context, widgetId, allRows, 3)
        bindRows(context, views, s,
            intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3),
            intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3),
            intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3),
            intArrayOf(R.id.w_side1, R.id.w_side2, R.id.w_side3),
            rows)
        views.show(R.id.w_empty, rows.isEmpty() && !s.privacy)
        if (rows.isEmpty() && !s.privacy) views.setTextViewText(R.id.w_empty, emptyLine(content))
        val wideFooter = if (range.isNotEmpty()) range else footerLine(s, content, shown)
        views.setTextViewText(R.id.w_footer, wideFooter)
        views.show(R.id.w_footer, !s.privacy && wideFooter.isNotEmpty())
        if (pages > 1 && cls != null) views.setOnClickPendingIntent(R.id.w_footer, pageIntent(context, cls, widgetId))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addNew(context, content))
        return views
    }

    private fun large(context: Context, s: Snapshot, content: CardContent, widgetId: Int = -1, cls: Class<*>? = null): RemoteViews {
        val views = s.theme.views(context, R.layout.widget_large)
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, "${s.monthLine} · ${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty())
        views.setTextViewText(R.id.w_label, labelLine(s, content))
        val (allRows, shown) = rowsFor(s, content)
        val (rows, pages, range) = window(context, widgetId, allRows, 5)
        bindRows(context, views, s,
            intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5),
            intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5),
            intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3, R.id.w_line4, R.id.w_line5),
            intArrayOf(R.id.w_side1, R.id.w_side2, R.id.w_side3, R.id.w_side4, R.id.w_side5),
            rows)
        views.show(R.id.w_empty, rows.isEmpty() && !s.privacy)
        if (rows.isEmpty() && !s.privacy) views.setTextViewText(R.id.w_empty, emptyLine(content))
        val bigFooter = if (range.isNotEmpty()) range else footerLine(s, content, shown)
        views.setTextViewText(R.id.w_footer, bigFooter)
        views.show(R.id.w_footer, !s.privacy && bigFooter.isNotEmpty())
        if (pages > 1 && cls != null) views.setOnClickPendingIntent(R.id.w_footer, pageIntent(context, cls, widgetId))
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        views.setOnClickPendingIntent(R.id.w_add, addNew(context, content))
        return views
    }

    private fun month(context: Context, state: Snapshot): RemoteViews {
        val views = state.theme.views(context, R.layout.widget_month)
        val today = LocalDate.now()
        views.setTextViewText(R.id.w_month, state.monthLine)
        views.setTextViewText(R.id.w_lunar, state.lunar)
        views.show(R.id.w_lunar, state.lunar.isNotEmpty())
        val grid = Bitmap.createBitmap(588, 436, Bitmap.Config.ARGB_8888)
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
            val baseline = index / 7 * 64f + 84f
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
        views.setOnClickPendingIntent(R.id.w_add, addNew(context, CardContent.ALL))
        return views
    }

    private fun bindRows(
        context: Context,
        views: RemoteViews,
        s: Snapshot,
        rowIds: IntArray,
        checkIds: IntArray,
        lineIds: IntArray,
        sideIds: IntArray,
        rows: List<Row>,
        twoLine: Boolean = true,
    ) {
        for (i in rowIds.indices) {
            val row = rows.getOrNull(i)
            if (row == null) {
                views.setViewVisibility(rowIds[i], View.GONE)
                views.setViewVisibility(checkIds[i], View.GONE)
                views.setViewVisibility(sideIds[i], View.GONE)
                views.setViewVisibility(lineIds[i], View.GONE)
                continue
            }
            views.setViewVisibility(rowIds[i], View.VISIBLE)
            views.setViewVisibility(sideIds[i], View.VISIBLE)
            views.setViewVisibility(lineIds[i], View.VISIBLE)
            views.setTextViewText(rowIds[i], row.title)
            views.setTextViewText(sideIds[i], when {
                row.date.isEmpty() -> row.side
                twoLine -> "${row.date}\n${row.side}"
                else -> "${row.date} · ${row.side}"
            })
            if (row.isSpecial) {
                // 生日用实心点，纪念日用空心环，和月历上的标记一致。
                views.setViewVisibility(checkIds[i], View.VISIBLE)
                views.setTextViewText(checkIds[i], if (row.kind == "birthday") "●" else "◦")
                views.setTextColor(checkIds[i], if (row.kind == "birthday") s.theme.accent else s.theme.secondary)
                views.setTextColor(rowIds[i], s.theme.ink)
                views.setTextColor(sideIds[i], if (row.kind == "birthday") s.theme.accent else s.theme.secondary)
                views.setOnClickPendingIntent(checkIds[i], null)
            } else {
                s.theme.bindRow(views, rowIds[i], checkIds[i])
                views.setViewVisibility(checkIds[i], View.VISIBLE)
                views.setTextViewText(checkIds[i], "○")
                views.setTextColor(checkIds[i], if (row.late) s.theme.accent else s.theme.secondary)
                views.setTextColor(rowIds[i], s.theme.ink)
                views.setTextColor(sideIds[i], if (row.late) s.theme.accent else s.theme.secondary)
                val id = row.todoId
                views.setOnClickPendingIntent(checkIds[i], if (id.isNullOrEmpty()) null else complete(context, id))
            }
        }
    }

    private fun RemoteViews.show(id: Int, visible: Boolean) {
        setViewVisibility(id, if (visible) View.VISIBLE else View.GONE)
    }

    // 悬浮窗与壁纸卡片复用这两句文案，保持三处一致。
    internal fun summaryLine(s: Snapshot): String = when {
        s.privacy -> ""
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
}

abstract class ThemeWidget : AppWidgetProvider() {
    open val preset: CardContent? get() = null

    companion object {
        const val CYCLE = "com.local.todobirthday.CYCLE_THEME"
        const val NEXT_PAGE = "com.local.todobirthday.NEXT_PAGE"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == NEXT_PAGE) {
            val manager = AppWidgetManager.getInstance(context)
            val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
            if (id !in manager.getAppWidgetIds(ComponentName(context, javaClass))) return
            Store.init(context)
            val prefs = context.getSharedPreferences("widgetPages", 0)
            val current = prefs.getInt(id.toString(), 0)
            prefs.edit().putInt(id.toString(), current + 1).apply()
            CalendarWidget.update(context, manager, id, javaClass)
            return
        }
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
        val content = context.getSharedPreferences(CalendarWidget.PREFS_CONTENT, 0).edit()
        val pages = context.getSharedPreferences("widgetPages", 0).edit()
        ids.forEach {
            editor.remove(it.toString())
            content.remove(it.toString())
            pages.remove(it.toString())
        }
        editor.apply()
        content.apply()
        pages.apply()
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

/** 预设内容的整卡：加组件时不用再选，一次点中就是你要的那张。 */
open class PresetWidget(private val fixed: CardContent) : ThemeWidget() {
    override val preset: CardContent get() = fixed
}
class SummaryWidget : PresetWidget(CardContent.ALL)
class TodoWidget : PresetWidget(CardContent.TODO)
class BirthdayWidget : PresetWidget(CardContent.BIRTHDAY)
class EventWidget : PresetWidget(CardContent.EVENT)
class MonthWidget : ThemeWidget()