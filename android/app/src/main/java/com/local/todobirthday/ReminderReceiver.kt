package com.local.todobirthday

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

/** 闹钟到点、以及通知上的「完成 / 推迟」都走这里。 */
class ReminderReceiver : BroadcastReceiver() {

    companion object {
        const val ACTION_FIRE = "com.local.todobirthday.FIRE"
        const val ACTION_COMPLETE = "com.local.todobirthday.COMPLETE"
        const val ACTION_SNOOZE = "com.local.todobirthday.SNOOZE"
        const val ACTION_REFRESH = "com.local.todobirthday.REFRESH"
        const val ACTION_OVERLAY_TOGGLE = "com.local.todobirthday.OVERLAY_TOGGLE"
        private val MINUTE: DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm")
    }

    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        Store.init(app)
        when (intent.action) {
            ACTION_OVERLAY_TOGGLE -> {
                if (OverlayService.isOn(app)) {
                    OverlayService.turnOff(app)
                } else if (OverlayService.canDraw(app)) {
                    OverlayService.turnOn(app)
                } else {
                    // 没给悬浮窗权限就直接把应用打开，让用户在设置里开
                    app.startActivity(
                        Intent(app, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    )
                }
                Reminders.refreshOngoing(app)
            }
            ACTION_COMPLETE -> {
                val id = intent.getStringExtra("id") ?: return
                Reminders.cancelNotification(app, id)
                complete(app, id)
                Reminders.reschedule(app)
                CalendarWidget.refreshAll(app)
                OverlayService.refresh(app)
                Reminders.refreshOngoing(app)
                app.sendBroadcast(Intent(ACTION_REFRESH).setPackage(app.packageName))
            }
            ACTION_SNOOZE -> {
                val id = intent.getStringExtra("id") ?: return
                Reminders.cancelNotification(app, id)
                val minutes = intent.getIntExtra("minutes", 60)
                snooze(app, id, minutes)
                Reminders.reschedule(app)
                CalendarWidget.refreshAll(app)
                OverlayService.refresh(app)
                Reminders.refreshOngoing(app)
                app.sendBroadcast(Intent(ACTION_REFRESH).setPackage(app.packageName))
            }
            else -> {
                val key = intent.getStringExtra("key") ?: return
                val title = intent.getStringExtra("title") ?: "提醒"
                val body = intent.getStringExtra("body") ?: ""
                val target = intent.getStringExtra("target") ?: ""
                val kind = intent.getStringExtra("kind") ?: "todo"
                Log.i("CalendarHelper", "fire $key at ${System.currentTimeMillis()} (intent at ${intent.getLongExtra("at", 0)})")
                Reminders.markFired(key)
                Reminders.post(app, title, body, target, key, kind)
                Reminders.log(app, "fire", kind, title, body, key)
                app.sendBroadcast(Intent(ACTION_REFRESH).setPackage(app.packageName))
            }
        }
    }

    private fun complete(context: Context, id: String) {
        var title = ""
        Store.mutate { data ->
            val todos = Logic.objects(data.optJSONArray("todos"))
            val target = todos.firstOrNull { it.optString("id") == id } ?: return@mutate "这条待办已不存在"
            title = target.optString("title")
            val list = Logic.arrayOf(todos.map { todo ->
                if (todo.optString("id") != id) todo else JSONObject(todo.toString()).apply {
                    put("done", true)
                    put("doneAt", Logic.nowIso())
                }
            })
            data.put("todos", list)
            // 重复的待办勾完自动生成下一次
            val repeat = target.optString("repeat", "none")
            if (repeat == "weekly" || repeat == "monthly") {
                val due = Logic.parseDue(target.optString("due"))
                if (due != null) {
                    var cursor = LocalDateTime.of(due.date, due.time ?: java.time.LocalTime.of(9, 0))
                    val step = if (repeat == "monthly") java.time.Period.ofMonths(1) else java.time.Period.ofWeeks(1)
                    val now = LocalDateTime.now()
                    var guard = 0
                    while (!cursor.isAfter(now) && guard < 500) {
                        cursor = cursor.plus(step)
                        guard += 1
                    }
                    val text = Logic.dueText(cursor.toLocalDate(), if (due.time != null) cursor.toLocalTime() else null)
                    val next = JSONObject().apply {
                        put("id", java.util.UUID.randomUUID().toString())
                        put("title", target.optString("title"))
                        put("due", text)
                        put("done", false)
                        put("repeat", repeat)
                        put("auto", true)
                        put("createdAt", Logic.nowIso())
                        put("doneAt", "")
                    }
                    data.put("todos", Logic.arrayOf(Logic.objects(data.optJSONArray("todos")) + next))
                }
            }
            null
        }
        clearFired(context, "t:$id:")
        Reminders.log(context, "complete", "todo", "完成", title.ifEmpty { id }, "t:$id")
    }

    private fun snooze(context: Context, id: String, minutes: Int) {
        var title = ""
        Store.mutate { data ->
            val todos = Logic.objects(data.optJSONArray("todos"))
            val target = todos.firstOrNull { it.optString("id") == id } ?: return@mutate "这条待办已不存在"
            title = target.optString("title")
            val next = LocalDateTime.now().plusMinutes(minutes.toLong().coerceIn(1, 60 * 24 * 7))
            val text = MINUTE.format(next)
            data.put("todos", Logic.arrayOf(todos.map { todo ->
                if (todo.optString("id") != id) todo else JSONObject(todo.toString()).apply {
                    put("due", text)
                }
            }))
            null
        }
        clearFired(context, "t:$id:")
        Reminders.log(context, "snooze", "todo", "推迟 $minutes 分钟", title.ifEmpty { id }, "t:$id")
    }

    private fun clearFired(context: Context, prefix: String) {
        Store.mutate { data ->
            val fired = data.optJSONObject("fired") ?: return@mutate null
            fired.keys().asSequence().filter { it.startsWith(prefix) }.toList().forEach { fired.remove(it) }
            data.put("fired", fired)
            null
        }
    }
}

/** 开机、应用更新、改时间/时区后，重排闹钟并补发最近 24 小时漏掉的提醒。 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != Intent.ACTION_TIME_CHANGED &&
            action != Intent.ACTION_TIMEZONE_CHANGED
        ) return
        val app = context.applicationContext
        Store.init(app)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Reminders.ensureChannels(app)
        Reminders.reschedule(app)
        Reminders.catchUp(app)
        CalendarWidget.refreshAll(app)
        Reminders.refreshOngoing(app)
        if (OverlayService.isOn(app) && OverlayService.canDraw(app)) OverlayService.turnOn(app)
    }
}
