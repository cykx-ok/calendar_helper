import AppKit

enum CardSize: String, CaseIterable {
    case small
    case wide
    case month

    var title: String {
        switch self {
        case .small: return "小卡 172 × 176"
        case .wide: return "宽卡 356 × 176"
        case .month: return "月历 356 × 356"
        }
    }

    var size: NSSize {
        switch self {
        case .small: return NSSize(width: 172, height: 176)
        case .wide: return NSSize(width: 356, height: 176)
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
    private let extrasKey = "desktopCard.extras"
    private var timer: Timer?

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

    func addCard(_ size: CardSize, from source: DesktopCard? = nil) {
        let extra = DesktopCard(id: UUID().uuidString)
        extra.size = size
        let theme = (source ?? self).view?.content.theme ?? (NSApp.delegate as? AppDelegate)?.cardTheme ?? .ocean
        defaults.set(theme.rawValue, forKey: extra.themeKey)
        if let screen = source?.panel?.screen ?? NSScreen.main {
            let area = extra.limits(on: screen)
            var frames = cards.compactMap { $0.panel?.frame.insetBy(dx: -5, dy: -5) }
            if panel == nil, let reserved = restoredFrame() {
                frames.append(reserved.insetBy(dx: -5, dy: -5))
            }
            let step = size.size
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
                        extra.lockKey, extra.topKey, extra.sizeKey, extra.focusKey] { defaults.removeObject(forKey: key) }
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
        view.cardSize = size
        view.locked = isLocked
        view.onTap = { [weak self] in self?.openApp() }
        view.onMoveEnd = { [weak self] point, snap in self?.finishDrag(at: point, snap: snap) }
        view.makeMenu = { [weak self] in self?.cardMenu() }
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
        let width = max(0, visible.width - size.size.width)
        let height = max(0, visible.height - size.size.height)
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
            return NSRect(origin: origin, size: size.size)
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
        return NSRect(origin: point, size: size.size)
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
        let themes = NSMenu()
        menu.addItem(withTitle: "主题", action: nil, keyEquivalent: "").submenu = themes
        for theme in CardTheme.allCases {
            add(theme.title, theme.rawValue, checked: theme == view?.content.theme, to: themes)
        }
        // 主卡和新增卡都能选内容：一张卡只讲一件事，桌面上摆几张各看各的。
        let modes = NSMenu()
        menu.addItem(withTitle: "显示内容", action: nil, keyEquivalent: "").submenu = modes
        let selected = defaults.string(forKey: focusKey) ?? "all"
        for (value, name) in [("all", "汇总"), ("todo", "待办"), ("birthday", "生日"), ("event", "纪念日")] {
            add(name, "focus:" + value, checked: value == selected, to: modes)
        }
        let sizes = NSMenu()
        menu.addItem(withTitle: "新增组件", action: nil, keyEquivalent: "").submenu = sizes
        for option in CardSize.allCases { add(option.title, "add:" + option.rawValue, to: sizes) }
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
        if value.hasPrefix("focus:") {
            defaults.set(String(value.dropFirst(6)), forKey: focusKey)
            DesktopCard.shared.refresh()
            return
        }
        if value.hasPrefix("add:"), let option = CardSize(rawValue: String(value.dropFirst(4))) {
            DesktopCard.shared.addCard(option, from: self)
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
            if let focus = defaults.string(forKey: card.focusKey), focus != "all" {
                let all: [CardItem]
                let title: String
                switch focus {
                case "todo":
                    all = content.todoItems
                    title = all.isEmpty ? "待办 · 空" : "待办 · \(all.count) 项"
                case "birthday":
                    all = content.birthdayItems
                    title = "生日 · \(all.count) 位"
                default:
                    all = content.eventItems
                    title = "纪念日 · \(all.count) 个"
                }
                content.canAdd = focus == "todo"
                content.summary = content.privateMode ? "内容已隐藏" : title
                let shown = min(all.count, 2)
                if all.count > shown {
                    content.overflow = "共 \(all.count) 个 · 还有 \(all.count - shown) 个"
                } else {
                    content.overflow = ""
                }
                content.items = content.privateMode ? [] : Array(all.prefix(content.overflow.isEmpty ? 3 : 2))
                if content.privateMode {
                    content.next = "隐私模式"
                } else if focus == "todo" {
                    content.next = all.isEmpty ? "没有待办，点 + 添加" : (all.first.map { $0.label.isEmpty ? $0.title : "\($0.title) · \($0.label)" } ?? "")
                } else if focus == "birthday" {
                    content.next = all.isEmpty ? "还没有记生日" : content.birthdayLine
                } else {
                    content.next = all.isEmpty ? "还没有记纪念日" : content.eventLine
                }
                content.marks = content.marks.mapValues {
                    $0.intersection(focus == "birthday" ? [.birthday] : focus == "event" ? [.event] : [.todo])
                }
            }
            card.view?.content = content
        }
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
    var label = ""
    var late = false
    var done = false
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
    /// 一共几个生日/纪念日，以及放不下的那句「还有 N 个」。
    var specialTotal = 0
    var overflow = ""
    /// 单内容卡（待办 / 生日 / 纪念日）用的完整清单，切换显示内容时直接换上去。
    var todoItems: [CardItem] = []
    var birthdayItems: [CardItem] = []
    var eventItems: [CardItem] = []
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
    private func checkRect(_ index: Int) -> NSRect {
        NSRect(x: 132, y: 37 + CGFloat(index) * 41, width: 30, height: 30)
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
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu?() }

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
        let opacity: CGFloat = reduceTransparency || content.material == .solid ? 1 : (content.material == .glass ? 0.96 : 0.92)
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
        let titleY: CGFloat = wide ? (empty ? 62 : 15) : 120
        draw(content.summary, font: rounded(13, .semibold), color: ink,
             at: NSPoint(x: left, y: titleY), width: wide && !empty ? width - 26 : width)
        if !wide || empty {
            draw(content.next, font: rounded(wide ? 13 : 12), color: secondary,
                 at: NSPoint(x: left, y: titleY + 22), width: width)
            return
        }

        let overflowing = !content.overflow.isEmpty
        let step: CGFloat = overflowing ? 37 : 41
        // 有「还有 N 个」这一行时只画两行，第三行留给它，不然会压在一起
        for (index, item) in content.items.prefix(overflowing ? 2 : 3).enumerated() {
            let row = 40 + CGFloat(index) * step + (item.label.isEmpty ? 8 : 0)
            if item.kind == "todo" {
                let circle = NSBezierPath(ovalIn: checkRect(index).insetBy(dx: 7, dy: 7))
                (item.late ? accent : secondary).setStroke()
                circle.lineWidth = 1.5
                circle.stroke()
            } else {
                let dot = NSRect(x: left + 4, y: row + (item.label.isEmpty ? 8 : 9), width: 7, height: 7)
                if item.kind == "birthday" {
                    accent.setFill()
                    NSBezierPath(ovalIn: dot).fill()
                } else {
                    secondary.setStroke()
                    let ring = NSBezierPath(ovalIn: dot.insetBy(dx: 0.75, dy: 0.75))
                    ring.lineWidth = 1.5
                    ring.stroke()
                }
            }
            let tint = item.kind == "birthday" ? accent : (item.late ? accent : secondary)
            draw(item.title, font: rounded(13, .medium), color: ink,
                 at: NSPoint(x: left + 23, y: row), width: width - 23)
            draw(item.label, font: rounded(11), color: tint,
                 at: NSPoint(x: left + 23, y: row + 18), width: width - 23)
        }
        if overflowing {
            let last = 40 + CGFloat(min(content.items.count, 2)) * step + 2
            draw(content.overflow, font: rounded(11, .medium), color: accent,
                 at: NSPoint(x: left, y: last), width: width)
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

    private func draw(_ text: String, font: NSFont, color: NSColor, at point: NSPoint, width: CGFloat, centered: Bool = false) {
        guard !text.isEmpty else { return }
        let paragraph = NSMutableParagraphStyle()
        if centered { paragraph.alignment = .center }
        paragraph.lineBreakMode = .byTruncatingTail
        let line = text.components(separatedBy: .newlines).joined(separator: " ")
        let attributed = NSAttributedString(string: line, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ])
        attributed.draw(in: NSRect(x: point.x, y: point.y, width: width, height: ceil(attributed.size().height)))
    }
}
