import Foundation

/// 单文档 JSON 存储，schema 与 macOS / Android 一致：todos / birthdays / events / settings / fired / log。
/// iOS 版放在沙盒的 Documents/data/data.json，用户可以在「文件」App 里看到并拷走。
final class CalendarStore {

    static let shared = CalendarStore()

    var data: [String: Any] = [:]
    private(set) var revision = 0
    /// 点通知进来时要闪一下的条目。
    var highlight = ""

    private let queue = DispatchQueue(label: "com.local.todobirthday.ios.store")

    /// 测试可以把数据目录指到临时路径，正常运行时是沙盒的 Documents/data。
    static var dataRootOverride: URL?

    var root: URL {
        if let override = CalendarStore.dataRootOverride { return override }
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent("data", isDirectory: true)
    }

    var dataURL: URL { root.appendingPathComponent("data.json") }

    private init() {
        data = load()
        revision = 1
    }

    // MARK: - 读写

    static func defaultSettings() -> [String: Any] {
        return [
            "notify": true,
            "todoRemind": true,
            "leadMinutes": 30,
            "todoAllDay": true,
            "overdueDaily": true,
            "overdueRepeatDays": 1,
            "overdueRepeatLimit": 30,
            "birthdayLeadDays": 1,
            "birthdayLeadList": [7, 1, 0],
            "eventLeadList": [30, 7, 1, 0],
            "eventAfterList": [1, 7, 30, 100, 365],
            "dailyAt": "09:00",
            "sound": "Glass",
            "widgetBirthdayMode": "countdown",
            "widgetTooltip": true,
            "widgetShowTodos": true,
            "widgetShowEvents": true,
            "widgetTheme": "auto",
            "appTheme": "ocean",
            "cardTheme": "ocean",
            "cardMaterial": "solid",
            "cardPrivacy": false,
            "cardLunar": true,
            "cardTodos": true,
            "cardBirthdays": true,
            "cardEvents": true,
        ]
    }

    private func empty() -> [String: Any] {
        return [
            "version": 3,
            "todos": [[String: Any]](),
            "birthdays": [[String: Any]](),
            "events": [[String: Any]](),
            "fired": [String: Double](),
            "log": [[String: Any]](),
            "settings": CalendarStore.defaultSettings(),
        ]
    }

    func load() -> [String: Any] {
        guard let raw = try? Data(contentsOf: dataURL),
              let parsed = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return empty() }
        return normalize(parsed)
    }

    func reload() {
        queue.sync { data = load(); revision += 1 }
    }

    private func normalize(_ raw: [String: Any]) -> [String: Any] {
        var out = raw
        out["todos"] = dedupe(out["todos"] as? [[String: Any]] ?? []) { item in
            "\(item["title"] as? String ?? "")|\(item["due"] as? String ?? "")|\(item["done"] as? Bool ?? false)"
        }
        out["birthdays"] = dedupe(out["birthdays"] as? [[String: Any]] ?? []) { item in
            "\(item["name"] as? String ?? "")|\(item["calendar"] as? String ?? "")|\(item["month"] as? Int ?? 0)|\(item["day"] as? Int ?? 0)"
        }
        out["events"] = dedupe(out["events"] as? [[String: Any]] ?? []) { item in
            "\(item["title"] as? String ?? "")|\(item["date"] as? String ?? "")"
        }
        if out["fired"] as? [String: Double] == nil { out["fired"] = [String: Double]() }
        if out["log"] as? [[String: Any]] == nil { out["log"] = [[String: Any]]() }

        let defaults = CalendarStore.defaultSettings()
        var settings = out["settings"] as? [String: Any] ?? [:]
        for (key, value) in defaults where settings[key] == nil { settings[key] = value }
        if settings["birthdayLeadList"] == nil, let lead = settings["birthdayLeadDays"] as? Int, lead > 0 {
            settings["birthdayLeadList"] = [lead]
        }
        out["settings"] = settings
        out["version"] = 3
        return out
    }

    /// 同一 id 只留第一条；标题和时间都相同的待办视作重复。
    private func dedupe(_ items: [[String: Any]], fingerprint: ([String: Any]) -> String) -> [[String: Any]] {
        var ids = Set<String>()
        var prints = Set<String>()
        var kept: [[String: Any]] = []
        for item in items {
            let id = item["id"] as? String ?? ""
            if !id.isEmpty && !ids.insert(id).inserted { continue }
            let print = fingerprint(item)
            if !print.isEmpty && !prints.insert(print).inserted { continue }
            kept.append(item)
        }
        return kept
    }

    func save() {
        queue.sync {
            try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            backupIfNeeded()
            guard let raw = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]) else { return }
            let tmp = root.appendingPathComponent("data.json.tmp")
            try? raw.write(to: tmp, options: .atomic)
            _ = try? FileManager.default.removeItem(at: dataURL)
            try? FileManager.default.moveItem(at: tmp, to: dataURL)
            revision += 1
        }
    }

    /// 每天一份备份，保留 14 天。
    private func backupIfNeeded() {
        guard FileManager.default.fileExists(atPath: dataURL.path) else { return }
        let dir = root.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("data-\(dayFormatter.string(from: Date())).json")
        if !FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.copyItem(at: dataURL, to: target)
        }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        let daily = names.filter { $0.hasPrefix("data-") && $0.hasSuffix(".json") }.sorted()
        for name in daily.dropLast(14) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
    }

    // MARK: - 数据访问

    var todos: [[String: Any]] { data["todos"] as? [[String: Any]] ?? [] }
    var birthdays: [[String: Any]] { data["birthdays"] as? [[String: Any]] ?? [] }
    var events: [[String: Any]] { data["events"] as? [[String: Any]] ?? [] }
    var settings: [String: Any] { data["settings"] as? [String: Any] ?? [:] }

    /// 导入时整份替换，仍走一遍 normalize，坏字段不会带进来。
    func replace(with object: [String: Any]) {
        data = normalize(object)
        save()
    }

    func clearFired(prefix: String) {
        guard var fired = data["fired"] as? [String: Double] else { return }
        for key in fired.keys where key.hasPrefix(prefix) { fired.removeValue(forKey: key) }
        data["fired"] = fired
    }

    func dailyClock() -> (Int, Int) {
        let text = settings["dailyAt"] as? String ?? "09:00"
        let parts = text.split(separator: ":")
        let hour = Int(parts.first ?? "9") ?? 9
        let minute = parts.count > 1 ? (Int(parts[1]) ?? 0) : 0
        return (min(hour, 23), min(minute, 59))
    }

    // MARK: - 给页面的状态

    func stateReply() -> [String: Any] {
        let now = Date()
        let today = dayFormatter.string(from: now)
        let enrichedTodos: [[String: Any]] = sortedTodos(todos).map { todo in
            var item = todo
            let due = todo["due"] as? String ?? ""
            var label = ""
            var tone = ""
            if !due.isEmpty {
                let timed = due.count > 10
                let date = timed ? minuteFormatter.date(from: due) : dayFormatter.date(from: due)
                if let date {
                    let diff = days(now, date)
                    let clock = timed ? String(format: " %02d:%02d", Calendar.current.component(.hour, from: date), Calendar.current.component(.minute, from: date)) : ""
                    if diff < 0 {
                        label = "逾期 \(-diff) 天"
                        tone = "late"
                    } else if diff == 0 {
                        label = "今天\(clock)"
                        if timed && date < now { tone = "late" }
                    } else if diff == 1 {
                        label = "明天\(clock)"
                    } else if diff == 2 {
                        label = "后天\(clock)"
                    } else if diff <= 60 {
                        label = "\(diff) 天后"
                    } else {
                        label = "\(Calendar.current.component(.month, from: date))/\(Calendar.current.component(.day, from: date))\(clock)"
                    }
                }
            }
            item["label"] = label
            item["tone"] = tone
            item["dateLabel"] = todoDateLabel(todo, now: now)
            return item
        }
        let enrichedBirthdays: [[String: Any]] = birthdays.map { birthday in
            var item = birthday
            let next = birthdayNext(birthday, from: now)
            let prev = birthdayPrev(birthday, from: now)
            let birthYear = birthday["year"] as? Int ?? 0
            var age = 0
            if birthYear > 0, let next {
                if (birthday["calendar"] as? String ?? "solar") == "lunar" {
                    age = (chinese.dateComponents([.year], from: next).year ?? 0) - birthYear
                } else {
                    age = Calendar.current.component(.year, from: next) - birthYear
                }
            }
            item["next"] = next.map { dayFormatter.string(from: $0) } ?? ""
            item["nextLunar"] = next.map { lunarLabel($0) } ?? ""
            item["nextAge"] = max(0, age)
            item["nextDays"] = next.map { days(now, $0) } ?? 0
            item["prev"] = prev.map { dayFormatter.string(from: $0) } ?? ""
            item["prevLunar"] = prev.map { lunarLabel($0) } ?? ""
            item["elapsedDays"] = prev.map { max(0, days($0, now)) } ?? 0
            return item
        }
        let enrichedEvents: [[String: Any]] = events.map { event in
            var item = event
            let base = parseMonthDay(event["date"] as? String ?? "")
            let next = eventNext(event, from: now)
            let yearly = (event["repeat"] as? String ?? "none") == "yearly"
            let years: Int
            if let base, let next, yearly {
                years = Calendar.current.component(.year, from: next) - Calendar.current.component(.year, from: base)
            } else {
                years = 0
            }
            item["next"] = next.map { dayFormatter.string(from: $0) } ?? ""
            item["nextDays"] = next.map { days(now, $0) } ?? 0
            item["elapsedDays"] = base.map { max(0, days($0, now)) } ?? 0
            item["years"] = max(0, years)
            item["yearly"] = yearly
            item["milestones"] = (event["milestones"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
            return item
        }
        return [
            "ok": true,
            "state": [
                "today": today,
                "todayLunar": lunarLabel(now),
                "now": ISO8601DateFormatter().string(from: now),
                "settings": settings,
                // 让页面按手机排版渲染；platform 用来收起安卓专属设置。
                "android": ["platform": "ios", "notifications": Reminders.shared.authorized],
                "desktopCard": ["visible": false, "size": "small", "top": false, "locked": false, "extraCount": 0],
                "highlight": highlight,
                "todos": enrichedTodos,
                "birthdays": enrichedBirthdays,
                "events": enrichedEvents,
            ],
        ]
    }
}