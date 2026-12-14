import Foundation

// 日期、农历与排序：和 macOS / Android 两端保持同一套口径，界面文案才一致。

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
        components.day = min(day, daysInMonth(target, month))
        if let date = Calendar.current.date(from: components), date >= startOfDay(now) { return date }
    }
    return nil
}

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

func normalizedMilestones(_ raw: Any?) -> [Int] {
    let numbers = (raw as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? []
    return Array(Set(numbers.filter { $0 > 0 && $0 <= 3650 })).sorted()
}

func normalizedRepeat(_ raw: String?) -> String {
    let value = raw ?? "none"
    return value == "weekly" || value == "monthly" ? value : "none"
}

func nowISO() -> String { ISO8601DateFormatter().string(from: Date()) }