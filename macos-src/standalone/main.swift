import AppKit
import UserNotifications
import WebKit

let home = FileManager.default.homeDirectoryForCurrentUser
let dataDirectory = home.appendingPathComponent("Library/Application Support/日历小帮手", isDirectory: true)
let legacyDataDirectory = home.appendingPathComponent(".dsh/todo-birthday-reminders", isDirectory: true)
let dataURL = dataDirectory.appendingPathComponent("data.json")
let loginPlistURL = home.appendingPathComponent("Library/LaunchAgents/com.local.todobirthday.app.plist")

let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    f.dateFormat = "yyyy-MM-dd"
    return f
}()
let minuteFormatter: DateFormatter = {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    f.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return f
}()
let chinese = Calendar(identifier: .chinese)
let lunarMonths = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "腊月"]
let lunarDays = ["初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
                 "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
                 "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]

func startOfDay(_ date: Date) -> Date { Calendar.current.startOfDay(for: date) }
func days(_ from: Date, _ to: Date) -> Int {
    Calendar.current.dateComponents([.day], from: startOfDay(from), to: startOfDay(to)).day ?? 0
}
func lunarParts(_ date: Date) -> (month: Int, day: Int, leap: Bool)? {
    let parts = chinese.dateComponents([.month, .day, .isLeapMonth], from: date)
    guard let month = parts.month, let day = parts.day, month >= 1, month <= 12, day >= 1, day <= 30 else { return nil }
    return (month, day, parts.isLeapMonth ?? false)
}
func lunarLabel(_ date: Date) -> String {
    guard let parts = lunarParts(date) else { return "" }
    return (parts.leap ? "闰" : "") + lunarMonths[parts.month - 1] + lunarDays[parts.day - 1]
}
func parseMonthDay(_ text: String) -> Date? { dayFormatter.date(from: text) }
/// 卡片右侧那一列：今年只写 12/24，跨年补上年份。
func compactDate(_ date: Date, now: Date = Date()) -> String {
    let c = Calendar.current
    let y = c.component(.year, from: date), ny = c.component(.year, from: now)
    let m = c.component(.month, from: date), d = c.component(.day, from: date)
    return y == ny ? "\(m)/\(d)" : "\(y)/\(m)/\(d)"
}
func todoDueDate(_ todo: [String: Any]) -> Date? {
    let due = todo["due"] as? String ?? ""
    guard !due.isEmpty else { return nil }
    return due.count > 10 ? minuteFormatter.date(from: due) : dayFormatter.date(from: due)
}
func todoDateLabel(_ todo: [String: Any], now: Date = Date()) -> String {
    guard let date = todoDueDate(todo) else { return "无日期" }
    let calendar = Calendar.current
    let year = calendar.component(.year, from: date)
    let currentYear = calendar.component(.year, from: now)
    let month = calendar.component(.month, from: date)
    let day = calendar.component(.day, from: date)
    let dateText = year == currentYear ? "\(month)月\(day)日" : "\(year)年\(month)月\(day)日"
    let due = todo["due"] as? String ?? ""
    guard due.count > 10 else { return dateText }
    return dateText + String(format: " %02d:%02d", calendar.component(.hour, from: date), calendar.component(.minute, from: date))
}
func sortedTodos(_ todos: [[String: Any]]) -> [[String: Any]] {
    return todos.sorted { left, right in
        let leftDate = todoDueDate(left)
        let rightDate = todoDueDate(right)
        if let leftDate, let rightDate, leftDate != rightDate { return leftDate < rightDate }
        if leftDate != nil && rightDate == nil { return true }
        if leftDate == nil && rightDate != nil { return false }
        let leftTitle = left["title"] as? String ?? ""
        let rightTitle = right["title"] as? String ?? ""
        let titleOrder = leftTitle.localizedCompare(rightTitle)
        return titleOrder == .orderedSame ? (left["id"] as? String ?? "") < (right["id"] as? String ?? "") : titleOrder == .orderedAscending
    }
}
func daysInMonth(_ year: Int, _ month: Int) -> Int {
    let calendar = Calendar.current
    guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
          let range = calendar.range(of: .day, in: .month, for: first) else { return 31 }
    return range.count
}
func elapsedText(from base: Date, to now: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: startOfDay(base), to: startOfDay(now))
    var pieces: [String] = []
    if let years = parts.year, years > 0 { pieces.append("\(years) 年") }
    if let months = parts.month, months > 0 { pieces.append("\(months) 个月") }
    if let days = parts.day, days > 0 || pieces.isEmpty { pieces.append("\(days) 天") }
    return pieces.joined(separator: " ")
}

/// The nearest lunar occurrence in one direction; a leap-month date falls back to the regular month.
func lunarWalk(month: Int, day: Int, leap: Bool, from now: Date, step: Int) -> Date? {
    for wantsLeap in (leap ? [true, false] : [false]) {
        var cursor = startOfDay(now)
        for _ in 0..<400 {
            if let parts = lunarParts(cursor), parts.month == month, parts.day == day, parts.leap == wantsLeap { return cursor }
            guard let next = Calendar.current.date(byAdding: .day, value: step, to: cursor) else { return nil }
            cursor = next
        }
    }
    return nil
}

/// Monochrome calendar glyph for the menu bar; template images follow the bar's tint.
func statusCalendarImage() -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
        NSColor.black.setStroke()
        let body = NSBezierPath(roundedRect: NSRect(x: 2.2, y: 1.8, width: 13.6, height: 12.4), xRadius: 2.6, yRadius: 2.6)
        body.lineWidth = 1.3
        body.stroke()
        let rule = NSBezierPath()
        rule.move(to: NSPoint(x: 2.2, y: 10.6))
        rule.line(to: NSPoint(x: 15.8, y: 10.6))
        rule.lineWidth = 1.3
        rule.stroke()
        NSColor.black.setFill()
        for x in [5.6, 12.4] as [CGFloat] {
            NSBezierPath(roundedRect: NSRect(x: x - 0.8, y: 12.8, width: 1.6, height: 3.0), xRadius: 0.8, yRadius: 0.8).fill()
        }
        for x in [5.4, 9.0, 12.6] as [CGFloat] {
            NSBezierPath(ovalIn: NSRect(x: x - 0.7, y: 6.0, width: 1.4, height: 1.4)).fill()
        }
        return true
    }
    image.isTemplate = true
    return image
}

func birthdayNext(_ birthday: [String: Any], from now: Date) -> Date? {
    let month = birthday["month"] as? Int ?? 1
    let day = birthday["day"] as? Int ?? 1
    if (birthday["calendar"] as? String ?? "solar") == "lunar" {
        return lunarWalk(month: month, day: day, leap: birthday["leap"] as? Bool ?? false, from: now, step: 1)
    }
    let currentYear = Calendar.current.component(.year, from: now)
    for target in [currentYear, currentYear + 1] {
        var components = DateComponents()
        components.year = target
        components.month = month
        // Clamp only when the day does not exist in that month (e.g. Feb 29 in a common year).
        components.day = min(day, daysInMonth(target, month))
        if let date = Calendar.current.date(from: components), date >= startOfDay(now) { return date }
    }
    return nil
}

/// The most recent occurrence on or before today, used for the elapsed-days counter.
func birthdayPrev(_ birthday: [String: Any], from now: Date) -> Date? {
    let month = birthday["month"] as? Int ?? 1
    let day = birthday["day"] as? Int ?? 1
    if (birthday["calendar"] as? String ?? "solar") == "lunar" {
        return lunarWalk(month: month, day: day, leap: birthday["leap"] as? Bool ?? false, from: now, step: -1)
    }
    let currentYear = Calendar.current.component(.year, from: now)
    for target in [currentYear, currentYear - 1] {
        var components = DateComponents()
        components.year = target
        components.month = month
        components.day = min(day, daysInMonth(target, month))
        if let date = Calendar.current.date(from: components), date <= startOfDay(now) { return date }
    }
    return nil
}

func eventNext(_ event: [String: Any], from now: Date) -> Date? {
    guard let base = parseMonthDay(event["date"] as? String ?? "") else { return nil }
    if (event["repeat"] as? String ?? "none") != "yearly" { return base }
    let parts = Calendar.current.dateComponents([.month, .day], from: base)
    let month = parts.month ?? 1
    let day = parts.day ?? 1
    let currentYear = Calendar.current.component(.year, from: now)
    for target in [currentYear, currentYear + 1] {
        var components = DateComponents()
        components.year = target
        components.month = month
        components.day = min(day, daysInMonth(target, month))
        if let date = Calendar.current.date(from: components), date >= startOfDay(now) { return date }
    }
    return nil
}

private final class QuickAddTimeToggle: NSObject {
    weak var picker: NSDatePicker?

    init(picker: NSDatePicker) { self.picker = picker }

    @objc func toggle(_ sender: NSButton) { picker?.isEnabled = sender.state == .on }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate, UNUserNotificationCenterDelegate {
    private var statusItem: NSStatusItem!
    private var window: NSWindow?
    private var quickAddTimeToggle: QuickAddTimeToggle?
    private var webView: WKWebView?
    private var pendingCardDate: String?
    private var data: [String: Any] = [:]
    /// Size + mtime of the last version read or written, so an external writer is detected.
    private var diskStamp = ""
    /// Entry to scroll to and flash after a notification is clicked.
    private var highlightID = ""
    /// True once macOS granted notification permission; otherwise osascript is used.
    private var canNotify = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        _ = load()
        diskStamp = fileStamp()
        backupIfNeeded()
        requestNotificationPermission()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = statusCalendarImage()
        statusItem.button?.imagePosition = .imageOnly
        statusItem.button?.toolTip = "菜鱼日历小助手"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
        Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.checkReminders() }
        checkReminders()
        DesktopCard.shared.onMenuChange = { [weak self] in self?.syncCardControls() }
        DesktopCard.shared.syncOnLaunch()
        if CommandLine.arguments.contains("--card-on-top") { DesktopCard.shared.staysOnTop = true }
        if CommandLine.arguments.contains("--desktop-card"), !DesktopCard.shared.isVisible {
            DesktopCard.shared.isOn = true
            DesktopCard.shared.toggle()
        }
        if CommandLine.arguments.contains("--open-window") || (!CommandLine.arguments.contains("--background") && !DesktopCard.shared.isVisible && !UserDefaults.standard.bool(forKey: "didPresentCalendar")) {
            openWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openWindow()
        return true
    }

    // MARK: data

    /// `size:mtime` for the data file, used to notice writes made by 别的进程.
    private func fileStamp() -> String {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: dataURL.path) else { return "missing" }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
        let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        return "\(size):\(modified)"
    }

    /// Read the file when someone else changed it. Keeping a stale snapshot in memory is
    /// what made the app overwrite edits made elsewhere.
    private func reloadIfChanged() {
        let current = fileStamp()
        guard current != diskStamp else { return }
        if load() { diskStamp = fileStamp() }
    }

    private func load() -> Bool {
        guard let raw = try? Data(contentsOf: dataURL),
              let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return false }
        data = object
        data["todos"] = data["todos"] as? [[String: Any]] ?? []
        data["birthdays"] = data["birthdays"] as? [[String: Any]] ?? []
        data["events"] = data["events"] as? [[String: Any]] ?? []
        data["fired"] = data["fired"] as? [String: Double] ?? [:]
        if data["settings"] as? [String: Any] == nil { data["settings"] = [:] }
        return true
    }

    private func save() {
        try? FileManager.default.createDirectory(at: dataDirectory, withIntermediateDirectories: true)
        // 从旧的 DSH 目录搬一次数据，之后就只用独立目录
        if !FileManager.default.fileExists(atPath: dataURL.path) {
            let legacyURL = legacyDataDirectory.appendingPathComponent("data.json")
            if FileManager.default.fileExists(atPath: legacyURL.path) {
                try? FileManager.default.copyItem(at: legacyURL, to: dataURL)
            }
        }
        guard let raw = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? raw.write(to: dataURL, options: .atomic)
        diskStamp = fileStamp()
    }

    private func normalizedMilestones(_ raw: Any?) -> [Int] {
        let numbers = (raw as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
        return Array(Set(numbers.filter { $0 > 0 && $0 <= 3650 })).sorted()
    }

    private func normalizedRepeat(_ raw: String?) -> String {
        let value = raw ?? "none"
        return value == "weekly" || value == "monthly" ? value : "none"
    }

    /// First occurrence after now for a repeating to-do; empty when it does not repeat.
    private func nextDueText(_ due: String, repeatMode: String) -> String {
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

    /// One copy of the data file per day, keeping two weeks.
    private func backupIfNeeded() {
        guard FileManager.default.fileExists(atPath: dataURL.path) else { return }
        let dir = dataDirectory.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent("data-\(dayFormatter.string(from: Date())).json")
        if !FileManager.default.fileExists(atPath: target.path) {
            try? FileManager.default.copyItem(at: dataURL, to: target)
        }
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        let daily = names.filter { $0.hasPrefix("data-") && $0.hasSuffix(".json") }.sorted()
        for name in daily.dropLast(14) { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
    }

    private func requestNotificationPermission() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            self?.canNotify = granted
        }
    }

    /// Drop reminder bookkeeping for one entry so an edited date can notify again.
    private func clearFired(prefix: String) {
        guard let fired = data["fired"] as? [String: Double] else { return }
        data["fired"] = fired.filter { !$0.key.hasPrefix(prefix) }
    }

    // MARK: hover details for the menu bar

    private func todoTip(_ todo: [String: Any], now: Date) -> String {
        let due = todo["due"] as? String ?? ""
        guard !due.isEmpty else { return "没有设截止日期" }
        var lines: [String] = []
        if due.count > 10, let date = minuteFormatter.date(from: due) {
            lines.append("截止 \(Calendar.current.component(.month, from: date)) 月 \(Calendar.current.component(.day, from: date)) 日 "
                + String(format: "%02d:%02d", Calendar.current.component(.hour, from: date), Calendar.current.component(.minute, from: date)))
            let diff = days(now, date)
            lines.append(diff < 0 ? "已逾期 \(-diff) 天" : diff == 0 ? "今天到期" : "还有 \(diff) 天")
        } else if let date = dayFormatter.date(from: due) {
            lines.append("截止 \(Calendar.current.component(.month, from: date)) 月 \(Calendar.current.component(.day, from: date)) 日")
            let diff = days(now, date)
            lines.append(diff < 0 ? "已逾期 \(-diff) 天" : diff == 0 ? "今天到期" : "还有 \(diff) 天")
        }
        if let created = todo["createdAt"] as? String, created.count >= 10 { lines.append("创建于 \(created.prefix(10))") }
        return lines.joined(separator: "\n")
    }

    private func birthdayTip(_ birthday: [String: Any], now: Date) -> String {
        let lunar = (birthday["calendar"] as? String ?? "solar") == "lunar"
        var lines = [(lunar ? "农历 " : "公历 ") + "\(birthday["month"] as? Int ?? 0) 月 \(birthday["day"] as? Int ?? 0) 日"]
        if let next = birthdayNext(birthday, from: now) {
            let diff = days(now, next)
            lines.append("下次 \(Calendar.current.component(.month, from: next)) 月 \(Calendar.current.component(.day, from: next)) 日 · "
                + (diff == 0 ? "今天" : "还有 \(diff) 天"))
        }
        if let prev = birthdayPrev(birthday, from: now) { lines.append("已过 \(max(0, days(prev, now))) 天") }
        let year = birthday["year"] as? Int ?? 0
        if year > 0, let next = birthdayNext(birthday, from: now) {
            let age = Calendar.current.component(.year, from: next) - year
            if age > 0 { lines.append("\(age) 岁") }
        }
        return lines.joined(separator: "\n")
    }

    private func eventTip(_ event: [String: Any], now: Date) -> String {
        var lines: [String] = []
        let base = parseMonthDay(event["date"] as? String ?? "")
        if let base { lines.append("起始 \(dayFormatter.string(from: base)) · 已过 \(max(0, days(base, now))) 天") }
        let yearly = (event["repeat"] as? String ?? "none") == "yearly"
        if let next = eventNext(event, from: now) {
            let diff = days(now, next)
            if yearly || diff >= 0 {
                lines.append("下次 \(Calendar.current.component(.month, from: next)) 月 \(Calendar.current.component(.day, from: next)) 日 · "
                    + (diff == 0 ? "今天" : "还有 \(diff) 天"))
            }
        }
        if yearly {
            var extra = "每年"
            if let base, let next = eventNext(event, from: now) {
                let years = Calendar.current.component(.year, from: next) - Calendar.current.component(.year, from: base)
                if years > 0 { extra += " · \(years) 周年" }
            }
            lines.append(extra)
        }
        return lines.joined(separator: "\n")
    }

    private var settings: [String: Any] {
        let defaults: [String: Any] = ["appTheme": "ocean", "cardTheme": "ocean", "cardMaterial": "solid",
            "cardPrivacy": false, "cardLunar": true, "cardTodos": true, "cardBirthdays": true, "cardEvents": true]
        return defaults.merging(data["settings"] as? [String: Any] ?? [:]) { _, saved in saved }
    }

    var cardTheme: CardTheme { CardTheme(rawValue: settings["cardTheme"] as? String ?? "") ?? .ocean }

    private func applyAppearance() {
        let day = settings["appTheme"] as? String == "day"
        window?.appearance = NSAppearance(named: day ? .aqua : .darkAqua)
        let paper = (day ? CardTheme.day : .ocean).palette(darkMode: !day).paper
        window?.backgroundColor = paper
        if #available(macOS 12, *) { webView?.underPageBackgroundColor = paper }
    }
    private var todos: [[String: Any]] { data["todos"] as? [[String: Any]] ?? [] }
    private var birthdays: [[String: Any]] { data["birthdays"] as? [[String: Any]] ?? [] }
    private var events: [[String: Any]] { data["events"] as? [[String: Any]] ?? [] }

    private func dailyClock() -> (Int, Int) {
        let text = settings["dailyAt"] as? String ?? "09:00"
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return (9, 0) }
        return (parts[0], parts[1])
    }

    private func state() -> [String: Any] {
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
            let nextText = next.map { dayFormatter.string(from: $0) } ?? ""
            let nextLunar = next.map { lunarLabel($0) } ?? ""
            let prevText = prev.map { dayFormatter.string(from: $0) } ?? ""
            let birthYear = birthday["year"] as? Int ?? 0
            var age = 0
            if birthYear > 0, let next {
                if (birthday["calendar"] as? String ?? "solar") == "lunar" {
                    age = (chinese.dateComponents([.year], from: next).year ?? 0) - birthYear
                } else {
                    age = Calendar.current.component(.year, from: next) - birthYear
                }
            }
            item["next"] = nextText
            item["nextLunar"] = nextLunar
            item["nextAge"] = max(0, age)
            item["nextDays"] = next.map { days(now, $0) } ?? 0
            item["prev"] = prevText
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
            // The panel derives every "节点" from the raw date and milestone list, so
            // there is only one place where the two flavours get mixed.
            item["milestones"] = (event["milestones"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
            return item
        }
        return [
            "ok": true,
            "state": [
                "today": today,
                "todayLunar": lunarLabel(now),
                "now": ISO8601DateFormatter().string(from: now),
                "rev": diskStamp,
                "settings": settings,
                "desktopCard": cardSettings(),
                "highlight": highlightID,
                "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
                "todos": enrichedTodos,
                "birthdays": enrichedBirthdays,
                "events": enrichedEvents,
            ],
        ]
    }

    private func cardSettings() -> [String: Any] {
        let card = DesktopCard.shared
        return ["visible": card.isVisible, "size": card.size.rawValue, "top": card.staysOnTop,
                "locked": card.isLocked, "extraCount": card.extraCount, "rows": card.rows,
                "version": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "",
                "previewRevision": card.previewRevision, "cards": card.inventory(theme: cardTheme,
                    material: CardMaterial(rawValue: settings["cardMaterial"] as? String ?? "") ?? .solid)]
    }

    private func syncCardControls() {
        guard let webView, let raw = try? JSONSerialization.data(withJSONObject: cardSettings()),
              let json = String(data: raw, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.updateCardControls?.(\(json))", completionHandler: nil)
    }

    private func reply(_ value: [String: Any]) {
        guard let webView, let raw = try? JSONSerialization.data(withJSONObject: value),
              let text = String(data: raw, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__bridgeReply(\(text))") { _, _ in }
    }

    private func apply(_ action: String, _ payload: [String: Any]) -> String? {
        if action == "closeWindow" {
            window?.orderOut(nil)
            return nil
        }
        reloadIfChanged()
        switch action {
        case "sync":
            return nil
        case "desktopCard":
            let card = DesktopCard.shared
            if let operation = payload["operation"] as? String {
                let identifier = payload["id"] as? String ?? "primary"
                let fields = payload["fields"] as? [String: Any] ?? [:]
                if operation == "add" {
                    guard let size = CardSize(rawValue: fields["size"] as? String ?? "") else { return "组件布局无效" }
                    card.addCard(size, fields: fields)
                } else {
                    guard let target = card.find(identifier) else { return "这张组件已不存在" }
                    switch operation {
                    case "update": target.configure(fields)
                    case "remove" where target !== card: card.removeExtras(target)
                    default: return "不支持此组件操作"
                    }
                }
                card.refresh()
                return nil
            }
            if let raw = payload["size"] as? String, let size = CardSize(rawValue: raw) { card.size = size }
            if let rows = payload["rows"] as? Int { card.rows = rows }
            if let visible = payload["visible"] as? Bool, visible != card.isVisible { card.toggle() }
            if let top = payload["top"] as? Bool { card.staysOnTop = top }
            if let locked = payload["locked"] as? Bool { card.isLocked = locked }
            if let corner = payload["corner"] as? String { card.place(corner) }
            if payload["removeExtras"] as? Bool == true { card.removeExtras() }
            if let raw = payload["add"] as? String, let size = CardSize(rawValue: raw) { card.addCard(size) }
            return nil
        case "updateSettings":
            var next = settings
            if let appTheme = payload["appTheme"] as? String, ["ocean", "day"].contains(appTheme) {
                next["appTheme"] = appTheme
            }
            if let material = payload["cardMaterial"] as? String, CardMaterial(rawValue: material) != nil {
                next["cardMaterial"] = material
            }
            for key in ["cardPrivacy", "cardLunar", "cardTodos", "cardBirthdays", "cardEvents"] {
                if let flag = payload[key] as? Bool { next[key] = flag }
            }
            if let count = payload["cardSpecialCount"] as? Int { next["cardSpecialCount"] = min(6, max(0, count)) }
            if let theme = payload["cardTheme"] as? String, CardTheme(rawValue: theme) != nil {
                next["cardTheme"] = theme
            }
            if let mode = payload["widgetBirthdayMode"] as? String {
                let allowed = ["countdown", "elapsed", "date", "all"]
                next["widgetBirthdayMode"] = allowed.contains(mode) ? mode : "countdown"
            }
            if let tooltip = payload["widgetTooltip"] as? Bool { next["widgetTooltip"] = tooltip }
            if let showEvents = payload["widgetShowEvents"] as? Bool { next["widgetShowEvents"] = showEvents }
            if let showTodos = payload["widgetShowTodos"] as? Bool { next["widgetShowTodos"] = showTodos }
            if let overdueDaily = payload["overdueDaily"] as? Bool { next["overdueDaily"] = overdueDaily }
            if let notify = payload["notify"] as? Bool { next["notify"] = notify }
            if let lead = payload["leadMinutes"] as? Int { next["leadMinutes"] = min(1440, max(0, lead)) }
            if let lead = payload["birthdayLeadDays"] as? Int { next["birthdayLeadDays"] = min(30, max(0, lead)) }
            if let clock = payload["dailyAt"] as? String { next["dailyAt"] = clock }
            if let sound = payload["sound"] as? String { next["sound"] = sound }
            data["settings"] = next
        case "addTodo":
            guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return "请填写待办内容" }
            let due = (payload["due"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !due.isEmpty, parseMonthDay(String(due.prefix(10))) == nil { return "日期无效" }
            let repeatMode = normalizedRepeat(payload["repeat"] as? String)
            var list = todos
            list.append(["id": UUID().uuidString, "title": String(title.prefix(200)), "due": due, "done": false, "repeat": repeatMode, "createdAt": ISO8601DateFormatter().string(from: Date()), "doneAt": ""])
            data["todos"] = list
        case "toggleTodo":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            let done = payload["done"] as? Bool ?? true
            guard let target = todos.first(where: { ($0["id"] as? String) == id }) else { return "这条待办已不存在" }
            var list = todos
            for index in list.indices where (list[index]["id"] as? String) == id {
                list[index]["done"] = done
                list[index]["doneAt"] = done ? ISO8601DateFormatter().string(from: Date()) : ""
            }
            if done {
                let repeatMode = normalizedRepeat(target["repeat"] as? String)
                let upcoming = nextDueText(target["due"] as? String ?? "", repeatMode: repeatMode)
                if !upcoming.isEmpty {
                    list.append(["id": UUID().uuidString, "title": target["title"] ?? "", "due": upcoming, "done": false,
                                 "repeat": repeatMode, "auto": true,
                                 "createdAt": ISO8601DateFormatter().string(from: Date()), "doneAt": ""])
                }
            }
            data["todos"] = list
        case "removeTodo", "removeBirthday", "removeEvent":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            let key = action == "removeTodo" ? "todos" : action == "removeBirthday" ? "birthdays" : "events"
            data[key] = (data[key] as? [[String: Any]] ?? []).filter { ($0["id"] as? String) != id }
        case "addBirthday":
            guard let name = (payload["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return "请填写名字" }
            let month = payload["month"] as? Int ?? 0
            let day = payload["day"] as? Int ?? 0
            let year = payload["year"] as? Int ?? 0
            let calendar = payload["calendar"] as? String == "lunar" ? "lunar" : "solar"
            guard month >= 1, month <= 12, day >= 1, day <= (calendar == "lunar" ? 30 : 31) else { return "日期无效" }
            var list = birthdays
            list.append(["id": UUID().uuidString, "name": String(name.prefix(80)), "calendar": calendar, "month": month, "day": day, "year": (year >= 1900 && year <= 2100) ? year : 0, "leap": calendar == "lunar" && (payload["leap"] as? Bool ?? false), "createdAt": ISO8601DateFormatter().string(from: Date())])
            data["birthdays"] = list
        case "addEvent":
            guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return "请填写名称" }
            guard let text = payload["date"] as? String, let date = parseMonthDay(String(text.prefix(10))) else { return "日期无效" }
            var list = events
            list.append(["id": UUID().uuidString, "title": String(title.prefix(120)), "date": dayFormatter.string(from: date), "repeat": payload["repeat"] as? String == "yearly" ? "yearly" : "none", "milestones": normalizedMilestones(payload["milestones"]), "createdAt": ISO8601DateFormatter().string(from: Date())])
            data["events"] = list
        case "updateTodo":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return "请填写待办内容" }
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
        case "updateBirthday":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            guard let name = (payload["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return "请填写名字" }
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
        case "updateEvent":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            guard let title = (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return "请填写名称" }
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
        case "snoozeTodo":
            guard let id = payload["id"] as? String else { return "缺少 id" }
            guard let target = todos.first(where: { ($0["id"] as? String) == id }) else { return "这条待办已不存在" }
            let mode = payload["mode"] as? String ?? "hour"
            let due = target["due"] as? String ?? ""
            let timed = due.count > 10
            let now = Date()
            var next: Date
            var allDay = false
            if mode == "hour" {
                next = now.addingTimeInterval(3600)
            } else {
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
            }
            let text = allDay ? dayFormatter.string(from: next) : minuteFormatter.string(from: next)
            data["todos"] = todos.map { todo -> [String: Any] in
                guard (todo["id"] as? String) == id else { return todo }
                var item = todo
                item["due"] = text
                return item
            }
            clearFired(prefix: "t:\(id):")
        case "clearDone":
            data["todos"] = todos.filter { !($0["done"] as? Bool ?? false) }
        case "exportData":
            let panel = NSSavePanel()
            panel.nameFieldStringValue = "todo-birthday-\(dayFormatter.string(from: Date())).json"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            guard let raw = try? JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]) else { return "导出失败" }
            do { try raw.write(to: url, options: .atomic) } catch { return "导出失败：\(error.localizedDescription)" }
            return nil
        case "importData":
            let panel = NSOpenPanel()
            panel.allowsMultipleSelection = false
            panel.canChooseDirectories = false
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            guard let raw = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return "这个文件不是有效的 JSON" }
            guard object["todos"] != nil || object["birthdays"] != nil || object["events"] != nil else { return "文件里没有待办、生日或纪念日" }
            // Keep a copy of the current file before replacing it.
            let dir = dataDirectory.appendingPathComponent("backups", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try? FileManager.default.copyItem(at: dataURL, to: dir.appendingPathComponent("data-before-import-\(Int(Date().timeIntervalSince1970)).json"))
            data = object
            data["todos"] = data["todos"] as? [[String: Any]] ?? []
            data["birthdays"] = data["birthdays"] as? [[String: Any]] ?? []
            data["events"] = data["events"] as? [[String: Any]] ?? []
            data["fired"] = data["fired"] as? [String: Double] ?? [:]
            if data["settings"] as? [String: Any] == nil { data["settings"] = [:] }
            return nil
        case "openDataFolder":
            NSWorkspace.shared.open(dataDirectory)
            return nil
        case "openRepo":
            if let url = URL(string: "https://github.com/cykx-ok/calendar_helper") { NSWorkspace.shared.open(url) }
            return nil
        default:
            return "未知操作"
        }
        save()
        applyAppearance()
        DesktopCard.shared.refresh()
        return nil
    }

    // MARK: reminders

    private func checkReminders() {
        reloadIfChanged()
        guard settings["notify"] as? Bool != false else { return }
        let now = Date()
        let clock = dailyClock()
        let lead = settings["leadMinutes"] as? Int ?? 30
        let birthdayLead = settings["birthdayLeadDays"] as? Int ?? 1
        let sound = settings["sound"] as? String ?? "Glass"
        var fired = data["fired"] as? [String: Double] ?? [:]
        let firedBefore = fired.count
        var messages: [(title: String, body: String, target: String)] = []
        for todo in todos where !(todo["done"] as? Bool ?? false) {
            let due = todo["due"] as? String ?? ""
            guard !due.isEmpty else { continue }
            var at: Date?
            if due.count > 10, let date = minuteFormatter.date(from: due) {
                at = date.addingTimeInterval(TimeInterval(-lead * 60))
            } else if let date = dayFormatter.date(from: due) {
                at = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: date)
            }
            guard let remindAt = at else { continue }
            let key = "t:\((todo["id"] as? String) ?? ""):\(due)"
            if fired[key] != nil { continue }
            let age = now.timeIntervalSince(remindAt)
            if age < 0 || age > 86400 { continue }
            fired[key] = now.timeIntervalSince1970
            messages.append((title: "待办提醒", body: "\((todo["title"] as? String) ?? "") · \(due)", target: (todo["id"] as? String) ?? ""))
        }
        // Anything still unticked gets one digest a day instead of going quiet.
        if settings["overdueDaily"] as? Bool != false {
            let digestAt = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: now) ?? now
            let digestAge = now.timeIntervalSince(digestAt)
            let key = "o:\(dayFormatter.string(from: now))"
            if digestAge >= 0, digestAge <= 86400, fired[key] == nil {
                let overdue = todos.compactMap { todo -> (String, Int)? in
                    guard !(todo["done"] as? Bool ?? false) else { return nil }
                    let due = todo["due"] as? String ?? ""
                    guard !due.isEmpty else { return nil }
                    let date = due.count > 10 ? minuteFormatter.date(from: due) : dayFormatter.date(from: due)
                    guard let date else { return nil }
                    let diff = days(date, now)
                    guard diff >= 1 else { return nil }
                    return ((todo["title"] as? String) ?? "", diff)
                }.sorted { $0.1 > $1.1 }
                if !overdue.isEmpty {
                    let names = overdue.prefix(3).map { "\($0.0)（\($0.1) 天）" }.joined(separator: "、")
                    let more = overdue.count > 3 ? " 等 \(overdue.count) 项" : ""
                    fired[key] = now.timeIntervalSince1970
                    messages.append((title: "待办逾期", body: names + more, target: ""))
                }
            }
        }
        for birthday in birthdays {
            guard let next = birthdayNext(birthday, from: now) else { continue }
            let at = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: next) ?? next
            let dateKey = dayFormatter.string(from: next)
            let name = (birthday["name"] as? String) ?? ""
            var items: [(kind: String, offset: Int)] = [(kind: "day", offset: 0)]
            if birthdayLead > 0 { items.append((kind: "lead", offset: birthdayLead)) }
            for item in items {
                let key = "b:\((birthday["id"] as? String) ?? ""):\(dateKey):\(item.kind)"
                if fired[key] != nil { continue }
                let remind = at.addingTimeInterval(TimeInterval(-item.offset * 86400))
                let age = now.timeIntervalSince(remind)
                if age < 0 || age > 86400 { continue }
                fired[key] = now.timeIntervalSince1970
                let month = Calendar.current.component(.month, from: next)
                let day = Calendar.current.component(.day, from: next)
                messages.append((title: "生日提醒", body: item.kind == "day"
                    ? "\(name) · 今天生日 🎂"
                    : "\(name) 的生日还有 \(item.offset) 天（\(month) 月 \(day) 日）", target: (birthday["id"] as? String) ?? ""))
            }
        }
        for event in events {
            guard let next = eventNext(event, from: now) else { continue }
            let at = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: next) ?? next
            let dateKey = dayFormatter.string(from: next)
            let title = (event["title"] as? String) ?? ""
            let years: Int
            if let base = parseMonthDay(event["date"] as? String ?? ""), (event["repeat"] as? String ?? "none") == "yearly" {
                years = Calendar.current.component(.year, from: next) - Calendar.current.component(.year, from: base)
            } else {
                years = 0
            }
            let milestones = (event["milestones"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
            if let base = parseMonthDay(event["date"] as? String ?? "") {
                // A leftover 365-day node can land on the 1st anniversary. The
                // calendar announcement owns that date, so the day node stays quiet.
                var announcedDates: Set<String> = [dayFormatter.string(from: base)]
                if (event["repeat"] as? String ?? "none") == "yearly" {
                    let currentYear = Calendar.current.component(.year, from: now)
                    for target in [currentYear - 1, currentYear, currentYear + 1] {
                        let month = Calendar.current.component(.month, from: base)
                        let day = min(Calendar.current.component(.day, from: base), daysInMonth(target, month))
                        if let occurrence = Calendar.current.date(from: DateComponents(year: target, month: month, day: day)) {
                            announcedDates.insert(dayFormatter.string(from: occurrence))
                        }
                    }
                }
                for milestone in milestones where milestone > 0 {
                    guard let date = Calendar.current.date(byAdding: .day, value: milestone, to: base) else { continue }
                    let at = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: date) ?? date
                    if announcedDates.contains(dayFormatter.string(from: at)) { continue }
                    let key = "m:\((event["id"] as? String) ?? ""):\(milestone)"
                    if fired[key] != nil { continue }
                    let age = now.timeIntervalSince(at)
                    if age < 0 || age > 86400 { continue }
                    fired[key] = now.timeIntervalSince1970
                    messages.append((title: "纪念日提醒", body: "今天是「\(title)」的第 \(milestone) 天", target: (event["id"] as? String) ?? ""))
                }
            }
            var items: [(kind: String, offset: Int)] = [(kind: "day", offset: 0)]
            if birthdayLead > 0, (event["repeat"] as? String ?? "none") == "yearly" { items.append((kind: "lead", offset: birthdayLead)) }
            for item in items {
                let key = "e:\((event["id"] as? String) ?? ""):\(dateKey):\(item.kind)"
                if fired[key] != nil { continue }
                let remind = at.addingTimeInterval(TimeInterval(-item.offset * 86400))
                let age = now.timeIntervalSince(remind)
                if age < 0 || age > 86400 { continue }
                fired[key] = now.timeIntervalSince1970
                messages.append((title: "纪念日提醒", body: item.kind == "day"
                    ? (years > 0 ? "今天是 \(title) 的 \(years) 周年 🎉" : "今天是 \(title) 🎉")
                    : "\(title) 还有 \(item.offset) 天", target: (event["id"] as? String) ?? ""))
            }
        }
        let pruned = fired.filter { now.timeIntervalSince1970 - $0.value < 60 * 86400 }
        if pruned.count != fired.count || fired.count != firedBefore {
            data["fired"] = pruned
            save()
        }
        for message in messages { notify(title: message.title, body: message.body, sound: sound, target: message.target) }
    }

    private func notify(title: String, body: String, sound: String, target: String) {
        if canNotify {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            content.userInfo = ["target": target]
            let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request) { [weak self] error in
                guard error != nil else { return }
                self?.scriptNotify(title: title, body: body, sound: sound)
            }
            return
        }
        scriptNotify(title: title, body: body, sound: sound)
    }

    private func scriptNotify(title: String, body: String, sound: String) {
        let safe = { (text: String) in text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: " ") }
        var script = "display notification \"\(safe(body))\" with title \"\(safe(title))\""
        if !sound.isEmpty { script += " sound name \"\(safe(sound))\"" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        try? process.run()
    }

    // MARK: notification delegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let target = response.notification.request.content.userInfo["target"] as? String ?? ""
        DispatchQueue.main.async {
            self.highlightID = target
            self.openWindow()
        }
        completionHandler()
    }

    // MARK: menu

    func menuNeedsUpdate(_ menu: NSMenu) { reloadIfChanged(); rebuild(menu) }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let now = Date()
        let open = sortedTodos(todos.filter { !($0["done"] as? Bool ?? false) })
        let today = dayFormatter.string(from: now)
        let dueToday = open.filter { (($0["due"] as? String) ?? "").prefix(10) == today }
        menu.addItem(disabled("\(Calendar.current.component(.month, from: now)) 月 \(Calendar.current.component(.day, from: now)) 日 · 农历\(lunarLabel(now))"))
        let overdueCount = open.filter { todo in
            let due = todo["due"] as? String ?? ""
            guard !due.isEmpty else { return false }
            let date = due.count > 10 ? minuteFormatter.date(from: due) : dayFormatter.date(from: due)
            guard let date else { return false }
            return due.count > 10 ? date < now : date < startOfDay(now)
        }.count
        menu.addItem(disabled("待办 \(open.count) 项" + (overdueCount > 0 ? " · 逾期 \(overdueCount)" : "") + " · 今天 \(dueToday.count) 项"))
        menu.addItem(NSMenuItem.separator())
        for todo in open.prefix(6) {
            let label = (todo["label"] as? String) ?? ""
            let title = (todo["title"] as? String) ?? ""
            let date = todoDateLabel(todo, now: now)
            let item = actionable("○ \(title) · \(date)\(label.isEmpty ? "" : " · \(label)")", #selector(toggleTodo(_:)))
            item.representedObject = todo["id"] as? String
            item.toolTip = todoTip(todo, now: now)
            menu.addItem(item)
        }
        if open.isEmpty { menu.addItem(disabled("没有未完成待办")) }
        if open.count > 6 { menu.addItem(actionable("查看全部 \(open.count) 项待办…", #selector(openWindow))) }
        let doneCount = todos.filter { $0["done"] as? Bool ?? false }.count
        if doneCount > 0 {
            let clear = actionable("清除已完成（\(doneCount)）", #selector(clearDoneItems))
            clear.toolTip = "删除所有已勾选的待办"
            menu.addItem(clear)
        }
        let upcomingBirthdays = birthdays.compactMap { birthday -> (entry: [String: Any], name: String, next: Date)? in
            guard let next = birthdayNext(birthday, from: now) else { return nil }
            return (birthday, (birthday["name"] as? String) ?? "", next)
        }.sorted { $0.next < $1.next }.prefix(3)
        if !upcomingBirthdays.isEmpty {
            menu.addItem(NSMenuItem.separator())
            for entry in upcomingBirthdays {
                let diff = days(now, entry.next)
                let item = actionable("🎂 \(entry.name) · \(diff == 0 ? "今天" : "\(diff) 天后")", #selector(openWindow))
                item.toolTip = birthdayTip(entry.entry, now: now)
                menu.addItem(item)
            }
        }
        let upcomingEvents = events.compactMap { event -> (event: [String: Any], next: Date)? in
            guard let next = eventNext(event, from: now) else { return nil }
            return (event, next)
        }.sorted { $0.next < $1.next }.prefix(3)
        if !upcomingEvents.isEmpty {
            menu.addItem(NSMenuItem.separator())
            for entry in upcomingEvents {
                let name = (entry.event["title"] as? String) ?? ""
                let base = parseMonthDay(entry.event["date"] as? String ?? "")
                let total = base.map { max(0, days($0, now)) } ?? 0
                let diff = days(now, entry.next)
                let title: String
                if (entry.event["repeat"] as? String) != "yearly", let base, base < startOfDay(now) {
                    title = "📅 \(name) · 已过 \(elapsedText(from: base, to: now))"
                } else {
                    let when = diff == 0 ? "今天" : "还有 \(diff) 天"
                    title = "📅 \(name) · \(when) · 已过 \(total) 天"
                }
                let item = actionable(title, #selector(openWindow))
                item.toolTip = eventTip(entry.event, now: now)
                menu.addItem(item)
            }
        }
        menu.addItem(NSMenuItem.separator())
        menu.addItem(actionable("打开菜鱼日历小助手", #selector(openWindow)))
        menu.addItem(actionable("查看今日待办", #selector(openTodayFromMenu)))
        menu.addItem(actionable("快速添加待办…", #selector(addFromMenu)))
        let card = actionable("显示桌面组件", #selector(toggleDesktopCard))
        card.state = DesktopCard.shared.isVisible ? .on : .off
        card.toolTip = "贴在桌面上的那张日历卡；再点一下收起"
        menu.addItem(card)
        let options = NSMenu()
        let front = actionable("始终置顶", #selector(pickCardLayer(_:)))
        front.representedObject = "front"
        front.state = DesktopCard.shared.staysOnTop ? .on : .off
        options.addItem(front)
        let back = actionable("贴在桌面", #selector(pickCardLayer(_:)))
        back.representedObject = "back"
        back.toolTip = "贴着桌面、被所有窗口盖住；按 F11 或「显示桌面」才看得到"
        back.state = DesktopCard.shared.staysOnTop ? .off : .on
        options.addItem(back)
        options.addItem(.separator())
        for option in CardSize.allCases {
            let item = actionable(option.title, #selector(pickCardSize(_:)))
            item.representedObject = option.rawValue
            item.state = DesktopCard.shared.size == option ? .on : .off
            options.addItem(item)
        }
        let sizeItem = NSMenuItem(title: "组件样式", action: nil, keyEquivalent: "")
        sizeItem.submenu = options
        menu.addItem(sizeItem)
        menu.addItem(actionable("打开数据文件夹", #selector(openDataFolder)))
        menu.addItem(actionable("刷新", #selector(refreshMenu)))
        let login = actionable("登录时启动", #selector(toggleLogin))
        login.state = FileManager.default.fileExists(atPath: loginPlistURL.path) ? .on : .off
        menu.addItem(login)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(actionable("退出", #selector(quit)))
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func actionable(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    @objc private func toggleTodo(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        _ = apply("toggleTodo", ["id": id, "done": true])
        statusItem.menu?.update()
        reply(state())
    }

    @objc private func refreshMenu() { statusItem.menu?.update() }

    @objc private func pickCardLayer(_ sender: NSMenuItem) {
        let front = (sender.representedObject as? String) != "back"
        DesktopCard.shared.staysOnTop = front
        syncCardControls()
        statusItem.menu?.update()
    }

    @objc private func toggleDesktopCard() {
        DesktopCard.shared.toggle()
        syncCardControls()
        statusItem.menu?.update()
    }

    @objc private func pickCardSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let picked = CardSize(rawValue: raw) else { return }
        DesktopCard.shared.size = picked
        syncCardControls()
        statusItem.menu?.update()
    }

    /// 桌面卡片点一下：把面板窗口叫出来。
    func revealFromDesktopCard() {
        openWindow()
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 点卡片上的某一条：打开面板并定位、闪一下那条记录。
    func revealCardItem(_ item: CardItem) {
        if !item.id.isEmpty { highlightID = item.id }
        revealFromDesktopCard()
    }

    func revealCardDate(_ value: String) {
        pendingCardDate = value
        revealFromDesktopCard()
        sendCardDate()
    }

    private func sendCardDate() {
        guard let value = pendingCardDate, let webView,
              let encoded = try? JSONEncoder().encode(value), let argument = String(data: encoded, encoding: .utf8) else { return }
        webView.evaluateJavaScript("typeof window.__openCardDate === 'function' && window.__openCardDate(\(argument))") { [weak self] result, _ in
            if result as? Bool == true, self?.pendingCardDate == value { self?.pendingCardDate = nil }
        }
    }

    func setCardTheme(_ theme: CardTheme) {
        _ = apply("updateSettings", ["cardTheme": theme.rawValue])
        reply(state())
    }

    func completeFromCard(_ id: String) {
        reloadIfChanged()
        guard settings["cardPrivacy"] as? Bool != true, settings["cardTodos"] as? Bool != false,
              todos.contains(where: { $0["id"] as? String == id && $0["done"] as? Bool != true }) else { return }
        _ = apply("toggleTodo", ["id": id, "done": true])
        statusItem.menu?.update()
        reply(state())
    }

    func quickAddFromCard(_ value: String? = nil) {
        addQuickTodo(value, fromCard: true)
    }

    @objc private func openTodayFromMenu() { revealCardDate(dayFormatter.string(from: Date())) }

    @objc private func addFromMenu() { addQuickTodo(nil, fromCard: false) }

    private func addQuickTodo(_ value: String?, fromCard: Bool) {
        reloadIfChanged()
        if fromCard && (settings["cardPrivacy"] as? Bool == true || settings["cardTodos"] as? Bool == false) { return }
        let due = value.flatMap(parseMonthDay) ?? Date()
        let alert = NSAlert()
        alert.messageText = "快速添加待办"
        let panel = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 104))
        let field = NSTextField(frame: NSRect(x: 0, y: 74, width: 320, height: 26))
        field.placeholderString = "想完成什么？"
        field.setAccessibilityLabel("待办内容")
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 40, width: 174, height: 26))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        picker.dateValue = due
        picker.setAccessibilityLabel("待办日期")
        let timePicker = NSDatePicker(frame: NSRect(x: 184, y: 6, width: 136, height: 26))
        timePicker.datePickerStyle = .textFieldAndStepper
        timePicker.datePickerElements = .hourMinute
        var defaultTime = Calendar.current.dateComponents([.year, .month, .day], from: due)
        defaultTime.hour = 9
        defaultTime.minute = 0
        timePicker.dateValue = Calendar.current.date(from: defaultTime) ?? due
        timePicker.isEnabled = false
        timePicker.setAccessibilityLabel("待办时间")
        let timeToggle = NSButton(checkboxWithTitle: "指定时间", target: nil, action: nil)
        timeToggle.frame = NSRect(x: 0, y: 6, width: 112, height: 24)
        timeToggle.setAccessibilityLabel("指定待办时间")
        quickAddTimeToggle = QuickAddTimeToggle(picker: timePicker)
        timeToggle.target = quickAddTimeToggle
        timeToggle.action = #selector(QuickAddTimeToggle.toggle(_:))
        let repeatMenu = NSPopUpButton(frame: NSRect(x: 184, y: 40, width: 136, height: 26), pullsDown: false)
        repeatMenu.addItems(withTitles: ["单次", "每周重复", "每月重复"])
        repeatMenu.setAccessibilityLabel("重复周期")
        panel.addSubview(field)
        panel.addSubview(picker)
        panel.addSubview(timeToggle)
        panel.addSubview(timePicker)
        panel.addSubview(repeatMenu)
        alert.accessoryView = panel
        alert.addButton(withTitle: "添加")
        alert.addButton(withTitle: "添加并继续")
        alert.addButton(withTitle: "取消").keyEquivalent = "\u{1b}"
        alert.window.appearance = NSAppearance(named: settings["appTheme"] as? String == "day" ? .aqua : .darkAqua)
        alert.window.initialFirstResponder = field
        NSApp.activate(ignoringOtherApps: true)
        while true {
            let response = alert.runModal()
            guard response == .alertFirstButtonReturn || response == .alertSecondButtonReturn else { return }
            let title = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, title.count <= 200 else {
                alert.informativeText = title.isEmpty ? "请填写待办内容" : "内容不能超过 200 个字符"
                continue
            }
            let mode = ["none", "weekly", "monthly"][max(0, repeatMenu.indexOfSelectedItem)]
            let dueValue: String
            if timeToggle.state == .on {
                var components = Calendar.current.dateComponents([.year, .month, .day], from: picker.dateValue)
                let time = Calendar.current.dateComponents([.hour, .minute], from: timePicker.dateValue)
                components.hour = time.hour
                components.minute = time.minute
                guard let timedDue = Calendar.current.date(from: components),
                      Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: timedDue) == components else {
                    alert.informativeText = "这个日期没有所选时间，请换一个时刻"
                    continue
                }
                dueValue = minuteFormatter.string(from: timedDue)
            } else {
                dueValue = dayFormatter.string(from: picker.dateValue)
            }
            if let error = apply("addTodo", ["title": title, "due": dueValue, "repeat": mode]) {
                alert.informativeText = error
                continue
            }
            statusItem.menu?.update()
            reply(state())
            guard response == .alertSecondButtonReturn else { return }
            field.stringValue = ""
            alert.informativeText = "已添加，可继续输入下一条"
            alert.window.makeFirstResponder(field)
        }
    }

    private func todoDetailText(_ todo: [String: Any]) -> String {
        var parts: [String] = []
        let dueValue = todo["due"] as? String ?? ""
        if let due = todoDueDate(todo) {
            let calendar = Calendar.current
            var text = "截止 \(calendar.component(.month, from: due)) 月 \(calendar.component(.day, from: due)) 日"
            if dueValue.count > 10 {
                text += String(format: " %02d:%02d", calendar.component(.hour, from: due), calendar.component(.minute, from: due))
            }
            parts.append(text)
        } else {
            parts.append("无日期")
        }
        switch todo["repeat"] as? String ?? "none" {
        case "weekly": parts.append("每周重复")
        case "monthly": parts.append("每月重复")
        default: break
        }
        if todo["priority"] as? String == "high" { parts.append("高优先级") }
        return parts.joined(separator: " · ")
    }

    private func birthdayDetailText(_ item: [String: Any]) -> String {
        let calendar = item["calendar"] as? String ?? "solar"
        let monthValue = max(1, min(12, item["month"] as? Int ?? 1))
        let dayValue = max(1, min(31, item["day"] as? Int ?? 1))
        if calendar == "lunar" {
            let monthName = lunarMonths[monthValue - 1]
            let dayName = lunarDays[max(0, min(29, dayValue - 1))]
            return "农历\(monthName)\(dayName) · 每年重复"
        }
        return "公历 \(monthValue) 月 \(dayValue) 日 · 每年重复"
    }

    private func eventDetailText(_ item: [String: Any]) -> String {
        var parts: [String] = []
        if let base = parseMonthDay(item["date"] as? String ?? "") {
            let calendar = Calendar.current
            parts.append("起始 \(calendar.component(.year, from: base)) 年 \(calendar.component(.month, from: base)) 月 \(calendar.component(.day, from: base)) 日")
        }
        if item["yearly"] as? Bool == true || (item["repeat"] as? String ?? "none") == "yearly" {
            if let years = item["years"] as? Int, years > 0 { parts.append("\(years) 周年") } else { parts.append("每年重复") }
        } else if let since = (item["sinceDays"] as? Int) ?? (item["elapsedDays"] as? Int), since > 0 {
            parts.append("已过 \(since) 天")
        }
        return parts.joined(separator: " · ")
    }

    func populateCardMonth(_ content: inout CardContent, at page: Date) {
        let now = Date()
        let calendar = Calendar.current
        let names = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        content.weekday = names[(calendar.component(.weekday, from: now) + 5) % 7]
        content.day = "\(calendar.component(.day, from: now))"
        content.monthNumber = calendar.component(.month, from: page)
        content.month = "\(content.monthNumber) 月"
        content.currentMonth = calendar.isDate(now, equalTo: page, toGranularity: .month)
        content.lunar = settings["cardLunar"] as? Bool == false ? "" : lunarLabel(now)
        content.marks = [:]
        content.dayLabels = [:]
        content.dayItems = [:]
        if let interval = calendar.dateInterval(of: .month, for: page) {
            content.firstColumn = (calendar.component(.weekday, from: interval.start) + 5) % 7
            content.dayCount = calendar.range(of: .day, in: .month, for: page)?.count ?? 0
            content.year = calendar.component(.year, from: page)
            if settings["cardLunar"] as? Bool != false {
                for offset in 0..<content.dayCount {
                    guard let date = calendar.date(byAdding: .day, value: offset, to: interval.start),
                          let parts = lunarParts(date) else { continue }
                    content.dayLabels[offset + 1] = parts.day == 1
                        ? (parts.leap ? "闰" : "") + lunarMonths[parts.month - 1] : lunarDays[parts.day - 1]
                }
            }
            let today = calendar.startOfDay(for: now)
            func relativeTrailing(_ date: Date) -> String {
                let diff = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: date)).day ?? 0
                if diff == 0 { return "今天" }
                if diff > 0 { return "\(diff) 天后" }
                return ""
            }
            func record(_ date: Date?, _ kind: CardMark, title: String, trailing: String, detail: String) {
                guard let date, date >= interval.start, date < interval.end else { return }
                let day = calendar.component(.day, from: date)
                content.marks[day, default: []].insert(kind)
                var entry = CardItem()
                entry.title = title
                entry.trailing = trailing
                entry.kind = kind.rawValue
                entry.detail = detail
                content.dayItems[day, default: []].append(entry)
            }
            if !content.privateMode {
                if settings["cardTodos"] as? Bool != false {
                    for todo in todos where todo["done"] as? Bool != true {
                        guard let due = todoDueDate(todo) else { continue }
                        let diff = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: due)).day ?? 0
                        let timed = (todo["due"] as? String ?? "").count > 10
                        let clock = timed ? String(format: " %02d:%02d", calendar.component(.hour, from: due), calendar.component(.minute, from: due)) : ""
                        let trailing: String
                        if diff < 0 { trailing = "逾期 \(-diff) 天" }
                        else if diff == 0 { trailing = "今天\(clock)" }
                        else { trailing = "\(diff) 天后" }
                        record(due, .todo, title: todo["title"] as? String ?? "", trailing: trailing, detail: todoDetailText(todo))
                    }
                }
                if settings["cardBirthdays"] as? Bool != false {
                    for birthday in birthdays {
                        guard let next = birthdayNext(birthday, from: interval.start) else { continue }
                        let name = birthday["name"] as? String ?? ""
                        let year = birthday["year"] as? Int ?? 0
                        let age = year > 0 ? max(0, calendar.component(.year, from: next) - year) : 0
                        record(next, .birthday, title: age > 0 ? "\(name) \(age) 岁" : name,
                               trailing: relativeTrailing(next), detail: birthdayDetailText(birthday))
                    }
                }
                if settings["cardEvents"] as? Bool != false {
                    for event in events {
                        let title = event["title"] as? String ?? ""
                        if let next = eventNext(event, from: interval.start) {
                            record(next, .event, title: title, trailing: relativeTrailing(next), detail: eventDetailText(event))
                        }
                        if let base = parseMonthDay(event["date"] as? String ?? "") {
                            for offset in normalizedMilestones(event["milestones"]) {
                                record(calendar.date(byAdding: .day, value: offset, to: base), .event,
                                       title: "\(title) 第 \(offset) 天", trailing: "", detail: eventDetailText(event))
                            }
                        }
                    }
                }
            }
        }
    }

    func desktopCardSnapshot() -> CardContent {
        reloadIfChanged()
        var content = CardContent()
        let options = settings
        content.theme = cardTheme
        content.material = CardMaterial(rawValue: options["cardMaterial"] as? String ?? "") ?? .solid
        let privacy = options["cardPrivacy"] as? Bool == true
        content.privateMode = privacy
        let showTodos = options["cardTodos"] as? Bool != false
        let showBirthdays = options["cardBirthdays"] as? Bool != false
        let showEvents = options["cardEvents"] as? Bool != false
        content.canAdd = showTodos && !privacy
        content.visibleKinds = Set([showTodos ? CardMark.todo : nil, showBirthdays ? .birthday : nil, showEvents ? .event : nil].compactMap { $0 })
        let now = Date()
        populateCardMonth(&content, at: now)
        if privacy {
            content.summary = "内容已隐藏"
            content.next = "隐私模式"
            return content
        }

        let raw = state()["state"] as? [String: Any] ?? [:]
        let todos = (raw["todos"] as? [[String: Any]]) ?? []
        let open = showTodos ? todos.filter { !($0["done"] as? Bool ?? false) } : []
        let late = open.filter { ($0["tone"] as? String ?? "") == "late" }
        struct Special {
            let kind: String
            let id: String
            let title: String
            let trailing: String
            let date: String
            let order: Int
            let detail: String
        }
        var specials: [Special] = []
        for item in (raw["birthdays"] as? [[String: Any]]) ?? [] where showBirthdays {
            guard let days = item["nextDays"] as? Int, days >= 0,
                  let name = item["name"] as? String, !name.isEmpty else { continue }
            let age = item["nextAge"] as? Int ?? 0
            specials.append(Special(kind: "birthday", id: item["id"] as? String ?? "",
                                    title: age > 0 ? "\(name) \(age) 岁" : name,
                                    trailing: days == 0 ? "今天" : "\(days) 天后",
                                    date: birthdayNext(item, from: now).map { compactDate($0, now: now) } ?? "",
                                    order: days, detail: birthdayDetailText(item)))
        }
        for item in (raw["events"] as? [[String: Any]]) ?? [] where showEvents {
            guard let title = item["title"] as? String, !title.isEmpty else { continue }
            var best: (Int, String)?
            func consider(_ left: Int, _ name: String) {
                guard left >= 0 else { return }
                if let current = best, current.0 <= left { return }
                best = (left, name)
            }
            if let days = item["nextDays"] as? Int, item["next"] as? String != "" {
                consider(days, title)
            }
            if let base = parseMonthDay(item["date"] as? String ?? "") {
                for offset in normalizedMilestones(item["milestones"]) {
                    consider(offset - days(base, now), "\(title) 第 \(offset) 天")
                }
                // 今天正好是纪念日的日子：就算下一年还有很远，也把它排到最前面
                let calendar = Calendar.current
                if calendar.component(.month, from: base) == calendar.component(.month, from: now),
                   calendar.component(.day, from: base) == calendar.component(.day, from: now),
                   let since = (item["sinceDays"] as? Int) ?? (item["elapsedDays"] as? Int), since > 0 {
                    best = (0, title)
                }
            }
            if let best {
                let when = Calendar.current.date(byAdding: .day, value: best.0, to: now) ?? now
                specials.append(Special(kind: "event", id: item["id"] as? String ?? "", title: best.1,
                                        trailing: best.0 == 0 ? "今天" : "\(best.0) 天后",
                                        date: compactDate(when, now: now),
                                        order: best.0, detail: eventDetailText(item)))
            } else if let since = (item["sinceDays"] as? Int) ?? (item["elapsedDays"] as? Int), since > 0 {
                specials.append(Special(kind: "event", id: item["id"] as? String ?? "", title: title,
                                        trailing: "已 \(since) 天",
                                        date: parseMonthDay(item["date"] as? String ?? "").map { compactDate($0, now: now) } ?? "",
                                        order: 100000, detail: eventDetailText(item)))
            }
        }
        // 三种来源统一成一条时间线：离今天越近越靠上，逾期的待办排最前。
        // 每张卡自己勾选「显示哪些」，三个都勾就是汇总卡，只勾一个就是单内容卡。
        let ordered = late + open.filter { ($0["tone"] as? String ?? "") != "late" }
        var all: [CardItem] = []
        for special in specials {
            var item = CardItem()
            item.kind = special.kind
            item.id = special.id
            item.title = special.title
            item.trailing = special.trailing
            item.date = special.date
            item.order = special.order
            item.detail = special.detail
            all.append(item)
        }
        for todo in ordered {
            var item = CardItem()
            item.id = todo["id"] as? String ?? ""
            item.title = todo["title"] as? String ?? ""
            item.kind = "todo"
            item.late = (todo["tone"] as? String ?? "") == "late"
            var trailing = todo["label"] as? String ?? ""
            if trailing.isEmpty { trailing = "无日期" }
            item.trailing = trailing
            item.date = todoDueDate(todo).map { compactDate($0, now: now) } ?? ""
            item.detail = todoDetailText(todo)
            item.order = todoDueDate(todo).map { days(now, $0) } ?? 9997
            if item.late && item.order >= 0 { item.order = -1 }
            all.append(item)
        }
        all.sort {
            if $0.order != $1.order { return $0.order < $1.order }
            if ($0.kind == "todo") != ($1.kind == "todo") { return $0.kind != "todo" }
            return ($0.title, $0.id) < ($1.title, $1.id)
        }

        // 汇总卡先说清这张卡在讲什么，再列内容（和 Android 的标签行对齐）。
        let birthdayCount = specials.filter { $0.kind == "birthday" }.count
        let eventCount = specials.filter { $0.kind == "event" }.count
        content.all = all
        content.counts = ["birthday": birthdayCount, "event": eventCount, "todo": open.count]
        content.emptyText = ["todo": "没有待办，点 + 添加",
                             "birthday": "还没有记生日",
                             "event": "还没有记纪念日"]
        return content
    }

    @objc private func openDataFolder() {
        NSWorkspace.shared.open(dataDirectory)
    }

    @objc private func clearDoneItems() {
        reloadIfChanged()
        let count = todos.filter { $0["done"] as? Bool == true }.count
        guard count > 0 else { return }
        let alert = NSAlert()
        alert.messageText = "清除 \(count) 条已完成的待办？"
        alert.informativeText = "未完成的待办不受影响。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "清除")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        _ = apply("clearDone", [:])
        statusItem.menu?.update()
        reply(state())
    }

    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: window

    @objc private func openWindow() {
        UserDefaults.standard.set(true, forKey: "didPresentCalendar")
        if window == nil { makeWindow() }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        reply(state())
        highlightID = ""
    }

    private func makeWindow() {
        let controller = WKUserContentController()
        controller.add(self, name: "api")
        let configuration = WKWebViewConfiguration()
        configuration.userContentController = controller
        let web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        web.uiDelegate = self
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 880, height: 740), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "菜鱼日历小助手"
        window.contentMinSize = NSSize(width: 390, height: 400)
        window.titlebarSeparatorStyle = .none
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.center()
        window.setFrameAutosaveName("CalendarHelper.Main")
        self.window = window
        self.webView = web
        applyAppearance()
        if let html = Bundle.main.url(forResource: "ui", withExtension: "html") {
            web.loadFileURL(html, allowingReadAccessTo: html.deletingLastPathComponent())
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        reply(state())
        sendCardDate()
    }

    // MARK: dialogs (WKWebView ignores alert/confirm without a UI delegate)

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "菜鱼日历小助手"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
        completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "菜鱼日历小助手"
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "api", let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        let payload = body["payload"] as? [String: Any] ?? [:]
        if action == "workspacePreview" {
            guard let request = payload["requestId"] as? Int, let webView else { return }
            let fields = payload["fields"] as? [String: Any] ?? [:]
            let card = DesktopCard.shared.find(payload["id"] as? String ?? "") ?? DesktopCard.shared
            let size = CardSize(rawValue: fields["size"] as? String ?? "") ?? card.size
            let rows = min(9, max(3, fields["rows"] as? Int ?? card.rows))
            let image = CardView.preview(card.previewContent(desktopCardSnapshot(), fields: fields),
                                         size: size, appearance: NSApp.effectiveAppearance, rows: rows)
            let source = image.map { "data:image/png;base64," + $0.base64EncodedString() } ?? ""
            webView.evaluateJavaScript("window.__workspacePreview(\(request), '\(source)')", completionHandler: nil)
            return
        }
        if action == "previewCard" {
            guard let request = payload["requestId"] as? Int, let webView else { return }
            let size = CardSize(rawValue: payload["size"] as? String ?? "") ?? .small
            let card = DesktopCard.shared
            let image = CardView.preview(card.previewContent(desktopCardSnapshot()), size: size, appearance: NSApp.effectiveAppearance, rows: card.rows)
            let source = image.map { "data:image/png;base64," + $0.base64EncodedString() } ?? ""
            webView.evaluateJavaScript("window.__cardPreview(\(request), '\(source)')", completionHandler: nil)
            return
        }
        if let error = apply(action, payload) {
            reply(["ok": false, "error": error])
            return
        }
        reply(state())
    }

    // MARK: login item

    @objc private func toggleLogin() {
        let manager = FileManager.default
        if manager.fileExists(atPath: loginPlistURL.path) {
            launchctl(["bootout", "gui/\(getuid())", loginPlistURL.path])
            try? manager.removeItem(at: loginPlistURL)
        } else {
            let executable = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
            let escaped = executable.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict>
            <key>Label</key><string>com.local.todobirthday.app</string>
            <key>ProgramArguments</key><array><string>\(escaped)</string><string>--background</string></array>
            <key>RunAtLoad</key><true/>
            </dict></plist>
            """
            try? manager.createDirectory(at: loginPlistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? plist.write(to: loginPlistURL, atomically: true, encoding: .utf8)
            launchctl(["bootstrap", "gui/\(getuid())", loginPlistURL.path])
        }
        statusItem.menu?.update()
    }

    private func launchctl(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
    }
}

// 离线渲染卡片预览：给构建与截图用，不需要启动菜单栏界面。
func dumpCardPreviews(_ arguments: [String]) {
    guard let index = arguments.firstIndex(of: "--dump-card-previews"), index + 1 < arguments.count else { return }
    let dir = arguments[index + 1]
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    func sample(_ kind: String, _ title: String, _ trailing: String, _ date: String, _ order: Int, id: String) -> CardItem {
        var item = CardItem()
        item.kind = kind; item.title = title; item.trailing = trailing; item.date = date; item.order = order; item.id = id
        return item
    }
    let items = [
        sample("birthday", "妈妈 58 岁", "3 天后", "12/20", 3, id: "sample-birthday"),
        sample("event", "在一起 第 520 天", "27 天后", "2027/1/13", 27, id: "sample-event"),
        sample("todo", "交房租", "今天", "12/17", 0, id: "sample-todo")
    ]
    let photo = arguments.count > index + 2 ? arguments[index + 2] : ""
    for (suffix, appearanceName) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
        for size in CardSize.allCases {
            var content = CardContent()
            content.theme = .ocean
            content.material = .solid
            content.month = "12 月"; content.weekday = "周四"; content.day = "17"; content.lunar = "农历冬月十七"
            content.section = "生日"; content.summary = "3 位"
            content.items = items; content.all = items
            content.year = 2026; content.monthNumber = 12; content.dayCount = 31; content.firstColumn = 2
            content.currentMonth = true; content.marks = [20: [.todo, .birthday], 17: [.todo]]
            content.canAdd = true
            if let image = CardView.preview(content, size: size, appearance: NSAppearance(named: appearanceName) ?? NSAppearance(named: .aqua)!, rows: 5) {
                try? image.write(to: URL(fileURLWithPath: dir).appendingPathComponent("card-\(size.rawValue)-\(suffix).png"))
            }
        }
    }
    if !photo.isEmpty, !photo.hasPrefix("--") {
        var content = CardContent()
        content.theme = .ocean; content.material = .solid; content.photoPath = photo
        content.month = "12 月"; content.weekday = "周四"; content.day = "17"; content.lunar = "农历冬月十七"
        content.section = "生日"; content.summary = "3 位"; content.items = items; content.all = items; content.canAdd = true
        if let image = CardView.preview(content, size: .big, appearance: NSAppearance(named: .darkAqua) ?? NSAppearance(named: .aqua)!, rows: 5) {
            try? image.write(to: URL(fileURLWithPath: dir).appendingPathComponent("card-big-photo.png"))
        }
    }
    exit(0)
}
func dumpPeekPreviews(_ arguments: [String]) {
    guard let index = arguments.firstIndex(of: "--dump-peek-previews"), index + 1 < arguments.count else { return }
    let dir = arguments[index + 1]
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    let models: [String: CardPeekModel] = [
        "peek-birthday": CardPeekModel(kind: "birthday", eyebrow: "生日", title: "妈妈 58 岁",
            primary: "12 月 20 日 · 周日 · 3 天后", secondary: "公历 12 月 20 日 · 每年重复"),
        "peek-todo": CardPeekModel(kind: "todo", eyebrow: "待办", title: "交水电费",
            primary: "12 月 16 日 · 周三 · 逾期 1 天", secondary: "截止 12 月 16 日 09:00", late: true),
        "peek-date": CardPeekModel(kind: "", eyebrow: "日期", title: "12 月 20 日 · 周日",
            primary: "农历十一月十二 · 共 1 项", secondary: "",
            rows: [.init(kind: "birthday", title: "妈妈 58 岁", trailing: "3 天后")]),
        "peek-month": CardPeekModel(kind: "", eyebrow: "月历", title: "2026 年 12 月",
            primary: "8 天有安排 · 共 8 项", secondary: "点具体日期看当天安排",
            rows: [.init(kind: "todo", title: "16 日 · 交水电费", trailing: "逾期 1 天"), .init(kind: "todo", title: "17 日 · 整理本周计划", trailing: "今天 09:30"), .init(kind: "todo", title: "18 日 · 预约周末展览", trailing: "1 天后")]),
        "peek-summary": CardPeekModel(kind: "", eyebrow: "今日速览", title: "12 月 17 日 · 周四",
            primary: "待办 5 · 生日 2 · 纪念日 2", secondary: "农历十一月初九",
            rows: [.init(kind: "todo", title: "交水电费", trailing: "逾期 1 天"), .init(kind: "todo", title: "整理本周计划", trailing: "今天 09:30"), .init(kind: "todo", title: "预约周末展览", trailing: "明天 10:00")])
    ]
    for (name, model) in models {
        for (suffix, dark) in [("dark", true), ("light", false)] {
            if let data = CardView.peekPreview(model, dark: dark) {
                try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(suffix).png"))
            }
        }
    }
    exit(0)
}
dumpPeekPreviews(CommandLine.arguments)
dumpCardPreviews(CommandLine.arguments)

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
