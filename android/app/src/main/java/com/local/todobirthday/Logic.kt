package com.local.todobirthday

import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit

/** 日期、展示文案与 state 组装，语义与 macOS 版逐条对齐。 */
object Logic {

    val DAY: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd")
    private val MINUTE: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm")
    private val ISO: DateTimeFormatter = DateTimeFormatter.ISO_INSTANT

    fun today(): LocalDate = LocalDate.now()
    fun nowIso(): String = ISO.format(Instant.now())

    fun objects(array: JSONArray?): List<JSONObject> {
        if (array == null) return emptyList()
        val list = ArrayList<JSONObject>(array.length())
        for (i in 0 until array.length()) array.optJSONObject(i)?.let { list.add(it) }
        return list
    }

    fun arrayOf(items: List<JSONObject>): JSONArray {
        val array = JSONArray()
        items.forEach { array.put(it) }
        return array
    }

    data class Due(val date: LocalDate, val time: LocalTime?)

    fun parseDue(text: String?): Due? {
        if (text.isNullOrBlank()) return null
        return try {
            if (text.length > 10) {
                val dt = LocalDateTime.parse(text, MINUTE)
                Due(dt.toLocalDate(), dt.toLocalTime())
            } else {
                Due(LocalDate.parse(text, DAY), null)
            }
        } catch (e: Exception) {
            null
        }
    }

    fun dueText(date: LocalDate, time: LocalTime?): String =
        if (time == null) DAY.format(date) else MINUTE.format(LocalDateTime.of(date, time))

    fun daysBetween(from: LocalDate, to: LocalDate): Int = ChronoUnit.DAYS.between(from, to).toInt()

    fun dateLabel(date: LocalDate, time: LocalTime?, today: LocalDate): String {
        val base = if (date.year == today.year) "${date.monthValue}月${date.dayOfMonth}日"
        else "${date.year}年${date.monthValue}月${date.dayOfMonth}日"
        return if (time == null) base else base + String.format(" %02d:%02d", time.hour, time.minute)
    }

    private fun clock(time: LocalTime?): String =
        if (time == null) "" else String.format(" %02d:%02d", time.hour, time.minute)

    fun todoSideLabel(due: Due, today: LocalDate): Pair<String, String> {
        val diff = daysBetween(today, due.date)
        val suffix = clock(due.time)
        return when {
            diff < 0 -> "逾期 ${-diff} 天" to "late"
            diff == 0 -> "今天$suffix" to if (due.time != null && LocalDateTime.of(due.date, due.time).isBefore(LocalDateTime.now())) "late" else ""
            diff == 1 -> "明天$suffix" to ""
            diff == 2 -> "后天$suffix" to ""
            diff <= 60 -> "$diff 天后" to ""
            else -> "${due.date.monthValue}/${due.date.dayOfMonth}$suffix" to ""
        }
    }

    fun daysInMonth(year: Int, month: Int): Int = LocalDate.of(year, month, 1).lengthOfMonth()

    fun birthdayNext(item: JSONObject, today: LocalDate): LocalDate? {
        val month = item.optInt("month", 1)
        val day = item.optInt("day", 1)
        if (item.optString("calendar", "solar") == "lunar") {
            return Lunar.walk(month, day, item.optBoolean("leap", false), today, 1)
        }
        for (year in intArrayOf(today.year, today.year + 1)) {
            val date = LocalDate.of(year, month, minOf(day, daysInMonth(year, month)))
            if (!date.isBefore(today)) return date
        }
        return null
    }

    fun birthdayPrev(item: JSONObject, today: LocalDate): LocalDate? {
        val month = item.optInt("month", 1)
        val day = item.optInt("day", 1)
        if (item.optString("calendar", "solar") == "lunar") {
            return Lunar.walk(month, day, item.optBoolean("leap", false), today, -1)
        }
        for (year in intArrayOf(today.year, today.year - 1)) {
            val date = LocalDate.of(year, month, minOf(day, daysInMonth(year, month)))
            if (!date.isAfter(today)) return date
        }
        return null
    }

    fun eventNext(item: JSONObject, today: LocalDate): LocalDate? {
        val base = runCatching { LocalDate.parse(item.optString("date"), DAY) }.getOrNull() ?: return null
        if (item.optString("repeat", "none") != "yearly") return base
        for (year in intArrayOf(today.year, today.year + 1)) {
            val date = LocalDate.of(year, base.monthValue, minOf(base.dayOfMonth, daysInMonth(year, base.monthValue)))
            if (!date.isBefore(today)) return date
        }
        return null
    }

    private fun birthdayAge(item: JSONObject, next: LocalDate): Int {
        val year = item.optInt("year", 0)
        if (year <= 0) return 0
        val age = if (item.optString("calendar", "solar") == "lunar") Lunar.lunarYear(next) - year
        else next.year - year
        return maxOf(0, age)
    }

    fun buildState(data: JSONObject, highlight: String): JSONObject {
        val today = today()
        val nowIso = nowIso()
        val todos = objects(data.optJSONArray("todos"))
        val birthdays = objects(data.optJSONArray("birthdays"))
        val events = objects(data.optJSONArray("events"))

        val enrichedTodos = todos.map { raw ->
            val item = JSONObject(raw.toString())
            val due = parseDue(raw.optString("due"))
            var label = ""
            var tone = ""
            var dateLabel = ""
            if (due != null) {
                val (text, toneValue) = todoSideLabel(due, today)
                label = text
                tone = toneValue
                dateLabel = dateLabel(due.date, due.time, today)
            }
            item.put("label", label)
            item.put("tone", tone)
            item.put("dateLabel", dateLabel)
            item
        }

        val enrichedBirthdays = birthdays.map { raw ->
            val item = JSONObject(raw.toString())
            val next = birthdayNext(raw, today)
            val prev = birthdayPrev(raw, today)
            item.put("next", next?.let { DAY.format(it) } ?: "")
            item.put("nextLunar", next?.let { Lunar.label(it) } ?: "")
            item.put("nextAge", if (next != null) birthdayAge(raw, next) else 0)
            item.put("nextDays", if (next != null) daysBetween(today, next) else 0)
            item.put("prev", prev?.let { DAY.format(it) } ?: "")
            item.put("prevLunar", prev?.let { Lunar.label(it) } ?: "")
            item.put("elapsedDays", if (prev != null) maxOf(0, daysBetween(prev, today)) else 0)
            item
        }

        val enrichedEvents = events.map { raw ->
            val item = JSONObject(raw.toString())
            val base = runCatching { LocalDate.parse(raw.optString("date"), DAY) }.getOrNull()
            val next = eventNext(raw, today)
            val yearly = raw.optString("repeat", "none") == "yearly"
            val years = if (base != null && next != null && yearly) next.year - base.year else 0
            item.put("next", next?.let { DAY.format(it) } ?: "")
            item.put("nextDays", if (next != null) daysBetween(today, next) else 0)
            item.put("elapsedDays", if (base != null) maxOf(0, daysBetween(base, today)) else 0)
            item.put("years", maxOf(0, years))
            item.put("yearly", yearly)
            item
        }

        return JSONObject().apply {
            put("ok", true)
            put(
                "state",
                JSONObject().apply {
                    put("today", DAY.format(today))
                    put("todayLunar", Lunar.label(today))
                    put("now", nowIso)
                    put("settings", data.optJSONObject("settings") ?: Store.defaultSettings())
                    put("highlight", highlight)
                    put("platform", "android")
                    put("todos", arrayOf(enrichedTodos))
                    put("birthdays", arrayOf(enrichedBirthdays))
                    put("events", arrayOf(enrichedEvents))
                },
            )
        }
    }
}
