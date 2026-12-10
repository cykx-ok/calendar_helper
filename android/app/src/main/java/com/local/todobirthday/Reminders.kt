package com.local.todobirthday

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * 提醒的排程与触发。
 *
 * 与 macOS 版的根本差别：Mac 版靠进程内 20 秒轮询，进程不在就漏；这里把未来 60 天的
 * 提醒点直接交给 AlarmManager（精确闹钟），应用不在前台、被划掉、重启都不影响。
 */
object ReminderEngine {

    private const val MAX_ALARMS = 240

    data class Point(
        val at: Long,
        /** 事情本身的时刻（不是提前提醒的时刻），补发时用来判断「事还没到就别补」。 */
        val dueAt: Long,
        val key: String,
        val title: String,
        val body: String,
        val target: String,
    )

    private fun at(date: LocalDate, time: LocalTime): Long =
        date.atTime(time).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()

    private fun clockOf(settings: JSONObject): LocalTime {
        val text = settings.optString("dailyAt", "09:00")
        val parts = text.split(":")
        val hour = parts.getOrNull(0)?.toIntOrNull() ?: 9
        val minute = parts.getOrNull(1)?.toIntOrNull() ?: 0
        return LocalTime.of(hour.coerceIn(0, 23), minute.coerceIn(0, 59))
    }

    /**
     * [now - lookback, now + horizon] 区间里的提醒点。
     * 提前量已经过去但事情还没到（刚建好一条 20 分钟后截止的待办）时，落到 10 秒后，
     * 否则这条提醒会永远不响。
     */
    fun points(data: JSONObject, now: Instant, lookbackMillis: Long, horizonMillis: Long): List<Point> {
        val settings = data.optJSONObject("settings") ?: Store.defaultSettings()
        val clock = clockOf(settings)
        val leadMinutes = settings.optInt("leadMinutes", 30).coerceIn(0, 1440)
        val birthdayLead = settings.optInt("birthdayLeadDays", 1).coerceIn(0, 30)
        val today = LocalDate.now()
        val nowMs = now.toEpochMilli()
        val out = ArrayList<Point>()
        val fromMs = nowMs - lookbackMillis
        val toMs = nowMs + horizonMillis

        fun add(atMs: Long, dueAt: Long, key: String, title: String, body: String, target: String) {
            if (atMs > fromMs && atMs <= toMs) out.add(Point(atMs, dueAt, key, title, body, target))
        }

        for (todo in Logic.objects(data.optJSONArray("todos"))) {
            if (todo.optBoolean("done", false)) continue
            val due = Logic.parseDue(todo.optString("due")) ?: continue
            val id = todo.optString("id")
            val title = todo.optString("title")
            val dueAt = at(due.date, due.time ?: clock)
            var atMs = if (due.time != null) dueAt - leadMinutes * 60_000L else dueAt
            // 提前量已经过去，但事情还没到：马上提醒一次，而不是彻底不响
            if (due.time != null && atMs <= nowMs && dueAt > nowMs) atMs = nowMs + 10_000
            add(atMs, dueAt, "t:$id:${todo.optString("due")}", "待办提醒",
                "$title · ${todo.optString("due").replace("T", " ")}", id)
        }

        // 逾期汇总：每天在 dailyAt 报一次，最多排两周
        if (settings.optBoolean("overdueDaily", true)) {
            val open = Logic.objects(data.optJSONArray("todos")).filter { !it.optBoolean("done", false) }
            for (offset in 0..13L) {
                val day = today.plusDays(offset)
                val atMs = at(day, clock)
                val late = open.mapNotNull { todo ->
                    val due = Logic.parseDue(todo.optString("due")) ?: return@mapNotNull null
                    val diff = Logic.daysBetween(due.date, day)
                    if (diff >= 1) (todo.optString("title") to diff) else null
                }.sortedByDescending { it.second }
                if (late.isEmpty()) continue
                val names = late.take(3).joinToString("、") { "${it.first}（${it.second} 天）" }
                val more = if (late.size > 3) " 等 ${late.size} 项" else ""
                add(atMs, atMs, "o:${Logic.DAY.format(day)}", "待办逾期", names + more, "")
            }
        }

        for (birthday in Logic.objects(data.optJSONArray("birthdays"))) {
            val next = Logic.birthdayNext(birthday, today) ?: continue
            val id = birthday.optString("id")
            val name = birthday.optString("name")
            val keyDate = Logic.DAY.format(next)
            val dayAt = at(next, clock)
            add(dayAt, dayAt, "b:$id:$keyDate:day", "生日提醒", "$name · 今天生日 🎂", id)
            if (birthdayLead > 0) {
                val remind = dayAt - birthdayLead * 86_400_000L
                if (remind > nowMs) {
                    add(remind, dayAt, "b:$id:$keyDate:lead", "生日提醒",
                        "$name 的生日还有 $birthdayLead 天（${next.monthValue} 月 ${next.dayOfMonth} 日）", id)
                }
            }
        }

        for (event in Logic.objects(data.optJSONArray("events"))) {
            val base = runCatching { LocalDate.parse(event.optString("date"), Logic.DAY) }.getOrNull() ?: continue
            val id = event.optString("id")
            val title = event.optString("title")
            val yearly = event.optString("repeat", "none") == "yearly"
            val next = Logic.eventNext(event, today)
            if (next != null) {
                val years = if (yearly) next.year - base.year else 0
                val keyDate = Logic.DAY.format(next)
                val dayAt = at(next, clock)
                add(dayAt, dayAt, "e:$id:$keyDate:day", "纪念日提醒",
                    if (years > 0) "今天是 $title 的 $years 周年 🎉" else "今天是 $title 🎉", id)
                if (birthdayLead > 0 && yearly) {
                    val remind = dayAt - birthdayLead * 86_400_000L
                    if (remind > nowMs) {
                        add(remind, dayAt, "e:$id:$keyDate:lead", "纪念日提醒", "$title 还有 $birthdayLead 天", id)
                    }
                }
            }
            // 固定天数节点：只排还没到的那一次
            val milestones = event.optJSONArray("milestones")
            if (milestones != null) {
                for (i in 0 until milestones.length()) {
                    val offset = milestones.optInt(i, 0)
                    if (offset <= 0) continue
                    val date = base.plusDays(offset.toLong())
                    if (date.isBefore(today)) continue
                    if (yearly && next != null && date == next) continue
                    val atMs = at(date, clock)
                    add(atMs, atMs, "m:$id:$offset", "纪念日提醒", "今天是「$title」的第 $offset 天", id)
                }
            }
        }

        return out.sortedBy { it.at }.take(MAX_ALARMS)
    }
}

object Reminders {

    private const val CHANNEL = "reminders"
    private const val PREFS = "calendar_helper"
    private const val KEY_CODES = "scheduled_codes"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) == null) {
            val channel = NotificationChannel(CHANNEL, "提醒", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "待办、生日、纪念日的到点提醒"
                enableVibration(true)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            manager.createNotificationChannel(channel)
        }
    }

    private fun alarmManager(context: Context): AlarmManager =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pending(context: Context, point: ReminderEngine.Point): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_FIRE
            putExtra("key", point.key)
            putExtra("title", point.title)
            putExtra("body", point.body)
            putExtra("target", point.target)
            putExtra("at", point.at)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(context, point.key.hashCode(), intent, flags)
    }

    fun cancelAll(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val codes = prefs.getStringSet(KEY_CODES, emptySet()) ?: emptySet()
        val manager = alarmManager(context)
        for (code in codes) {
            val intent = Intent(context, ReminderReceiver::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            PendingIntent.getBroadcast(context, code.toInt(), intent, flags).let { manager.cancel(it) }
        }
        prefs.edit().putStringSet(KEY_CODES, emptySet()).apply()
    }

    /** 把未来 60 天（最多 240 个）提醒点交给系统闹钟。 */
    fun reschedule(context: Context) {
        cancelAll(context)
        val data = Store.load()
        val now = Instant.now()
        val points = ReminderEngine.points(data, now, 0, 60L * 24 * 3600 * 1000)
        val manager = alarmManager(context)
        val codes = HashSet<String>()
        val fired = data.optJSONObject("fired") ?: JSONObject()
        for (point in points) {
            if (fired.has(point.key)) continue
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !manager.canScheduleExactAlarms()) {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
                } else {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
                }
                codes.add(point.key.hashCode().toString())
            } catch (e: SecurityException) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
                codes.add(point.key.hashCode().toString())
            }
        }
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putStringSet(KEY_CODES, codes).apply()
        Log.i("CalendarHelper", "reschedule ${points.size} points at ${now.toEpochMilli()}")
    }

    fun markFired(key: String) {
        Store.mutate { data ->
            val fired = data.optJSONObject("fired") ?: JSONObject()
            fired.put(key, Instant.now().toEpochMilli())
            data.put("fired", fired)
            null
        }
    }

    /** 启动/开机后补发最近 24 小时真的错过了的通知（事情已经发生过的才算）。 */
    fun catchUp(context: Context) {
        val data = Store.load()
        val now = Instant.now()
        val nowMs = now.toEpochMilli()
        val fired = data.optJSONObject("fired") ?: JSONObject()
        val missed = ReminderEngine.points(data, now, 24 * 3600 * 1000L, 0)
            .filter { it.dueAt <= nowMs && !fired.has(it.key) }
        for (point in missed) {
            markFired(point.key)
            post(context, point.title, point.body, point.target, point.key)
        }
        pruneFired()
    }

    private fun pruneFired() {
        Store.mutate { data ->
            val fired = data.optJSONObject("fired") ?: return@mutate null
            val cutoff = Instant.now().toEpochMilli() - 60L * 24 * 3600 * 1000
            val kept = JSONObject()
            for (key in fired.keys()) if (fired.optLong(key) >= cutoff) kept.put(key, fired.optLong(key))
            data.put("fired", kept)
            null
        }
    }

    fun post(context: Context, title: String, body: String, target: String, key: String) {
        ensureChannels(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("highlight", target)
        }
        val openFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val content = PendingIntent.getActivity(context, key.hashCode(), open, openFlags)

        val id = target.ifEmpty { key }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder.setSmallIcon(R.drawable.ic_notify)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(content)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)

        if (target.isNotEmpty()) {
            builder.addAction(completeAction(context, target))
            builder.addAction(snoozeAction(context, target, 10, "10 分钟"))
            builder.addAction(snoozeAction(context, target, 60, "1 小时"))
        }
        manager.notify(id.hashCode(), builder.build())
    }

    private fun completeAction(context: Context, id: String): Notification.Action {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_COMPLETE
            putExtra("id", id)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getBroadcast(context, ("c:$id").hashCode(), intent, flags)
        return Notification.Action.Builder(null, "完成", pending).build()
    }

    private fun snoozeAction(context: Context, id: String, minutes: Int, label: String): Notification.Action {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_SNOOZE
            putExtra("id", id)
            putExtra("minutes", minutes)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getBroadcast(context, ("s$minutes:$id").hashCode(), intent, flags)
        return Notification.Action.Builder(null, label, pending).build()
    }

    fun cancelNotification(context: Context, id: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.cancel(id.hashCode())
    }

    fun canPostNotifications(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return false
        return manager.areNotificationsEnabled()
    }
}
