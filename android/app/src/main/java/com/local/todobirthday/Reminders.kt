package com.local.todobirthday

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/**
 * 提醒引擎。
 *
 * 和 mac 版的根本差别：这里不是「一个事件一个点」，而是把「提前提醒（可多档）＋当天＋逾期之后每隔 N 天
 * 一直提醒到完成为止」全部展开成未来的提醒点，一次性交给系统精确闹钟。所以应用不在、手机重启都不漏，
 * 而且逾期的事不会被忘掉。
 */
object ReminderEngine {

    private const val MAX_ALARMS = 400

    data class Point(
        val at: Long,
        /** 事情本身的时刻（不是提前提醒的时刻），补发时用来判断「事还没到就别补」。 */
        val dueAt: Long,
        val key: String,
        val kind: String,
        val title: String,
        val body: String,
        val target: String,
        val big: Boolean = false,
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

    private fun ints(array: JSONArray?): List<Int> {
        if (array == null) return emptyList()
        val out = ArrayList<Int>(array.length())
        for (i in 0 until array.length()) {
            val value = array.optInt(i, -1)
            if (value in 0..3650) out.add(value)
        }
        return out.distinct().sorted()
    }

    /**
     * [now - lookback, now + horizon] 区间里的提醒点。
     * 提前量已经过去但事情还没到（刚建好一条 20 分钟后截止的待办）时，落到 10 秒后，否则会永远不响。
     */
    fun points(data: JSONObject, now: Instant, lookbackMillis: Long, horizonMillis: Long): List<Point> {
        val settings = data.optJSONObject("settings") ?: Store.defaultSettings()
        if (!settings.optBoolean("notify", true)) return emptyList()
        val clock = clockOf(settings)
        val leadMinutes = settings.optInt("leadMinutes", 30).coerceIn(0, 7 * 24 * 60)
        val overdueOn = settings.optBoolean("overdueDaily", true)
        val overdueStep = settings.optInt("overdueRepeatDays", 1).coerceIn(1, 30)
        val overdueLimit = settings.optInt("overdueRepeatLimit", 30).coerceIn(1, 365)
        val birthdayLeads = ints(settings.optJSONArray("birthdayLeadList")).ifEmpty {
            listOf(settings.optInt("birthdayLeadDays", 1).coerceIn(0, 30))
        }
        val eventLeads = ints(settings.optJSONArray("eventLeadList"))
        val eventAfters = ints(settings.optJSONArray("eventAfterList"))

        val today = LocalDate.now()
        val nowMs = now.toEpochMilli()
        val out = ArrayList<Point>()
        val keys = HashSet<String>()
        val fromMs = nowMs - lookbackMillis
        val toMs = nowMs + horizonMillis

        fun add(atMs: Long, dueAt: Long, key: String, kind: String, title: String, body: String, target: String, big: Boolean = false) {
            if (atMs <= fromMs || atMs > toMs) return
            if (!keys.add(key)) return
            out.add(Point(atMs, dueAt, key, kind, title, body, target, big))
        }

        // ---------------- 待办：提前 + 到点 + 逾期后每隔 N 天一直提醒 ----------------
        if (settings.optBoolean("todoRemind", true)) {
            for (todo in Logic.objects(data.optJSONArray("todos"))) {
                if (todo.optBoolean("done", false)) continue
                val due = Logic.parseDue(todo.optString("due")) ?: continue
                val id = todo.optString("id")
                val title = todo.optString("title").ifEmpty { "待办" }
                val stamp = todo.optString("due")
                val dueAt = at(due.date, due.time ?: clock)

                if (due.time != null) {
                    var leadAt = dueAt - leadMinutes * 60_000L
                    if (leadAt <= nowMs && dueAt > nowMs) leadAt = nowMs + 10_000
                    val leadText = when {
                        leadMinutes >= 1440 -> "还有 ${leadMinutes / 1440} 天"
                        leadMinutes >= 60 -> "还有 ${leadMinutes / 60} 小时"
                        leadMinutes > 0 -> "还有 $leadMinutes 分钟"
                        else -> "时间到了"
                    }
                    if (leadMinutes > 0) add(leadAt, dueAt, "t:$id:$stamp:lead", "todo", "待办提醒", "$title · $leadText（${pretty(stamp)}）", id)
                    add(dueAt, dueAt, "t:$id:$stamp:due", "todo", "到时间了", "$title · ${pretty(stamp)}", id)
                } else {
                    add(dueAt, dueAt, "t:$id:$stamp:day", "todo", "今天要做", "$title · ${pretty(stamp)}", id)
                }

                // 逾期以后：不是只提醒一次，而是每 N 天一直提醒，直到打勾
                if (overdueOn) {
                    for (n in 1..overdueLimit) {
                        val day = due.date.plusDays(n.toLong() * overdueStep)
                        val atMs = at(day, clock)
                        if (atMs > toMs) break
                        val late = Logic.daysBetween(due.date, day)
                        add(atMs, atMs, "t:$id:$stamp:late$n", "overdue", "还没完成", "$title · 已经逾期 $late 天", id, big = true)
                    }
                }
            }
        }

        // ---------------- 生日：多档提前 + 当天 ----------------
        for (birthday in Logic.objects(data.optJSONArray("birthdays"))) {
            val id = birthday.optString("id")
            val name = birthday.optString("name").ifEmpty { "生日" }
            val anchor = birthday.optDate("anchor")
            for (occ in Logic.occurrences(birthday, today)) {
                val keyDate = Logic.DAY.format(occ)
                val dayAt = at(occ, clock)
                val years = if (anchor != null) maxOf(0, occ.year - anchor.year) else 0
                val ages = Logic.birthdayAgeOn(birthday, occ)
                add(dayAt, dayAt, "b:$id:$keyDate:day", "birthday", "生日提醒",
                    if (years > 0) "$name 今天 $years 岁生日 🎂" else "$name 今天生日 🎂", id, big = true)
                for (lead in birthdayLeads) {
                    if (lead <= 0) continue
                    val remindAt = dayAt - lead * 86_400_000L
                    add(remindAt, dayAt, "b:$id:$keyDate:lead$lead", "birthday", "生日提醒",
                        "$name 的生日还有 $lead 天（${occ.monthValue} 月 ${occ.dayOfMonth} 日${if (ages >= 0 && years > 0) " · 满 $years 岁" else ""}）", id)
                }
            }
        }

        // ---------------- 纪念日：多档提前 + 当天 + 之后第 N 天 ----------------
        for (event in Logic.objects(data.optJSONArray("events"))) {
            val id = event.optString("id")
            val title = event.optString("title").ifEmpty { "纪念日" }
            val base = runCatching { LocalDate.parse(event.optString("date"), Logic.DAY) }.getOrNull() ?: continue
            val keysDates = Logic.occurrences(event, today)
            for (occ in keysDates) {
                val keyDate = Logic.DAY.format(occ)
                val dayAt = at(occ, clock)
                val years = occ.year - base.year
                add(dayAt, dayAt, "e:$id:$keyDate:day", "event", "纪念日提醒",
                    if (years > 0) "今天是「$title」的 $years 周年" else "今天是「$title」", id, big = true)
                for (lead in eventLeads) {
                    if (lead <= 0) continue
                    val remindAt = dayAt - lead * 86_400_000L
                    add(remindAt, dayAt, "e:$id:$keyDate:lead$lead", "event", "纪念日提醒",
                        "「$title」还有 $lead 天（${occ.monthValue} 月 ${occ.dayOfMonth} 日）", id)
                }
                val afters = (eventAfters + ints(event.optJSONArray("milestones"))).distinct()
                for (after in afters) {
                    if (after <= 0) continue
                    val afterAt = at(occ.plusDays(after.toLong()), clock)
                    add(afterAt, afterAt, "e:$id:$keyDate:after$after", "event", "纪念日",
                        "「$title」已经 ${after} 天（${occ.monthValue} 月 ${occ.dayOfMonth} 日）", id)
                }
            }
        }

        return out.sortedBy { it.at }.take(MAX_ALARMS)
    }

    fun pretty(stamp: String): String {
        val parsed = Logic.parseDue(stamp) ?: return stamp
        val date = "${parsed.date.monthValue} 月 ${parsed.date.dayOfMonth} 日"
        return if (parsed.time == null) date else date + String.format(" %02d:%02d", parsed.time.hour, parsed.time.minute)
    }
}

object Reminders {

    private const val CHANNEL = "reminders"
    private const val CHANNEL_ONGOING = "ongoing"
    private const val ONGOING_ID = 7301
    private const val PREFS = "calendar_helper"
    private const val KEY_CODES = "scheduled_codes"
    private const val KEY_REV = "scheduled_rev"

    /** 同一份数据在一天内算过的提醒点直接复用：排程和补发不再各算一遍。 */
    private val pointCache = LinkedHashMap<String, List<ReminderEngine.Point>>()

    private fun pointsFor(data: JSONObject, now: Instant, lookback: Long, horizon: Long): List<ReminderEngine.Point> {
        val stamp = "${Store.revision}|${LocalDate.now()}|$lookback|$horizon"
        pointCache[stamp]?.let { return it }
        val fresh = ReminderEngine.points(data, now, lookback, horizon)
        pointCache[stamp] = fresh
        if (pointCache.size > 4) pointCache.remove(pointCache.keys.first())
        return fresh
    }

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL) == null) {
            val channel = NotificationChannel(CHANNEL, "提醒", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "待办、生日、纪念日的到点与逾期提醒"
                enableVibration(true)
                setShowBadge(true)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            }
            manager.createNotificationChannel(channel)
        }
        if (manager.getNotificationChannel(CHANNEL_ONGOING) == null) {
            val channel = NotificationChannel(CHANNEL_ONGOING, "常驻提醒条", NotificationManager.IMPORTANCE_LOW).apply {
                description = "通知栏一直挂着今天还剩几件事，静音、不震动"
                enableVibration(false)
                setSound(null, null)
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            manager.createNotificationChannel(channel)
        }
    }

    /**
     * 常驻提醒条：设置里打开后一直挂在通知栏，显示还剩几件事 / 最近一件，点开直接办。
     * 全部做完就自己撤掉，不占地方。
     */
    fun refreshOngoing(context: Context) {
        ensureChannels(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val data = runCatching { Store.load() }.getOrNull()
        if (data == null) return
        val enabled = data.optJSONObject("settings")?.optBoolean("ongoing", true) ?: true
        if (!enabled || !canPostNotifications(context)) {
            manager.cancel(ONGOING_ID)
            return
        }
        val state = runCatching {
            Logic.buildState(data, "", Store.revision).optJSONObject("state")
        }.getOrNull() ?: return
        val open = Logic.objects(state.optJSONArray("todos"))
            .filter { !it.optBoolean("done", false) }
        if (open.isEmpty()) {
            // 待办清空了就换成最近的生日/纪念日倒计时，别留个空条；都没有就撤掉
            val soon = runCatching {
                val birthdays = Logic.objects(state.optJSONArray("birthdays")).map {
                    Triple(it.optString("name"), it.optInt("nextDays", -1), "生日")
                }
                val events = Logic.objects(state.optJSONArray("events")).map {
                    Triple(it.optString("title"), it.optInt("nextDays", -1), "纪念日")
                }
                (birthdays + events).filter { it.second in 0..30 }.minByOrNull { it.second }
            }.getOrNull()
            if (soon == null) {
                manager.cancel(ONGOING_ID)
                return
            }
            val whenText = if (soon.second == 0) "就是今天" else "还有 ${soon.second} 天"
            val openFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val content = PendingIntent.getActivity(context, ONGOING_ID,
                Intent(context, MainActivity::class.java).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }, openFlags)
            val quiet = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, CHANNEL_ONGOING)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            quiet.setSmallIcon(R.drawable.ic_notify)
                .setColor(Color.parseColor("#B4562F"))
                .setContentTitle("${soon.first} ${soon.third}$whenText")
                .setContentText("今天没有待办，记着点日子就好")
                .setContentIntent(content)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setShowWhen(false)
                .setPriority(Notification.PRIORITY_LOW)
                .addAction(overlayAction(context))
            manager.notify(ONGOING_ID, quiet.build())
            return
        }
        val late = open.filter { it.optString("tone") == "late" }
        val first = late.firstOrNull() ?: open.first()
        val title = when {
            late.isNotEmpty() -> "${late.size} 件逾期没做完"
            open.size == 1 -> "还有 1 件事没办"
            else -> "今天还有 ${open.size} 件事"
        }
        val firstLine = first.optString("title") + first.optString("label").let { if (it.isEmpty()) "" else " · $it" }
        val more = open.take(4).joinToString("\n") { item ->
            "· " + item.optString("title") + item.optString("label").let { if (it.isEmpty()) "" else "  " + it }
        }

        val openFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val content = PendingIntent.getActivity(context, ONGOING_ID,
            Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }, openFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ONGOING)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder.setSmallIcon(R.drawable.ic_notify)
            .setColor(Color.parseColor("#B4562F"))
            .setContentTitle(title)
            .setContentText(firstLine)
            .setStyle(Notification.BigTextStyle().bigText(if (open.size > 1) more else firstLine))
            .setContentIntent(content)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setPriority(Notification.PRIORITY_LOW)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        val target = first.optString("id")
        if (target.isNotEmpty()) builder.addAction(completeAction(context, target))
        builder.addAction(overlayAction(context))
        manager.notify(ONGOING_ID, builder.build())
    }

    /** 常驻通知上的「浮窗卡片 / 收起卡片」一键开关。 */
    private fun overlayAction(context: Context): Notification.Action {
        val on = OverlayService.isOn(context)
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_OVERLAY_TOGGLE
        }
        val pi = PendingIntent.getBroadcast(
            context, 9101, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Action.Builder(null, if (on) "收起卡片" else "浮窗卡片", pi).build()
    }

    fun markOngoingDirty(context: Context) {
        refreshOngoing(context)
    }

    private fun alarmManager(context: Context): AlarmManager =
        context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun pending(context: Context, point: ReminderEngine.Point): PendingIntent {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ReminderReceiver.ACTION_FIRE
            putExtra("key", point.key)
            putExtra("kind", point.kind)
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

    /** 把未来 60 天（最多 400 个）提醒点交给系统闹钟。排好的集合没变就直接跳过，避免每次操作都重排。 */
    fun reschedule(context: Context) {
        val started = System.currentTimeMillis()
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        // 数据没变就什么都不做，冷启动和后台刷新都不再重排几百个闹钟
        if (prefs.getInt(KEY_REV, -1) == Store.revision) {
            Log.i("CalendarHelper", "reschedule skipped, rev ${Store.revision} already scheduled")
            return
        }
        val data = Store.load()
        val now = Instant.now()
        val fired = data.optJSONObject("fired") ?: JSONObject()
        val points = pointsFor(data, now, 0, 60L * 24 * 3600 * 1000)
            .filter { !fired.has(it.key) }
        val codes = points.map { it.key.hashCode().toString() }.toHashSet()
        if (prefs.getStringSet(KEY_CODES, emptySet()) == codes) {
            prefs.edit().putInt(KEY_REV, Store.revision).apply()
            Log.i("CalendarHelper", "reschedule skipped, ${codes.size} alarms unchanged (${System.currentTimeMillis() - started}ms)")
            return
        }
        cancelAll(context)
        val manager = alarmManager(context)
        val exact = Build.VERSION.SDK_INT < Build.VERSION_CODES.S || manager.canScheduleExactAlarms()
        for (point in points) {
            try {
                if (exact) manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
                else manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
            } catch (e: SecurityException) {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, point.at, pending(context, point))
            }
        }
        prefs.edit().putStringSet(KEY_CODES, codes).putInt(KEY_REV, Store.revision).apply()
        Log.i("CalendarHelper", "reschedule ${points.size} alarms in ${System.currentTimeMillis() - started}ms exact=$exact")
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
        val missed = pointsFor(data, now, 24 * 3600 * 1000L, 0)
            .filter { it.kind != "overdue" && it.dueAt <= nowMs && !fired.has(it.key) }
        for (point in missed) {
            markFired(point.key)
            post(context, point.title, point.body, point.target, point.key, point.kind)
        }
        if (missed.isNotEmpty()) Log.i("CalendarHelper", "catchUp 补发 ${missed.size} 条")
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

    /** 提醒流水：既写 logcat（tag=CalendarHelper），也留一份在数据里给「记录」页看。 */
    fun log(context: Context, action: String, kind: String, title: String, body: String, key: String) {
        Log.i("CalendarHelper", "log $action [$kind] $title · $body ($key)")
        Store.mutate { data ->
            val log = data.optJSONArray("log") ?: JSONArray()
            val list = ArrayList<JSONObject>()
            for (i in 0 until log.length()) log.optJSONObject(i)?.let { list.add(it) }
            list.add(JSONObject().apply {
                put("at", Logic.nowIso())
                put("action", action)
                put("kind", kind)
                put("title", title)
                put("body", body)
                put("key", key)
            })
            data.put("log", Logic.arrayOf(list.takeLast(200)))
            null
        }
    }

    fun post(context: Context, title: String, body: String, target: String, key: String, kind: String = "todo") {
        ensureChannels(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra("highlight", target)
        }
        val openFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val content = PendingIntent.getActivity(context, key.hashCode(), open, openFlags)

        // 同一条待办/同一个生日只留一条通知：新的覆盖旧的，避免叠一屏
        val id = target.ifEmpty { key }
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder.setSmallIcon(R.drawable.ic_notify)
            .setColor(Color.parseColor("#B4562F"))
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setContentIntent(content)
            .setWhen(System.currentTimeMillis())
            .setShowWhen(true)
            .setCategory(if (kind == "overdue") Notification.CATEGORY_REMINDER else Notification.CATEGORY_EVENT)
            .setPriority(Notification.PRIORITY_HIGH)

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
