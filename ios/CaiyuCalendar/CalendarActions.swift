import Foundation

/// 页面能触发的全部动作；返回错误文案表示这次修改不落地（和两端一致）。
extension CalendarStore {

    func apply(_ action: String, _ payload: [String: Any]) -> String? {
        switch action {
        case "sync":
            return nil
        case "updateSettings":
            updateSettings(payload)
        case "addTodo":
            return addTodo(payload)
        case "toggleTodo":
            return toggleTodo(payload)
        case "updateTodo":
            return updateTodo(payload)
        case "snoozeTodo":
            return snoozeTodo(payload)
        case "clearDone":
            data["todos"] = todos.filter { !($0["done"] as? Bool ?? false) }
        case "removeTodo", "removeBirthday", "removeEvent":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            let key = action == "removeTodo" ? "todos" : action == "removeBirthday" ? "birthdays" : "events"
            data[key] = (data[key] as? [[String: Any]] ?? []).filter { ($0["id"] as? String) != id }
            let prefix = action == "removeTodo" ? "t:" : action == "removeBirthday" ? "b:" : "e:"
            clearFired(prefix: "\(prefix)\(id):")
            appendLog(kind: "remove", title: payload["title"] as? String ?? "")
        case "addBirthday":
            return addBirthday(payload)
        case "updateBirthday":
            return updateBirthday(payload)
        case "addEvent":
            return addEvent(payload)
        case "updateEvent":
            return updateEvent(payload)
        case "clearLog":
            data["log"] = [[String: Any]]()
        default:
            return nil
        }
        save()
        Reminders.shared.refresh()
        return nil
    }

    // MARK: - 设置

    private func updateSettings(_ payload: [String: Any]) {
        var next = settings
        if let appTheme = payload["appTheme"] as? String {
            next["appTheme"] = appTheme == "day" ? "day" : "ocean"
        }
        if let material = payload["cardMaterial"] as? String {
            next["cardMaterial"] = (material == "glass" || material == "frost") ? material : "solid"
        }
        for key in ["cardPrivacy", "cardLunar", "cardTodos", "cardBirthdays", "cardEvents",
                    "widgetTooltip", "widgetShowEvents", "widgetShowTodos", "overdueDaily",
                    "notify", "todoRemind", "todoAllDay", "ongoing"] {
            if let flag = payload[key] as? Bool { next[key] = flag }
        }
        if let theme = payload["cardTheme"] as? String {
            let allowed = ["ocean", "day", "system", "light", "dark", "sage", "dusk"]
            next["cardTheme"] = allowed.contains(theme) ? theme : "ocean"
        }
        if let mode = payload["widgetBirthdayMode"] as? String {
            let allowed = ["countdown", "elapsed", "date", "all"]
            next["widgetBirthdayMode"] = allowed.contains(mode) ? mode : "countdown"
        }
        if let lead = payload["leadMinutes"] as? Int { next["leadMinutes"] = min(1440, max(0, lead)) }
        if let days = payload["overdueRepeatDays"] as? Int { next["overdueRepeatDays"] = min(30, max(1, days)) }
        if let limit = payload["overdueRepeatLimit"] as? Int { next["overdueRepeatLimit"] = min(365, max(1, limit)) }
        if let lead = payload["birthdayLeadDays"] as? Int { next["birthdayLeadDays"] = min(30, max(0, lead)) }
        for key in ["birthdayLeadList", "eventLeadList", "eventAfterList"] {
            if let raw = payload[key] {
                next[key] = normalizedMilestones(raw).filter { $0 <= 3650 }
            }
        }
        if let clock = payload["dailyAt"] as? String, clock.range(of: #"^\d{1,2}:\d{2}$"#, options: .regularExpression) != nil {
            next["dailyAt"] = clock
        }
        if let sound = payload["sound"] as? String { next["sound"] = sound }
        data["settings"] = next
    }

    // MARK: - 待办

    /// 循环待办结束后，下一次应该在什么时候。
    func nextDueText(_ due: String, repeatMode: String) -> String {
        guard repeatMode == "weekly" || repeatMode == "monthly", !due.isEmpty else { return "" }
        let timed = due.count > 10
        guard let base = timed ? minuteFormatter.date(from: due) : dayFormatter.date(from: due) else { return "" }
        var cursor = base
        let anchorDay = Calendar.current.component(.day, from: base)
        for _ in 0..<500 {
            if repeatMode == "monthly",
               let currentMonth = Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: cursor)),
               let first = Calendar.current.date(byAdding: .month, value: 1, to: currentMonth),
               let range = Calendar.current.range(of: .day, in: .month, for: first),
               let candidate = Calendar.current.date(byAdding: .day, value: min(anchorDay, range.count) - 1, to: first) {
                cursor = Calendar.current.date(bySettingHour: Calendar.current.component(.hour, from: base),
                                               minute: Calendar.current.component(.minute, from: base),
                                               second: 0, of: candidate) ?? candidate
            } else {
                cursor = Calendar.current.date(byAdding: .day, value: 7, to: cursor) ?? cursor
            }
            if cursor > Date() { break }
        }
        return timed ? minuteFormatter.string(from: cursor) : dayFormatter.string(from: cursor)
    }

    private func addTodo(_ payload: [String: Any]) -> String? {
        guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return "请填写待办内容"
        }
        let due = (payload["due"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !due.isEmpty, parseMonthDay(String(due.prefix(10))) == nil { return "日期无效" }
        let repeatMode = normalizedRepeat(payload["repeat"] as? String)
        var list = todos
        if list.contains(where: { !($0["done"] as? Bool ?? false)
            && (($0["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == title
            && ($0["due"] as? String ?? "") == due }) {
            return "已经有一条一样的了"
        }
        list.append(["id": UUID().uuidString, "title": String(title.prefix(200)), "due": due, "done": false,
                     "repeat": repeatMode, "createdAt": nowISO(), "doneAt": ""])
        data["todos"] = list
        appendLog(kind: "add", title: String(title.prefix(60)))
        return nil
    }

    private func toggleTodo(_ payload: [String: Any]) -> String? {
        guard let id = payload["id"] as? String else { return "缺少 id" }
        let done = payload["done"] as? Bool ?? true
        guard let target = todos.first(where: { ($0["id"] as? String) == id }) else { return "这条待办已不存在" }
        var list = todos
        for index in list.indices where (list[index]["id"] as? String) == id {
            list[index]["done"] = done
            list[index]["doneAt"] = done ? nowISO() : ""
        }
        if done {
            let repeatMode = normalizedRepeat(target["repeat"] as? String)
            let upcoming = nextDueText(target["due"] as? String ?? "", repeatMode: repeatMode)
            if !upcoming.isEmpty {
                list.append(["id": UUID().uuidString, "title": target["title"] ?? "", "due": upcoming, "done": false,
                             "repeat": repeatMode, "auto": true, "createdAt": nowISO(), "doneAt": ""])
            }
        }
        data["todos"] = list
        clearFired(prefix: "t:\(id):")
        appendLog(kind: done ? "done" : "undone", title: target["title"] as? String ?? "")
        return nil
    }

    private func updateTodo(_ payload: [String: Any]) -> String? {
        guard let id = payload["id"] as? String else { return "缺少 id" }
        guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return "请填写待办内容"
        }
        let due = (payload["due"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !due.isEmpty, parseMonthDay(String(due.prefix(10))) == nil { return "日期无效" }
        var hit = false
        data["todos"] = todos.map { todo -> [String: Any] in
            guard (todo["id"] as? String) == id else { return todo }
            hit = true
            var item = todo
            item["title"] = String(title.prefix(200))
            item["due"] = due
            if payload["repeat"] is String { item["repeat"] = normalizedRepeat(payload["repeat"] as? String) }
            return item
        }
        if !hit { return "这条待办已不存在" }
        clearFired(prefix: "t:\(id):")
        return nil
    }

    private func snoozeTodo(_ payload: [String: Any]) -> String? {
        guard let id = payload["id"] as? String else { return "缺少 id" }
        guard let target = todos.first(where: { ($0["id"] as? String) == id }) else { return "这条待办已不存在" }
        let mode = payload["mode"] as? String ?? "hour"
        let due = target["due"] as? String ?? ""
        let timed = due.count > 10
        let now = Date()
        var next: Date
        var allDay = false
        switch mode {
        case "ten":
            next = now.addingTimeInterval(600)
        case "tonight":
            next = Calendar.current.date(bySettingHour: 20, minute: 0, second: 0, of: startOfDay(now)) ?? now
        case "tomorrow", "week":
            let clock = dailyClock()
            let targetDay = Calendar.current.date(byAdding: .day, value: mode == "week" ? 7 : 1, to: startOfDay(now)) ?? now
            allDay = !timed
            var hour = clock.0
            var minute = clock.1
            if !allDay, let parsed = minuteFormatter.date(from: due) {
                hour = Calendar.current.component(.hour, from: parsed)
                minute = Calendar.current.component(.minute, from: parsed)
            }
            next = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: targetDay) ?? targetDay
        default:
            next = now.addingTimeInterval(3600)
        }
        if mode == "ten" || mode == "hour" || mode == "tonight" { allDay = false }
        let text = allDay ? dayFormatter.string(from: next) : minuteFormatter.string(from: next)
        data["todos"] = todos.map { todo -> [String: Any] in
            guard (todo["id"] as? String) == id else { return todo }
            var item = todo
            item["due"] = text
            return item
        }
        clearFired(prefix: "t:\(id):")
        appendLog(kind: "snooze", title: target["title"] as? String ?? "")
        return nil
    }

    // MARK: - 生日

    private func addBirthday(_ payload: [String: Any]) -> String? {
        guard let name = (payload["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return "请填写名字"
        }
        let month = payload["month"] as? Int ?? 0
        let day = payload["day"] as? Int ?? 0
        let year = payload["year"] as? Int ?? 0
        let calendar = payload["calendar"] as? String == "lunar" ? "lunar" : "solar"
        guard month >= 1, month <= 12, day >= 1, day <= (calendar == "lunar" ? 30 : 31) else { return "日期无效" }
        var list = birthdays
        if list.contains(where: { (($0["name"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == name
            && ($0["month"] as? Int) == month && ($0["day"] as? Int) == day }) {
            return "这个生日已经在里面了"
        }
        list.append(["id": UUID().uuidString, "name": String(name.prefix(80)), "calendar": calendar,
                     "month": month, "day": day, "year": (year >= 1900 && year <= 2100) ? year : 0,
                     "leap": calendar == "lunar" && (payload["leap"] as? Bool ?? false), "createdAt": nowISO()])
        data["birthdays"] = list
        return nil
    }

    private func updateBirthday(_ payload: [String: Any]) -> String? {
        guard let id = payload["id"] as? String else { return "缺少 id" }
        guard let name = (payload["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else {
            return "请填写名字"
        }
        let month = payload["month"] as? Int ?? 0
        let day = payload["day"] as? Int ?? 0
        let year = payload["year"] as? Int ?? 0
        let calendar = payload["calendar"] as? String == "lunar" ? "lunar" : "solar"
        guard month >= 1, month <= 12, day >= 1, day <= (calendar == "lunar" ? 30 : 31) else { return "日期无效" }
        var hit = false
        data["birthdays"] = birthdays.map { birthday -> [String: Any] in
            guard (birthday["id"] as? String) == id else { return birthday }
            hit = true
            var item = birthday
            item["name"] = String(name.prefix(80))
            item["calendar"] = calendar
            item["month"] = month
            item["day"] = day
            item["year"] = (year >= 1900 && year <= 2100) ? year : 0
            item["leap"] = calendar == "lunar" && (payload["leap"] as? Bool ?? false)
            return item
        }
        if !hit { return "这条生日已不存在" }
        clearFired(prefix: "b:\(id):")
        return nil
    }

    // MARK: - 纪念日

    private func addEvent(_ payload: [String: Any]) -> String? {
        guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return "请填写名称"
        }
        guard let text = payload["date"] as? String, let date = parseMonthDay(String(text.prefix(10))) else { return "日期无效" }
        let repeatMode = payload["repeat"] as? String == "yearly" ? "yearly" : "none"
        var list = events
        let stamp = dayFormatter.string(from: date)
        if list.contains(where: { (($0["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) == title
            && ($0["date"] as? String) == stamp && (($0["repeat"] as? String) ?? "none") == repeatMode }) {
            return "这个纪念日已经在里面了"
        }
        list.append(["id": UUID().uuidString, "title": String(title.prefix(120)), "date": stamp, "repeat": repeatMode,
                     "milestones": normalizedMilestones(payload["milestones"]), "createdAt": nowISO()])
        data["events"] = list
        return nil
    }

    private func updateEvent(_ payload: [String: Any]) -> String? {
        guard let id = payload["id"] as? String else { return "缺少 id" }
        guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else {
            return "请填写名称"
        }
        guard let text = payload["date"] as? String, let date = parseMonthDay(String(text.prefix(10))) else { return "日期无效" }
        var hit = false
        data["events"] = events.map { event -> [String: Any] in
            guard (event["id"] as? String) == id else { return event }
            hit = true
            var item = event
            item["title"] = String(title.prefix(120))
            item["date"] = dayFormatter.string(from: date)
            item["repeat"] = payload["repeat"] as? String == "yearly" ? "yearly" : "none"
            if payload["milestones"] != nil { item["milestones"] = normalizedMilestones(payload["milestones"]) }
            return item
        }
        if !hit { return "这条纪念日已不存在" }
        clearFired(prefix: "e:\(id):")
        clearFired(prefix: "m:\(id):")
        return nil
    }

    // MARK: - 流水

    /// 提醒、完成、推迟都留一条记录，设置页「提醒流水」看得到。
    func appendLog(kind: String, title: String, body: String = "") {
        guard !title.isEmpty else { return }
        let names = ["done": "完成", "undone": "取消完成", "snooze": "推迟", "add": "新增",
                     "remove": "删除", "notify": "提醒"]
        var log = data["log"] as? [[String: Any]] ?? []
        log.insert(["id": UUID().uuidString, "kind": kind, "action": names[kind] ?? kind,
                    "title": title, "body": body, "at": nowISO()], at: 0)
        data["log"] = Array(log.prefix(200))
    }
}
