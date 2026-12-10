import AppKit

/// 桌面卡片尺寸：小（只报日期和一句话）/ 宽（右边多一列待办）。
enum CardSize: String, CaseIterable {
    case small
    case wide

    var title: String {
        switch self {
        case .small: return "小卡 176 × 176"
        case .wide: return "宽卡 360 × 176"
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
final class DesktopCard {

    static let shared = DesktopCard()

    private var panel: NSPanel?
    private var view: CardView?
    private let defaults = UserDefaults.standard
    private let originKeyX = "desktopCard.x"
    private let originKeyY = "desktopCard.y"
    private let onKey = "desktopCard.on"
    private let topKey = "desktopCard.top"
    private let sizeKey = "desktopCard.size"
    private var timer: Timer?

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
            // 尺寸变了要重建窗口，老的画面尺寸对不上
            if isVisible {
                hide()
                show()
            }
        }
    }

    /// 卡片是否浮在窗口之上。默认 true：macOS 的「桌面层」会被任何窗口盖住，
    /// 那样等于看不见，所以默认浮着；菜单里可以关掉，回到老实的桌面层。
    var staysOnTop: Bool {
        get { defaults.object(forKey: topKey) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: topKey)
            if isVisible { hide(); show() }
        }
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
        let box = size.size
        let width = box.width
        let height = box.height
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let savedX = defaults.object(forKey: originKeyX) as? Double
        let savedY = defaults.object(forKey: originKeyY) as? Double
        // 记住的坐标未必还放得下（比如从窄卡换成宽卡），先收进屏幕再摆
        let x = min(max(savedX ?? Double(screen.maxX - width - 28), Double(screen.minX + 8)),
                    Double(screen.maxX - width - 8))
        let y = min(max(savedY ?? Double(screen.maxY - height - 24), Double(screen.minY + 8)),
                    Double(screen.maxY - height - 8))

        let panel = NSPanel(
            contentRect: NSRect(x: x, y: y, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = staysOnTop
            ? .floating
            : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        let view = CardView(frame: NSRect(x: 0, y: 0, width: width, height: height))
        view.wide = size == .wide
        view.onTap = { [weak self] in self?.openApp() }
        view.onMove = { [weak self] delta in self?.move(by: delta) }
        view.onMoveEnd = { [weak self] in self?.rememberOrigin() }
        panel.contentView = view

        panel.orderFrontRegardless()
        self.panel = panel
        self.view = view
        refresh()

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    private func move(by delta: NSPoint) {
        guard let panel else { return }
        var frame = panel.frame
        frame.origin.x += delta.x
        frame.origin.y += delta.y
        let screen = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? frame
        // 别让卡片拖到屏幕外面
        frame.origin.x = min(max(frame.origin.x, screen.minX - 8), screen.maxX - frame.width + 8)
        frame.origin.y = min(max(frame.origin.y, screen.minY - 8), screen.maxY - frame.height + 8)
        panel.setFrameOrigin(frame.origin)
    }

    private func rememberOrigin() {
        guard let panel else { return }
        defaults.set(Double(panel.frame.origin.x), forKey: originKeyX)
        defaults.set(Double(panel.frame.origin.y), forKey: originKeyY)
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
    var onMove: ((NSPoint) -> Void)?
    var onMoveEnd: (() -> Void)?

    private var dragOrigin: NSPoint = .zero
    private var moved = false

    override var isFlipped: Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragOrigin = event.locationInWindow
        moved = false
    }

    override func mouseDragged(with event: NSEvent) {
        let point = event.locationInWindow
        let dx = point.x - dragOrigin.x
        let dy = point.y - dragOrigin.y
        if abs(dx) > 2 || abs(dy) > 2 { moved = true }
        if moved {
            // 窗口坐标是左下原点，视图是翻转坐标，纵向取反
            onMove?(NSPoint(x: dx, y: dy))
            dragOrigin = point
        }
    }

    override func mouseUp(with event: NSEvent) {
        if moved { onMoveEnd?() } else { onTap?() }
    }

    private var dark: Bool {
        effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: rect, xRadius: 18, yRadius: 18)

        let bg = dark
            ? NSColor(srgbRed: 0.09, green: 0.08, blue: 0.07, alpha: 1.0)
            : NSColor(srgbRed: 0.97, green: 0.95, blue: 0.91, alpha: 1.0)
        bg.setFill()
        path.fill()

        let border = dark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.08)
        border.setStroke()
        path.lineWidth = 1
        path.stroke()

        let ink = dark ? NSColor(srgbRed: 0.96, green: 0.94, blue: 0.91, alpha: 1)
                       : NSColor(srgbRed: 0.17, green: 0.13, blue: 0.10, alpha: 1)
        let ink3 = dark ? NSColor(white: 1, alpha: 0.52) : NSColor(srgbRed: 0.45, green: 0.41, blue: 0.37, alpha: 1)
        let terra = dark ? NSColor(srgbRed: 0.91, green: 0.66, blue: 0.49, alpha: 1)
                         : NSColor(srgbRed: 0.71, green: 0.34, blue: 0.20, alpha: 1)
        let hair = dark ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.10)

        let pad: CGFloat = 16

        draw("\(content.month.isEmpty ? "" : content.month + " · ")\(content.weekday)",
             font: .systemFont(ofSize: 11, weight: .medium), color: ink3,
             at: NSPoint(x: pad, y: 14))

        let bigFont = NSFont(name: "NewYork-Bold", size: 46) ?? NSFont.systemFont(ofSize: 46, weight: .bold)
        draw(content.day, font: bigFont, color: ink, at: NSPoint(x: pad, y: 30))

        if !content.lunar.isEmpty {
            draw("农历 \(content.lunar)", font: .systemFont(ofSize: 10), color: ink3,
                 at: NSPoint(x: pad, y: 88))
        }

        if wide {
            drawWide(pad: pad, ink: ink, ink3: ink3, terra: terra, hair: hair)
        } else {
            // 陶土色细线
            let line = NSBezierPath()
            line.move(to: NSPoint(x: pad, y: 104))
            line.line(to: NSPoint(x: bounds.width - pad, y: 104))
            hair.setStroke()
            line.lineWidth = 1
            line.stroke()

            draw(content.summary, font: .systemFont(ofSize: 11.5, weight: .semibold), color: terra,
                 at: NSPoint(x: pad, y: 112))
            draw(content.next, font: .systemFont(ofSize: 9.5), color: ink3,
                 at: NSPoint(x: pad, y: 132), width: bounds.width - pad * 2)
        }
    }

    /// 右半边：竖分隔线 + 三条待办。
    private func drawWide(pad: CGFloat, ink: NSColor, ink3: NSColor, terra: NSColor, hair: NSColor) {
        let columnX = pad + 96
        let divider = NSBezierPath()
        divider.move(to: NSPoint(x: columnX, y: 20))
        divider.line(to: NSPoint(x: columnX, y: bounds.height - 20))
        hair.setStroke()
        divider.lineWidth = 1
        divider.stroke()

        let left = columnX + 16
        let rightWidth = bounds.width - left - pad

        draw(content.summary, font: .systemFont(ofSize: 11, weight: .semibold), color: terra,
             at: NSPoint(x: left, y: 14), width: rightWidth)

        let slice = Array(content.items.prefix(3))
        if slice.isEmpty {
            draw(content.next, font: .systemFont(ofSize: 11), color: ink3,
                 at: NSPoint(x: left, y: 44), width: rightWidth)
            return
        }

        var y: CGFloat = 40
        for item in slice {
            let dot = NSBezierPath(ovalIn: NSRect(x: left, y: y + 6, width: 5, height: 5))
            (item.late ? terra : ink3).setFill()
            dot.fill()

            draw(item.title, font: .systemFont(ofSize: 11.5, weight: .medium), color: ink,
                 at: NSPoint(x: left + 11, y: y), width: rightWidth - 11)

            if !item.label.isEmpty {
                draw(item.label, font: .systemFont(ofSize: 9.5), color: item.late ? terra : ink3,
                     at: NSPoint(x: left + 11, y: y + 15), width: rightWidth - 11)
            }
            y += 35
        }
    }

    private func draw(_ text: String, font: NSFont, color: NSColor, at point: NSPoint, width: CGFloat? = nil) {
        guard !text.isEmpty else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
        let maxWidth = width ?? bounds.width - point.x - 16
        let attributed = NSAttributedString(string: text, attributes: attributes)
        // 高度按字体实际高度给，别抄一个固定值把大字裁掉
        let height = attributed.size().height
        attributed.draw(in: NSRect(x: point.x, y: point.y, width: maxWidth, height: height))
    }
}
