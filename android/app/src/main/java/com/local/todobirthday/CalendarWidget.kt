package com.local.todobirthday

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.time.LocalDate
import java.time.YearMonth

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
        fun of(key: String?): CardContent = entries.firstOrNull { it.key == key || it.name == key } ?: ALL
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

    const val PREFS_CONTENT = "widgetContent"
    private const val PREFS_MONTH = "widgetMonthSelection"
    private const val PAGES = "widgetPages"
    private val minMonth = YearMonth.of(1901, 1)
    private val maxMonth = YearMonth.of(2099, 12)

    private val sizeClasses = listOf(
        SmallWidget::class.java, WideWidget::class.java, LargeWidget::class.java, MonthWidget::class.java,
        SummaryWidget::class.java, TodoWidget::class.java, BirthdayWidget::class.java, EventWidget::class.java,
        FocusWidget::class.java,
    ).associateBy { it.name }

    fun refreshAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        for (cls in sizeClasses.values) {
            val ids = manager.getAppWidgetIds(ComponentName(context, cls))
            if (ids.isEmpty()) continue
            for (id in ids) update(context, manager, id, cls)
        }
    }

    fun contentOf(context: Context, widgetId: Int): CardContent =
        CardContent.of(context.getSharedPreferences(PREFS_CONTENT, 0).getString(widgetId.toString(), null))

    fun setContent(context: Context, widgetId: Int, content: CardContent) {
        context.getSharedPreferences(PREFS_CONTENT, 0).edit().putString(widgetId.toString(), content.key).apply()
        setPage(context, widgetId, 0)
    }

    fun providerClass(component: ComponentName?): Class<*>? = sizeClasses[component?.className]

    fun update(context: Context, manager: AppWidgetManager, widgetId: Int, cls: Class<*>, options: Bundle? = null) {
        val override = context.getSharedPreferences("widgetThemes", 0).getString(widgetId.toString(), null)
        val selected = if (cls == MonthWidget::class.java) selectedDate(context, widgetId) else null
        val state = snapshot(context, override, selected)
        val views = if (selected != null) {
            month(context, state, selected, widgetId)
        } else {
            val content = when (cls) {
                SummaryWidget::class.java -> CardContent.ALL
                TodoWidget::class.java -> CardContent.TODO
                BirthdayWidget::class.java -> CardContent.BIRTHDAY
                EventWidget::class.java -> CardContent.EVENT
                else -> contentOf(context, widgetId)
            }
            val size = sizeName(cls)
            val height = (options ?: manager.getAppWidgetOptions(widgetId)).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
            if (size == "focus") focus(context, state, widgetId) else list(context, state, content, size, height, widgetId, cls)
        }
        views.setOnClickPendingIntent(R.id.w_theme, action(context, cls, widgetId, ThemeWidget.CYCLE))
        val themeLabel = CardTheme.label(override ?: state.theme.name)
        views.setContentDescription(R.id.w_theme, if (override == null) "主题：跟随全局，$themeLabel。切换此组件主题" else "主题：$themeLabel。切换此组件主题")
        runCatching { manager.updateAppWidget(widgetId, views) }
            .onFailure { Log.w("CalendarHelper", "widget update $cls#$widgetId failed: ${it.message}") }
    }

    private fun openApp(context: Context, highlight: String? = null, newTodo: Boolean = false): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            if (!highlight.isNullOrEmpty()) {
                data = Uri.Builder().scheme("calendarwidget").authority("item").appendPath(highlight).build()
                putExtra("highlight", highlight)
            } else if (newTodo) {
                data = Uri.parse("calendarwidget://new-todo")
                putExtra("focusInput", true)
            }
        }
        return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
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
    internal data class Special(val kind: String, val title: String, val detail: String, val order: Int, val side: String, val date: String, val id: String) {
        val isBirthday: Boolean get() = kind == "birthday"
        fun render(): String = if (title.isEmpty()) detail else "$title · $detail"
    }

    /** 卡片上的一行：左边标题，右边天数；todoId 为空表示这一行没有勾选圈。 */
    internal data class Row(val title: String, val side: String, val id: String, val kind: String, val late: Boolean = false, val date: String = "", val order: Int = Int.MAX_VALUE) {
        val isSpecial: Boolean get() = kind != "todo"
    }

    internal data class MonthItem(val kind: String, val title: String, val id: String)

    internal data class Snapshot(
        val theme: CardTheme,
        val showTodos: Boolean,
        val privacy: Boolean,
        val today: LocalDate,
        val monthItems: Map<LocalDate, List<MonthItem>>,
        val showLunar: Boolean,
        val day: String,
        val monthLine: String,
        val monthShort: String,
        val weekday: String,
        val lunar: String,
        val todos: List<Pair<String, String>>, // 文案 to id
        val specials: List<Special>,
        val specialCap: Int,
        val openCount: Int,
        val lateCount: Int,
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

    internal fun snapshot(context: Context, overrideTheme: String? = null, monthDate: LocalDate? = null): Snapshot {
        Store.init(context)
        val today = LocalDate.now()
        val data = runCatching { Store.load() }.getOrDefault(JSONObject())
        val settings = data.optJSONObject("settings") ?: Store.defaultSettings()
        val showTodos = settings.optBoolean("cardTodos", true)
        val showBirthdays = settings.optBoolean("cardBirthdays", true)
        val showEvents = settings.optBoolean("cardEvents", true)
        val rawCap = settings.optInt("cardSpecialCount", 2)
        val privacy = settings.optBoolean("cardPrivacy")
        val showLunar = settings.optBoolean("cardLunar", true)
        val birthdayItems = if (showBirthdays && !privacy) Logic.objects(data.optJSONArray("birthdays")) else emptyList()
        val eventItems = if (showEvents && !privacy) Logic.objects(data.optJSONArray("events")) else emptyList()
        val rawTodos = Logic.objects(data.optJSONArray("todos"))
        val todos = if (showTodos && !privacy) rawTodos.filterNot { it.optBoolean("done") } else emptyList()
        val monthItems = mutableMapOf<LocalDate, MutableList<MonthItem>>()
        val displayMonth = monthDate?.let { YearMonth.from(it) }
        fun addMonthDay(date: LocalDate?, item: JSONObject, kind: String, titleKey: String) {
            if (date != null && displayMonth == YearMonth.from(date)) {
                monthItems.getOrPut(date) { mutableListOf() }.add(MonthItem(kind, item.optString(titleKey), item.optString("id")))
            }
        }
        val todoRows = todos.map { todo ->
            val due = Logic.parseDue(todo.optString("due"))
            val order = due?.let { Logic.daysBetween(today, it.date) } ?: Int.MAX_VALUE
            val late = due?.let { Logic.todoSideLabel(it, today).second == "late" } ?: false
            if (displayMonth != null) addMonthDay(due?.date, todo, "todo", "title")
            val date = due?.let { compactDate(it.date.toString(), today) } ?: ""
            val side = when {
                due == null -> "无日期"
                order < 0 -> "逾期 ${-order} 天"
                late -> "今天逾期"
                order == 0 -> Logic.todoSideLabel(due, today).first
                order == 1 -> "明天"
                else -> "$order 天后"
            }
            Row(todo.optString("title"), side, todo.optString("id"), "todo", late, date, order)
        }.sortedWith(compareBy<Row> { it.order }.thenBy { !it.late })
        // 生日 + 纪念日 → 特殊节点，按距今天数升序；同天生日优先。
        val specials = ArrayList<Special>()
        if (!privacy) {
            for (item in birthdayItems) {
                if (monthDate != null) runCatching { Logic.occurrences(item, monthDate) }.getOrDefault(emptyList())
                    .forEach { addMonthDay(it, item, "birthday", "name") }
                val next = runCatching { Logic.birthdayNext(item, today) }.getOrNull() ?: continue
                val days = Logic.daysBetween(today, next)
                val name = item.optString("name")
                if (name.isEmpty()) continue
                val age = Logic.birthdayAgeOn(item, next)
                val title = if (age > 0) "$name $age 岁" else name
                val side = when {
                    days == 0 -> "今天"
                    days == 1 -> "明天"
                    else -> "$days 天"
                }
                val detail = if (days == 0) "今天生日" else "$days 天后生日"
                specials.add(Special("birthday", title, detail, days, side, compactDate(next.toString(), today), item.optString("id")))
            }
            for (item in eventItems) {
                if (monthDate != null) runCatching { Logic.occurrences(item, monthDate) }.getOrDefault(emptyList())
                    .forEach { addMonthDay(it, item, "event", "title") }
                val title = item.optString("title")
                if (title.isEmpty()) continue
                val next = runCatching { Logic.eventNext(item, today) }.getOrNull() ?: continue
                val days = Logic.daysBetween(today, next)
                val detail = when {
                    days == 0 -> "就是今天"
                    days > 0 -> "还有 $days 天"
                    else -> "已经 ${-days} 天"
                }
                val side = when {
                    days == 0 -> "今天"
                    days == 1 -> "明天"
                    days > 0 -> "$days 天后"
                    else -> "已 ${-days} 天"
                }
                val order = if (days >= 0) days else Int.MAX_VALUE
                specials.add(Special("event", title, detail, order, side, compactDate(next.toString(), today), item.optString("id")))
            }
            specials.sortWith(compareBy({ it.order }, { if (it.isBirthday) 0 else 1 }, { it.title }))
        }
        val lateItems = todoRows.filter { it.late }
        return Snapshot(
            theme = CardTheme(context, overrideTheme ?: settings.optString("cardTheme", "ocean"), settings.optString("cardMaterial")),
            showTodos = showTodos,
            privacy = privacy,
            today = today,
            monthItems = monthItems,
            showLunar = showLunar,
            day = today.dayOfMonth.toString(),
            monthLine = "${today.year} 年 ${today.monthValue} 月",
            monthShort = "${today.monthValue} 月",
            weekday = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[today.dayOfWeek.value - 1],
            lunar = if (showLunar) lunarLine(today) else "",
            todos = todoRows.take(8).map { (if (it.side == "无日期") it.title else "${it.title} · ${it.side}") to it.id },
            specials = specials,
            specialCap = if (rawCap <= 0) Int.MAX_VALUE else rawCap.coerceIn(1, 6),
            openCount = todos.size,
            lateCount = lateItems.size,
            lateIds = lateItems.map { it.id }.toSet(),
            birthdayTotal = birthdayItems.size,
            eventTotal = eventItems.size,
            todoRows = todoRows,
        )
    }

    /** 给引导页与配置页用的真实卡片（同一份 layout，看到的就是桌面上会看到的）。 */
    fun preview(context: Context, size: String, content: CardContent = CardContent.ALL, page: Int = 0): RemoteViews {
        return if (size == "month") {
            val today = LocalDate.now()
            month(context, snapshot(context, monthDate = today), today)
        } else if (size == "focus") {
            focus(context, snapshot(context))
        } else {
            list(context, snapshot(context), content, size, requestedPage = page)
        }
    }

    fun monthPinPreview(context: Context): RemoteViews {
        val today = LocalDate.now()
        val state = snapshot(context).copy(privacy = true, showTodos = false, monthItems = emptyMap())
        return month(context, state, today)
    }

    fun previewSize(context: Context, size: String): Pair<Int, Int> {
        val density = context.resources.displayMetrics.density
        fun dp(value: Int) = (value * density).toInt()
        return when (size) {
            "small" -> dp(168) to dp(168)
            "wide" -> dp(320) to dp(150)
            "large", "month", "focus" -> dp(320) to dp(320)
            else -> error("Unknown widget size")
        }
    }

    fun sizeClass(size: String): Class<*> = when (size) {
        "wide" -> WideWidget::class.java
        "large" -> LargeWidget::class.java
        "month" -> MonthWidget::class.java
        "focus" -> FocusWidget::class.java
        else -> SmallWidget::class.java
    }

    fun sizeName(cls: Class<*>): String = when (cls) {
        SmallWidget::class.java -> "small"
        LargeWidget::class.java -> "large"
        MonthWidget::class.java -> "month"
        FocusWidget::class.java -> "focus"
        else -> "wide"
    }

    /** 这张卡要显示的**全部**行；分页在 bind 那一层切窗口，不再丢掉后面的内容。 */
    private fun rowsFor(s: Snapshot, content: CardContent): List<Row> {
        val specials = s.specials.map { Row(it.title, it.side, it.id, it.kind, date = it.date, order = it.order) }
        return when (content) {
            CardContent.TODO -> s.todoRows
            CardContent.BIRTHDAY -> specials.filter { it.kind == "birthday" }
            CardContent.EVENT -> specials.filter { it.kind == "event" }
            CardContent.ALL -> (specials.take(s.specialCap) + s.todoRows).sortedBy { it.order }
        }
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
        CardContent.TODO -> "没有未完成待办"
        CardContent.BIRTHDAY -> "暂无生日"
        CardContent.EVENT -> "暂无纪念日"
        CardContent.ALL -> "暂无安排"
    }

    private fun setPage(context: Context, widgetId: Int, page: Int) {
        context.getSharedPreferences(PAGES, 0).edit().putInt(widgetId.toString(), page).apply()
    }

    private fun action(context: Context, cls: Class<*>, widgetId: Int, action: String, value: String = ""): PendingIntent {
        val intent = Intent(context, cls).setAction(action)
            .setData(Uri.Builder().scheme("calendarwidget").authority("action").appendPath(value).build())
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        return PendingIntent.getBroadcast(context, widgetId, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private val rowIds = intArrayOf(R.id.w_row1, R.id.w_row2, R.id.w_row3, R.id.w_row4, R.id.w_row5)
    private val checkIds = intArrayOf(R.id.w_ck1, R.id.w_ck2, R.id.w_ck3, R.id.w_ck4, R.id.w_ck5)
    private val lineIds = intArrayOf(R.id.w_line1, R.id.w_line2, R.id.w_line3, R.id.w_line4, R.id.w_line5)
    private val sideIds = intArrayOf(R.id.w_side1, R.id.w_side2, R.id.w_side3, R.id.w_side4, R.id.w_side5)

    internal fun rowCapacity(size: String, height: Int, fontScale: Float): Int {
        if (height <= 0) return when (size) { "small" -> 2; "large" -> 5; else -> 3 }
        val scaled = height / fontScale.coerceAtLeast(1f)
        return when (size) {
            "small" -> if (scaled < 134) 1 else 2
            "large" -> ((scaled - 102) / 25).toInt().coerceIn(1, 5)
            else -> ((scaled - 48) / 26).toInt().coerceIn(1, 3)
        }
    }

    private fun list(
        context: Context, s: Snapshot, content: CardContent, size: String, height: Int = 0,
        widgetId: Int = -1, cls: Class<*>? = null, requestedPage: Int = 0,
    ): RemoteViews {
        val small = size == "small"
        val large = size == "large"
        val layout = if (small) R.layout.widget_small else if (large) R.layout.widget_large else R.layout.widget_wide
        val views = s.theme.views(context, layout)
        val scale = context.resources.configuration.fontScale
        val compact = height > 0 && height / scale.coerceAtLeast(1f) < 134
        views.setTextViewText(R.id.w_day, s.day)
        views.setTextViewText(R.id.w_month, if (small) s.monthShort else "${if (large) s.monthLine else s.monthShort} · ${s.weekday}")
        views.setContentDescription(R.id.w_day, "${s.monthLine} ${s.day} 日，${s.weekday}")
        views.setTextViewText(R.id.w_lunar, s.lunar)
        views.show(R.id.w_lunar, s.lunar.isNotEmpty() && !compact)
        views.setTextViewText(R.id.w_label, if (small && !s.privacy && content == CardContent.ALL) "概览" else labelLine(s, content))
        val slots = rowCapacity(size, height, scale)
        val allRows = rowsFor(s, content)
        val pages = ((allRows.size + slots - 1) / slots).coerceAtLeast(1)
        val saved = if (cls == null) requestedPage else context.getSharedPreferences(PAGES, 0).getInt(widgetId.toString(), 0)
        val page = if (saved < 0) 0 else saved % pages
        val start = page * slots
        val rows = allRows.drop(start).take(slots)
        bindRows(context, views, s, if (small) 2 else if (large) 5 else 3, rows, small || compact, cls != null)
        views.show(R.id.w_empty, rows.isEmpty() && !s.privacy)
        views.setTextViewText(R.id.w_empty, emptyLine(content))
        views.show(R.id.w_pager, pages > 1)
        views.setTextViewText(R.id.w_footer, "${page + 1}/$pages")
        views.setContentDescription(R.id.w_footer, "第 ${page + 1} 页，共 $pages 页")
        if (pages > 1 && cls != null) {
            val previous = if (page > 0) page - 1 else pages - 1
            val next = if (page < pages - 1) page + 1 else 0
            views.setOnClickPendingIntent(R.id.w_prev, action(context, cls, widgetId, ThemeWidget.SET_PAGE, previous.toString()))
            views.setOnClickPendingIntent(R.id.w_next, action(context, cls, widgetId, ThemeWidget.SET_PAGE, next.toString()))
        }
        views.setOnClickPendingIntent(R.id.w_root, openApp(context))
        val supportsQuickAdd = content == CardContent.ALL || content == CardContent.TODO
        views.show(R.id.w_add, supportsQuickAdd)
        if (supportsQuickAdd) views.setOnClickPendingIntent(R.id.w_add, openApp(context, newTodo = true))
        return views
    }

    /** 大数字卡上的一个节点：生日、纪念日或待办，只展示最靠前的一个。 */
    internal data class FocusNode(
        val kind: String, val title: String, val side: String, val date: String,
        val order: Int, val late: Boolean, val id: String,
    )

    private data class FocusMetric(val prefix: String, val number: String, val unit: String, val late: Boolean)

    private fun focusNodes(s: Snapshot): List<FocusNode> {
        val nodes = ArrayList<FocusNode>()
        s.specials.forEach { sp ->
            nodes.add(FocusNode(sp.kind, sp.title, sp.side, sp.date, sp.order, false, sp.id))
        }
        s.todoRows.forEach { row ->
            nodes.add(FocusNode("todo", row.title, row.side, row.date, row.order, row.late, row.id))
        }
        return nodes
    }

    private fun focusMetric(node: FocusNode): FocusMetric {
        val side = node.side
        fun digits() = side.filter { it.isDigit() }
        return when {
            side == "今天" -> FocusMetric("", "今天", "", false)
            side == "明天" -> FocusMetric("还有", "1", "天", false)
            side == "今天逾期" -> FocusMetric("逾期", "0", "天", true)
            side.startsWith("逾期") -> FocusMetric("逾期", digits().ifEmpty { "0" }, "天", true)
            side.startsWith("今天 ") -> FocusMetric("", "今天", side.removePrefix("今天 ").trim(), false)
            side.startsWith("已 ") -> FocusMetric("已经", digits().ifEmpty { "0" }, "天", false)
            side.endsWith("天后") -> FocusMetric("还有", digits().ifEmpty { "0" }, "天后", false)
            side.endsWith(" 天") -> FocusMetric("还有", digits().ifEmpty { "0" }, "天", false)
            side.isEmpty() || side == "无日期" -> FocusMetric("", "——", "", false)
            else -> FocusMetric("", side, "", false)
        }
    }

    private fun prettyDate(raw: String, today: LocalDate): String {
        if (raw.isEmpty()) return ""
        val parts = raw.split("/")
        val year: Int
        val month: Int
        val day: Int
        when (parts.size) {
            3 -> { year = parts[0].toIntOrNull() ?: return raw; month = parts[1].toIntOrNull() ?: return raw; day = parts[2].toIntOrNull() ?: return raw }
            2 -> { year = today.year; month = parts[0].toIntOrNull() ?: return raw; day = parts[1].toIntOrNull() ?: return raw }
            else -> return raw
        }
        val date = runCatching { LocalDate.of(year, month, day) }.getOrNull() ?: return raw
        val week = arrayOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")[date.dayOfWeek.value - 1]
        val base = "${date.monthValue} 月 ${date.dayOfMonth} 日 · $week"
        return if (date.year != today.year) "${date.year} 年 $base" else base
    }

    private fun focus(context: Context, s: Snapshot, widgetId: Int = -1): RemoteViews {
        val theme = s.theme
        val views = theme.views(context, R.layout.widget_focus)
        val nodes = focusNodes(s)
        val saved = if (widgetId == -1) 0 else context.getSharedPreferences(PAGES, 0).getInt(widgetId.toString(), 0)
        val index = if (nodes.isEmpty()) -1 else ((saved % nodes.size) + nodes.size) % nodes.size
        val node = if (index >= 0) nodes[index] else null
        views.setOnClickPendingIntent(R.id.w_root, openApp(context, node?.id))

        if (s.privacy || node == null) {
            views.setTextViewText(R.id.w_focus_label, if (s.privacy) "内容已隐藏" else "菜鱼日历")
            views.show(R.id.w_focus_prefix, false)
            views.setTextViewText(R.id.w_focus_number, "——")
            views.setTextColor(R.id.w_focus_number, theme.ink)
            views.show(R.id.w_focus_unit, false)
            views.setTextViewText(R.id.w_focus_title, if (s.privacy) "" else "还没有安排")
            views.setTextViewText(R.id.w_focus_date, if (s.privacy) "" else "点一下打开应用记一个")
            views.show(R.id.w_focus_index, false)
            views.show(R.id.w_focus_cycle, false)
            views.setContentDescription(R.id.w_root, if (s.privacy) "内容已隐藏" else "还没有安排")
            return views
        }

        val metric = focusMetric(node)
        val label = when (node.kind) {
            "birthday" -> "生日 · ${s.birthdayTotal} 位"
            "event" -> "纪念日 · ${s.eventTotal} 个"
            else -> "待办 · ${s.openCount} 项" + (if (s.lateCount > 0) " · 逾期 ${s.lateCount}" else "")
        }
        views.setTextViewText(R.id.w_focus_label, label)
        views.setTextViewText(R.id.w_focus_prefix, metric.prefix)
        views.show(R.id.w_focus_prefix, metric.prefix.isNotEmpty())
        views.setTextViewText(R.id.w_focus_number, metric.number)
        views.setTextColor(R.id.w_focus_number, if (metric.late) theme.warning else theme.ink)
        views.setTextViewText(R.id.w_focus_unit, metric.unit)
        views.show(R.id.w_focus_unit, metric.unit.isNotEmpty())
        views.setTextViewText(R.id.w_focus_title, node.title)
        views.setTextViewText(R.id.w_focus_date, prettyDate(node.date, s.today))
        views.show(R.id.w_focus_date, node.date.isNotEmpty())
        views.setContentDescription(R.id.w_root, "菜鱼日历 · ${kindLabel(node.kind)} · ${node.title} · ${node.side}")
        if (nodes.size > 1) {
            views.show(R.id.w_focus_index, true)
            views.show(R.id.w_focus_cycle, true)
            views.setTextViewText(R.id.w_focus_index, "${index + 1} / ${nodes.size}")
            val next = (index + 1) % nodes.size
            if (widgetId != -1) {
                views.setOnClickPendingIntent(R.id.w_focus_cycle, action(context, FocusWidget::class.java, widgetId, ThemeWidget.SET_PAGE, next.toString()))
            }
        } else {
            views.show(R.id.w_focus_index, false)
            views.show(R.id.w_focus_cycle, false)
        }
        return views
    }

    private fun lunarLine(date: LocalDate): String = runCatching { Lunar.label(date) }
        .getOrNull()?.takeIf { it.isNotBlank() }?.let { "农历 $it" }.orEmpty()

    internal fun monthWeeks(month: YearMonth): List<List<LocalDate?>> {
        val offset = month.atDay(1).dayOfWeek.value - 1
        val size = (offset + month.lengthOfMonth() + 6) / 7 * 7
        return List(size) { index ->
            (index + 1 - offset).takeIf { it in 1..month.lengthOfMonth() }?.let(month::atDay)
        }.chunked(7)
    }

    private fun selectedDate(context: Context, widgetId: Int): LocalDate =
        parseDate(context.getSharedPreferences(PREFS_MONTH, 0).getString(widgetId.toString(), null)) ?: LocalDate.now()

    private fun parseDate(value: String?): LocalDate? = value?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        ?.takeIf { YearMonth.from(it) in minMonth..maxMonth }

    private fun kindLabel(kind: String) = when (kind) {
        "birthday" -> "生日"
        "event" -> "纪念日"
        else -> "待办"
    }

    private val marks = listOf("todo" to "▪", "birthday" to "●", "event" to "◆")

    private fun month(context: Context, state: Snapshot, selected: LocalDate, widgetId: Int = -1): RemoteViews {
        val theme = state.theme
        val views = theme.views(context, R.layout.widget_month)
        val display = YearMonth.from(selected)
        val live = widgetId != -1
        fun select(date: LocalDate? = null) = action(context, MonthWidget::class.java, widgetId, ThemeWidget.SELECT_DAY, date?.toString() ?: "today")
        views.setTextViewText(R.id.w_month, "${display.year} 年 ${display.monthValue} 月")
        views.setTextColor(R.id.w_today, theme.accent)
        views.show(R.id.w_today, selected != state.today)
        views.setTextColor(R.id.w_agenda_label, theme.secondary)
        views.setTextColor(R.id.w_agenda, theme.ink)
        views.setInt(R.id.w_agenda_panel, "setBackgroundColor", theme.surface)
        views.show(R.id.w_prev, display > minMonth)
        views.show(R.id.w_next, display < maxMonth)
        val agenda = state.monthItems[selected].orEmpty()
        val lunar = if (state.showLunar) lunarLine(selected) else ""
        views.setTextViewText(R.id.w_agenda_label, listOf("${selected.monthValue} 月 ${selected.dayOfMonth} 日", lunar).filter { it.isNotEmpty() }.joinToString(" · "))
        val first = agenda.firstOrNull()
        views.setTextViewText(R.id.w_agenda_count, if (agenda.size > 1) "${agenda.size} 项" else "")
        views.setTextColor(R.id.w_agenda_count, theme.secondary)
        views.show(R.id.w_agenda_count, agenda.size > 1)
        views.setTextViewText(R.id.w_agenda, when {
            state.privacy -> "内容已隐藏"
            first == null -> "当天暂无安排"
            else -> "${kindLabel(first.kind)} · ${first.title}"
        })
        if (live) {
            if (display > minMonth) views.setOnClickPendingIntent(R.id.w_prev, select(display.minusMonths(1).atDay(1)))
            if (display < maxMonth) views.setOnClickPendingIntent(R.id.w_next, select(display.plusMonths(1).atDay(1)))
            views.setOnClickPendingIntent(R.id.w_today, select())
            views.setOnClickPendingIntent(R.id.w_agenda, openApp(context, first?.id))
            views.setOnClickPendingIntent(R.id.w_add, openApp(context, newTodo = true))
        }
        fun cell(text: String, date: LocalDate? = null, header: Boolean = false): RemoteViews {
            val cell = RemoteViews(context.packageName, R.layout.widget_month_cell)
            val items = state.monthItems[date].orEmpty()
            val focused = date == selected
            cell.setTextViewText(R.id.w_cell_day, text)
            cell.setTextColor(R.id.w_cell_day, when {
                date == state.today -> theme.accent
                header -> theme.secondary
                else -> theme.ink
            })
            if (focused) cell.setInt(R.id.w_cell, "setBackgroundColor", theme.selection)
            if (date != null && items.isNotEmpty()) {
                val symbols = android.text.SpannableStringBuilder()
                for ((kind, mark) in marks) {
                    if (items.none { it.kind == kind }) continue
                    if (symbols.isNotEmpty()) symbols.append(' ')
                    val start = symbols.length
                    symbols.append(mark)
                    symbols.setSpan(android.text.style.ForegroundColorSpan(theme.marker(kind)), start, symbols.length, 0)
                }
                cell.setTextViewText(R.id.w_cell_marks, symbols)
            }
            cell.show(R.id.w_cell_marks, !header)
            if (date != null) {
                val details = items.groupingBy { it.kind }.eachCount().entries.joinToString("，") { "${it.value} 项${kindLabel(it.key)}" }
                cell.setContentDescription(R.id.w_cell, listOfNotNull(
                    "${date.monthValue} 月 ${date.dayOfMonth} 日", "今天".takeIf { date == state.today },
                    "已选中".takeIf { focused }, details.takeIf { it.isNotEmpty() },
                ).joinToString("，"))
                if (live) cell.setOnClickPendingIntent(R.id.w_cell, select(date))
            }
            return cell
        }
        fun week(cells: List<RemoteViews>) = RemoteViews(context.packageName, R.layout.widget_month_week).apply {
            for (cell in cells) addView(R.id.w_week, cell)
        }
        views.removeAllViews(R.id.w_weekdays)
        views.addView(R.id.w_weekdays, week("一二三四五六日".map { cell(it.toString(), header = true) }))
        views.removeAllViews(R.id.w_grid)
        for (week in monthWeeks(display)) {
            views.addView(R.id.w_grid, week(week.map { cell(it?.dayOfMonth?.toString().orEmpty(), it) }))
        }
        return views
    }

    private fun bindRows(
        context: Context,
        views: RemoteViews,
        s: Snapshot,
        slots: Int,
        rows: List<Row>,
        singleLine: Boolean,
        live: Boolean,
    ) {
        for (i in 0 until slots) {
            val row = rows.getOrNull(i)
            views.show(lineIds[i], row != null)
            if (row == null) {
                views.setTextViewText(rowIds[i], "")
                views.setTextViewText(sideIds[i], "")
                views.setContentDescription(rowIds[i], null)
                views.setContentDescription(checkIds[i], null)
                views.setOnClickPendingIntent(checkIds[i], null)
                views.setOnClickPendingIntent(rowIds[i], null)
                continue
            }
            views.setTextViewText(rowIds[i], row.title)
            views.setContentDescription(rowIds[i], listOf(row.title, row.date, row.side).filter { it.isNotEmpty() }.joinToString("，"))
            views.setTextViewText(sideIds[i], when {
                row.date.isEmpty() -> row.side
                singleLine -> row.side
                else -> "${row.date}\n${row.side}"
            })
            views.setTextViewText(checkIds[i], when (row.kind) { "birthday" -> "●"; "event" -> "◆"; else -> "○" })
            views.setTextColor(checkIds[i], s.theme.marker(row.kind))
            views.setTextColor(rowIds[i], s.theme.ink)
            views.setTextColor(sideIds[i], if (row.late) s.theme.warning else s.theme.secondary)
            views.setContentDescription(checkIds[i], if (row.isSpecial) kindLabel(row.kind) else "完成待办：${row.title}")
            views.setOnClickPendingIntent(checkIds[i], if (live && !row.isSpecial && row.id.isNotEmpty()) complete(context, row.id) else null)
            views.setOnClickPendingIntent(rowIds[i], if (live) openApp(context, row.id) else null)
        }
    }

    internal fun updateSelection(context: Context, widgetId: Int, intent: Intent) {
        val key = widgetId.toString()
        val value = intent.data?.lastPathSegment
        when (intent.action) {
            ThemeWidget.SET_PAGE -> value?.toIntOrNull()?.takeIf { it >= 0 }?.let { setPage(context, widgetId, it) }
            ThemeWidget.SELECT_DAY -> {
                val editor = context.getSharedPreferences(PREFS_MONTH, 0).edit()
                if (value == "today") editor.remove(key).apply()
                else parseDate(value)?.let { editor.putString(key, it.toString()).apply() }
            }
        }
    }

    internal fun clearSelection(context: Context, ids: IntArray) {
        for (name in listOf(PREFS_CONTENT, PREFS_MONTH, PAGES, "widgetThemes")) {
            val editor = context.getSharedPreferences(name, 0).edit()
            ids.forEach { editor.remove(it.toString()) }
            editor.apply()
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
    companion object {
        const val CYCLE = "com.local.todobirthday.CYCLE_THEME"
        const val SET_PAGE = "com.local.todobirthday.SET_PAGE"
        const val SELECT_DAY = "com.local.todobirthday.SELECT_WIDGET_DAY"
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != SET_PAGE && intent.action != SELECT_DAY && intent.action != CYCLE) return super.onReceive(context, intent)
        val manager = AppWidgetManager.getInstance(context)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (id !in manager.getAppWidgetIds(ComponentName(context, javaClass))) return
        if (intent.action != CYCLE) {
            if ((intent.action == SELECT_DAY) != (this is MonthWidget)) return
            CalendarWidget.updateSelection(context, id, intent)
            CalendarWidget.update(context, manager, id, javaClass)
            return
        }
        Store.init(context)
        val prefs = context.getSharedPreferences("widgetThemes", 0)
        val global = Store.load().optJSONObject("settings")?.optString("cardTheme", "ocean")
        val choices = CardTheme.names.filterNot { it == global }
        val current = prefs.getString(id.toString(), null)
        val next = choices.getOrNull(choices.indexOfFirst { it == current } + 1)
        prefs.edit().putString(id.toString(), next).apply()
        CalendarWidget.update(context, manager, id, javaClass)
        android.widget.Toast.makeText(context, if (next == null) "已恢复全局主题" else "此组件：${CardTheme.label(next)}", android.widget.Toast.LENGTH_SHORT).show()
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        CalendarWidget.clearSelection(context, ids)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        ids.forEach { CalendarWidget.update(context, manager, it, javaClass) }
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle?) {
        CalendarWidget.update(context, manager, id, javaClass, options)
    }
}

class SmallWidget : ThemeWidget()
class WideWidget : ThemeWidget()
class LargeWidget : ThemeWidget()

class SummaryWidget : ThemeWidget()
class TodoWidget : ThemeWidget()
class BirthdayWidget : ThemeWidget()
class EventWidget : ThemeWidget()
class MonthWidget : ThemeWidget()
class FocusWidget : ThemeWidget()
