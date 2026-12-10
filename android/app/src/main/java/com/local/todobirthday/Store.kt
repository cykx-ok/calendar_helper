package com.local.todobirthday

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * 单文档 JSON 存储，schema 与 macOS 版完全一致（todos / birthdays / events / settings / fired）。
 * 目录在应用私有空间：files/data/data.json，卸载即清空，不依赖任何外部进程。
 */
object Store {

    private lateinit var ctx: Context
    private val lock = Any()
    private const val VERSION = 2

    fun init(context: Context) {
        ctx = context.applicationContext
        dir().mkdirs()
    }

    fun dir(): File = File(ctx.filesDir, "data")
    fun dataFile(): File = File(dir(), "data.json")

    private fun empty(): JSONObject = JSONObject().apply {
        put("version", VERSION)
        put("todos", JSONArray())
        put("birthdays", JSONArray())
        put("events", JSONArray())
        put("fired", JSONObject())
        put("settings", defaultSettings())
    }

    fun defaultSettings(): JSONObject = JSONObject().apply {
        put("notify", true)
        put("leadMinutes", 30)
        put("birthdayLeadDays", 1)
        put("dailyAt", "09:00")
        put("sound", "Glass")
        put("overdueDaily", true)
        put("widgetBirthdayMode", "countdown")
        put("widgetTooltip", true)
        put("widgetShowTodos", true)
        put("widgetShowEvents", true)
    }

    fun load(): JSONObject = synchronized(lock) { loadLocked() }

    private fun loadLocked(): JSONObject {
        val file = dataFile()
        if (!file.exists()) return empty()
        val raw = runCatching { file.readText(Charsets.UTF_8) }.getOrNull() ?: return empty()
        val parsed = runCatching { JSONObject(raw) }.getOrNull() ?: run {
            // 坏文件留档，避免直接被覆盖掉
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
        val settings = out.optJSONObject("settings") ?: JSONObject()
        val defaults = defaultSettings()
        val merged = JSONObject()
        for (key in defaults.keys()) {
            merged.put(key, if (settings.has(key)) settings.get(key) else defaults.get(key))
        }
        for (key in settings.keys()) if (!merged.has(key)) merged.put(key, settings.get(key))
        out.put("settings", merged)
        out.put("version", VERSION)
        return out
    }

    fun save(data: JSONObject) = synchronized(lock) { saveLocked(data) }

    private fun saveLocked(data: JSONObject) {
        dir().mkdirs()
        backupIfNeeded()
        val tmp = File(dir(), "data.json.tmp")
        tmp.writeText(data.toString(2), Charsets.UTF_8)
        if (!tmp.renameTo(dataFile())) {
            dataFile().writeText(data.toString(2), Charsets.UTF_8)
            tmp.delete()
        }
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
