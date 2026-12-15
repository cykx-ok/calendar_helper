package com.local.todobirthday

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.util.UUID

/** 页面能触发的全部动作。 */
object Actions {

    fun apply(data: JSONObject, action: String, payload: JSONObject): String? {
        when (action) {
            "sync" -> return null
            "updateSettings" -> updateSettings(data, payload)
            "addTodo" -> return addTodo(data, payload)
            "toggleTodo" -> return toggleTodo(data, payload)
            "updateTodo" -> return updateTodo(data, payload)
            "snoozeTodo" -> return snoozeTodo(data, payload)
            "clearDone" -> data.put("todos", Logic.arrayOf(Logic.objects(data.optJSONArray("todos")).filter { !it.optBoolean("done", false) }))
            "removeTodo" -> {
                data.put("todos", removeById(data, "todos", payload))
                clearFired(data, "t:${payload.optString("id")}:")
            }
            "addBirthday" -> return addBirthday(data, payload)
            "updateBirthday" -> return updateBirthday(data, payload)
            "removeBirthday" -> {
                data.put("birthdays", removeById(data, "birthdays", payload))
                clearFired(data, "b:${payload.optString("id")}:")
            }
            "addEvent" -> return addEvent(data, payload)
            "updateEvent" -> return updateEvent(data, payload)
            "removeEvent" -> {
                data.put("events", removeById(data, "events", payload))
                clearFired(data, "e:${payload.optString("id")}:")
            }
            "clearLog" -> data.put("log", JSONArray())
            "openDataFolder" -> return null
            else -> return "未知操作"
        }
        return null
    }

    private fun removeById(data: JSONObject, key: String, payload: JSONObject): JSONArray {
        val id = payload.optString("id")
        return Logic.arrayOf(Logic.objects(data.optJSONArray(key)).filter { it.optString("id") != id })
    }

    private fun days(array: JSONArray?): JSONArray {
        if (array == null) return JSONArray()
        val values = LinkedHashSet<Int>()
        for (i in 0 until array.length()) {
            val value = array.optInt(i, -1)
            if (value in 0..3650) values.add(value)
        }
        return JSONArray(values.sorted())
    }

    private fun updateSettings(data: JSONObject, payload: JSONObject) {
        val settings = data.optJSONObject("settings") ?: Store.defaultSettings()
        if (payload.has("cardTheme")) {
            val theme = payload.optString("cardTheme")
            settings.put("cardTheme", if (theme in CardTheme.names) theme else "ocean")
        }
        if (payload.has("appTheme")) settings.put("appTheme", if (payload.optString("appTheme") == "day") "day" else "ocean")
        if (payload.has("cardMaterial")) {
            val material = payload.optString("cardMaterial")
            settings.put("cardMaterial", if (material == "glass" || material == "frost") material else "solid")
        }
        for (key in listOf("cardPrivacy", "cardLunar", "cardTodos", "cardBirthdays", "cardEvents")) {
            if (payload.has(key)) settings.put(key, payload.optBoolean(key, key != "cardPrivacy"))
        }
        if (payload.has("cardSpecialCount")) settings.put("cardSpecialCount", payload.optInt("cardSpecialCount", 2).coerceIn(0, 6))
        if (payload.has("widgetBirthdayMode")) {
            val mode = payload.optString("widgetBirthdayMode")
            settings.put("widgetBirthdayMode", if (mode in listOf("countdown", "elapsed", "date", "all")) mode else "countdown")
        }
        for (key in listOf("widgetTooltip", "widgetShowEvents", "widgetShowTodos", "overdueDaily", "notify", "todoRemind", "todoAllDay", "ongoing")) {
            if (payload.has(key)) settings.put(key, payload.optBoolean(key))
        }
        if (payload.has("leadMinutes")) settings.put("leadMinutes", payload.optInt("leadMinutes").coerceIn(0, 7 * 24 * 60))
        if (payload.has("overdueRepeatDays")) settings.put("overdueRepeatDays", payload.optInt("overdueRepeatDays").coerceIn(1, 30))
        if (payload.has("overdueRepeatLimit")) settings.put("overdueRepeatLimit", payload.optInt("overdueRepeatLimit").coerceIn(1, 365))
        if (payload.has("birthdayLeadDays")) settings.put("birthdayLeadDays", payload.optInt("birthdayLeadDays").coerceIn(0, 30))
        if (payload.has("birthdayLeadList")) settings.put("birthdayLeadList", days(payload.optJSONArray("birthdayLeadList")))
        if (payload.has("eventLeadList")) settings.put("eventLeadList", days(payload.optJSONArray("eventLeadList")))
        if (payload.has("eventAfterList")) settings.put("eventAfterList", days(payload.optJSONArray("eventAfterList")))
        if (payload.has("dailyAt")) {
            val text = payload.optString("dailyAt")
            if (Regex("^\\d{1,2}:\\d{2}$").matches(text)) settings.put("dailyAt", text)
        }
        if (payload.has("sound")) settings.put("sound", payload.optString("sound"))
        data.put("settings", settings)
    }

    private fun normalizeRepeat(value: String?): String =
        if (value == "weekly" || value == "monthly") value else "none"

    private fun nextDueText(due: String, repeat: String): String {
        if (repeat != "weekly" && repeat != "monthly") return ""
        val parsed = Logic.parseDue(due) ?: return ""
        val timed = parsed.time != null
        val anchorDay = parsed.date.dayOfMonth
        var cursorDate = parsed.date
        var cursor = LocalDateTime.of(cursorDate, parsed.time ?: LocalTime.of(9, 0))
        val now = LocalDateTime.now()
        var guard = 0
        while (!cursor.isAfter(now) && guard < 500) {
            cursorDate = if (repeat == "monthly") {
                val firstOfNextMonth = cursorDate.withDayOfMonth(1).plusMonths(1)
                firstOfNextMonth.withDayOfMonth(minOf(anchorDay, firstOfNextMonth.lengthOfMonth()))
            } else cursorDate.plusWeeks(1)
            cursor = LocalDateTime.of(cursorDate, parsed.time ?: LocalTime.of(9, 0))
            guard += 1
        }
        return Logic.dueText(cursor.toLocalDate(), if (timed) cursor.toLocalTime() else null)
    }

    private fun addTodo(data: JSONObject, payload: JSONObject): String? {
        val title = payload.optString("title").trim()
        if (title.isEmpty()) return "请填写待办内容"
        val due = payload.optString("due").trim()
        if (due.isNotEmpty() && Logic.parseDue(due) == null) return "日期无效"
        val repeat = normalizeRepeat(payload.optString("repeat"))
        val existing = Logic.objects(data.optJSONArray("todos"))
        if (existing.any { !it.optBoolean("done", false) && it.optString("title").trim() == title && it.optString("due") == due }) {
            return "已经有一条一样的了"
        }
        val item = JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("title", title.take(200))
            put("due", due)
            put("done", false)
            put("repeat", repeat)
            put("createdAt", Logic.nowIso())
            put("doneAt", "")
        }
        data.put("todos", Logic.arrayOf(existing + item))
        return null
    }

    private fun toggleTodo(data: JSONObject, payload: JSONObject): String? {
        val id = payload.optString("id")
        if (id.isEmpty()) return "缺少 id"
        val done = if (payload.has("done")) payload.optBoolean("done") else true
        val todos = Logic.objects(data.optJSONArray("todos"))
        val target = todos.firstOrNull { it.optString("id") == id } ?: return "这条待办已不存在"
        val updated = todos.map { todo ->
            if (todo.optString("id") != id) todo else JSONObject(todo.toString()).apply {
                put("done", done)
                put("doneAt", if (done) Logic.nowIso() else "")
            }
        }
        data.put("todos", Logic.arrayOf(updated))
        if (done) {
            val repeat = normalizeRepeat(target.optString("repeat"))
            val upcoming = nextDueText(target.optString("due"), repeat)
            if (upcoming.isNotEmpty()) {
                val next = JSONObject().apply {
                    put("id", UUID.randomUUID().toString())
                    put("title", target.optString("title"))
                    put("due", upcoming)
                    put("done", false)
                    put("repeat", repeat)
                    put("auto", true)
                    put("createdAt", Logic.nowIso())
                    put("doneAt", "")
                }
                data.put("todos", Logic.arrayOf(Logic.objects(data.optJSONArray("todos")) + next))
            }
        }
        clearFired(data, "t:$id:")
        return null
    }

    private fun updateTodo(data: JSONObject, payload: JSONObject): String? {
        val id = payload.optString("id")
        if (id.isEmpty()) return "缺少 id"
        val title = payload.optString("title").trim()
        if (title.isEmpty()) return "请填写待办内容"
        val due = payload.optString("due").trim()
        if (due.isNotEmpty() && Logic.parseDue(due) == null) return "日期无效"
        val todos = Logic.objects(data.optJSONArray("todos"))
        if (todos.none { it.optString("id") == id }) return "这条待办已不存在"
        data.put("todos", Logic.arrayOf(todos.map { todo ->
            if (todo.optString("id") != id) todo else JSONObject(todo.toString()).apply {
                put("title", title.take(200))
                put("due", due)
                if (payload.has("repeat")) put("repeat", normalizeRepeat(payload.optString("repeat")))
            }
        }))
        clearFired(data, "t:$id:")
        return null
    }

    private fun snoozeTodo(data: JSONObject, payload: JSONObject): String? {
        val id = payload.optString("id")
        val todos = Logic.objects(data.optJSONArray("todos"))
        val target = todos.firstOrNull { it.optString("id") == id } ?: return "这条待办已不存在"
        val mode = payload.optString("mode", "hour")
        val due = target.optString("due")
        val timed = due.length > 10
        val now = LocalDateTime.now()
        val next: LocalDateTime = when (mode) {
            "ten" -> now.plusMinutes(10).withSecond(0).withNano(0)
            "tonight" -> now.toLocalDate().atTime(20, 0)
            "tomorrow" -> now.toLocalDate().plusDays(1).atTime(clock())
            "week" -> now.toLocalDate().plusDays(7).atTime(clock())
            else -> now.plusHours(1).withSecond(0).withNano(0)
        }
        val text = if (timed || mode != "tomorrow" && mode != "week") Logic.dueText(next.toLocalDate(), next.toLocalTime())
        else Logic.DAY.format(next.toLocalDate())
        data.put("todos", Logic.arrayOf(todos.map { todo ->
            if (todo.optString("id") != id) todo else JSONObject(todo.toString()).apply { put("due", text) }
        }))
        clearFired(data, "t:$id:")
        return null
    }

    private fun clock(): LocalTime {
        val text = Store.load().optJSONObject("settings")?.optString("dailyAt") ?: "09:00"
        val parts = text.split(":")
        val hour = parts.getOrNull(0)?.toIntOrNull() ?: 9
        val minute = parts.getOrNull(1)?.toIntOrNull() ?: 0
        return LocalTime.of(hour.coerceIn(0, 23), minute.coerceIn(0, 59))
    }

    private fun clearFired(data: JSONObject, prefix: String) {
        val fired = data.optJSONObject("fired") ?: return
        fired.keys().asSequence().filter { it.startsWith(prefix) }.toList().forEach { fired.remove(it) }
        data.put("fired", fired)
    }

    private fun addBirthday(data: JSONObject, payload: JSONObject): String? {
        val name = payload.optString("name").trim()
        if (name.isEmpty()) return "请填写名字"
        val calendar = if (payload.optString("calendar") == "lunar") "lunar" else "solar"
        val month = payload.optInt("month", 0)
        val day = payload.optInt("day", 0)
        val year = payload.optInt("year", 0)
        val maxDay = if (calendar == "lunar") 30 else 31
        if (month !in 1..12 || day !in 1..maxDay) return "日期无效"
        val list = Logic.objects(data.optJSONArray("birthdays"))
        if (list.any { it.optString("name").trim() == name && it.optInt("month") == month && it.optInt("day") == day }) {
            return "这个生日已经在里面了"
        }
        val item = JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("name", name.take(80))
            put("calendar", calendar)
            put("month", month)
            put("day", day)
            put("year", if (year in 1900..2100) year else 0)
            put("leap", calendar == "lunar" && payload.optBoolean("leap", false))
            put("createdAt", Logic.nowIso())
        }
        data.put("birthdays", Logic.arrayOf(list + item))
        return null
    }

    private fun updateBirthday(data: JSONObject, payload: JSONObject): String? {
        val id = payload.optString("id")
        if (id.isEmpty()) return "缺少 id"
        val name = payload.optString("name").trim()
        if (name.isEmpty()) return "请填写名字"
        val calendar = if (payload.optString("calendar") == "lunar") "lunar" else "solar"
        val month = payload.optInt("month", 0)
        val day = payload.optInt("day", 0)
        val year = payload.optInt("year", 0)
        val maxDay = if (calendar == "lunar") 30 else 31
        if (month !in 1..12 || day !in 1..maxDay) return "日期无效"
        val list = Logic.objects(data.optJSONArray("birthdays"))
        if (list.none { it.optString("id") == id }) return "这条生日已不存在"
        data.put("birthdays", Logic.arrayOf(list.map { birthday ->
            if (birthday.optString("id") != id) birthday else JSONObject(birthday.toString()).apply {
                put("name", name.take(80))
                put("calendar", calendar)
                put("month", month)
                put("day", day)
                put("year", if (year in 1900..2100) year else 0)
                put("leap", calendar == "lunar" && payload.optBoolean("leap", false))
            }
        }))
        clearFired(data, "b:$id:")
        return null
    }

    private fun addEvent(data: JSONObject, payload: JSONObject): String? {
        val title = payload.optString("title").trim()
        if (title.isEmpty()) return "请填写名称"
        val base = Logic.parseDue(payload.optString("date").take(10)) ?: return "日期无效"
        val repeat = if (payload.optString("repeat") == "yearly") "yearly" else "none"
        val list = Logic.objects(data.optJSONArray("events"))
        val stamp = Logic.DAY.format(base.date)
        if (list.any { it.optString("title").trim() == title && it.optString("date") == stamp && it.optString("repeat", "none") == repeat }) {
            return "这个纪念日已经在里面了"
        }
        val item = JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("title", title.take(120))
            put("date", stamp)
            put("repeat", repeat)
            put("milestones", days(payload.optJSONArray("milestones")))
            put("createdAt", Logic.nowIso())
        }
        data.put("events", Logic.arrayOf(list + item))
        return null
    }

    private fun updateEvent(data: JSONObject, payload: JSONObject): String? {
        val id = payload.optString("id")
        if (id.isEmpty()) return "缺少 id"
        val title = payload.optString("title").trim()
        if (title.isEmpty()) return "请填写名称"
        val base = Logic.parseDue(payload.optString("date").take(10)) ?: return "日期无效"
        val list = Logic.objects(data.optJSONArray("events"))
        if (list.none { it.optString("id") == id }) return "这条纪念日已不存在"
        data.put("events", Logic.arrayOf(list.map { event ->
            if (event.optString("id") != id) event else JSONObject(event.toString()).apply {
                put("title", title.take(120))
                put("date", Logic.DAY.format(base.date))
                put("repeat", if (payload.optString("repeat") == "yearly") "yearly" else "none")
                if (payload.has("milestones")) put("milestones", days(payload.optJSONArray("milestones")))
            }
        }))
        clearFired(data, "e:$id:")
        return null
    }
}
