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

/** 日期、展示文案与 state 组装。 */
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

    fun hasnMonth(item: JSONObject): Boolean = item.has("month")

    fun anchor(item: JSONObject): LocalDate? {
        if (item.has("year") && item.optInt("year", 0) > 0) {
            val month = item.optInt("month", 1)
            val day = item.optInt("day", 1)
            return runCatching { LocalDate.of(item.optInt("year"), month, minOf(day, daysInMonth(item.optInt("year"), month))) }.getOrNull()
        }
        return runCatching { LocalDate.parse(item.optString("date"), DAY) }.getOrNull()
    }

    /**
     * 一件事（生日 / 纪念日）在「去年、今年、明年」三次发生的具体日期。
     * 提前提醒和「之后第 N 天」都要跨年才不漏，所以一次给全。
     */
    fun occurrences(item: JSONObject, today: LocalDate): List<LocalDate> {
        val out = ArrayList<LocalDate>(3)
        if (item.has("month")) {
            val month = item.optInt("month", 1)
            val day = item.optInt("day", 1)
            if (item.optString("calendar", "solar") == "lunar") {
                val leap = item.optBoolean("leap", false)
                Lunar.walk(month, day, leap, today.minusDays(400), 1)?.let { out.add(it) }
                Lunar.walk(month, day, leap, today, 1)?.let { if (out.none { d -> d == it }) out.add(it) }
                Lunar.walk(month, day, leap, today.plusDays(400), 1)?.let { if (out.none { d -> d == it }) out.add(it) }
            } else {
                for (year in today.year - 1..today.year + 1) {
                    out.add(LocalDate.of(year, month, minOf(day, daysInMonth(year, month))))
                }
            }
            return out.distinct()
        }

        val base = runCatching { LocalDate.parse(item.optString("date"), DAY) }.getOrNull() ?: return emptyList()
        if (item.optString("repeat", "none") != "yearly") {
            if (base.year < today.year - 1) out.add(base) else out.add(base)
            return out.distinct()
        }
        for (year in maxOf(base.year, today.year - 1)..today.year + 1) {
            out.add(LocalDate.of(year, base.monthValue, minOf(base.dayOfMonth, daysInMonth(year, base.monthValue))))
        }
        return out.distinct()
    }

    fun birthdayNext(item: JSONObject, today: LocalDate): LocalDate? =
        occurrences(item, today).filter { !it.isBefore(today) }.minOrNull()

    fun birthdayPrev(item: JSONObject, today: LocalDate): LocalDate? =
        occurrences(item, today).filter { !it.isAfter(today) }.maxOrNull()

    fun eventNext(item: JSONObject, today: LocalDate): LocalDate? {
        val base = runCatching { LocalDate.parse(item.optString("date"), DAY) }.getOrNull() ?: return null
        if (item.optString("repeat", "none") != "yearly") return base
        return occurrences(item, today).filter { !it.isBefore(today) }.minOrNull()
    }

    fun birthdayAgeOn(item: JSONObject, next: LocalDate): Int {
        val year = item.optInt("year", 0)
        if (year <= 0) return 0
        val age = if (item.optString("calendar", "solar") == "lunar") Lunar.lunarYear(next) - year
        else next.year - year
        return maxOf(0, age)
    }

    fun birthdayAge(item: JSONObject, today: LocalDate): Int {
        val next = birthdayNext(item, today) ?: return 0
        return birthdayAgeOn(item, next)
    }

    // ------------------------------------------------------------------ state

    private val cache = LinkedHashMap<Int, JSONObject>()
    private const val CACHE_SIZE = 4

    /** state 组装有农历换算，按「数据版本 + 高亮项」缓存，同一份数据反复刷新时不再重算。 */
    fun buildState(data: JSONObject, highlight: String, revision: Int): JSONObject {
        val key = revision * 31 + highlight.hashCode()
        cache[key]?.let { return it }
        val built = buildStateUncached(data, highlight, revision)
        cache[key] = built
        if (cache.size > CACHE_SIZE) cache.remove(cache.keys.first())
        return built
    }

    private fun buildStateUncached(data: JSONObject, highlight: String, revision: Int): JSONObject {
        val today = today()
        val todos = objects(data.optJSONArray("todos"))
        val birthdays = objects(data.optJSONArray("birthdays"))
        val events = objects(data.optJSONArray("events"))

        val enrichedTodos = todos.map { raw ->
            val item = JSONObject(raw.toString())
            val due = parseDue(raw.optString("due"))
            var label = ""
            var tone = ""
            var dateLabel = ""
            var lateDays = 0
            if (due != null) {
                val (text, toneValue) = todoSideLabel(due, today)
                label = text
                tone = toneValue
                dateLabel = dateLabel(due.date, due.time, today)
                lateDays = maxOf(0, daysBetween(due.date, today))
            }
            item.put("label", label)
            item.put("tone", tone)
            item.put("dateLabel", dateLabel)
            item.put("lateDays", lateDays)
            item
        }

        val enrichedBirthdays = birthdays.map { raw ->
            val item = JSONObject(raw.toString())
            val next = birthdayNext(raw, today)
            val prev = birthdayPrev(raw, today)
            item.put("next", next?.let { DAY.format(it) } ?: "")
            item.put("nextLunar", next?.let { Lunar.label(it) } ?: "")
            item.put("nextAge", if (next != null) birthdayAgeOn(raw, next) else 0)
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
            val last = occurrences(raw, today).filter { !it.isAfter(today) }.maxOrNull()
            item.put("next", next?.let { DAY.format(it) } ?: "")
            item.put("nextDays", if (next != null) daysBetween(today, next) else 0)
            item.put("elapsedDays", if (base != null) maxOf(0, daysBetween(base, today)) else 0)
            item.put("sinceDays", if (last != null) maxOf(0, daysBetween(last, today)) else 0)
            item.put("years", maxOf(0, years))
            item.put("yearly", yearly)
            item
        }

        val log = ArrayList<JSONObject>()
        val rawLog = data.optJSONArray("log")
        if (rawLog != null) {
            for (i in rawLog.length() - 1 downTo 0) {
                rawLog.optJSONObject(i)?.let { log.add(it) }
                if (log.size >= 40) break
            }
        }

        return JSONObject().apply {
            put("ok", true)
            put(
                "state",
                JSONObject().apply {
                    put("today", DAY.format(today))
                    put("todayLunar", Lunar.label(today))
                    put("now", nowIso())
                    put("rev", revision)
                    put("settings", data.optJSONObject("settings") ?: Store.defaultSettings())
                    put("highlight", highlight)
                    put("platform", "android")
                    put("todos", arrayOf(enrichedTodos))
                    put("birthdays", arrayOf(enrichedBirthdays))
                    put("events", arrayOf(enrichedEvents))
                    put("log", arrayOf(log))
                },
            )
        }
    }
}

fun JSONObject.optDate(key: String): LocalDate? =
    runCatching { LocalDate.parse(optString(key), Logic.DAY) }.getOrNull()
