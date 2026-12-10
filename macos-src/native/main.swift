import AppKit
import WebKit

let home = FileManager.default.homeDirectoryForCurrentUser
let dataDirectory = home.appendingPathComponent(".dsh/todo-birthday-reminders", isDirectory: true)
let snapshotURL = dataDirectory.appendingPathComponent("menu.json")
let loginPlistURL = home.appendingPathComponent("Library/LaunchAgents/com.local.todobirthday.menu.plist")
let dshLoginPlistURL = home.appendingPathComponent("Library/LaunchAgents/com.local.todobirthday.dsh.plist")

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var widgetWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.title = "待办"
            button.font = NSFont.menuBarFont(ofSize: 12)
            button.toolTip = "待办与生日"
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        let snapshot = loadSnapshot()
        if snapshot.isEmpty {
            menu.addItem(disabled("还没有数据，先在 DSH 里添加"))
            menu.addItem(NSMenuItem.separator())
        } else {
            let counts = snapshot["counts"] as? [String: Any] ?? [:]
            let dateLabel = snapshot["dateLabel"] as? String ?? ""
            let lunar = snapshot["lunar"] as? String ?? ""
            let header = lunar.isEmpty ? dateLabel : "\(dateLabel)  \(lunar)"
            if !header.isEmpty { menu.addItem(disabled(header)) }
            let openCount = counts["open"] as? Int ?? 0
            let dueToday = counts["dueToday"] as? Int ?? 0
            menu.addItem(disabled("待办 \(openCount) 项 · 今天 \(dueToday) 项"))
            menu.addItem(NSMenuItem.separator())
            if let todos = snapshot["todos"] as? [[String: Any]], !todos.isEmpty {
                for todo in todos {
                    let title = todo["title"] as? String ?? ""
                    let when = todo["label"] as? String ?? ""
                    let late = (todo["tone"] as? String) == "late"
                    let item = actionable("\(late ? "⚠" : "○") \(title)\(when.isEmpty ? "" : "  \(when)")", action: #selector(toggleTodo(_:)))
                    item.representedObject = todo["id"] as? String
                    menu.addItem(item)
                }
            } else {
                menu.addItem(disabled("没有未完成待办"))
            }
            if let birthdays = snapshot["birthdays"] as? [[String: Any]], !birthdays.isEmpty {
                menu.addItem(NSMenuItem.separator())
                for birthday in birthdays {
                    let name = birthday["name"] as? String ?? ""
                    let when = birthday["when"] as? String ?? ""
                    let detail = birthday["detail"] as? String ?? ""
                    menu.addItem(disabled("🎂 \(name)  \(when)  \(detail)"))
                }
            }
            if let events = snapshot["events"] as? [[String: Any]], !events.isEmpty {
                menu.addItem(NSMenuItem.separator())
                for event in events {
                    let title = event["title"] as? String ?? ""
                    let summary = event["summary"] as? String ?? ""
                    let detail = event["detail"] as? String ?? ""
                    menu.addItem(disabled("📅 \(title)  \(summary)  \(detail)"))
                }
            }
        }
        menu.addItem(NSMenuItem.separator())
        menu.addItem(actionable("打开置顶悬浮窗", action: #selector(openWidget)))
        menu.addItem(actionable("在浏览器打开", action: #selector(openInBrowser)))
        let login = actionable("登录时启动（菜单栏 + DSH）", action: #selector(toggleLogin))
        login.state = FileManager.default.fileExists(atPath: loginPlistURL.path) ? .on : .off
        menu.addItem(login)
        menu.addItem(NSMenuItem.separator())
        menu.addItem(actionable("退出菜单栏图标", action: #selector(quit)))
    }

    private func loadSnapshot() -> [String: Any] {
        guard let data = try? Data(contentsOf: snapshotURL) else { return [:] }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func actionable(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func widgetURL() -> URL? {
        let snapshot = loadSnapshot()
        guard let origin = snapshot["origin"] as? String, !origin.isEmpty else { return nil }
        return URL(string: origin + "/todo-birthday-reminders/widget")
    }

    @objc private func openWidget() {
        guard let url = widgetURL() else {
            NSSound.beep()
            return
        }
        let window = widgetWindow ?? makeWindow()
        if let web = window.contentView as? WKWebView {
            web.load(URLRequest(url: url))
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func openInBrowser() {
        guard let url = widgetURL() else {
            NSSound.beep()
            return
        }
        NSWorkspace.shared.open(url)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 700),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "待办与生日"
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.center()
        let web = WKWebView(frame: window.contentView?.bounds ?? .zero)
        web.autoresizingMask = [.width, .height]
        window.contentView = web
        widgetWindow = window
        return window
    }

    @objc private func toggleTodo(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        let snapshot = loadSnapshot()
        guard let origin = snapshot["origin"] as? String, !origin.isEmpty,
              let url = URL(string: origin + "/todo-birthday-reminders/api") else {
            NSSound.beep()
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["action": "toggleTodo", "id": id, "done": true])
        URLSession.shared.dataTask(with: request) { [weak self] _, _, _ in
            DispatchQueue.main.async {
                self?.statusItem.menu?.update()
            }
        }.resume()
    }

    @objc private func toggleLogin() {
        let manager = FileManager.default
        if manager.fileExists(atPath: loginPlistURL.path) {
            launchctl(["bootout", "gui/\(getuid())", loginPlistURL.path])
            try? manager.removeItem(at: loginPlistURL)
            launchctl(["bootout", "gui/\(getuid())", dshLoginPlistURL.path])
            try? manager.removeItem(at: dshLoginPlistURL)
        } else {
            let executable = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
            writeAgent(at: loginPlistURL, label: "com.local.todobirthday.menu", program: [executable], interactive: true)
            launchctl(["bootstrap", "gui/\(getuid())", loginPlistURL.path])
            let dshApp = "/Applications/DeepSeek Harness.app"
            if manager.fileExists(atPath: dshApp) {
                writeAgent(at: dshLoginPlistURL, label: "com.local.todobirthday.dsh", program: ["/usr/bin/open", dshApp], interactive: false)
                launchctl(["bootstrap", "gui/\(getuid())", dshLoginPlistURL.path])
            }
        }
        statusItem.menu?.update()
    }

    private func writeAgent(at url: URL, label: String, program: [String], interactive: Bool) {
        let arguments = program.map { "<string>\(xmlEscaped($0))</string>" }.joined()
        let extra = interactive ? "<key>ProcessType</key><string>Interactive</string>" : ""
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
            <key>Label</key><string>\(label)</string>
            <key>ProgramArguments</key><array>\(arguments)</array>
            <key>RunAtLoad</key><true/>\(extra)
        </dict>
        </plist>
        """
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? plist.write(to: url, atomically: true, encoding: .utf8)
    }

    private func xmlEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private func launchctl(_ arguments: [String]) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try? process.run()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
application.run()
