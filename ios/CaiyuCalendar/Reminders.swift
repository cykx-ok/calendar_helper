import Foundation
import UserNotifications

/// 本地提醒：iOS 不允许常驻后台轮询，所以把所有该响的时间点提前排进系统通知队列。
/// 数据一变、应用回到前台就重排一次，逻辑和 macOS 那份「算下一次该提醒的时刻」一致。
final class Reminders: NSObject, UNUserNotificationCenterDelegate {

    static let shared = Reminders()

    /// 延迟取，命令行里跑逻辑测试（没有 app bundle）时不会炸。
    private lazy var center = UNUserNotificationCenter.current()
    private let prefix = "caiyu."
    private(set) var authorized = false

    func setup() {
        center.delegate = self
        center.getNotificationSettings { [weak self] settings in
            self?.authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        }
    }

    func requestPermission() {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
            self?.authorized = granted
            if granted { self?.refresh() }
        }
    }

    func refresh() {
        // 没有 app bundle 的场景（比如纯逻辑测试）直接跳过，不碰系统通知中心。
        guard Bundle.main.bundleIdentifier != nil else { return }
        let store = CalendarStore.shared
        let settings = store.settings
        guard settings["notify"] as? Bool != false else {
            center.removeAllPendingNotificationRequests()
            return
        }
        let lead = settings["leadMinutes"] as? Int ?? 30
        let birthdayLeads = (settings["birthdayLeadList"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? [1]
        let eventLeads = (settings["eventLeadList"] as? [Any])?.compactMap { ($0 as? NSNumber)?.intValue } ?? [1]
        let clock = store.dailyClock()
        let now = Date()
        let horizon = now.addingTimeInterval(45 * 86400)
        var requests: [UNNotificationRequest] = []

        func reminderDate(_ date: Date) -> Date {
            Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0, of: date) ?? date
        }

        // 待办：有时间的按提前量提醒，只有日期的按当天提醒时间。
        for todo in store.todos where !(todo["done"] as? Bool ?? false) {
            let due = todo["due"] as? String ?? ""
            guard !due.isEmpty else { continue }
            var at: Date?
            if due.count > 10, let date = minuteFormatter.date(from: due) {
                at = date.addingTimeInterval(TimeInterval(-lead * 60))
            } else if let date = dayFormatter.date(from: due) {
                at = reminderDate(date)
            }
            guard let fire = at, fire > now, fire < horizon else { continue }
            let id = todo["id"] as? String ?? UUID().uuidString
            requests.append(request(id: "\(prefix)todo.\(id)",
                                    title: "待办提醒",
                                    body: "\(todo["title"] as? String ?? "") · \(due)",
                                    at: fire,
                                    target: id))
        }

        // 生日：提前 N 天、当天各来一条。
        for birthday in store.birthdays {
            guard let next = birthdayNext(birthday, from: now) else { continue }
            for leadDays in birthdayLeads {
                guard let day = Calendar.current.date(byAdding: .day, value: -leadDays, to: next) else { continue }
                let fire = reminderDate(day)
                guard fire > now, fire < horizon else { continue }
                let name = birthday["name"] as? String ?? ""
                let body = leadDays == 0 ? "今天是 \(name) 的生日" : "还有 \(leadDays) 天是 \(name) 的生日"
                requests.append(request(id: "\(prefix)birthday.\(birthday["id"] as? String ?? name).\(leadDays)",
                                        title: "生日", body: body, at: fire,
                                        target: birthday["id"] as? String ?? ""))
            }
        }

        // 纪念日：提前 N 天提醒。
        for event in store.events {
            guard let next = eventNext(event, from: now) else { continue }
            for leadDays in eventLeads {
                guard let day = Calendar.current.date(byAdding: .day, value: -leadDays, to: next) else { continue }
                let fire = reminderDate(day)
                guard fire > now, fire < horizon else { continue }
                let title = event["title"] as? String ?? ""
                let body = leadDays == 0 ? "今天是 \(title)" : "还有 \(leadDays) 天是 \(title)"
                requests.append(request(id: "\(prefix)event.\(event["id"] as? String ?? title).\(leadDays)",
                                        title: "纪念日", body: body, at: fire,
                                        target: event["id"] as? String ?? ""))
            }
        }

        // 每天固定时刻看一眼逾期：有未完成的逾期待办才排。
        let overdue = store.todos.contains { todo in
            guard !(todo["done"] as? Bool ?? false), let date = todoDueDate(todo) else { return false }
            return days(now, date) < 0
        }
        if overdue, let daily = Calendar.current.date(bySettingHour: clock.0, minute: clock.1, second: 0,
                                                     of: Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now) {
            let late = store.todos.filter { todo in
                guard !(todo["done"] as? Bool ?? false), let date = todoDueDate(todo) else { return false }
                return days(now, date) < 0
            }.count
            requests.append(request(id: "\(prefix)daily", title: "还有没做完的事",
                                    body: "\(late) 项待办已逾期", at: daily, target: "", repeats: true))
        }

        center.removeAllPendingNotificationRequests()
        for request in requests.prefix(56) { center.add(request, withCompletionHandler: nil) }
    }

    private func request(id: String, title: String, body: String, at date: Date,
                         target: String, repeats: Bool = false) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["target": target]
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        if repeats { components = Calendar.current.dateComponents([.hour, .minute], from: date) }
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    // MARK: - 通知回调

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let target = notification.request.content.userInfo["target"] as? String ?? ""
        if !target.isEmpty {
            CalendarStore.shared.highlight = target
            CalendarStore.shared.appendLog(kind: "notify", title: notification.request.content.title,
                                           body: notification.request.content.body)
            CalendarStore.shared.save()
            NotificationCenter.default.post(name: .caiyuDataChanged, object: nil)
        }
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let target = response.notification.request.content.userInfo["target"] as? String ?? ""
        if !target.isEmpty {
            CalendarStore.shared.highlight = target
            NotificationCenter.default.post(name: .caiyuDataChanged, object: nil)
        }
        completionHandler()
    }
}

extension Notification.Name {
    static let caiyuDataChanged = Notification.Name("caiyu.data.changed")
}