import AppKit

enum CardSize: String, CaseIterable {
    case small
    case wide
    case month

    var title: String {
        switch self {
        case .small: return "小卡 172 × 176"
        case .wide: return "宽卡 380 × 188"
        case .month: return "月历 356 × 356"
        }
    }

    var size: NSSize {
        switch self {
        case .small: return NSSize(width: 172, height: 176)
        case .wide: return NSSize(width: 380, height: 188)
        case .month: return NSSize(width: 356, height: 356)
        }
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
    /// 固定在卡片最上面那一条（待办用 id，生日/纪念日用 title）。
    var pinned: String {
        get { defaults.string(forKey: pinKey) ?? "" }
        set { defaults.set(newValue, forKey: pinKey); DesktopCard.shared.refresh() }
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
        for extra in extras { extra.show() }
    }

    func addCard(_ size: CardSize, kinds: Set<String>? = nil, from source: DesktopCard? = nil) {
        let extra = DesktopCard(id: UUID().uuidString)
        extra.size = size
        if let kinds { extra.showKinds = kinds }
        let theme = (source ?? self).view?.content.theme ?? (NSApp.delegate as? AppDelegate)?.cardTheme ?? .ocean
        defaults.set(theme.rawValue, forKey: extra.themeKey)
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
        extra.show()
    }

    func removeExtras(_ target: DesktopCard? = nil) {
        extras.removeAll { extra in
            guard target == nil || target === extra else { return false }
            extra.hide()
            for key in [extra.originKeyX, extra.originKeyY, extra.positionKey, extra.themeKey,
                        extra.lockKey, extra.topKey, extra.sizeKey, extra.focusKey, extra.showKey, extra.pinKey] { defaults.removeObject(forKey: key) }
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
        panel.isReleasedWhenClosed = false

        let view = CardView(frame: NSRect(origin: .zero, size: frame.size))
        view.maxRows = rows
        view.cardSize = size
        view.locked = isLocked
        view.onTap = { [weak self] in self?.openApp() }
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
        backdrop.layer?.cornerRadius = 22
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
        let rowsMenu = NSMenu()
        menu.addItem(withTitle: "显示行数", action: nil, keyEquivalent: "").submenu = rowsMenu
        for count in [5, 6, 7, 8] {
            add("\(count) 行", "rows:\(count)", checked: rows == count, enabled: size == .wide, to: rowsMenu)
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
        sizes.addItem(.separator())
        add("月历卡 356 × 356", "add:month", to: sizes)
        add("小卡 172 × 176", "add:small", to: sizes)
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
        add(id == nil ? "隐藏主卡" : "删除此组件", "hide")
        return menu
    }

    @objc private func selectItem(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String else { return }
        defer { DesktopCard.shared.onMenuChange?() }
        if value.hasPrefix("show:toggle:") {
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
            showKinds = [String(value.dropFirst(10))]
            DesktopCard.shared.refresh()
            return
        }
        if value == "show:all" {
            showKinds = ["todo", "birthday", "event"]
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("add:") {
            let option = String(value.dropFirst(4))
            if option == "month" { DesktopCard.shared.addCard(.month, kinds: ["birthday"], from: self) }
            else if option == "small" { DesktopCard.shared.addCard(.small, from: self) }
            else if option == "all" { DesktopCard.shared.addCard(.wide, kinds: ["todo", "birthday", "event"], from: self) }
            else { DesktopCard.shared.addCard(.wide, kinds: [option], from: self) }
            return
        }
        if let theme = CardTheme(rawValue: value) {
            if id == nil { (NSApp.delegate as? AppDelegate)?.setCardTheme(theme) }
            else {
                defaults.set(value, forKey: themeKey)
                DesktopCard.shared.refresh()
            }
            return
        }
        if value.hasPrefix("rows:") {
            rows = Int(value.dropFirst(5)) ?? 5
            return
        }
        if let option = CardSize(rawValue: value) { size = option; return }
        switch value {
        case "desktop": staysOnTop = false
        case "floating": staysOnTop = true
        case "lock": isLocked.toggle()
        case "hide":
            if id == nil { isOn = false; hide() }
            else { DesktopCard.shared.removeExtras(self) }
        default: place(value)
        }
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
        guard let snapshot = (NSApp.delegate as? AppDelegate)?.desktopCardSnapshot() else { return }
        for card in cards {
            var content = snapshot
            if card.id != nil, let theme = defaults.string(forKey: card.themeKey).flatMap(CardTheme.init(rawValue:)) {
                content.theme = theme
            }
            let kinds = card.showKinds
            content = card.compose(content, kinds: kinds)
            card.view?.pinnedID = card.pinned
            card.view?.content = content
        }
    }

    /// 把「全部内容」按这张卡勾选的那几项切成它要的样子。
    private func compose(_ snapshot: CardContent, kinds: Set<String>) -> CardContent {
        var content = snapshot
        guard !content.privateMode else {
            content.summary = "内容已隐藏"
            content.items = []
            content.next = "隐私模式"
            return content
        }
        let order = ["birthday", "event", "todo"]
        let picked = order.filter { kinds.contains($0) }
        var list = content.all.filter { kinds.contains($0.kind) }
        // 固定：被钉住的那条永远在第一行，其他照时间排。
        let pin = pinned
        if !pin.isEmpty {
            let key: (CardItem) -> String = { $0.kind == "todo" ? $0.id : $0.title }
            if let index = list.firstIndex(where: { key($0) == pin }) {
                list.insert(list.remove(at: index), at: 0)
            }
        }
        content.items = list
        content.canAdd = kinds.contains("todo")
        content.summary = ""
        if picked.count == 1 {
            let kind = picked[0]
            let count = content.counts[kind] ?? 0
            let unit = kind == "birthday" ? "位" : (kind == "event" ? "个" : "项")
            content.summary = "\(kind == "todo" ? "待办" : kind == "birthday" ? "生日" : "纪念日") · \(count) \(unit)"
            content.next = count == 0 ? (content.emptyText[kind] ?? "暂无内容")
                : (kind == "todo" ? (list.first.map { $0.title + ($0.trailing.isEmpty ? "" : " · " + $0.trailing) } ?? "")
                   : (kind == "birthday" ? content.birthdayLine : content.eventLine))
        } else {
            var parts: [String] = []
            if kinds.contains("birthday") { parts.append("生日 \(content.counts["birthday"] ?? 0)") }
            if kinds.contains("event") { parts.append("纪念日 \(content.counts["event"] ?? 0)") }
            if kinds.contains("todo") { parts.append("待办 \(content.counts["todo"] ?? 0)") }
            content.summary = parts.joined(separator: " · ")
            content.next = snapshot.next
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

enum CardMark: CaseIterable { case todo, birthday, event }

struct CardItem {
    var id = ""
    var title = ""
    /// 右侧那一列天数：逾期 2 天 / 今天 / 364 天后。
    var trailing = ""
    /// 右侧那一列日期：12/24，跨年写成 2027/12/24。
    var date = ""
    var late = false
    var done = false
    var order = 0
    /// todo / birthday / event：生日与纪念日没有勾选圈，换成一颗小圆点。
    var kind = "todo"
}

struct CardContent {
    var privateMode = false
    var birthdayLine = "暂无生日"
    var eventLine = "暂无纪念日"
    var theme: CardTheme = .ocean
    var material: CardMaterial = .solid
    var canAdd = true
    var year = 0
    var firstColumn = 0
    var dayCount = 0
    var marks: [Int: Set<CardMark>] = [:]
    var weekday = ""
    var day = ""
    var month = ""
    var lunar = ""
    var summary = ""
    var next = ""
    var items: [CardItem] = []
    /// 一共几个生日/纪念日。
    var specialTotal = 0
    var overflow = ""
    /// 三种来源合成的完整时间线，以及各自的总数（卡片按自己勾选的那几项过滤）。
    var all: [CardItem] = []
    var counts: [String: Int] = [:]
    var emptyText: [String: String] = [:]
}

final class CardView: NSView {

    static func preview(_ content: CardContent, size: CardSize, appearance: NSAppearance) -> Data? {
        let view = CardView(frame: NSRect(origin: .zero, size: size.size))
        view.appearance = appearance
        view.content = content
        view.cardSize = size
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: Int(size.size.width) * 2, height: Int(size.size.height) * 2,
                bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.translateBy(x: 0, y: size.size.height * 2)
        context.scaleBy(x: 2, y: -2)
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
            let cap = cardSize == .wide ? maxRows : 2
            rowOffset = max(0, min(rowOffset, max(0, content.items.count - cap)))
            backdrop?.isHidden = content.material != .frost || reduceTransparency
            backdrop?.state = .active
            backdrop?.appearance = NSAppearance(named: darkPaper ? .darkAqua : .aqua)
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
        }
    }
    var cardSize: CardSize = .small { didSet { needsDisplay = true } }
    private var wide: Bool { cardSize == .wide }
    private var reduceTransparency: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency }
    private var darkPaper: Bool {
        content.theme == .system ? dark : [.ocean, .dark, .dusk].contains(content.theme)
    }
    private static let fish = Bundle.main.url(forResource: "Fish", withExtension: "svg").flatMap { NSImage(contentsOf: $0) }
    private var addRect: NSRect { NSRect(x: bounds.maxX - 40, y: 7, width: 32, height: 32) }
    private var rowStart: CGFloat = 35
    private var rowOffset = 0
    private var lastShown = 0
    private var lastStep: CGFloat = 24
    private var scrollAcc: CGFloat = 0
    /// 被固定的那一条（待办用 id，生日/纪念日用标题）。
    var pinnedID = ""
    var maxRows = 5
    var onPin: ((String, Bool) -> Void)?
    private var pendingPin: (String, Bool)?
    private func checkRect(_ index: Int) -> NSRect {
        NSRect(x: 137, y: rowStart - 4 + CGFloat(index) * 23, width: 28, height: 23)
    }
    private func rowItem(at point: NSPoint) -> CardItem? {
        guard wide, lastShown > 0 else { return nil }
        guard point.y >= rowStart - 6, point.y <= rowStart + CGFloat(lastShown) * lastStep else { return nil }
        let index = Int((point.y - (rowStart - 6)) / lastStep)
        let target = rowOffset + index
        guard target >= 0, target < content.items.count else { return nil }
        return content.items[target]
    }

    override func scrollWheel(with event: NSEvent) {
        let cap = wide ? maxRows : 2
        let total = content.items.count
        guard wide, total > cap else { return super.scrollWheel(with: event) }
        let unit: CGFloat = 24
        scrollAcc += event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 6)
        while scrollAcc <= -unit { rowOffset = min(total - cap, rowOffset + 1); scrollAcc += unit }
        while scrollAcc >= unit { rowOffset = max(0, rowOffset - 1); scrollAcc -= unit }
        needsDisplay = true
    }

    @objc private func togglePinItem(_ sender: NSMenuItem) {
        guard let pending = pendingPin else { return }
        onPin?(pending.0, pending.1)
    }

    private func hitTodo(_ point: NSPoint) -> String? {
        guard wide else { return nil }
        return content.items.enumerated().first { checkRect($0.offset).contains(point) }?.element.id
    }
    private var pressedTodo: String?
    var onTap: (() -> Void)?
    var onMoveEnd: ((NSPoint, Bool) -> Void)?
    var makeMenu: (() -> NSMenu?)?
    var locked = false {
        didSet {
            toolTip = locked ? "位置已锁定 · 右键解锁" : "拖动摆放 · 按住 Option 松开可取消吸附"
            window?.invalidateCursorRects(for: self)
        }
    }

    private var dragOrigin: NSPoint = .zero
    private var windowOrigin: NSPoint = .zero
    private var moved = false

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = makeMenu?() ?? NSMenu()
        let point = convert(event.locationInWindow, from: nil)
        guard let item = rowItem(at: point) else { return menu }
        let key = item.kind == "todo" ? item.id : item.title
        guard !key.isEmpty else { return menu }
        let isPinned = key == pinnedID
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
        if content.canAdd { addCursorRect(addRect, cursor: .pointingHand) }
        if wide {
            for index in content.items.indices { addCursorRect(checkRect(index), cursor: .pointingHand) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        dragOrigin = window.convertPoint(toScreen: event.locationInWindow)
        windowOrigin = window.frame.origin
        pressedTodo = hitTodo(convert(event.locationInWindow, from: nil))
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        let point = NSEvent.mouseLocation
        let dx = point.x - dragOrigin.x
        let dy = point.y - dragOrigin.y
        guard moved || hypot(dx, dy) >= 3 else { return }
        moved = true
        guard !locked else { return }
        NSCursor.closedHand.set()
        window?.setFrameOrigin(NSPoint(x: windowOrigin.x + dx, y: windowOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        guard moved else {
            let point = convert(event.locationInWindow, from: nil)
            let app = NSApp.delegate as? AppDelegate
            if content.canAdd && addRect.contains(point) { app?.quickAddFromCard() }
            else if let id = pressedTodo, hitTodo(point) == id {
                if event.clickCount == 1 { app?.completeFromCard(id) }
            } else { onTap?() }
            return
        }
        guard !locked else { return }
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
        let hair = ink.withAlphaComponent(0.13)
        let pixel = 1 / (window?.backingScaleFactor ?? 2)
        let rect = bounds.insetBy(dx: pixel / 2, dy: pixel / 2)
        let surface = NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22)
        let opacity: CGFloat = reduceTransparency || content.material == .solid ? 1 : (content.material == .glass ? 1 : 0.97)
        paper.withAlphaComponent(opacity).setFill()
        surface.fill()
        hair.setStroke()
        surface.lineWidth = pixel
        surface.stroke()

        if content.canAdd {
            accent.withAlphaComponent(0.13).setFill()
            NSBezierPath(ovalIn: addRect.insetBy(dx: 4, dy: 4)).fill()
            accent.setFill()
            NSRect(x: addRect.midX - 6, y: addRect.midY - 1, width: 12, height: 2).fill()
            NSRect(x: addRect.midX - 1, y: addRect.midY - 6, width: 2, height: 12).fill()
        }
        if content.theme == .ocean || content.theme == .day {
            let fishRect: NSRect
            switch cardSize {
            case .month: fishRect = NSRect(x: 231, y: 10, width: 70, height: 35)
            case .wide: fishRect = NSRect(x: 65, y: 5, width: 44, height: 22)
            case .small: fishRect = NSRect(x: 90, y: 48, width: 62, height: 31)
            }
            if let fish = Self.fish {
                fish.draw(in: fishRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            } else {
                draw("🐟", font: rounded(18), color: accent, at: fishRect.origin, width: fishRect.width)
            }
        }
        if cardSize == .month {
            drawMonth(ink: ink, secondary: secondary, accent: accent, paper: paper)
            return
        }

        let pad: CGFloat = 17
        let divider: CGFloat = 124
        let dateWidth = (wide ? divider : bounds.width) - 2 * pad
        let header = [content.month, content.weekday].filter { !$0.isEmpty }.joined(separator: "  ")
        draw(header, font: rounded(13, .semibold), color: accent,
             at: NSPoint(x: pad, y: wide ? 27 : 13), width: dateWidth)
        draw(content.day, font: rounded(wide ? 62 : 51, .bold), color: ink,
             at: NSPoint(x: pad - 2, y: wide ? 43 : 27), width: dateWidth + 2)
        if !content.lunar.isEmpty {
            draw("农历" + content.lunar, font: rounded(11), color: secondary,
                 at: NSPoint(x: pad, y: wide ? 124 : 89), width: dateWidth)
        }

        hair.setFill()
        if wide {
            NSRect(x: divider, y: 20, width: pixel, height: bounds.height - 40).fill()
        } else {
            NSRect(x: pad, y: 111, width: dateWidth, height: pixel).fill()
        }
        let left = wide ? divider + pad : pad
        let width = bounds.width - left - pad
        let empty = content.items.isEmpty
        let titleY: CGFloat = wide ? (empty ? 60 : 14) : 118
        draw(content.summary, font: rounded(wide ? 13 : 12, .semibold), color: ink,
             at: NSPoint(x: left, y: titleY), width: width)
        if empty {
            draw(content.next, font: rounded(wide ? 13 : 12), color: secondary,
                 at: NSPoint(x: left, y: titleY + 24), width: width)
            return
        }

        // 一行一件事：左标记 + 标题 + 具体日期 + 天数（和 Android 的版式对齐）。
        let capacity = wide ? maxRows : 2
        let total = content.items.count
        rowOffset = min(max(0, total - capacity), max(0, rowOffset))
        let shown = min(capacity, total - rowOffset)
        let step: CGFloat = wide ? 24 : 21
        var start: CGFloat = wide ? 36 : 138
        if wide {
            let body = bounds.height - start - 24
            start += max(0, (body - CGFloat(shown) * step) / 2)
        }
        rowStart = start
        lastShown = shown
        lastStep = step
        let alert = NSColor(srgbRed: 1, green: 0.44, blue: 0.42, alpha: 1)
        for index in 0..<shown {
            let item = content.items[rowOffset + index]
            let row = start + CGFloat(index) * step
            let marker = NSRect(x: left + 1, y: row + (wide ? 6 : 5), width: 8, height: 8)
            if item.kind == "todo" {
                let circle = NSBezierPath(ovalIn: marker)
                (item.late ? alert : secondary).setStroke()
                circle.lineWidth = 1.4
                circle.stroke()
            } else if item.kind == "birthday" {
                accent.setFill()
                NSBezierPath(ovalIn: marker).fill()
            } else {
                secondary.setStroke()
                let ring = NSBezierPath(ovalIn: marker.insetBy(dx: 0.7, dy: 0.7))
                ring.lineWidth = 1.4
                ring.stroke()
            }
            // 固定住的那条左边有一道细竖条，一眼能认出它不按时间排。
            let key = item.kind == "todo" ? item.id : item.title
            if !pinnedID.isEmpty, key == pinnedID {
                accent.withAlphaComponent(0.9).setFill()
                NSBezierPath(roundedRect: NSRect(x: left - 7, y: row + 3, width: 2.5, height: 13),
                             xRadius: 1.2, yRadius: 1.2).fill()
            }
            let tint = item.late ? alert : (item.kind == "birthday" ? accent : secondary)
            let textWidth = wide ? width - 18 - 122 : width - 15
            draw(item.title, font: rounded(wide ? 13 : 11.5, .medium), color: ink,
                 at: NSPoint(x: left + 17, y: row), width: textWidth)
            if wide {
                if !item.date.isEmpty {
                    draw(item.date, font: rounded(9.5), color: secondary.withAlphaComponent(0.75),
                         at: NSPoint(x: left + width - 118, y: row + 2), width: 56, align: .right)
                }
                draw(item.trailing, font: rounded(11), color: tint,
                     at: NSPoint(x: left + width - 58, y: row + 1), width: 58, align: .right)
            }
        }
        // 还有更多就告诉你怎么看：滚轮 / 触控板往下滑。
        if total > capacity {
            let label = "\(rowOffset + 1)–\(rowOffset + shown) / \(total)　滚动查看"
            draw(label, font: rounded(10), color: secondary.withAlphaComponent(0.75),
                 at: NSPoint(x: left, y: bounds.height - 19), width: width, align: .right)
        }
    }

    private func drawMonth(ink: NSColor, secondary: NSColor, accent: NSColor, paper: NSColor) {
        draw("\(content.year) 年 \(content.month)", font: rounded(18, .bold), color: ink,
             at: NSPoint(x: 19, y: 13), width: 122)
        draw(content.lunar, font: rounded(12), color: secondary, at: NSPoint(x: 144, y: 18), width: 84)
        let columnWidth: CGFloat = 46
        for (index, name) in ["一", "二", "三", "四", "五", "六", "日"].enumerated() {
            draw(name, font: rounded(12, .medium), color: index > 4 ? accent : secondary,
                 at: NSPoint(x: 17 + CGFloat(index) * columnWidth, y: 51), width: columnWidth, centered: true)
        }
        let rows = max(5, (content.firstColumn + content.dayCount + 6) / 7)
        let rowHeight = CGFloat(244) / CGFloat(rows)
        for offset in 0..<content.dayCount {
            let day = offset + 1
            let slot = content.firstColumn + offset
            let left = 17 + CGFloat(slot % 7) * columnWidth
            let center = 71 + (CGFloat(slot / 7) + 0.5) * rowHeight
            let today = String(day) == content.day
            if today {
                accent.setFill()
                NSBezierPath(ovalIn: NSRect(x: left + 9, y: center - 17, width: 28, height: 28)).fill()
            }
            draw(String(day), font: rounded(15, today ? .bold : .medium), color: today ? paper : ink,
                 at: NSPoint(x: left, y: center - 12), width: columnWidth, centered: true)
            guard let marks = content.marks[day] else { continue }
            var dotX = left + columnWidth / 2 - CGFloat(marks.count - 1) * 3 - 2
            for kind in CardMark.allCases where marks.contains(kind) {
                switch kind {
                case .todo: accent.setFill()
                case .birthday: NSColor.systemPink.setFill()
                case .event: NSColor.systemOrange.setFill()
                }
                NSBezierPath(ovalIn: NSRect(x: dotX, y: center + 13, width: 4, height: 4)).fill()
                dotX += 6
            }
        }
        let footer = [content.summary, content.next].filter { !$0.isEmpty }.joined(separator: "  ·  ")
        draw(footer, font: rounded(12, .medium), color: secondary, at: NSPoint(x: 18, y: 321), width: 320, centered: true)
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
