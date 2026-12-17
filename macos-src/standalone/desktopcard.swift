import AppKit
import UniformTypeIdentifiers

enum CardSize: String, CaseIterable {
    case small
    case wide
    case big
    case month

    var title: String {
        switch self {
        case .small: return "小卡 232 × 236"
        case .wide: return "宽卡 380 × 188"
        case .big: return "大数字 300 × 300"
        case .month: return "月历 356 × 356"
        }
    }

    var size: NSSize {
        switch self {
        case .small: return NSSize(width: 232, height: 236)
        case .wide: return NSSize(width: 380, height: 188)
        case .big: return NSSize(width: 300, height: 300)
        case .month: return NSSize(width: 356, height: 356)
        }
    }
}

/// 所有卡片共用的一套视觉参数：圆角、细线、悬停透明度、三种标记的颜色。
/// 新加大数字卡和旧的小卡、宽卡、月历都从这里取值，避免各画各的。
enum CardStyle {
    static let corner: CGFloat = 22
    static let hairline: CGFloat = 0.13
    static let pill: CGFloat = 0.12
    static let pillHover: CGFloat = 0.26
    static let rowHover: CGFloat = 0.08
    static let rowPress: CGFloat = 0.15

    static func kindColor(_ kind: String, dark: Bool) -> NSColor {
        switch kind {
        case "birthday": return dark ? NSColor(srgbRed: 1, green: 0.73, blue: 0.55, alpha: 1) : NSColor(srgbRed: 0.54, green: 0.26, blue: 0.12, alpha: 1)
        case "event": return dark ? NSColor(srgbRed: 0.80, green: 0.73, blue: 1, alpha: 1) : NSColor(srgbRed: 0.38, green: 0.28, blue: 0.62, alpha: 1)
        default: return .clear
        }
    }

    static func lateColor(_ dark: Bool) -> NSColor {
        dark ? NSColor(srgbRed: 1, green: 0.68, blue: 0.59, alpha: 1)
             : NSColor(srgbRed: 0.64, green: 0.18, blue: 0.13, alpha: 1)
    }
}

/// 贴在桌面上的日历卡片。
///
/// 为什么不是系统小组件：macOS 的 WidgetKit 插件要由 pkd 注册，而 pkd 只认带开发者
/// 团队标识的签名；这台机器没有签名证书（`security find-identity` 是空的），ad-hoc
/// 签名的 appex 会被静默丢掉（`kLSDataErr` / "extension record not found"）。
/// 所以用窗口贴桌面来达到一样的效果：位置自己记住、能拖、能点。
final class DesktopCard: NSObject {

    static let shared = DesktopCard(id: nil)
    private let id: String?
    private var extras: [DesktopCard] = []
    var extraCount: Int { extras.count }
    private var cards: [DesktopCard] { [self] + extras }
    var onMenuChange: (() -> Void)?
    private var monthPage: Date?
    private(set) var previewRevision = 0

    private var panel: NSPanel?
    private var view: CardView?
    private let defaults = UserDefaults.standard
    private var prefix: String { id.map { "desktopCard.\($0)." } ?? "desktopCard." }
    private var originKeyX: String { prefix + "x" }
    private var originKeyY: String { prefix + "y" }
    private var onKey: String { prefix + "on" }
    private var topKey: String { prefix + "top" }
    private var sizeKey: String { prefix + "size" }
    private var lockKey: String { prefix + "locked" }
    private var positionKey: String { prefix + "position" }
    private var themeKey: String { prefix + "theme" }
    private var focusKey: String { prefix + "focus" }
    private var showKey: String { prefix + "show" }
    private var pinKey: String { prefix + "pin" }
    private var rowsKey: String { prefix + "rows" }
    private var nameKey: String { prefix + "name" }
    private var materialKey: String { prefix + "material" }
    private var filterKey: String { prefix + "filter" }
    private var photoKey: String { prefix + "photo" }
    private var identifier: String { id ?? "primary" }

    /// 大数字卡的自定义背景图片路径；空字符串表示使用主题渐变。
    var photoPath: String {
        get { defaults.string(forKey: photoKey) ?? "" }
        set {
            if newValue.isEmpty { defaults.removeObject(forKey: photoKey) }
            else { defaults.set(newValue, forKey: photoKey) }
            previewRevision += 1
            view?.needsDisplay = true
        }
    }

    func find(_ identifier: String) -> DesktopCard? {
        cards.first { $0.identifier == identifier }
    }

    func inventory(theme: CardTheme, material: CardMaterial) -> [[String: Any]] {
        cards.map { card in
            let name = card.defaults.string(forKey: card.nameKey) ?? (card.id == nil ? "主组件" : "独立组件")
            return ["id": card.identifier, "name": name, "visible": card.isVisible,
                    "size": card.size.rawValue, "rows": card.rows, "kinds": card.showKinds.sorted(),
                    "theme": card.defaults.string(forKey: card.themeKey) ?? theme.rawValue,
                    "material": card.defaults.string(forKey: card.materialKey) ?? material.rawValue,
                    "filter": card.defaults.string(forKey: card.filterKey) ?? "all", "top": card.staysOnTop,
                    "locked": card.isLocked, "photo": !card.photoPath.isEmpty, "revision": card.previewRevision]
        }
    }

    func configure(_ fields: [String: Any]) {
        if let name = fields["name"] as? String {
            let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty { defaults.set(String(clean.prefix(32)), forKey: nameKey) }
        }
        if let raw = fields["size"] as? String, let value = CardSize(rawValue: raw) { size = value }
        if let count = fields["rows"] as? Int { rows = count }
        if let kinds = fields["kinds"] as? [String], !kinds.isEmpty { showKinds = Set(kinds) }
        if let raw = fields["theme"] as? String, CardTheme(rawValue: raw) != nil { defaults.set(raw, forKey: themeKey) }
        if let raw = fields["material"] as? String, CardMaterial(rawValue: raw) != nil { defaults.set(raw, forKey: materialKey) }
        if let filter = fields["filter"] as? String, ["all", "overdue"].contains(filter) { defaults.set(filter, forKey: filterKey) }
        if let photo = fields["photo"] as? String { photoPath = photo }
        if let top = fields["top"] as? Bool { staysOnTop = top }
        if let locked = fields["locked"] as? Bool { isLocked = locked }
        if let corner = fields["corner"] as? String { place(corner) }
        if let visible = fields["visible"] as? Bool {
            isOn = visible
            if visible { show() } else { hide() }
        }
        previewRevision += 1
        view?.showFirstRow()
    }
    /// 固定在卡片最上面那一条。仍兼容旧版保存的待办 ID 与生日、纪念日标题。
    var pinned: String {
        get { defaults.string(forKey: pinKey) ?? "" }
        set {
            defaults.set(newValue, forKey: pinKey)
            previewRevision += 1
            view?.showFirstRow()
            DesktopCard.shared.refresh()
            if id == nil { onMenuChange?() }
        }
    }
    private let extrasKey = "desktopCard.extras"
    private var timer: Timer?

    /// 这张卡显示哪几类内容；三个都在就是汇总卡，只有一个就是单内容卡。
    /// 老版本存的是单选 focus，这里做一次迁移。
    var showKinds: Set<String> {
        get {
            if let saved = defaults.stringArray(forKey: showKey), !saved.isEmpty {
                return Set(saved)
            }
            switch defaults.string(forKey: focusKey) ?? "all" {
            case "todo": return ["todo"]
            case "birthday": return ["birthday"]
            case "event": return ["event"]
            default: return ["todo", "birthday", "event"]
            }
        }
        set {
            let list = ["todo", "birthday", "event"].filter { newValue.contains($0) }
            defaults.set(list.isEmpty ? ["todo", "birthday", "event"] : list, forKey: showKey)
            defaults.removeObject(forKey: focusKey)
            previewRevision += 1
            view?.showFirstRow()
        }
    }

    private init(id: String?) {
        self.id = id
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(reflow(_:)),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    var isLocked: Bool {
        get { defaults.bool(forKey: lockKey) }
        set {
            defaults.set(newValue, forKey: lockKey)
            view?.locked = newValue
        }
    }

    var isOn: Bool {
        get { defaults.object(forKey: onKey) as? Bool ?? false }
        set { defaults.set(newValue, forKey: onKey) }
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    var size: CardSize {
        get { CardSize(rawValue: defaults.string(forKey: sizeKey) ?? "") ?? .small }
        set {
            guard newValue != size else { return }
            defaults.set(newValue.rawValue, forKey: sizeKey)
            view?.cardSize = newValue
            reflow()
        }
    }

    /// 宽卡显示几行，默认 5；行数变了卡片跟着变高，不用滚动也能看全。
    var rows: Int {
        get {
            let saved = defaults.integer(forKey: rowsKey)
            return saved == 0 ? 5 : min(9, max(3, saved))
        }
        set {
            defaults.set(min(9, max(3, newValue)), forKey: rowsKey)
            previewRevision += 1
            view?.maxRows = rows
            reflow()
            refresh()
        }
    }

    /// 宽卡高度跟着行数走；其它尺寸固定。
    var frameSize: NSSize {
        guard size == .wide else { return size.size }
        return NSSize(width: 380, height: 36 + CGFloat(rows) * 24 + 32)
    }

    var staysOnTop: Bool {
        get { defaults.bool(forKey: topKey) }
        set {
            defaults.set(newValue, forKey: topKey)
            panel?.level = level
        }
    }

    private var level: NSWindow.Level {
        staysOnTop ? .floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }

    func syncOnLaunch() {
        extras = (defaults.stringArray(forKey: extrasKey) ?? []).map { DesktopCard(id: $0) }
        if isOn { show() }
        for extra in extras where defaults.object(forKey: extra.onKey) == nil || extra.isOn { extra.show() }
    }

    @discardableResult
    func addCard(_ size: CardSize, kinds: Set<String>? = nil, from source: DesktopCard? = nil,
                 fields: [String: Any] = [:]) -> DesktopCard {
        let extra = DesktopCard(id: UUID().uuidString)
        extra.size = size
        if let kinds { extra.showKinds = kinds }
        let theme = (source ?? self).defaults.string(forKey: (source ?? self).themeKey).flatMap(CardTheme.init(rawValue:))
            ?? (NSApp.delegate as? AppDelegate)?.cardTheme ?? .ocean
        defaults.set(theme.rawValue, forKey: extra.themeKey)
        extra.configure(fields.filter { !["visible", "corner"].contains($0.key) })
        if let screen = source?.panel?.screen ?? NSScreen.main {
            let area = extra.limits(on: screen)
            var frames = cards.compactMap { $0.panel?.frame.insetBy(dx: -5, dy: -5) }
            if panel == nil, let reserved = restoredFrame() {
                frames.append(reserved.insetBy(dx: -5, dy: -5))
            }
            let step = extra.frameSize
            var origin = NSPoint(x: area.maxX - CGFloat(cards.count * 24), y: area.maxY - CGFloat(cards.count * 24))
            search: for column in stride(from: area.maxX, through: area.minX, by: -(step.width + 12)) {
                for row in stride(from: area.maxY, through: area.minY, by: -(step.height + 12)) {
                    let candidate = NSRect(x: column, y: row, width: step.width, height: step.height)
                    if !frames.contains(where: { $0.intersects(candidate) }) {
                        origin = candidate.origin
                        break search
                    }
                }
            }
            _ = extra.placement(origin, on: screen, snap: false)
        }
        extras.append(extra)
        defaults.set(extras.compactMap { $0.id }, forKey: extrasKey)
        extra.isOn = true
        extra.show()
        return extra
    }

    func removeExtras(_ target: DesktopCard? = nil) {
        extras.removeAll { extra in
            guard target == nil || target === extra else { return false }
            extra.hide()
            for key in [extra.originKeyX, extra.originKeyY, extra.positionKey, extra.themeKey,
                        extra.lockKey, extra.topKey, extra.sizeKey, extra.focusKey, extra.showKey, extra.pinKey,
                        extra.rowsKey, extra.onKey, extra.nameKey, extra.materialKey, extra.filterKey, extra.photoKey] { defaults.removeObject(forKey: key) }
            return true
        }
        defaults.set(extras.compactMap { $0.id }, forKey: extrasKey)
        refresh()
    }

    func toggle() {
        if isVisible {
            hide()
            isOn = false
        } else {
            isOn = true
            show()
        }
    }

    func hide() {
        panel?.orderOut(nil)
        panel = nil
        view = nil
        if id == nil { refresh() }
    }

    func show() {
        if panel != nil { refresh(); return }
        guard let frame = restoredFrame() else { return }

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = level
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.isReleasedWhenClosed = false

        let view = CardView(frame: NSRect(origin: .zero, size: frame.size))
        view.maxRows = rows
        view.cardSize = size
        view.locked = isLocked
        view.onTap = { [weak self] in self?.openApp() }
        view.onMonthStep = { [weak self] delta in
            guard let self else { return }
            if delta == 0 { self.monthPage = nil }
            else {
                let calendar = Calendar.current
                let start = calendar.dateInterval(of: .month, for: self.monthPage ?? Date())?.start ?? Date()
                self.monthPage = calendar.date(byAdding: .month, value: delta, to: start)
            }
            DesktopCard.shared.refresh()
        }
        view.onDay = { value in (NSApp.delegate as? AppDelegate)?.revealCardDate(value) }
        view.onAdd = { date in (NSApp.delegate as? AppDelegate)?.quickAddFromCard(date) }
        view.onComplete = { id in (NSApp.delegate as? AppDelegate)?.completeFromCard(id) }
        view.onItem = { item in (NSApp.delegate as? AppDelegate)?.revealCardItem(item) }
        view.onMoveEnd = { [weak self] point, snap in self?.finishDrag(at: point, snap: snap) }
        view.makeMenu = { [weak self] in self?.cardMenu() }
        view.pinnedID = pinned
        view.onPin = { [weak self] key, on in
            guard let self else { return }
            self.pinned = on ? key : ""
        }
        let backdrop = NSVisualEffectView(frame: view.frame)
        backdrop.blendingMode = .behindWindow
        backdrop.material = .hudWindow
        backdrop.state = .inactive
        backdrop.wantsLayer = true
        backdrop.layer?.cornerRadius = CardStyle.corner
        backdrop.layer?.masksToBounds = true
        let container = NSView(frame: view.frame)
        container.wantsLayer = true
        view.wantsLayer = true
        for child in [backdrop as NSView, view] {
            child.autoresizingMask = [.width, .height]
            container.addSubview(child)
        }
        view.backdrop = backdrop
        panel.contentView = container

        self.panel = panel
        self.view = view
        DesktopCard.shared.refresh()
        panel.orderFrontRegardless()
    }

    private func limits(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        let width = max(0, visible.width - frameSize.width)
        let height = max(0, visible.height - frameSize.height)
        let insetX = min(12, width / 2)
        let insetY = min(12, height / 2)
        return NSRect(x: visible.minX + insetX, y: visible.minY + insetY,
                      width: width - 2 * insetX, height: height - 2 * insetY)
    }

    private func displayID(_ screen: NSScreen) -> Int {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
    }

    private func restoredFrame() -> NSRect? {
        let saved = defaults.dictionary(forKey: positionKey)
        let display = saved?["display"] as? Int
        let legacy = NSPoint(x: defaults.double(forKey: originKeyX), y: defaults.double(forKey: originKeyY))
        let hasLegacy = defaults.object(forKey: originKeyX) != nil && defaults.object(forKey: originKeyY) != nil
        let preferred = NSScreen.screens.first { screen in
            if let display { return displayID(screen) == display }
            return hasLegacy && screen.frame.contains(legacy)
        }
        guard let screen = preferred ?? NSScreen.main ?? NSScreen.screens.first else { return nil }
        let area = limits(on: screen)
        if let horizontal = saved?["horizontal"] as? Double, let vertical = saved?["vertical"] as? Double {
            let origin = NSPoint(x: area.minX + area.width * horizontal, y: area.minY + area.height * vertical)
            return NSRect(origin: origin, size: frameSize)
        }
        let origin = hasLegacy ? legacy : NSPoint(x: area.maxX, y: area.maxY)
        return placement(origin, on: screen, snap: false)
    }

    @objc private func reflow(_ notification: Notification? = nil) {
        guard let panel, let frame = restoredFrame() else { return }
        panel.setFrame(frame, display: true)
    }

    private func placement(_ origin: NSPoint, on screen: NSScreen, snap: Bool) -> NSRect {
        let area = limits(on: screen)
        func coordinate(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
            let edge = value - lower < upper - value ? lower : upper
            if snap && abs(edge - value) <= 20 { return edge }
            return min(upper, max(lower, value))
        }
        let point = NSPoint(x: coordinate(origin.x, area.minX, area.maxX),
                            y: coordinate(origin.y, area.minY, area.maxY))
        defaults.set(Double(point.x), forKey: originKeyX)
        defaults.set(Double(point.y), forKey: originKeyY)
        let position: [String: Any] = ["display": displayID(screen),
            "horizontal": area.width > 0 ? Double((point.x - area.minX) / area.width) : 1,
            "vertical": area.height > 0 ? Double((point.y - area.minY) / area.height) : 1]
        defaults.set(position, forKey: positionKey)
        return NSRect(origin: point, size: frameSize)
    }

    private func finishDrag(at point: NSPoint, snap: Bool) {
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) })
            ?? panel.screen ?? NSScreen.main else { return }
        panel.setFrame(placement(panel.frame.origin, on: screen, snap: snap), display: true)
    }

    func place(_ corner: String) {
        guard !isLocked, let screen = panel?.screen ?? NSScreen.main else { return }
        let area = limits(on: screen)
        let origin: NSPoint
        switch corner {
        case "topLeft": origin = NSPoint(x: area.minX, y: area.maxY)
        case "topRight": origin = NSPoint(x: area.maxX, y: area.maxY)
        case "bottomLeft": origin = area.origin
        case "bottomRight": origin = NSPoint(x: area.maxX, y: area.minY)
        default: return
        }
        let frame = placement(origin, on: screen, snap: false)
        panel?.setFrame(frame, display: true)
    }

    private func cardMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title: String, _ value: String, checked: Bool = false, enabled: Bool = true, to parent: NSMenu? = nil) {
            let item = (parent ?? menu).addItem(withTitle: title, action: #selector(selectItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = checked ? .on : .off
            item.isEnabled = enabled
        }
        for option in CardSize.allCases { add(option.title, option.rawValue, checked: size == option) }
        if size == .wide {
            let rowsMenu = NSMenu()
            menu.addItem(withTitle: "显示行数", action: nil, keyEquivalent: "").submenu = rowsMenu
            for count in 3...9 {
                add("\(count) 行", "rows:\(count)", checked: rows == count, to: rowsMenu)
            }
        }
        if size == .big {
            let nodes = NSMenu()
            menu.addItem(withTitle: "显示哪个节点", action: nil, keyEquivalent: "").submenu = nodes
            add("自动（最近）", "node:", checked: pinned.isEmpty, to: nodes)
            for item in (view?.nodeOptions ?? []).prefix(12) {
                add("\(item.title) · \(item.trailing)", "node:" + item.pinKey,
                    checked: item.matchesPin(pinned), to: nodes)
            }
            let photos = NSMenu()
            menu.addItem(withTitle: "背景图片", action: nil, keyEquivalent: "").submenu = photos
            add("选择照片…", "photo:pick", to: photos)
            add("移除背景图片", "photo:clear", checked: photoPath.isEmpty, to: photos)
        }
        let themes = NSMenu()
        menu.addItem(withTitle: "主题", action: nil, keyEquivalent: "").submenu = themes
        for theme in CardTheme.allCases {
            add(theme.title, theme.rawValue, checked: theme == view?.content.theme, to: themes)
        }
        // 每张卡自己勾「显示哪些」，勾满三个就是一张能看全部的汇总卡。
        let modes = NSMenu()
        menu.addItem(withTitle: "显示内容", action: nil, keyEquivalent: "").submenu = modes
        let showing = showKinds
        for (value, name) in [("todo", "待办"), ("birthday", "生日"), ("event", "纪念日")] {
            add(name, "show:toggle:" + value, checked: showing.contains(value), to: modes)
        }
        modes.addItem(.separator())
        add("全部（汇总）", "show:all", checked: showing.count == 3, to: modes)
        add("只看待办", "show:only:todo", checked: showing == ["todo"], to: modes)
        add("只看生日", "show:only:birthday", checked: showing == ["birthday"], to: modes)
        add("只看纪念日", "show:only:event", checked: showing == ["event"], to: modes)
        let sizes = NSMenu()
        menu.addItem(withTitle: "新增组件", action: nil, keyEquivalent: "").submenu = sizes
        add("汇总卡（待办 + 生日 + 纪念日）", "add:all", to: sizes)
        add("待办卡", "add:todo", to: sizes)
        add("生日卡", "add:birthday", to: sizes)
        add("纪念日卡", "add:event", to: sizes)
        add("大数字卡（单个节点）", "add:big", to: sizes)
        sizes.addItem(.separator())
        add("月历卡 356 × 356", "add:month", to: sizes)
        add("小卡 232 × 236", "add:small", to: sizes)
        menu.addItem(.separator())
        add("贴在桌面", "desktop", checked: !staysOnTop)
        add("始终置顶", "floating", checked: staysOnTop)
        menu.addItem(.separator())
        add("锁定位置", "lock", checked: isLocked)
        add("左上角", "topLeft", enabled: !isLocked)
        add("右上角", "topRight", enabled: !isLocked)
        add("左下角", "bottomLeft", enabled: !isLocked)
        add("右下角", "bottomRight", enabled: !isLocked)
        menu.addItem(.separator())
        add(id == nil ? "隐藏主卡" : "隐藏此组件", "hide")
        return menu
    }

    @objc private func selectItem(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String else { return }
        defer { DesktopCard.shared.onMenuChange?() }
        if value.hasPrefix("show:toggle:") {
            defaults.removeObject(forKey: filterKey)
            var next = showKinds
            let kind = String(value.dropFirst(12))
            if next.contains(kind) {
                // 至少留一项，不然卡上什么都不显示
                if next.count > 1 { next.remove(kind) }
            } else {
                next.insert(kind)
            }
            showKinds = next
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("show:only:") {
            defaults.removeObject(forKey: filterKey)
            showKinds = [String(value.dropFirst(10))]
            DesktopCard.shared.refresh()
            return
        }
        if value == "show:all" {
            defaults.removeObject(forKey: filterKey)
            showKinds = ["todo", "birthday", "event"]
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("node:") {
            defaults.removeObject(forKey: filterKey)
            pinned = String(value.dropFirst(5))
            DesktopCard.shared.refresh()
            return
        }
        if value == "photo:pick" {
            DispatchQueue.main.async { [weak self] in self?.pickPhoto() }
            return
        }
        if value == "photo:clear" {
            photoPath = ""
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("add:") {
            let option = String(value.dropFirst(4))
            if option == "month" { DesktopCard.shared.addCard(.month, from: self) }
            else if option == "small" { DesktopCard.shared.addCard(.small, from: self) }
            else if option == "big" { DesktopCard.shared.addCard(.big, kinds: ["birthday", "event"], from: self) }
            else if option == "all" { DesktopCard.shared.addCard(.wide, kinds: ["todo", "birthday", "event"], from: self) }
            else { DesktopCard.shared.addCard(.wide, kinds: [option], from: self) }
            return
        }
        if let theme = CardTheme(rawValue: value) {
            configure(["theme": theme.rawValue])
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("rows:") {
            rows = Int(value.dropFirst(5)) ?? 5
            return
        }
        if let option = CardSize(rawValue: value) {
            if option == .month { defaults.removeObject(forKey: filterKey) }
            size = option
            DesktopCard.shared.refresh()
            return
        }
        switch value {
        case "desktop": staysOnTop = false
        case "floating": staysOnTop = true
        case "lock": isLocked.toggle()
        case "hide": isOn = false; hide()
        default: place(value)
        }
    }

    private func pickPhoto() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "选择一张照片作为大数字卡的背景"
        panel.prompt = "用作背景"
        if let path = photoPath as String?, !path.isEmpty { panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent() }
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        photoPath = url.path
        DesktopCard.shared.refresh()
    }

    private func openApp() {
        (NSApp.delegate as? AppDelegate)?.revealFromDesktopCard()
    }

    func refresh() {
        guard cards.contains(where: { $0.view != nil }) else {
            timer?.invalidate()
            timer = nil
            return
        }
        if timer == nil {
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        }
        guard let app = NSApp.delegate as? AppDelegate else { return }
        let snapshot = app.desktopCardSnapshot()
        for card in cards where card.view != nil {
            var content = snapshot
            if card.size == .month, let page = card.monthPage {
                app.populateCardMonth(&content, at: page)
            }
            content = card.previewContent(content)
            card.view?.pinnedID = card.pinned
            card.view?.content = content
        }
    }

    /// 把「全部内容」按这张卡勾选的那几项切成它要的样子。
    func previewContent(_ snapshot: CardContent, fields: [String: Any] = [:]) -> CardContent {
        var content = snapshot
        content.theme = (fields["theme"] as? String ?? defaults.string(forKey: themeKey)).flatMap(CardTheme.init(rawValue:)) ?? content.theme
        content.material = (fields["material"] as? String ?? defaults.string(forKey: materialKey)).flatMap(CardMaterial.init(rawValue:)) ?? content.material
        content.photoPath = fields["photo"] as? String ?? defaults.string(forKey: photoKey) ?? ""
        let kinds = (fields["kinds"] as? [String]).map { Set($0).intersection(["todo", "birthday", "event"]) } ?? showKinds
        if (fields["filter"] as? String ?? defaults.string(forKey: filterKey)) == "overdue" {
            content.all = content.all.filter { $0.kind == "todo" && $0.late }
            content.counts = ["todo": content.all.count]
            content.emptyText["todo"] = "没有逾期待办"
            content.marks = [:]
        }
        return compose(content, kinds: kinds.isEmpty ? showKinds : kinds)
    }

    private func compose(_ snapshot: CardContent, kinds: Set<String>) -> CardContent {
        var content = snapshot
        content.section = kinds.count != 1 ? "汇总" : (kinds.contains("todo") ? "待办" : kinds.contains("birthday") ? "生日" : "纪念日")
        content.visibleKinds = content.visibleKinds.filter { kinds.contains($0.rawValue) }
        content.marks = snapshot.marks.compactMapValues { marks in
            let selected = marks.filter { kinds.contains($0.rawValue) }
            return selected.isEmpty ? nil : selected
        }
        guard !content.privateMode else {
            content.summary = "内容已隐藏"
            content.items = []
            content.all = []
            content.marks = [:]
            content.counts = [:]
            content.next = "隐私模式"
            content.canAdd = false
            return content
        }
        let order = ["birthday", "event", "todo"]
        let picked = order.filter { kinds.contains($0) }
        var list = content.all.filter { kinds.contains($0.kind) }
        // 固定：被钉住的那条永远在第一行，其他照时间排。
        let pin = pinned
        if let index = list.firstIndex(where: { $0.matchesPin(pin) }) {
            list.insert(list.remove(at: index), at: 0)
        }
        content.items = list
        content.canAdd = snapshot.canAdd && kinds.contains("todo")
        content.summary = ""
        if picked.count == 1 {
            let kind = picked[0]
            let count = content.counts[kind] ?? 0
            let unit = kind == "birthday" ? "位" : (kind == "event" ? "个" : "项")
            content.summary = "\(count) \(unit)"
            content.next = kind == "todo" && !content.canAdd ? "待办显示已关闭" : (content.emptyText[kind] ?? "暂无内容")
        } else {
            var parts: [String] = []
            if kinds.contains("birthday") { parts.append("生日 \(content.counts["birthday"] ?? 0)") }
            if kinds.contains("event") { parts.append("纪念日 \(content.counts["event"] ?? 0)") }
            if kinds.contains("todo") { parts.append("待办 \(content.counts["todo"] ?? 0)") }
            content.summary = parts.joined(separator: " · ")
            content.next = list.isEmpty ? (content.canAdd ? "点 + 添加待办" : "暂无日程") : ""
        }
        return content
    }
}

enum CardTheme: String, CaseIterable {
    case ocean, day, system, light, dark, sage, dusk

    var title: String {
        switch self {
        case .ocean: return "深海"
        case .day: return "晴海"
        case .system: return "跟随系统"
        case .light: return "晴昼"
        case .dark: return "夜幕"
        case .sage: return "松绿"
        case .dusk: return "暮紫"
        }
    }

    func palette(darkMode: Bool) -> (paper: NSColor, ink: NSColor, secondary: NSColor, accent: NSColor) {
        func color(_ rgb: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                    blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }
        switch self {
        case .system: return (darkMode ? CardTheme.dark : .light).palette(darkMode: darkMode)
        case .ocean: return (color(0x182140), color(0xf6f7ff), color(0xc5cbea), color(0x83e8d0))
        case .day: return (color(0xeef9fc), color(0x183354), color(0x537186), color(0x087e80))
        case .light: return (color(0xFFFCF7), color(0x252320), color(0x706B65), color(0xC54030))
        case .dark: return (color(0x242427), color(0xFAF9F6), color(0xBCB8B4), color(0xFF8979))
        case .sage: return (color(0xE5F0E8), color(0x183C34), color(0x49675D), color(0x217460))
        case .dusk: return (color(0x27243F), color(0xFBF6FF), color(0xC8BFDF), color(0xFFBE93))
        }
    }
}

enum CardMaterial: String { case solid, glass, frost }

enum CardMark: String, CaseIterable { case todo, birthday, event }

struct CardItem {
    var id = ""
    var title = ""
    /// 右侧那一列天数：逾期 2 天 / 今天 / 364 天后。
    var trailing = ""
    /// 右侧那一列日期：12/24，跨年写成 2027/12/24。
    var date = ""
    var late = false
    var order = 0
    /// todo / birthday / event：生日与纪念日没有勾选圈，换成一颗小圆点。
    var kind = "todo"
    /// 悬停提示和单击轻预览里的补充说明：截止时间、每年重复、起始日期等。
    var detail = ""
    var pinKey: String { id.isEmpty ? "" : "\(kind):\(id)" }

    func matchesPin(_ key: String) -> Bool {
        !key.isEmpty && (key == pinKey || key == (kind == "todo" ? id : title))
    }
}

struct CardContent {
    var privateMode = false
    var theme: CardTheme = .ocean
    var material: CardMaterial = .solid
    var photoPath = ""
    var canAdd = true
    var year = 0
    var monthNumber = 0
    var currentMonth = true
    var visibleKinds = Set(CardMark.allCases)
    var section = "汇总"
    var firstColumn = 0
    var dayCount = 0
    var marks: [Int: Set<CardMark>] = [:]
    var dayLabels: [Int: String] = [:]
    var weekday = ""
    var day = ""
    var month = ""
    var lunar = ""
    var summary = ""
    var next = ""
    var items: [CardItem] = []
    /// 三种来源合成的完整时间线，以及各自的总数（卡片按自己勾选的那几项过滤）。
    var all: [CardItem] = []
    var counts: [String: Int] = [:]
    var emptyText: [String: String] = [:]
    /// 月历上某一天的全部安排，供单击日期时的轻预览使用。
    var dayItems: [Int: [CardItem]] = [:]
}


struct CardPeekModel {
    struct Row {
        var kind: String
        var title: String
        var trailing: String = ""
    }

    var kind = ""
    var eyebrow = ""
    var title = ""
    var primary = ""
    var secondary = ""
    var rows: [Row] = []
    var late = false
    var footer = "单击预览 · 双击打开详情"
}

/// 把系统小组件做不到的「点一下先看看」补上：不抢焦点的小浮层，只放这一条的关键信息。
final class CardPeekView: NSView {
    static let width: CGFloat = 306

    private let model: CardPeekModel
    private let palette: (paper: NSColor, ink: NSColor, secondary: NSColor, accent: NSColor)
    private let dark: Bool

    init(frame: NSRect, model: CardPeekModel, palette: (paper: NSColor, ink: NSColor, secondary: NSColor, accent: NSColor), dark: Bool) {
        self.model = model
        self.palette = palette
        self.dark = dark
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    private static func attributes(_ font: NSFont, _ color: NSColor, lineBreak: NSLineBreakMode = .byWordWrapping) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = lineBreak
        style.lineSpacing = 1
        style.minimumLineHeight = font.pointSize * 1.16
        style.maximumLineHeight = font.pointSize * 1.16
        return [.font: font, .foregroundColor: color, .paragraphStyle: style]
    }

    private static func textHeight(_ value: String, font: NSFont, width: CGFloat, maxHeight: CGFloat) -> CGFloat {
        guard !value.isEmpty else { return 0 }
        let rect = (value as NSString).boundingRect(
            with: NSSize(width: width, height: maxHeight),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes(font, .labelColor)
        )
        return ceil(rect.height)
    }

    static func height(for model: CardPeekModel) -> CGFloat {
        let inner = width - 28
        var h: CGFloat = 12 + 15 + 6
        h += min(42, max(20, textHeight(model.title, font: rounded(16, .semibold), width: inner, maxHeight: 42)))
        h += 5 + 16
        if !model.secondary.isEmpty {
            h += 4 + min(34, textHeight(model.secondary, font: rounded(11.5), width: inner, maxHeight: 34))
        }
        if !model.rows.isEmpty {
            h += 6 + CGFloat(model.rows.count) * 20
        }
        h += 25 + 10
        return ceil(h)
    }

    private func tint(for kind: String) -> NSColor {
        if kind == "birthday" || kind == "event" { return CardStyle.kindColor(kind, dark: dark) }
        return palette.accent
    }

    override func draw(_ dirtyRect: NSRect) {
        let surfaceRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let surface = NSBezierPath(roundedRect: surfaceRect, xRadius: 16, yRadius: 16)
        palette.paper.withAlphaComponent(0.985).setFill()
        surface.fill()
        palette.ink.withAlphaComponent(0.14).setStroke()
        surface.lineWidth = 1
        surface.stroke()

        let inner = bounds.width - 28
        var y: CGFloat = 12
        let accent = tint(for: model.kind)

        let dot = NSBezierPath(ovalIn: NSRect(x: 14, y: y + 4, width: 6, height: 6))
        accent.setFill()
        dot.fill()
        let eyebrowAttrs = Self.attributes(Self.rounded(10.5, .semibold), accent, lineBreak: .byTruncatingTail)
        (model.eyebrow as NSString).draw(at: NSPoint(x: 26, y: y - 1), withAttributes: eyebrowAttrs)
        y += 15 + 6

        let titleFont = Self.rounded(16, .semibold)
        let titleAttrs = Self.attributes(titleFont, palette.ink)
        let titleHeight = min(42, max(20, Self.textHeight(model.title, font: titleFont, width: inner, maxHeight: 42)))
        (model.title as NSString).draw(with: NSRect(x: 14, y: y, width: inner, height: titleHeight),
                                       options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: titleAttrs)
        y += titleHeight + 5

        let primaryColor = model.late ? CardStyle.lateColor(dark) : accent
        let primaryAttrs = Self.attributes(Self.rounded(12.5, .medium), primaryColor, lineBreak: .byTruncatingTail)
        (model.primary as NSString).draw(with: NSRect(x: 14, y: y, width: inner, height: 17),
                                         options: [.usesLineFragmentOrigin], attributes: primaryAttrs)
        y += 16
        if !model.secondary.isEmpty {
            y += 4
            let secondaryFont = Self.rounded(11.5)
            let secondaryAttrs = Self.attributes(secondaryFont, palette.secondary, lineBreak: .byTruncatingTail)
            let secondaryHeight = min(34, Self.textHeight(model.secondary, font: secondaryFont, width: inner, maxHeight: 34))
            (model.secondary as NSString).draw(with: NSRect(x: 14, y: y, width: inner, height: secondaryHeight),
                                               options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: secondaryAttrs)
            y += secondaryHeight
        }
        if !model.rows.isEmpty {
            y += 6
            for row in model.rows.prefix(4) {
                let color = tint(for: row.kind)
                if row.kind == "event" {
                    let diamond = NSBezierPath()
                    let c = NSPoint(x: 18, y: y + 9)
                    let r: CGFloat = 3.2
                    diamond.move(to: NSPoint(x: c.x, y: c.y - r))
                    diamond.line(to: NSPoint(x: c.x + r, y: c.y))
                    diamond.line(to: NSPoint(x: c.x, y: c.y + r))
                    diamond.line(to: NSPoint(x: c.x - r, y: c.y))
                    diamond.close()
                    color.setFill()
                    diamond.fill()
                } else {
                    let mark = NSBezierPath(ovalIn: NSRect(x: 14.5, y: y + 5.5, width: 7, height: 7))
                    if row.kind == "todo" {
                        color.setStroke()
                        mark.lineWidth = 1.4
                        mark.stroke()
                    } else {
                        color.setFill()
                        mark.fill()
                    }
                }
                let trailingWidth: CGFloat = row.trailing.isEmpty ? 0 : 74
                let rowAttrs = Self.attributes(Self.rounded(12), palette.ink, lineBreak: .byTruncatingTail)
                (row.title as NSString).draw(with: NSRect(x: 26, y: y, width: inner - 12 - trailingWidth, height: 18),
                                             options: [.usesLineFragmentOrigin], attributes: rowAttrs)
                if !row.trailing.isEmpty {
                    let trailAttrs = Self.attributes(Self.rounded(10.5), palette.secondary, lineBreak: .byTruncatingTail)
                    let size = (row.trailing as NSString).size(withAttributes: trailAttrs)
                    (row.trailing as NSString).draw(at: NSPoint(x: bounds.maxX - 14 - size.width, y: y + 2), withAttributes: trailAttrs)
                }
                y += 20
            }
        }

        let dividerY = bounds.height - 25
        palette.ink.withAlphaComponent(0.10).setFill()
        NSRect(x: 14, y: dividerY, width: inner, height: 1).fill()
        let footerAttrs = Self.attributes(Self.rounded(10.5), palette.secondary.withAlphaComponent(0.78), lineBreak: .byTruncatingTail)
        (model.footer as NSString).draw(at: NSPoint(x: 14, y: dividerY + 6), withAttributes: footerAttrs)
    }
}

private final class CardPeekPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class CardView: NSView {

    static func preview(_ content: CardContent, size: CardSize, appearance: NSAppearance, rows: Int = 5) -> Data? {
        let dimensions = size == .wide ? NSSize(width: size.size.width, height: 68 + CGFloat(rows) * 24) : size.size
        let view = CardView(frame: NSRect(origin: .zero, size: dimensions))
        view.appearance = appearance
        view.maxRows = rows
        view.content = content
        view.cardSize = size
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(dimensions.width) * 2, height: Int(dimensions.height) * 2,
                bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: dimensions.height * 2)
        context.scaleBy(x: 2, y: -2)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        view.draw(view.bounds)
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    static func peekPreview(_ model: CardPeekModel, theme: CardTheme = .ocean, dark: Bool = true, padding: CGFloat = 18) -> Data? {
        let size = NSSize(width: CardPeekView.width, height: CardPeekView.height(for: model))
        let dimensions = NSSize(width: size.width + padding * 2, height: size.height + padding * 2)
        let view = CardPeekView(frame: NSRect(origin: .zero, size: size), model: model,
                                palette: theme.palette(darkMode: dark), dark: dark)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(dimensions.width) * 2, height: Int(dimensions.height) * 2,
                bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: dimensions.height * 2)
        context.scaleBy(x: 2, y: -2)
        context.translateBy(x: padding, y: padding)
        context.setShadow(offset: CGSize(width: 0, height: -5), blur: 14, color: NSColor.black.withAlphaComponent(0.32).cgColor)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        view.draw(view.bounds)
        guard let image = context.makeImage() else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    weak var backdrop: NSVisualEffectView?
    var content = CardContent() {
        didSet {
            rowOffset = min(rowOffset, lastOffset)
            pendingPin = nil
            hover = nil
            hidePeek(animated: false)
            backdrop?.isHidden = content.material != .frost || reduceTransparency || !content.photoPath.isEmpty
            backdrop?.state = .active
            backdrop?.appearance = NSAppearance(named: darkPaper ? .darkAqua : .aqua)
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }
    var cardSize: CardSize = .small { didSet { showFirstRow() } }
    private var wide: Bool { cardSize == .wide }
    private var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    private var darkPaper: Bool {
        content.theme == .system ? dark : [.ocean, .dark, .dusk].contains(content.theme)
    }
    private static let fish = Bundle.main.url(forResource: "Fish", withExtension: "svg").flatMap { NSImage(contentsOf: $0) }
    private var addRect: NSRect { NSRect(x: bounds.maxX - 39, y: 8, width: 30, height: 30) }
    private var rowStart: CGFloat { wide ? 40 : 102 }
    private var rowStep: CGFloat { wide ? 24 : 31 }
    private var rowLeft: CGFloat { wide ? 132 : 13 }
    private var rowWidth: CGFloat { bounds.width - rowLeft - 14 }
    private var capacity: Int { wide ? maxRows : 3 }
    private var lastOffset: Int { max(0, content.items.count - 1) / capacity * capacity }
    private var visibleRows: ArraySlice<CardItem> { content.items.dropFirst(rowOffset).prefix(capacity) }
    private var rowOffset = 0
    private var scrollAcc: CGFloat = 0
    private var monthScrollAcc: CGFloat = 0
    private var monthSwipeConsumed = false
    var pinnedID = ""
    var maxRows = 5 { didSet { showFirstRow() } }
    var onPin: ((String, Bool) -> Void)?
    var onMonthStep: ((Int) -> Void)?
    var onDay: ((String) -> Void)?
    var onAdd: ((String?) -> Void)?
    var onComplete: ((String) -> Void)?
    private var pendingPin: (String, Bool)?
    private var peekPanel: NSPanel?
    private var peekTimer: Timer?
    private var peekToken: String?
    private var pendingSingleClick: DispatchWorkItem?
    private static weak var activePeek: CardView?

    deinit {
        pendingSingleClick?.cancel()
        peekTimer?.invalidate()
        if let panel = peekPanel {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if newWindow == nil { hidePeek(animated: false) }
        super.viewWillMove(toWindow: newWindow)
    }

    private func rowRect(_ index: Int) -> NSRect {
        NSRect(x: rowLeft, y: rowStart + CGFloat(index) * rowStep, width: rowWidth, height: rowStep)
    }
    private func rowItem(at point: NSPoint) -> CardItem? {
        guard cardSize != .month, cardSize != .big else { return nil }
        return visibleRows.enumerated().first { rowRect($0.offset).contains(point) }?.element
    }

    // MARK: 大数字卡

    /// 大数字卡展示的候选节点：优先生日、纪念日；没有特殊节点时才轮到待办。
    /// 排序与列表卡一致：天数升序，同级生日在前。
    var nodeOptions: [CardItem] {
        let sorted = content.items.sorted { a, b in
            if a.order != b.order { return a.order < b.order }
            if (a.kind == "todo") != (b.kind == "todo") { return a.kind != "todo" }
            return (a.title, a.id) < (b.title, b.id)
        }
        let specials = sorted.filter { $0.kind != "todo" }
        return specials.isEmpty ? sorted : specials
    }

    /// 当前显示的那一个节点：右键选中的（固定）优先，否则取最近的。
    private var featuredItem: CardItem? {
        if let pinned = content.items.first(where: { $0.matchesPin(pinnedID) }) { return pinned }
        return nodeOptions.first
    }

    private var cycleRect: NSRect { NSRect(x: bounds.maxX - 94, y: bounds.height - 38, width: 76, height: 24) }
    private var nodeSwap: CGFloat = 1
    private var nodeSwapTimer: Timer?
    private var nodeSwapStart: TimeInterval = 0

    /// 切换节点时让中间的日期信息轻轻上移淡入；开启「减少动态效果」时直接到位。
    private func animateNodeSwap() {
        nodeSwapTimer?.invalidate()
        nodeSwapTimer = nil
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            nodeSwap = 1
            needsDisplay = true
            return
        }
        nodeSwap = 0
        nodeSwapStart = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            let t = min(1, (ProcessInfo.processInfo.systemUptime - self.nodeSwapStart) / 0.26)
            let eased = 1 - pow(1 - t, 3)
            self.nodeSwap = CGFloat(t >= 1 ? 1 : eased)
            self.needsDisplay = true
            if t >= 1 {
                timer.invalidate()
                self.nodeSwapTimer = nil
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        nodeSwapTimer = timer
        needsDisplay = true
    }

    private static var photoCache: [String: NSImage] = [:]
    private var bigPhoto: NSImage? {
        let path = content.photoPath
        guard !path.isEmpty else { return nil }
        if let cached = Self.photoCache[path] { return cached }
        guard let image = NSImage(contentsOfFile: path) else { return nil }
        Self.photoCache[path] = image
        return image
    }

    private func bigMetric(_ item: CardItem) -> (prefix: String, number: String, unit: String, late: Bool) {
        let text = item.trailing.trimmingCharacters(in: .whitespaces)
        let digits = Int(text.components(separatedBy: CharacterSet.decimalDigits.inverted).joined())
        if text.contains("今天") || text.contains("就是今天") { return ("", "今天", "", false) }
        if text.contains("逾期") { return ("逾期", digits.map(String.init) ?? "0", "天", true) }
        if text.contains("明天") { return ("还有", "1", "天", false) }
        if text.contains("已") && text.contains("天") { return ("已经", digits.map(String.init) ?? "0", "天", false) }
        if text.contains("天后") { return ("还有", digits.map(String.init) ?? "0", "天后", false) }
        if text.contains("天") { return ("还有", digits.map(String.init) ?? "0", "天", false) }
        if text == "无日期" { return ("", "——", "", false) }
        return ("", text, "", false)
    }

    private func prettyDate(_ raw: String) -> String {
        let parts = raw.split(separator: "/").map(String.init)
        guard parts.count >= 2, let month = Int(parts[parts.count - 2]), let day = Int(parts[parts.count - 1]) else { return raw }
        let currentYear = Calendar.current.component(.year, from: Date())
        let year = parts.count >= 3 ? (Int(parts[0]) ?? currentYear) : currentYear
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        let date = Calendar.current.date(from: components)
        let weekday = date.map { ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][Calendar.current.component(.weekday, from: $0) - 1] } ?? ""
        let prefix = parts.count >= 3 ? "\(year) 年 " : ""
        return "\(prefix)\(month) 月 \(day) 日" + (weekday.isEmpty ? "" : " · \(weekday)")
    }

    private func kindTitle(_ kind: String) -> String {
        switch kind {
        case "birthday": return "生日"
        case "event": return "纪念日"
        default: return "待办"
        }
    }

    func showFirstRow() { setRowOffset(0) }

    private func setRowOffset(_ value: Int) {
        rowOffset = max(0, min(value, lastOffset))
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func scrollWheel(with event: NSEvent) {
        if cardSize == .month {
            if event.phase == .began {
                monthScrollAcc = 0
                monthSwipeConsumed = false
            }
            if event.phase == .ended {
                monthScrollAcc = 0
                monthSwipeConsumed = false
                return super.scrollWheel(with: event)
            }
            guard event.momentumPhase.isEmpty else { return super.scrollWheel(with: event) }
            let deltaX = event.scrollingDeltaX
            let deltaY = event.scrollingDeltaY
            guard deltaX != 0, abs(deltaX) > abs(deltaY) * 1.15 else { return super.scrollWheel(with: event) }
            monthScrollAcc += event.hasPreciseScrollingDeltas ? deltaX : (deltaX > 0 ? 32 : -32)
            guard abs(monthScrollAcc) >= 32 else { return }
            if !event.phase.isEmpty {
                guard !monthSwipeConsumed else { return }
                monthSwipeConsumed = true
            }
            activate(.monthStep(monthScrollAcc > 0 ? -1 : 1))
            monthScrollAcc = 0
            return
        }
        guard cardSize != .month, lastOffset > 0 else { return super.scrollWheel(with: event) }
        if event.phase == .began { scrollAcc = 0 }
        guard event.momentumPhase.isEmpty else { return }
        let delta = event.scrollingDeltaY
        guard delta != 0 else { return }
        scrollAcc += event.hasPreciseScrollingDeltas ? delta : (delta > 0 ? 32 : -32)
        guard abs(scrollAcc) >= 32 else { return }
        activate(.rowPage(scrollAcc > 0 ? -1 : 1))
        scrollAcc = 0
    }

    @objc private func togglePinItem(_ sender: NSMenuItem) {
        guard let pending = pendingPin else { return }
        onPin?(pending.0, pending.1)
    }

    @objc private func addForDay(_ sender: NSMenuItem) {
        guard content.canAdd, let date = sender.representedObject as? String else { return }
        onAdd?(date)
    }

    private enum Target: Equatable {
        case open, add, complete(String), rowPage(Int), monthStep(Int), date(String), item(String), cycle
    }
    private var pressed: Target?
    private var hover: Target?
    private var tracking: NSTrackingArea?
    private var completingID: String?
    var onTap: (() -> Void)?
    var onItem: ((CardItem) -> Void)?
    var onMoveEnd: ((NSPoint, Bool) -> Void)?
    var makeMenu: (() -> NSMenu?)?
    var locked = false {
        didSet {
            toolTip = locked
                ? (cardSize == .month ? "单击预览 · 双击打开 · 触控板横向轻扫换月 · 右键解锁" : "单击预览 · 双击打开 · 位置已锁定 · 右键解锁")
                : (cardSize == .month ? "单击预览 · 双击打开 · 触控板横向轻扫换月 · 拖动摆放 · 右键设置" : "单击预览 · 双击打开 · 拖动摆放 · 按住 Option 松开可取消吸附")
            window?.invalidateCursorRects(for: self)
        }
    }

    private var dragOrigin: NSPoint = .zero
    private var windowOrigin: NSPoint = .zero
    private var moved = false

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        if let tracking { removeTrackingArea(tracking) }
        let next = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(next)
        tracking = next
        super.updateTrackingAreas()
    }
    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let value = hit(point)
        let hint = controls.first { $0.1 == value }?.2
        let row = rowItem(at: point).map { [$0.title, $0.date, $0.trailing].filter { !$0.isEmpty }.joined(separator: " · ") + " · 单击预览 · 双击打开" }
        let big = cardSize == .big
            ? featuredItem.map { [$0.kind == "birthday" ? "生日" : ($0.kind == "event" ? "纪念日" : "待办"), $0.title, $0.date, $0.trailing].filter { !$0.isEmpty }.joined(separator: " · ") + " · 单击预览 · 双击打开" }
            : nil
        let text = hint ?? row ?? big ?? (cardSize == .month
            ? (locked ? "单击预览 · 双击打开 · 触控板横向轻扫换月 · 右键解锁" : "单击预览 · 双击打开 · 触控板横向轻扫换月 · 拖动摆放 · 右键设置")
            : (locked ? "单击预览 · 双击打开 · 右键解锁" : "单击预览 · 双击打开 · 拖动摆放 · 右键设置"))
        if toolTip != text { toolTip = text }
        if hover != value {
            hover = value
            needsDisplay = true
        }
    }
    override func mouseExited(with event: NSEvent) {
        hover = nil
        toolTip = nil
        needsDisplay = true
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        hidePeek(animated: false)
        let menu = makeMenu?() ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        if content.canAdd, case .date(let value) = hit(point) {
            let entry = NSMenuItem(title: "添加 \(value) 的待办", action: #selector(addForDay(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = value
            menu.insertItem(entry, at: 0)
            menu.insertItem(.separator(), at: 1)
            return menu
        }
        guard let item = rowItem(at: point) else { return menu }
        let key = item.pinKey
        guard !key.isEmpty else { return menu }
        let isPinned = item.matchesPin(pinnedID)
        pendingPin = (key, !isPinned)
        let entry = NSMenuItem(title: isPinned ? "取消固定「\(item.title)」" : "固定「\(item.title)」在最上面",
                               action: #selector(togglePinItem(_:)), keyEquivalent: "")
        entry.target = self
        menu.insertItem(entry, at: 0)
        menu.insertItem(.separator(), at: 1)
        return menu
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: locked ? .pointingHand : .openHand)
        for (rect, _, _) in controls {
            addCursorRect(rect, cursor: .pointingHand)
        }
    }

    private var monthColumns: CGFloat { (bounds.width - 34) / 7 }
    private var monthRows: CGFloat { CGFloat(max(5, (content.firstColumn + content.dayCount + 6) / 7)) }
    private var monthRowHeight: CGFloat { (bounds.height - 115) / monthRows }
    private func dayRect(_ day: Int) -> NSRect {
        let slot = content.firstColumn + day - 1
        return NSRect(x: 17 + CGFloat(slot % 7) * monthColumns, y: 76 + CGFloat(slot / 7) * monthRowHeight,
                      width: monthColumns, height: monthRowHeight)
    }
    private func isoDate(_ day: Int) -> String {
        String(format: "%04d-%02d-%02d", content.year, content.monthNumber, day)
    }
    private func monthButton(_ delta: Int) -> NSRect {
        let reserve: CGFloat = content.canAdd ? 42 : 0
        return NSRect(x: bounds.width - reserve - 105 + CGFloat(delta + 1) * 30, y: 10, width: 28, height: 29)
    }
    private func pageButton(_ delta: Int) -> NSRect {
        NSRect(x: delta < 0 ? rowLeft : bounds.maxX - 37, y: bounds.height - 24, width: 23, height: 20)
    }
    private var controls: [(NSRect, Target, String)] {
        var result: [(NSRect, Target, String)] = []
        if cardSize == .big {
            if nodeOptions.count > 1 { result.append((cycleRect, .cycle, "换一个节点")) }
            return result
        }
        if content.canAdd { result.append((addRect, .add, "快速添加待办")) }
        if cardSize == .month {
            result += [(-1, "上个月"), (0, "回到本月"), (1, "下个月")].map { (monthButton($0.0), .monthStep($0.0), $0.1) }
            if content.year > 0, (1...12).contains(content.monthNumber), content.dayCount > 0 {
                result += (1...content.dayCount).map { day in
                    var label = "预览 \(content.monthNumber) 月 \(day) 日安排"
                    if let lunar = content.dayLabels[day] { label += " · \(lunar)" }
                    if let marks = content.marks[day] {
                        let names = [(.todo, "待办"), (.birthday, "生日"), (.event, "纪念日")] as [(CardMark, String)]
                        label += " · 有" + names.filter { marks.contains($0.0) }.map { $0.1 }.joined(separator: "、")
                    }
                    label += " · 双击打开"
                    if content.canAdd { label += " · ⌥ 点击添加" }
                    return (dayRect(day), .date(isoDate(day)), label)
                }
            }
        } else {
            result += visibleRows.enumerated().compactMap { index, item in
                guard item.kind == "todo", !item.id.isEmpty else { return nil }
                var rect = rowRect(index)
                rect.size.width = 26
                return (rect, .complete(item.id), "完成：\(item.title)")
            }
            for (index, item) in visibleRows.enumerated() {
                let label = [item.title, item.date, item.trailing].filter { !$0.isEmpty }.joined(separator: " · ")
                result.append((rowRect(index), .item(item.pinKey), "预览：\(label) · 双击打开"))
            }
            if rowOffset > 0 { result.append((pageButton(-1), .rowPage(-1), "上一页")) }
            if rowOffset < lastOffset { result.append((pageButton(1), .rowPage(1), "下一页")) }
        }
        return result
    }

    private func hit(_ point: NSPoint) -> Target {
        controls.first { $0.0.contains(point) }?.1 ?? .open
    }

    // MARK: 单击轻预览

    private func peekToken(for target: Target) -> String {
        switch target {
        case .item(let key): return "item:\(key)"
        case .date(let value): return "date:\(value)"
        case .open:
            if cardSize == .big { return "big:\(featuredItem?.pinKey ?? "open")" }
            return "open:\(cardSize.rawValue)"
        default: return ""
        }
    }

    private func itemPeek(_ item: CardItem) -> CardPeekModel {
        let dateText = item.date.isEmpty ? "" : prettyDate(item.date)
        let trailing = item.trailing.trimmingCharacters(in: .whitespacesAndNewlines)
        var primaryParts: [String] = []
        if !dateText.isEmpty { primaryParts.append(dateText) }
        if !trailing.isEmpty { primaryParts.append(trailing) }
        let primary = primaryParts.isEmpty ? "暂无日期" : primaryParts.joined(separator: " · ")
        var secondary = item.detail
        if secondary.isEmpty {
            switch item.kind {
            case "birthday": secondary = "每年重复"
            case "event": secondary = "纪念日节点"
            default: secondary = "双击打开可编辑或完成"
            }
        }
        return CardPeekModel(
            kind: item.kind,
            eyebrow: kindTitle(item.kind),
            title: item.title.isEmpty ? "未命名" : item.title,
            primary: primary,
            secondary: secondary,
            rows: [],
            late: item.late
        )
    }

    private func datePeek(_ value: String) -> CardPeekModel? {
        guard let date = dayFormatter.date(from: value) else { return nil }
        let calendar = Calendar.current
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let weekday = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][calendar.component(.weekday, from: date) - 1]
        let isToday = value == dayFormatter.string(from: Date())
        let lunar = lunarLabel(date)
        let title = "\(month) 月 \(day) 日 · \(weekday)" + (isToday ? " · 今天" : "")
        if content.privateMode {
            return CardPeekModel(kind: "", eyebrow: "日期", title: title,
                                 primary: lunar.isEmpty ? "内容已隐藏" : "农历\(lunar) · 内容已隐藏",
                                 secondary: "隐私模式下只显示日期与农历")
        }
        let items = content.dayItems[day] ?? []
        var primaryParts: [String] = []
        if !lunar.isEmpty { primaryParts.append("农历\(lunar)") }
        primaryParts.append(items.isEmpty ? "没有安排" : "共 \(items.count) 项")
        var secondary = ""
        if items.isEmpty {
            secondary = content.canAdd ? "双击打开应用 · 按住 Option 点击日期可添加待办" : "双击打开应用查看这一天"
        } else if items.count > 4 {
            secondary = "还有 \(items.count - 4) 项，双击打开查看全部"
        }
        let rows = items.prefix(4).map { CardPeekModel.Row(kind: $0.kind, title: $0.title, trailing: $0.trailing) }
        return CardPeekModel(kind: "", eyebrow: "日期", title: title,
                             primary: primaryParts.joined(separator: " · "), secondary: secondary, rows: Array(rows))
    }

    private func summaryPeek() -> CardPeekModel {
        let title = "\(content.month) \(content.day) 日 · \(content.weekday)"
        if content.privateMode {
            return CardPeekModel(kind: "", eyebrow: "今日速览", title: title,
                                 primary: content.lunar.isEmpty ? "内容已隐藏" : "农历\(content.lunar) · 内容已隐藏",
                                 secondary: "隐私模式下只显示日期与农历")
        }
        let visible = content.all.filter { item in
            guard let mark = CardMark(rawValue: item.kind) else { return true }
            return content.visibleKinds.contains(mark)
        }
        var countParts: [String] = []
        if content.visibleKinds.contains(.todo) { countParts.append("待办 \(content.counts["todo"] ?? 0)") }
        if content.visibleKinds.contains(.birthday) { countParts.append("生日 \(content.counts["birthday"] ?? 0)") }
        if content.visibleKinds.contains(.event) { countParts.append("纪念日 \(content.counts["event"] ?? 0)") }
        let primary = countParts.isEmpty ? "今天没有安排" : countParts.joined(separator: " · ")
        let rows = visible.prefix(3).map { CardPeekModel.Row(kind: $0.kind, title: $0.title, trailing: $0.trailing) }
        return CardPeekModel(kind: "", eyebrow: "今日速览", title: title,
                             primary: primary, secondary: content.lunar.isEmpty ? "" : "农历\(content.lunar)",
                             rows: Array(rows))
    }

    private func monthPeek() -> CardPeekModel {
        let title = "\(content.year) 年 \(content.monthNumber) 月"
        if content.privateMode {
            return CardPeekModel(kind: "", eyebrow: "月历", title: title, primary: "内容已隐藏",
                                 secondary: "隐私模式下只显示日期与农历")
        }
        let days = content.dayItems.keys.sorted()
        let total = content.dayItems.values.reduce(0) { $0 + $1.count }
        let primary = total == 0 ? "这个月还没有安排" : "\(days.count) 天有安排 · 共 \(total) 项"
        let rows: [CardPeekModel.Row] = days.prefix(3).compactMap { day in
            guard let first = content.dayItems[day]?.first, let list = content.dayItems[day] else { return nil }
            return CardPeekModel.Row(kind: first.kind, title: "\(day) 日 · \(first.title)",
                                     trailing: list.count > 1 ? "等 \(list.count) 项" : first.trailing)
        }
        return CardPeekModel(kind: "", eyebrow: "月历", title: title, primary: primary,
                             secondary: total == 0 ? "双击打开应用查看整月" : "点具体日期看当天安排",
                             rows: rows)
    }

    private func peekModel(for target: Target) -> CardPeekModel? {
        switch target {
        case .item(let key):
            guard let item = content.all.first(where: { $0.pinKey == key }) ?? content.items.first(where: { $0.pinKey == key }) else { return nil }
            return itemPeek(item)
        case .date(let value):
            return datePeek(value)
        case .open:
            if cardSize == .big, let item = featuredItem { return itemPeek(item) }
            if cardSize == .month { return monthPeek() }
            return summaryPeek()
        default:
            return nil
        }
    }

    private func hidePeek(animated: Bool = true) {
        peekTimer?.invalidate()
        peekTimer = nil
        if Self.activePeek === self { Self.activePeek = nil }
        guard let panel = peekPanel else { peekToken = nil; return }
        peekPanel = nil
        peekToken = nil
        let finish = {
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }
        if animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.14
                panel.animator().alphaValue = 0
            }, completionHandler: finish)
        } else {
            finish()
        }
    }

    private func showPeek(for target: Target, at point: NSPoint) {
        guard let window, let model = peekModel(for: target) else { return }
        let token = peekToken(for: target)
        if peekPanel != nil, peekToken == token {
            hidePeek(animated: true)
            return
        }
        if let other = Self.activePeek, other !== self { other.hidePeek(animated: false) }
        hidePeek(animated: false)
        Self.activePeek = self
        let size = NSSize(width: CardPeekView.width, height: CardPeekView.height(for: model))
        let view = CardPeekView(frame: NSRect(origin: .zero, size: size), model: model,
                                palette: content.theme.palette(darkMode: dark), dark: dark)
        let panel = CardPeekPanel(contentRect: NSRect(origin: .zero, size: size),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: window.level.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .transient]
        panel.isReleasedWhenClosed = false
        panel.contentView = view

        let cardFrame = window.frame
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? cardFrame
        let gap: CGFloat = 8
        var x = cardFrame.midX - size.width / 2
        x = min(max(visible.minX + 8, x), max(visible.minX + 8, visible.maxX - size.width - 8))
        var y = cardFrame.maxY + gap
        if y + size.height > visible.maxY {
            y = cardFrame.minY - size.height - gap
        }
        if y < visible.minY + 8 {
            y = min(max(visible.minY + 8, cardFrame.minY), max(visible.minY + 8, visible.maxY - size.height - 8))
        }
        let finalOrigin = NSPoint(x: x, y: y)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrameOrigin(reduceMotion ? finalOrigin : NSPoint(x: x, y: y - 6))
        panel.alphaValue = 0
        peekPanel = panel
        peekToken = token
        window.addChildWindow(panel, ordered: .above)
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0 : 0.18
            panel.animator().alphaValue = 1
            if !reduceMotion { panel.animator().setFrameOrigin(finalOrigin) }
        }
        let timer = Timer(timeInterval: 5.2, repeats: false) { [weak self, weak panel] _ in
            guard let self, let panel, self.peekPanel === panel else { return }
            self.hidePeek(animated: true)
        }
        RunLoop.main.add(timer, forMode: .common)
        peekTimer = timer
        _ = point
    }

    private final class AccessibleButton: NSAccessibilityElement {
        var perform: (() -> Bool)?
        override func accessibilityPerformPress() -> Bool { perform?() ?? false }
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityLabel() -> String? {
        if cardSize == .big, let item = featuredItem {
            return "菜鱼日历 · \(kindTitle(item.kind)) · \(item.title) · \(item.trailing)"
        }
        return "菜鱼日历 · \(content.month)\(content.currentMonth ? content.day + " 日" : "") · \(content.summary)"
    }
    override func accessibilityChildren() -> [Any]? {
        guard let window else { return [] }
        let openLabel = cardSize == .big ? (featuredItem.map { "打开：\($0.title)" } ?? "打开菜鱼日历小助手") : "打开菜鱼日历小助手"
        let visible = controls + [(NSRect(x: 13, y: 12, width: 90, height: 25), .open, openLabel)]
        return visible.map { rect, action, title in
            let element = AccessibleButton()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(title)
            element.setAccessibilityFrame(window.convertToScreen(convert(rect, to: nil)))
            element.perform = { [weak self] in
                guard let self, action == .open || self.controls.contains(where: { $0.1 == action }) else { return false }
                self.activate(action)
                return true
            }
            return element
        }
    }

    private func performOpen(_ target: Target) {
        switch target {
        case .open:
            hidePeek(animated: false)
            if cardSize == .big, let item = featuredItem { onItem?(item) }
            else { onTap?() }
        case .item(let key):
            guard let item = content.all.first(where: { $0.pinKey == key }) ?? content.items.first(where: { $0.pinKey == key }) else { return }
            hidePeek(animated: false)
            onItem?(item)
        case .date(let value):
            hidePeek(animated: false)
            onDay?(value)
        default:
            break
        }
    }

    private func scheduleSingleClick(for target: Target, at point: NSPoint) {
        pendingSingleClick?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pendingSingleClick = nil
            self.showPeek(for: target, at: point)
        }
        pendingSingleClick = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
    }

    private func activate(_ target: Target) {
        switch target {
        case .open, .item, .date:
            performOpen(target)
        case .add:
            hidePeek(animated: false)
            onAdd?(nil)
        case .complete(let id):
            guard completingID == nil else { return }
            hidePeek(animated: false)
            completingID = id
            needsDisplay = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                self?.completingID = nil
                self?.onComplete?(id)
            }
        case .rowPage(let direction):
            hidePeek(animated: false)
            setRowOffset(rowOffset + direction * capacity)
        case .monthStep(let direction):
            hidePeek(animated: false)
            onMonthStep?(direction)
        case .cycle:
            hidePeek(animated: false)
            let options = nodeOptions
            guard options.count > 1, let current = featuredItem,
                  let index = options.firstIndex(where: { $0.pinKey == current.pinKey }) else {
                if let first = options.first { onPin?(first.pinKey, true) }
                return
            }
            onPin?(options[(index + 1) % options.count].pinKey, true)
            animateNodeSwap()
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        if let other = Self.activePeek, other !== self { other.hidePeek(animated: false) }
        pendingSingleClick?.cancel()
        pendingSingleClick = nil
        dragOrigin = window.convertPoint(toScreen: event.locationInWindow)
        windowOrigin = window.frame.origin
        pressed = hit(convert(event.locationInWindow, from: nil))
        moved = false
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let point = NSEvent.mouseLocation
        let dx = point.x - dragOrigin.x
        let dy = point.y - dragOrigin.y
        guard moved || hypot(dx, dy) >= 3 else { return }
        moved = true
        let canDrag: Bool = {
            switch pressed { case .open, .item: return true; default: return false }
        }()
        guard !locked, canDrag else { return }
        NSCursor.closedHand.set()
        window?.setFrameOrigin(NSPoint(x: windowOrigin.x + dx, y: windowOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = nil
            needsDisplay = true
        }
        guard moved else {
            let point = convert(event.locationInWindow, from: nil)
            let target = hit(point)
            guard pressed == target else { return }
            if content.canAdd, event.modifierFlags.contains(.option), case .date(let date) = target {
                hidePeek(animated: false)
                onAdd?(date)
                return
            }
            if event.clickCount >= 2 {
                pendingSingleClick?.cancel()
                pendingSingleClick = nil
                performOpen(target)
                return
            }
            switch target {
            case .open, .item, .date:
                scheduleSingleClick(for: target, at: point)
            default:
                activate(target)
            }
            return
        }
        let canDrag: Bool = {
            switch pressed { case .open, .item: return true; default: return false }
        }()
        guard !locked, canDrag else { return }
        NSCursor.openHand.set()
        onMoveEnd?(NSEvent.mouseLocation, !event.modifierFlags.contains(.option))
    }

    private var dark: Bool {
        effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private func rounded(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    override func draw(_ dirtyRect: NSRect) {
        let (paper, ink, secondary, accent) = content.theme.palette(darkMode: dark)
        let hair = ink.withAlphaComponent(CardStyle.hairline)
        let pixel = 1 / (window?.backingScaleFactor ?? 2)
        let rect = bounds.insetBy(dx: pixel / 2, dy: pixel / 2)
        if cardSize == .big {
            drawBig((paper, ink, secondary, accent), pixel: pixel, rect: rect)
            return
        }
        let surface = NSBezierPath(roundedRect: rect, xRadius: CardStyle.corner, yRadius: CardStyle.corner)
        let opacity: CGFloat = reduceTransparency || content.material == .solid ? 1 : (content.material == .glass ? 0.94 : 0.87)
        paper.withAlphaComponent(opacity).setFill()
        surface.fill()
        let tint = paper.blended(withFraction: darkPaper ? 0.15 : 0.09, of: accent) ?? paper
        NSGradient(starting: tint.withAlphaComponent(opacity), ending: paper.withAlphaComponent(0))?.draw(in: surface, angle: 75)
        hair.setStroke()
        surface.lineWidth = pixel
        surface.stroke()

        if content.canAdd {
            pill(addRect, tint: accent, strength: hover == .add ? CardStyle.pillHover : CardStyle.pill)
            let plus = NSBezierPath()
            plus.move(to: NSPoint(x: addRect.midX - 5, y: addRect.midY))
            plus.line(to: NSPoint(x: addRect.midX + 5, y: addRect.midY))
            plus.move(to: NSPoint(x: addRect.midX, y: addRect.midY - 5))
            plus.line(to: NSPoint(x: addRect.midX, y: addRect.midY + 5))
            accent.setStroke()
            plus.lineWidth = 1.6
            plus.lineCapStyle = .round
            plus.stroke()
        }
        if content.theme == .ocean || content.theme == .day {
            let fishRect: NSRect
            switch cardSize {
            case .month: fishRect = NSRect(x: 292, y: 43, width: 42, height: 21)
            case .wide: fishRect = NSRect(x: 56, y: 12, width: 49, height: 24)
            case .small: fishRect = NSRect(x: 151, y: 43, width: 53, height: 26)
            case .big: fishRect = NSRect(x: 238, y: 18, width: 40, height: 20)
            }
            Self.fish?.draw(in: fishRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if cardSize == .month {
            drawMonth(ink: ink, secondary: secondary, accent: accent, paper: paper)
            return
        }

        let dateWidth: CGFloat = wide ? 96 : 107
        draw(content.month + "  " + content.weekday, font: rounded(12, .semibold), color: accent,
             at: NSPoint(x: 15, y: wide ? 40 : 14), width: dateWidth)
        draw(content.day, font: rounded(wide ? 57 : 42, .bold), color: ink,
             at: NSPoint(x: 13, y: wide ? 57 : 25), width: dateWidth + 2)
        draw(content.lunar, font: rounded(11), color: secondary,
             at: NSPoint(x: 15, y: wide ? 123 : 70), width: dateWidth)
        hair.setFill()
        if wide {
            NSRect(x: 116, y: 17, width: pixel, height: bounds.height - 34).fill()
        } else {
            NSRect(x: rowLeft, y: 88, width: rowWidth, height: pixel).fill()
        }
        let title = wide ? (content.section == "汇总" && !content.privateMode ? "日程汇总" : content.section) : content.section
        if wide {
            draw(title, font: rounded(14, .bold), color: ink, at: NSPoint(x: rowLeft, y: 15), width: 70)
            draw(content.summary, font: rounded(10.5, .medium), color: secondary,
                 at: NSPoint(x: rowLeft + 73, y: 18), width: rowWidth - 101, align: .right)
        } else {
            let subtitle = content.section == "汇总" || content.privateMode ? content.summary : content.section + " · " + content.summary
            draw(subtitle, font: rounded(10.5, .semibold), color: secondary,
                 at: NSPoint(x: rowLeft, y: 90), width: rowWidth)
        }
        if content.items.isEmpty {
            draw(content.next, font: rounded(wide ? 14 : 12, .medium), color: secondary,
                 at: NSPoint(x: rowLeft, y: wide ? max(53, bounds.height / 2 - 6) : 113), width: rowWidth, centered: true)
            return
        }

        for (index, item) in visibleRows.enumerated() {
            drawRow(item, in: rowRect(index), ink: ink, secondary: secondary, accent: accent)
        }
        if lastOffset > 0 {
            let label = "第 \(rowOffset / capacity + 1) / \(lastOffset / capacity + 1) 页"
            draw(label, font: rounded(10, .medium), color: secondary,
                 at: NSPoint(x: rowLeft, y: bounds.height - 20), width: rowWidth, centered: true)
            if rowOffset > 0 { chevron(-1, rect: pageButton(-1), color: accent, highlighted: hover == .rowPage(-1)) }
            if rowOffset < lastOffset { chevron(1, rect: pageButton(1), color: accent, highlighted: hover == .rowPage(1)) }
        }
    }

    private func pill(_ rect: NSRect, tint: NSColor, strength: CGFloat = CardStyle.pill) {
        tint.withAlphaComponent(strength).setFill()
        NSBezierPath(roundedRect: rect, xRadius: min(8, rect.height / 2), yRadius: min(8, rect.height / 2)).fill()
    }

    private func chevron(_ delta: Int, rect: NSRect, color: NSColor, highlighted: Bool) {
        pill(rect, tint: color, strength: highlighted ? CardStyle.pillHover : CardStyle.pill)
        let arrow = NSBezierPath()
        let direction = CGFloat(delta)
        arrow.move(to: NSPoint(x: rect.midX - 2 * direction, y: rect.midY - 4))
        arrow.line(to: NSPoint(x: rect.midX + 2 * direction, y: rect.midY))
        arrow.line(to: NSPoint(x: rect.midX - 2 * direction, y: rect.midY + 4))
        color.setStroke()
        arrow.lineWidth = 1.6
        arrow.lineCapStyle = .round
        arrow.lineJoinStyle = .round
        arrow.stroke()
    }

    private func itemColor(_ kind: String, accent: NSColor) -> NSColor {
        kind == "todo" ? accent : CardStyle.kindColor(kind, dark: darkPaper)
    }

    private func marker(_ kind: String, in rect: NSRect, accent: NSColor, override: NSColor? = nil) {
        let color = override ?? itemColor(kind, accent: accent)
        if kind == "event" {
            color.setFill()
            let diamond = NSBezierPath()
            diamond.move(to: NSPoint(x: rect.midX, y: rect.minY))
            diamond.line(to: NSPoint(x: rect.maxX, y: rect.midY))
            diamond.line(to: NSPoint(x: rect.midX, y: rect.maxY))
            diamond.line(to: NSPoint(x: rect.minX, y: rect.midY))
            diamond.close()
            diamond.fill()
        } else if kind == "birthday" {
            color.setFill()
            NSBezierPath(ovalIn: rect).fill()
        } else {
            color.setStroke()
            let ring = NSBezierPath(ovalIn: rect.insetBy(dx: 0.6, dy: 0.6))
            ring.lineWidth = 1.25
            ring.stroke()
        }
    }

    private func drawRow(_ item: CardItem, in rect: NSRect, ink: NSColor, secondary: NSColor, accent: NSColor) {
        let rowTop = rect.minY
        let lateColor = CardStyle.lateColor(darkPaper)
        let completing = completingID == item.id
        let tone = item.late ? lateColor : (item.kind == "todo" ? secondary : itemColor(item.kind, accent: accent))
        let rowKey = Target.item(item.pinKey)
        let pressedRow = pressed == rowKey
        if hover == rowKey || pressedRow {
            pill(rect.insetBy(dx: -2, dy: 1), tint: accent, strength: pressedRow ? CardStyle.rowPress : CardStyle.rowHover)
        }
        if item.matchesPin(pinnedID) && hover != rowKey && !pressedRow { pill(rect.insetBy(dx: -2, dy: 1), tint: accent) }
        if item.kind == "todo", hover == .complete(item.id) || completing {
            pill(NSRect(x: rect.minX + 1, y: rect.midY - 8, width: 16, height: 16), tint: accent, strength: CardStyle.pillHover)
        }
        if completing {
            let check = NSBezierPath()
            check.move(to: NSPoint(x: rect.minX + 5.5, y: rect.midY))
            check.line(to: NSPoint(x: rect.minX + 8, y: rect.midY + 2.6))
            check.line(to: NSPoint(x: rect.minX + 12.5, y: rect.midY - 2.6))
            accent.setStroke()
            check.lineWidth = 1.5
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            check.stroke()
        } else {
            marker(item.kind, in: NSRect(x: rect.minX + 4, y: rect.midY - 4.5, width: 9, height: 9), accent: item.late ? lateColor : accent)
        }
        let titleColor = completing ? secondary.withAlphaComponent(0.55) : ink
        if wide {
            let badge = NSRect(x: rect.maxX - 68, y: rowTop + 3, width: 68, height: 18)
            if !item.trailing.isEmpty && (item.late || item.order == 0) { pill(badge, tint: tone) }
            let showDate = item.order != 0 && item.order != 1 && !item.date.isEmpty
            let dateWidth: CGFloat = showDate ? (item.date.count > 5 ? 66 : 38) : 0
            let titleWidth = rect.width - 100 - dateWidth
            draw(item.title, font: rounded(12.5, .medium), color: titleColor, at: NSPoint(x: rect.minX + 26, y: rowTop + 4), width: titleWidth)
            if completing { strike(item.title, font: rounded(12.5, .medium), at: NSPoint(x: rect.minX + 26, y: rowTop + 4), width: titleWidth, color: secondary) }
            if showDate {
                draw(item.date, font: .monospacedDigitSystemFont(ofSize: 10, weight: .regular), color: secondary,
                     at: NSPoint(x: badge.minX - dateWidth, y: rowTop + 6), width: dateWidth - 4, align: .right)
            }
            draw(item.trailing, font: rounded(10, .medium), color: completing ? secondary.withAlphaComponent(0.55) : tone,
                 at: NSPoint(x: badge.minX + 3, y: rowTop + 5), width: badge.width - 6, align: .right)
        } else {
            let detail = [item.date, item.trailing].filter { !$0.isEmpty }.joined(separator: " · ")
            draw(item.title, font: rounded(12, .medium), color: titleColor, at: NSPoint(x: rect.minX + 26, y: rowTop), width: rect.width - 26)
            if completing { strike(item.title, font: rounded(12, .medium), at: NSPoint(x: rect.minX + 26, y: rowTop), width: rect.width - 26, color: secondary) }
            draw(detail, font: rounded(10), color: completing ? secondary.withAlphaComponent(0.55) : tone, at: NSPoint(x: rect.minX + 26, y: rowTop + 15), width: rect.width - 26)
        }
    }

    /// 完成待办时在标题上划一道线，然后再通知数据层刷新。
    private func strike(_ text: String, font: NSFont, at point: NSPoint, width: CGFloat, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .paragraphStyle: paragraph])
        let textWidth = min(width, ceil(attributed.size().width))
        let line = NSBezierPath()
        line.move(to: NSPoint(x: point.x, y: point.y + ceil(attributed.size().height) / 2))
        line.line(to: NSPoint(x: point.x + textWidth, y: point.y + ceil(attributed.size().height) / 2))
        color.withAlphaComponent(0.8).setStroke()
        line.lineWidth = 1.1
        line.stroke()
    }

    private func drawBig(_ palette: (paper: NSColor, ink: NSColor, secondary: NSColor, accent: NSColor), pixel: CGFloat, rect: NSRect) {
        let ease = max(0, min(1, nodeSwap))
        let shift = (1 - ease) * 10
        func faded(_ color: NSColor) -> NSColor { color.withAlphaComponent(color.alphaComponent * ease) }
        let surface = NSBezierPath(roundedRect: rect, xRadius: CardStyle.corner, yRadius: CardStyle.corner)
        let photo = bigPhoto
        let onPhoto = photo != nil
        let ink = onPhoto ? NSColor.white : palette.ink
        let secondary = onPhoto ? NSColor.white.withAlphaComponent(0.82) : palette.secondary
        let accent = onPhoto ? NSColor.white.withAlphaComponent(0.96) : palette.accent
        let opacity: CGFloat = reduceTransparency || content.material == .solid ? 1 : (content.material == .glass ? 0.94 : 0.87)

        if let photo {
            NSGraphicsContext.saveGraphicsState()
            surface.addClip()
            let size = photo.size
            let scale = max(bounds.width / max(size.width, 1), bounds.height / max(size.height, 1))
            let drawSize = NSSize(width: size.width * scale, height: size.height * scale)
            let dest = NSRect(x: (bounds.width - drawSize.width) / 2, y: (bounds.height - drawSize.height) / 2,
                              width: drawSize.width, height: drawSize.height)
            photo.draw(in: dest, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                       hints: [.interpolation: NSImageInterpolation.high.rawValue])
            NSGradient(colors: [NSColor(white: 0, alpha: 0.20), NSColor(white: 0, alpha: 0.36), NSColor(white: 0.02, alpha: 0.68)])?
                .draw(in: surface, angle: 90)
            NSGraphicsContext.restoreGraphicsState()
        } else {
            palette.paper.withAlphaComponent(opacity).setFill()
            surface.fill()
            let tint = palette.paper.blended(withFraction: darkPaper ? 0.16 : 0.10, of: palette.accent) ?? palette.paper
            NSGradient(starting: tint.withAlphaComponent(opacity), ending: palette.paper.withAlphaComponent(0))?
                .draw(in: surface, angle: 75)
            if let glow = NSGradient(starting: accent.withAlphaComponent(0.16), ending: accent.withAlphaComponent(0)) {
                NSGraphicsContext.saveGraphicsState()
                surface.addClip()
                glow.draw(fromCenter: NSPoint(x: bounds.maxX - 34, y: bounds.maxY - 30), radius: 0,
                          toCenter: NSPoint(x: bounds.maxX - 34, y: bounds.maxY - 30), radius: 200, options: [])
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        (onPhoto ? NSColor.white.withAlphaComponent(0.20) : palette.ink.withAlphaComponent(CardStyle.hairline)).setStroke()
        surface.lineWidth = pixel
        surface.stroke()

        guard !content.privateMode else {
            draw("内容已隐藏", font: rounded(15, .semibold), color: secondary,
                 at: NSPoint(x: 24, y: bounds.height / 2 - 12), width: bounds.width - 48, centered: true)
            return
        }
        if (content.theme == .ocean || content.theme == .day), !onPhoto {
            Self.fish?.draw(in: NSRect(x: bounds.maxX - 58, y: 18, width: 40, height: 20),
                            from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        guard let item = featuredItem else {
            draw(content.next.isEmpty ? "还没有可显示的节点" : content.next, font: rounded(14, .medium), color: secondary,
                 at: NSPoint(x: 24, y: bounds.height / 2 - 12), width: bounds.width - 48, centered: true)
            return
        }

        let tone = onPhoto ? accent : (item.late ? CardStyle.lateColor(darkPaper) : itemColor(item.kind, accent: accent))
        marker(item.kind, in: NSRect(x: 22, y: 23 + shift, width: 9, height: 9), accent: accent, override: faded(onPhoto ? accent : tone))
        draw(kindTitle(item.kind) + (pinnedID.isEmpty ? "" : " · 已固定"), font: rounded(11.5, .semibold), color: faded(tone),
             at: NSPoint(x: 37, y: 19 + shift), width: 180)

        let metric = bigMetric(item)
        let valueColor = metric.late ? (onPhoto ? NSColor.white : CardStyle.lateColor(darkPaper)) : ink
        let count = metric.number.count
        let bigSize: CGFloat = metric.number == "今天" ? 84 : (count <= 1 ? 112 : (count == 2 ? 98 : (count == 3 ? 80 : 62)))
        let numberFont = rounded(bigSize, .bold)
        let unitFont = rounded(20, .bold)
        let num = NSAttributedString(string: metric.number, attributes: [.font: numberFont, .foregroundColor: faded(valueColor)])
        let unit = NSAttributedString(string: metric.unit, attributes: [.font: unitFont, .foregroundColor: faded(metric.late ? valueColor : secondary)])
        let gap: CGFloat = metric.unit.isEmpty ? 0 : 8
        let total = num.size().width + gap + unit.size().width
        let numHeight = ceil(num.size().height)
        let startX = max(18, (bounds.width - total) / 2)
        if !metric.prefix.isEmpty {
            draw(metric.prefix, font: rounded(12.5, .semibold), color: faded(secondary),
                 at: NSPoint(x: 20, y: 50 + shift), width: bounds.width - 40, centered: true)
        }
        let numberTop: CGFloat = 68 + shift + max(0, (128 - numHeight) / 2)
        num.draw(at: NSPoint(x: startX, y: numberTop))
        if !metric.unit.isEmpty {
            unit.draw(at: NSPoint(x: startX + num.size().width + gap, y: numberTop + numHeight - ceil(unit.size().height) - 13))
        }

        draw(item.title, font: rounded(17, .bold), color: faded(ink),
             at: NSPoint(x: 22, y: 204 + shift), width: bounds.width - 44, centered: true)
        let dateLine = prettyDate(item.date)
        if !dateLine.isEmpty {
            draw(dateLine, font: rounded(11.5, .medium), color: faded(secondary),
                 at: NSPoint(x: 22, y: 232 + shift), width: bounds.width - 44, centered: true)
        }

        let options = nodeOptions
        if options.count > 1 {
            let currentKey = item.pinKey
            let index = options.firstIndex(where: { $0.pinKey == currentKey }) ?? -1
            let label = index >= 0 ? "\(index + 1) / \(options.count)" : "已固定"
            draw(label, font: rounded(10.5, .medium), color: secondary,
                 at: NSPoint(x: 22, y: bounds.height - 31), width: 80)
            let hot = hover == .cycle
            pill(cycleRect, tint: accent, strength: hot ? CardStyle.pillHover : CardStyle.pill)
            draw("换一个", font: rounded(11, .semibold), color: accent,
                 at: NSPoint(x: cycleRect.minX + 11, y: cycleRect.minY + 4), width: 44)
            draw("›", font: rounded(15, .bold), color: accent,
                 at: NSPoint(x: cycleRect.maxX - 19, y: cycleRect.minY + 1), width: 11, centered: true)
        } else if !pinnedID.isEmpty {
            draw("已固定这一个节点", font: rounded(10.5), color: secondary,
                 at: NSPoint(x: 22, y: bounds.height - 31), width: 160)
        }
    }

    private func drawMonth(ink: NSColor, secondary: NSColor, accent: NSColor, paper: NSColor) {
        draw("\(content.year) 年 \(content.month)", font: rounded(18, .bold), color: ink,
             at: NSPoint(x: 19, y: 13), width: 170)
        let marked = content.marks.count
        let detail = content.privateMode ? "" : (marked == 0 ? "本月暂无安排" : "\(marked) 天有安排")
        draw([content.currentMonth ? content.lunar : "", detail].filter { !$0.isEmpty }.joined(separator: " · "), font: rounded(11), color: secondary,
             at: NSPoint(x: 19, y: 39), width: 190)
        for delta in [-1, 1] { chevron(delta, rect: monthButton(delta), color: accent, highlighted: hover == .monthStep(delta)) }
        let todayButton = monthButton(0)
        pill(todayButton, tint: accent, strength: hover == .monthStep(0) ? CardStyle.pillHover : CardStyle.pill)
        draw("今", font: rounded(11, .semibold), color: accent,
             at: NSPoint(x: todayButton.minX, y: todayButton.minY + 7), width: todayButton.width, centered: true)
        for (index, name) in ["一", "二", "三", "四", "五", "六", "日"].enumerated() {
            draw(name, font: rounded(12, .medium), color: index > 4 ? accent : secondary,
                 at: NSPoint(x: 17 + CGFloat(index) * monthColumns, y: 57), width: monthColumns, centered: true)
        }
        for offset in 0..<content.dayCount {
            let day = offset + 1
            let cell = dayRect(day)
            let today = content.currentMonth && String(day) == content.day
            if !today, hover == .date(isoDate(day)) {
                pill(cell.insetBy(dx: 5, dy: 3), tint: accent, strength: CardStyle.rowPress + 0.03)
            }
            if today {
                accent.setFill()
                NSBezierPath(ovalIn: NSRect(x: cell.midX - 12, y: cell.midY - 18, width: 24, height: 24)).fill()
            }
            draw(String(day), font: rounded(15, today ? .bold : .medium), color: today ? paper : ink,
                 at: NSPoint(x: cell.minX, y: cell.midY - 15), width: cell.width, centered: true)
            if let lunar = content.dayLabels[day] {
                draw(lunar, font: rounded(9), color: secondary,
                     at: NSPoint(x: cell.minX, y: cell.midY + 6), width: cell.width, centered: true)
            }
            guard let marks = content.marks[day] else { continue }
            var dotX = cell.midX - CGFloat(marks.count - 1) * 3.5 - 2.5
            for kind in CardMark.allCases where marks.contains(kind) {
                marker(kind.rawValue, in: NSRect(x: dotX, y: cell.midY + 16, width: 4, height: 4), accent: accent)
                dotX += 7
            }
        }
        let footerY = bounds.height - 26
        if content.privateMode {
            draw("隐私模式 · 日程已隐藏", font: rounded(11), color: secondary,
                 at: NSPoint(x: 18, y: footerY), width: bounds.width - 36, centered: true)
        } else {
            let groups: [(CardMark, String)] = [(.todo, "待办"), (.birthday, "生日"), (.event, "纪念日")].filter { content.visibleKinds.contains($0.0) }
            if groups.isEmpty {
                draw("点击日期查看待办", font: rounded(11), color: secondary, at: NSPoint(x: 18, y: footerY), width: bounds.width - 36, centered: true)
            }
            for (index, group) in groups.enumerated() {
                let left = bounds.midX + CGFloat(index) * 80 - CGFloat(groups.count - 1) * 40 - 19
                marker(group.0.rawValue, in: NSRect(x: left, y: footerY + 4, width: 7, height: 7), accent: accent)
                draw(group.1, font: rounded(11), color: secondary, at: NSPoint(x: left + 12, y: footerY), width: 62)
            }
        }
    }

    private func draw(_ text: String, font: NSFont, color: NSColor, at point: NSPoint, width: CGFloat,
                      centered: Bool = false, align: NSTextAlignment = .left) {
        guard !text.isEmpty else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = centered ? .center : align
        paragraph.lineBreakMode = .byTruncatingTail
        let line = text.components(separatedBy: .newlines).joined(separator: " ")
        let attributed = NSAttributedString(string: line, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ])
        attributed.draw(in: NSRect(x: point.x, y: point.y, width: width, height: ceil(attributed.size().height)))
    }
}
