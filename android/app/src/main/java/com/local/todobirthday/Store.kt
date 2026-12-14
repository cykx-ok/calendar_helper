package com.local.todobirthday

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 单文档 JSON 存储，schema 与 macOS 版保持兼容（todos / birthdays / events / settings / fired），
 * 额外加了 log（提醒流水）。目录在应用私有空间：files/data/data.json。
 */
object Store {

    private lateinit var ctx: Context
    private val lock = Any()
    private const val VERSION = 3

    /** 每次落盘 +1，页面靠它判断「有没有变」，没变就不重绘。 */
    @Volatile
    var revision: Int = 0
        private set

    fun init(context: Context) {
        if (::ctx.isInitialized) return
        ctx = context.applicationContext
        dir().mkdirs()
        revision = load().length()
    }

    fun dir(): File = File(ctx.filesDir, "data")
    fun dataFile(): File = File(dir(), "data.json")

    private fun empty(): JSONObject = JSONObject().apply {
        put("version", VERSION)
        put("todos", JSONArray())
        put("birthdays", JSONArray())
        put("events", JSONArray())
        put("fired", JSONObject())
        put("log", JSONArray())
        put("settings", defaultSettings())
    }

    fun defaultSettings(): JSONObject = JSONObject().apply {
        // 提醒
        put("notify", true)
        put("todoRemind", true)
        put("leadMinutes", 30)
        put("todoAllDay", true)
        put("overdueDaily", true)
        put("overdueRepeatDays", 1)
        put("overdueRepeatLimit", 30)
        put("birthdayLeadDays", 1)
        put("birthdayLeadList", JSONArray(listOf(7, 1, 0)))
        put("eventLeadList", JSONArray(listOf(30, 7, 1, 0)))
        put("eventAfterList", JSONArray(listOf(1, 7, 30, 100, 365)))
        put("dailyAt", "09:00")
        put("sound", "Glass")
        // 显示
        put("widgetBirthdayMode", "countdown")
        put("widgetTooltip", true)
        put("widgetShowTodos", true)
        put("widgetShowEvents", true)
        put("widgetTheme", "auto")
        put("appTheme", "ocean")
        put("cardTheme", "ocean")
        put("cardMaterial", "solid")
        put("cardPrivacy", false)
        put("cardLunar", true)
        put("cardTodos", true)
        put("cardBirthdays", true)
        put("cardEvents", true)
        put("cardSpecialCount", 2) // 0 = 全部
    }

    fun load(): JSONObject = synchronized(lock) { loadLocked() }

    private fun loadLocked(): JSONObject {
        val file = dataFile()
        if (!file.exists()) return empty()
        val raw = runCatching { file.readText(Charsets.UTF_8) }.getOrNull() ?: return empty()
        val parsed = runCatching { JSONObject(raw) }.getOrNull() ?: run {
            runCatching { file.copyTo(File(dir(), "data.broken-${System.currentTimeMillis()}.json")) }
            return empty()
        }
        return normalize(parsed)
    }

    private fun normalize(raw: JSONObject): JSONObject {
        val out = JSONObject(raw.toString())
        if (out.optJSONArray("todos") == null) out.put("todos", JSONArray())
        if (out.optJSONArray("birthdays") == null) out.put("birthdays", JSONArray())
        if (out.optJSONArray("events") == null) out.put("events", JSONArray())
        if (out.optJSONObject("fired") == null) out.put("fired", JSONObject())
        if (out.optJSONArray("log") == null) out.put("log", JSONArray())

        // 去重：同一 id 只留第一条；标题与时间都相同的待办视作重复
        out.put("todos", dedupe(Logic.objects(out.optJSONArray("todos"))) { item ->
            item.optString("title") + "|" + item.optString("due") + "|" + item.optBoolean("done", false)
        })
        out.put("birthdays", dedupe(Logic.objects(out.optJSONArray("birthdays"))) { item ->
            item.optString("name") + "|" + item.optString("calendar") + "|" + item.optInt("month") + "|" + item.optInt("day")
        })
        out.put("events", dedupe(Logic.objects(out.optJSONArray("events"))) { item ->
            item.optString("title") + "|" + item.optString("date")
        })

        val settings = out.optJSONObject("settings") ?: JSONObject()
        val defaults = defaultSettings()
        val merged = JSONObject()
        for (key in defaults.keys()) {
            merged.put(key, if (settings.has(key)) settings.get(key) else defaults.get(key))
        }
        for (key in settings.keys()) if (!merged.has(key)) merged.put(key, settings.get(key))
        if (!settings.has("birthdayLeadList") && merged.optInt("birthdayLeadDays", 0) > 0) {
            merged.put("birthdayLeadList", JSONArray(listOf(merged.optInt("birthdayLeadDays"))))
        }
        out.put("settings", merged)
        out.put("version", VERSION)
        return out
    }

    private fun dedupe(items: List<JSONObject>, fingerprint: (JSONObject) -> String): JSONArray {
        val ids = HashSet<String>()
        val prints = HashSet<String>()
        val kept = ArrayList<JSONObject>(items.size)
        for (item in items) {
            val id = item.optString("id")
            if (id.isNotEmpty() && !ids.add(id)) continue
            val print = fingerprint(item)
            if (print.isNotEmpty() && !prints.add(print)) continue
            kept.add(item)
        }
        return Logic.arrayOf(kept)
    }

    fun save(data: JSONObject) = synchronized(lock) { saveLocked(data) }

    private fun saveLocked(data: JSONObject) {
        dir().mkdirs()
        backupIfNeeded()
        val text = data.toString(2)
        val tmp = File(dir(), "data.json.tmp")
        tmp.writeText(text, Charsets.UTF_8)
        if (!tmp.renameTo(dataFile())) {
            dataFile().writeText(text, Charsets.UTF_8)
            tmp.delete()
        }
        revision += 1
        // 壁纸卡片自己画，数据一变就让它重画一帧
        CardWallpaperService.refresh()
    }

    /** 读-改-写一次完成；block 返回错误文案表示这次修改不落地。 */
    fun mutate(block: (JSONObject) -> String?): Pair<JSONObject, String?> = synchronized(lock) {
        val data = loadLocked()
        val error = block(data)
        if (error == null) saveLocked(data)
        data to error
    }

    private fun backupIfNeeded() {
        val source = dataFile()
        if (!source.exists()) return
        val backupDir = File(dir(), "backups").apply { mkdirs() }
        val stamp = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        val target = File(backupDir, "data-$stamp.json")
        if (!target.exists()) runCatching { source.copyTo(target) }
        val daily = backupDir.listFiles { f -> f.name.startsWith("data-") && f.name.endsWith(".json") }
            ?.sortedBy { it.name } ?: return
        daily.dropLast(14).forEach { runCatching { it.delete() } }
    }
}
