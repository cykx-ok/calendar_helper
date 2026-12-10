package com.local.todobirthday

import android.icu.util.ChineseCalendar
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Date

/** 农历换算：直接用系统 ICU 的中国历，不内置年份表，闰月由 ICU 判定。 */
object Lunar {

    private val MONTHS = arrayOf("正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "腊月")
    private val DAYS = arrayOf(
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十",
    )

    data class Parts(val month: Int, val day: Int, val leap: Boolean)

    // 中国历换算一次要十几微秒，跨年找生日会连着问上千天，缓存一下能把首屏从秒级降到毫秒级
    private val partsCache = HashMap<LocalDate, Parts?>()
    private val walkCache = HashMap<String, LocalDate?>()

    private fun calendarFor(date: LocalDate): ChineseCalendar {
        val cal = ChineseCalendar()
        cal.timeZone = android.icu.util.TimeZone.getDefault()
        cal.time = Date(date.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli())
        return cal
    }

    fun parts(date: LocalDate): Parts? {
        if (partsCache.containsKey(date)) return partsCache[date]
        val value = partsUncached(date)
        if (partsCache.size > 6000) partsCache.clear()
        partsCache[date] = value
        return value
    }

    private fun partsUncached(date: LocalDate): Parts? {
        val cal = calendarFor(date)
        val month = cal.get(ChineseCalendar.MONTH) + 1
        val day = cal.get(ChineseCalendar.DAY_OF_MONTH)
        val leap = cal.get(ChineseCalendar.IS_LEAP_MONTH) == 1
        if (month !in 1..12 || day !in 1..30) return null
        return Parts(month, day, leap)
    }

    fun label(date: LocalDate): String {
        val p = parts(date) ?: return ""
        return (if (p.leap) "闰" else "") + MONTHS[p.month - 1] + DAYS[p.day - 1]
    }

    /** 从 from 起按 step 方向走，找到最近的同名农历日；闰月生日在没有闰月的年份回退到平月。 */
    fun walk(month: Int, day: Int, leap: Boolean, from: LocalDate, step: Int): LocalDate? {
        val key = "$month-$day-$leap-$step-$from"
        if (walkCache.containsKey(key)) return walkCache[key]
        val found = walkUncached(month, day, leap, from, step)
        if (walkCache.size > 400) walkCache.clear()
        walkCache[key] = found
        return found
    }

    private fun walkUncached(month: Int, day: Int, leap: Boolean, from: LocalDate, step: Int): LocalDate? {
        val wants = if (leap) listOf(true, false) else listOf(false)
        val zone = ZoneId.systemDefault()
        for (want in wants) {
            // 只建一个日历对象然后逐日 add，比每天新建一次 ICU 日历快两个数量级
            val cal = ChineseCalendar()
            cal.timeZone = android.icu.util.TimeZone.getDefault()
            cal.time = Date(from.atStartOfDay(zone).toInstant().toEpochMilli())
            repeat(400) {
                val p = Parts(
                    cal.get(ChineseCalendar.MONTH) + 1,
                    cal.get(ChineseCalendar.DAY_OF_MONTH),
                    cal.get(ChineseCalendar.IS_LEAP_MONTH) == 1,
                )
                if (p.month == month && p.day == day && p.leap == want) {
                    return Instant.ofEpochMilli(cal.timeInMillis).atZone(zone).toLocalDate()
                }
                cal.add(ChineseCalendar.DATE, step)
            }
        }
        return null
    }

    /** 农历年（用于年龄）：ICU 的中国历年份。 */
    fun lunarYear(date: LocalDate): Int = calendarFor(date).get(ChineseCalendar.EXTENDED_YEAR)
}
