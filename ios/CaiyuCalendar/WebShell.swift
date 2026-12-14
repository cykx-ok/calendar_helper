import UIKit
import WebKit
import UniformTypeIdentifiers

/// 网页界面 + 桥接。共用 macos-src/standalone 下的 ui.html、ocean.css、Fish.svg，
/// 数据读写、提醒、导入导出都在原生这一侧完成。
final class WebShell: UIViewController, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate {

    private var webView: WKWebView!
    private var pendingImport = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.04, green: 0.08, blue: 0.16, alpha: 1)

        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "api")
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.websiteDataStore = .default()

        webView = WKWebView(frame: view.bounds, configuration: configuration)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.scrollView.backgroundColor = view.backgroundColor
        webView.underPageBackgroundColor = view.backgroundColor
        webView.scrollView.bounces = false
        webView.allowsBackForwardNavigationGestures = false
        webView.isOpaque = false
        webView.backgroundColor = view.backgroundColor
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        guard let page = Bundle.main.url(forResource: "ui", withExtension: "html") else { return }
        webView.loadFileURL(page, allowingReadAccessTo: Bundle.main.resourceURL ?? page.deletingLastPathComponent())

        NotificationCenter.default.addObserver(self, selector: #selector(dataChanged),
                                               name: .caiyuDataChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foreground),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    // MARK: - 生命周期

    @objc private func dataChanged() { pushState() }

    @objc private func foreground() {
        CalendarStore.shared.reload()
        Reminders.shared.refresh()
        pushState()
    }

    /// 把最新状态推给页面；页面用 window.__bridgeReply 接手。
    private func pushState() {
        reply(CalendarStore.shared.stateReply())
    }

    private func reply(_ value: [String: Any]) {
        guard let raw = try? JSONSerialization.data(withJSONObject: value),
              let text = String(data: raw, encoding: .utf8) else { return }
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.__bridgeReply(\(text))") { _, _ in }
        }
    }

    private func replyError(_ message: String) {
        reply(["ok": false, "error": message])
    }

    // MARK: - 桥接

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        let action = body["action"] as? String ?? ""
        let payload = body["payload"] as? [String: Any] ?? [:]
        let store = CalendarStore.shared

        switch action {
        case "exportData":
            exportData()
            return
        case "importData":
            importData()
            return
        case "openDataFolder":
            share(store.dataURL)
            return
        case "previewCard":
            // iOS 首版没有主屏组件，预览请求直接忽略。
            return
        case "pickDate", "pickTime":
            presentPicker(action: action, payload: payload)
            return
        default:
            break
        }

        store.reload()
        if let error = store.apply(action, payload) {
            replyError(error)
            return
        }
        reply(store.stateReply())
    }

    // MARK: - 导入导出

    private func exportData() {
        let store = CalendarStore.shared
        let name = "菜鱼日历-\(dayFormatter.string(from: Date())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        if let raw = try? JSONSerialization.data(withJSONObject: store.data, options: [.prettyPrinted, .sortedKeys]) {
            try? raw.write(to: url, options: .atomic)
        }
        share(url)
    }

    private func share(_ url: URL) {
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(sheet, animated: true)
    }

    private func importData() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    // MARK: - WKUIDelegate

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "好", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "确定", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pushState()
    }
}

// MARK: - 导入

extension WebShell: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        let store = CalendarStore.shared
        guard let raw = try? Data(contentsOf: url),
              let object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else {
            replyError("这个文件不是有效的 JSON")
            return
        }
        guard object["todos"] != nil || object["birthdays"] != nil || object["events"] != nil else {
            replyError("文件里没有待办、生日或纪念日")
            return
        }
        store.replace(with: object)
        Reminders.shared.refresh()
        pushState()
    }
}

// MARK: - 日期／时间选择

extension WebShell {

    func presentPicker(action: String, payload: [String: Any]) {
        let field = payload["field"] as? String ?? ""
        let kind: String
        let mode: UIDatePicker.Mode
        if field == "eventDate" || (action == "pickDate" && field.isEmpty && payload["value"] != nil) {
            kind = field == "eventDate" ? "eventDate" : "date"
            mode = .date
        } else if field == "dailyAt" || (action == "pickTime" && field.isEmpty) {
            kind = field == "dailyAt" ? "dailyAt" : "time"
            mode = .time
        } else {
            kind = action == "pickTime" ? "time" : "date"
            mode = .date
        }

        let text = payload["value"] as? String ?? ""
        var initial = Date()
        if mode == .date, !text.isEmpty, let parsed = dayFormatter.date(from: String(text.prefix(10))) {
            initial = parsed
        } else if mode == .time, !text.isEmpty {
            let parts = text.split(separator: ":")
            if let hour = Int(parts.first ?? "9"), parts.count > 1, let minute = Int(parts[1]) {
                initial = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
            }
        }

        let sheet = PickerSheet(mode: mode, initial: initial) { [weak self] date in
            let value = mode == .date
                ? dayFormatter.string(from: date)
                : String(format: "%02d:%02d", Calendar.current.component(.hour, from: date),
                         Calendar.current.component(.minute, from: date))
            self?.webView.evaluateJavaScript("window.__pickerResult && window.__pickerResult('\(kind)','\(value)')")
        }
        sheet.modalPresentationStyle = .pageSheet
        if let controller = sheet.sheetPresentationController {
            controller.detents = [.medium()]
            controller.prefersGrabberVisible = true
        }
        present(sheet, animated: true)
    }
}

/// 一个只有滚轮和最简按钮的底部弹层，颜色跟深海主题对齐。
final class PickerSheet: UIViewController {

    private let picker = UIDatePicker()
    private let onDone: (Date) -> Void
    private let initial: Date

    init(mode: UIDatePicker.Mode, initial: Date, onDone: @escaping (Date) -> Void) {
        self.initial = initial
        self.onDone = onDone
        super.init(nibName: nil, bundle: nil)
        picker.datePickerMode = mode
        picker.preferredDatePickerStyle = .wheels
        picker.overrideUserInterfaceStyle = .dark
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        let navy = UIColor(red: 0.07, green: 0.11, blue: 0.21, alpha: 1)
        view.backgroundColor = navy

        let title = UILabel()
        title.text = picker.datePickerMode == .time ? "选择时间" : "选择日期"
        title.textColor = .white
        title.font = .systemFont(ofSize: 16, weight: .semibold)

        let cancel = UIButton(type: .system)
        cancel.setTitle("取消", for: .normal)
        cancel.addTarget(self, action: #selector(close), for: .touchUpInside)

        let done = UIButton(type: .system)
        done.setTitle("完成", for: .normal)
        done.setTitleColor(UIColor(red: 0.56, green: 0.94, blue: 0.82, alpha: 1), for: .normal)
        done.addTarget(self, action: #selector(confirm), for: .touchUpInside)

        let bar = UIStackView(arrangedSubviews: [cancel, UIView(), title, UIView(), done])
        bar.axis = .horizontal
        bar.alignment = .center
        bar.distribution = .equalCentering
        bar.translatesAutoresizingMaskIntoConstraints = false

        picker.date = initial
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bar)
        view.addSubview(picker)

        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            bar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            bar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            picker.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 8),
            picker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            picker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
        ])
    }

    @objc private func close() { dismiss(animated: true) }

    @objc private func confirm() {
        let value = picker.date
        dismiss(animated: true) { [onDone] in onDone(value) }
    }
}
