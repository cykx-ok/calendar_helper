import AppKit

/// 桌面卡片尺寸：小（只报日期和一句话）/ 宽（右边多一列待办）。
enum CardSize: String, CaseIterable {
    case small
    case wide

    var title: String {
        switch self {
        case .small: return "小卡 172 × 176"
        case .wide: return "宽卡 356 × 176"
        }
    }

    var size: NSSize {
        switch self {
        case .small: return NSSize(width: 172, height: 176)
        case .wide: return NSSize(width: 356, height: 176)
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

    static let shared = DesktopCard()
    var onMenuChange: (() -> Void)?

    private var panel: NSPanel?
    private var view: CardView?
    private let defaults = UserDefaults.standard
    private let originKeyX = "desktopCard.x"
    private let originKeyY = "desktopCard.y"
    private let onKey = "desktopCard.on"
    private let topKey = "desktopCard.top"
    private let sizeKey = "desktopCard.size"
    private let lockKey = "desktopCard.locked"
    private let positionKey = "desktopCard.position"
    private var timer: Timer?

    private override init() {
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
            view?.wide = newValue == .wide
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
        guard isOn else { return }
        show()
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
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
        panel = nil
        view = nil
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
        view.wide = size == .wide
        view.locked = isLocked
        view.onTap = { [weak self] in self?.openApp() }
        view.onMoveEnd = { [weak self] point, snap in self?.finishDrag(at: point, snap: snap) }
        view.makeMenu = { [weak self] in self?.cardMenu() }
        panel.contentView = view

        panel.orderFrontRegardless()
        self.panel = panel
        self.view = view
        refresh()

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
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
        func add(_ title: String, _ value: String, checked: Bool = false, enabled: Bool = true) {
            let item = menu.addItem(withTitle: title, action: #selector(selectItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = checked ? .on : .off
            item.isEnabled = enabled
        }
        for option in CardSize.allCases { add(option.title, option.rawValue, checked: size == option) }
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
        add("隐藏卡片", "hide")
        return menu
    }

    @objc private func selectItem(_ item: NSMenuItem) {
        guard let value = item.representedObject as? String else { return }
        defer { onMenuChange?() }
        if let option = CardSize(rawValue: value) { size = option; return }
        switch value {
        case "desktop": staysOnTop = false
        case "floating": staysOnTop = true
        case "lock": isLocked.toggle()
        case "hide": isOn = false; hide()
        default: place(value)
        }
    }

    private func openApp() {
        (NSApp.delegate as? AppDelegate)?.revealFromDesktopCard()
    }

    func refresh() {
        guard let view, let snapshot = (NSApp.delegate as? AppDelegate)?.desktopCardSnapshot() else { return }
        view.content = snapshot
        view.needsDisplay = true
    }
}

struct CardItem {
    var title = ""
    var label = ""
    var late = false
    var done = false
}

struct CardContent {
    var weekday = ""
    var day = ""
    var month = ""
    var lunar = ""
    var summary = ""
    var next = ""
    var items: [CardItem] = []
}

final class CardView: NSView {

    var content = CardContent() { didSet { needsDisplay = true } }
    var wide = false { didSet { needsDisplay = true } }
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
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        dragOrigin = window.convertPoint(toScreen: event.locationInWindow)
        windowOrigin = window.frame.origin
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
        guard moved else { onTap?(); return }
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
        let night = dark
        let paper = night ? NSColor(srgbRed: 0.145, green: 0.14, blue: 0.135, alpha: 1)
                          : NSColor(srgbRed: 1, green: 0.989, blue: 0.968, alpha: 1)
        let ink = night ? NSColor(white: 0.97, alpha: 1) : NSColor(white: 0.13, alpha: 1)
        let secondary = ink.withAlphaComponent(night ? 0.72 : 0.68)
        let accent = night ? NSColor(srgbRed: 1, green: 0.53, blue: 0.46, alpha: 1)
                           : NSColor(srgbRed: 206 / 255, green: 73 / 255, blue: 56 / 255, alpha: 1)
        let hair = ink.withAlphaComponent(night ? 0.16 : 0.11)
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        let rect = bounds.insetBy(dx: pixel / 2, dy: pixel / 2)
        let surface = NSBezierPath(roundedRect: rect, xRadius: 22, yRadius: 22)
        paper.setFill()
        surface.fill()
        hair.setStroke()
        surface.lineWidth = pixel
        surface.stroke()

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
             at: NSPoint(x: left, y: titleY), width: width)
        if !wide || empty {
            draw(content.next, font: rounded(wide ? 13 : 12), color: secondary,
                 at: NSPoint(x: left, y: titleY + 22), width: width)
            return
        }

        for (index, item) in content.items.prefix(3).enumerated() {
            let row = 42 + CGFloat(index) * 41 + (item.label.isEmpty ? 8 : 0)
            let dot = NSBezierPath(ovalIn: NSRect(x: left, y: row + 6, width: 6, height: 6))
            (item.late ? accent : ink.withAlphaComponent(0.28)).setFill()
            dot.fill()
            draw(item.title, font: rounded(13, .medium), color: ink,
                 at: NSPoint(x: left + 13, y: row), width: width - 13)
            draw(item.label, font: rounded(11), color: item.late ? accent : secondary,
                 at: NSPoint(x: left + 13, y: row + 18), width: width - 13)
        }
    }

    private func draw(_ text: String, font: NSFont, color: NSColor, at point: NSPoint, width: CGFloat) {
        guard !text.isEmpty else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let line = text.components(separatedBy: .newlines).joined(separator: " ")
        let attributed = NSAttributedString(string: line, attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: paragraph
        ])
        attributed.draw(in: NSRect(x: point.x, y: point.y, width: width, height: ceil(attributed.size().height)))
    }
}
