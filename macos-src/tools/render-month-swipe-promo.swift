import AppKit
import ImageIO
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate {
    var cardTheme: CardTheme = .ocean
    func revealCardDate(_ value: String) {}
    func quickAddFromCard(_ value: String?) {}
    func completeFromCard(_ id: String) {}
    func revealFromDesktopCard() {}
    func desktopCardSnapshot() -> CardContent { CardContent() }
    func populateCardMonth(_ content: inout CardContent, at page: Date) {}
}

@main
struct MonthSwipePromo {
    static let width = 1440
    static let height = 900
    static let app = NSApplication.shared
    static let delegate = AppDelegate()
    static let monthNames = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    static let lunarDays = ["初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十", "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十", "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"]

    static func main() throws {
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        app.finishLaunching()
        let first = try renderCard(year: 2026, month: 12, current: true)
        let second = try renderCard(year: 2027, month: 1, current: false)
        var frames: [CGImage] = []
        for index in 0..<9 {
            let progress = ease(Double(index) / 8)
            frames.append(try compose(outgoing: first, incoming: second, progress: progress, reverse: false, gesture: index))
        }
        for index in 0..<9 {
            let progress = ease(Double(index) / 8)
            frames.append(try compose(outgoing: second, incoming: first, progress: progress, reverse: true, gesture: 8 - index))
        }
        let output = CommandLine.arguments.dropFirst().first ?? "screenshots/mac-month-swipe.gif"
        try writeGIF(frames, to: output)
        print(output)
    }

    static func ease(_ value: Double) -> Double { value * value * (3 - 2 * value) }

    static func renderCard(year: Int, month: Int, current: Bool) throws -> CGImage {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = 1
        guard let firstDay = calendar.date(from: components),
              let days = calendar.range(of: .day, in: .month, for: firstDay) else { throw RenderError.invalidDate }
        let weekday = calendar.component(.weekday, from: firstDay)
        let imageContent = CardContent(
            theme: .ocean,
            year: year,
            monthNumber: month,
            currentMonth: current,
            firstColumn: (weekday + 5) % 7,
            dayCount: days.count,
            marks: [3: [.todo], 8: [.birthday], 14: [.event, .todo], 21: [.birthday], 27: [.event]],
            dayLabels: lunarLabels(calendar: calendar, firstDay: firstDay, dayCount: days.count),
            day: current ? "16" : "",
            month: "\(month) 月",
            lunar: current ? lunarLabel(calendar: Calendar(identifier: .chinese), date: calendar.date(byAdding: .day, value: 15, to: firstDay)!) : "",
            summary: "5 天有安排"
        )
        guard let data = CardView.preview(imageContent, size: .month, appearance: NSAppearance(named: .darkAqua)!) ,
              let image = NSBitmapImageRep(data: data)?.cgImage else { throw RenderError.previewFailed }
        return image
    }

    static func lunarLabels(calendar: Calendar, firstDay: Date, dayCount: Int) -> [Int: String] {
        let lunar = Calendar(identifier: .chinese)
        return Dictionary(uniqueKeysWithValues: (1...dayCount).compactMap { day -> (Int, String)? in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: firstDay) else { return nil }
            let value = lunar.dateComponents([.day], from: date).day ?? 1
            return (day, lunarDays[max(0, min(lunarDays.count - 1, value - 1))])
        })
    }

    static func lunarLabel(calendar: Calendar, date: Date) -> String {
        let parts = calendar.dateComponents([.month, .day, .isLeapMonth], from: date)
        guard let month = parts.month, let day = parts.day, (1...12).contains(month), (1...30).contains(day) else { return "" }
        return (parts.isLeapMonth == true ? "闰" : "") + monthNames[month - 1] + lunarDays[day - 1]
    }

    static func compose(outgoing: CGImage, incoming: CGImage, progress: Double, reverse: Bool, gesture: Int) throws -> CGImage {
        guard let cg = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw RenderError.canvasFailed }
        let context = NSGraphicsContext(cgContext: cg, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        drawBackground(cg)
        drawText("CAIYU  /  DESKTOP CALENDAR", at: NSPoint(x: 112, y: 800), size: 15, weight: .semibold, color: NSColor(calibratedRed: 0.55, green: 0.92, blue: 0.85, alpha: 1), tracking: 3)
        drawText("月份切换，\n轻扫即达。", at: NSPoint(x: 108, y: 565), size: 61, weight: .bold, color: .white, tracking: -1.5, lineSpacing: 10)
        drawText("桌面月历 · 触控板横向轻扫", at: NSPoint(x: 112, y: 425), size: 23, weight: .medium, color: NSColor(calibratedWhite: 0.82, alpha: 1))
        drawText("无需打开主窗口，月份箭头与「今」按钮仍在。", at: NSPoint(x: 112, y: 385), size: 16, weight: .regular, color: NSColor(calibratedWhite: 0.65, alpha: 1))
        drawPill(cg, text: "\(reverse ? "2027.01" : "2026.12")  →  \(reverse ? "2026.12" : "2027.01")", rect: CGRect(x: 112, y: 302, width: 250, height: 44))
        let distance = CGFloat(progress) * 510
        let cardY: CGFloat = 198
        let fromX = CGFloat(810) + (reverse ? distance : -distance)
        let toX = CGFloat(810) + (reverse ? distance - 510 : 510 - distance)
        if progress < 1 { drawCard(outgoing, at: NSPoint(x: fromX, y: cardY), alpha: 1 - CGFloat(progress) * 0.08) }
        if progress > 0 { drawCard(incoming, at: NSPoint(x: toX, y: cardY), alpha: 0.15 + CGFloat(progress) * 0.85) }
        drawTrackpad(cg, center: CGPoint(x: 1070, y: 116), phase: CGFloat(gesture) / 8, reverse: reverse)
        drawText("SWIPE TO EXPLORE", at: NSPoint(x: 1130, y: 110), size: 12, weight: .semibold, color: NSColor(calibratedRed: 0.64, green: 0.91, blue: 0.85, alpha: 1), tracking: 2)
        drawText("菜鱼日历小助手  ·  真实组件渲染  ·  示例日历数据", at: NSPoint(x: 112, y: 66), size: 12, weight: .regular, color: NSColor(calibratedWhite: 0.58, alpha: 1))
        NSGraphicsContext.restoreGraphicsState()
        guard let image = cg.makeImage() else { throw RenderError.canvasFailed }
        return image
    }

    static func drawBackground(_ context: CGContext) {
        context.setFillColor(CGColor(red: 0.035, green: 0.09, blue: 0.16, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let colors = [CGColor(red: 0.035, green: 0.09, blue: 0.16, alpha: 1), CGColor(red: 0.055, green: 0.18, blue: 0.25, alpha: 1)] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: CGPoint(x: 100, y: 850), end: CGPoint(x: 1360, y: 50), options: [])
        context.setStrokeColor(NSColor(calibratedRed: 0.45, green: 0.84, blue: 0.79, alpha: 0.12).cgColor)
        context.setLineWidth(1)
        for index in 0..<9 {
            let x = CGFloat(720 + index * 92)
            context.strokeEllipse(in: CGRect(x: x, y: 500 - CGFloat(index % 3) * 80, width: 330, height: 330))
        }
        for index in 0..<90 {
            let x = CGFloat((index * 179 + 31) % width)
            let y = CGFloat((index * 293 + 79) % height)
            context.setFillColor(NSColor(calibratedRed: 0.53, green: 0.89, blue: 0.85, alpha: CGFloat(index % 4 + 1) * 0.08).cgColor)
            context.fillEllipse(in: CGRect(x: x, y: y, width: 2, height: 2))
        }
    }

    static func drawCard(_ image: CGImage, at origin: NSPoint, alpha: CGFloat) {
        let rect = CGRect(x: origin.x, y: origin.y, width: 430, height: 430)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.48)
        shadow.shadowBlurRadius = 44
        shadow.shadowOffset = NSSize(width: 0, height: -18)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()
        NSBezierPath(roundedRect: rect, xRadius: 28, yRadius: 28).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.current?.cgContext.saveGState()
        NSGraphicsContext.current?.cgContext.setAlpha(alpha)
        NSGraphicsContext.current?.cgContext.interpolationQuality = .high
        NSGraphicsContext.current?.cgContext.draw(image, in: rect)
        NSGraphicsContext.current?.cgContext.restoreGState()
    }

    static func drawPill(_ context: CGContext, text: String, rect: CGRect) {
        context.setFillColor(NSColor(calibratedRed: 0.11, green: 0.31, blue: 0.36, alpha: 0.86).cgColor)
        context.addPath(Path.roundedRect(rect, cornerRadius: 22))
        context.fillPath()
        drawText(text, at: NSPoint(x: rect.minX + 18, y: rect.minY + 13), size: 14, weight: .semibold, color: NSColor(calibratedRed: 0.63, green: 0.96, blue: 0.87, alpha: 1))
    }

    static func drawTrackpad(_ context: CGContext, center: CGPoint, phase: CGFloat, reverse: Bool) {
        let rect = CGRect(x: center.x - 34, y: center.y - 23, width: 68, height: 46)
        context.setStrokeColor(NSColor(calibratedWhite: 1, alpha: 0.44).cgColor)
        context.setLineWidth(1.4)
        context.addPath(Path.roundedRect(rect, cornerRadius: 8))
        context.strokePath()
        context.move(to: CGPoint(x: rect.minX + 2, y: center.y + 6))
        context.addLine(to: CGPoint(x: rect.maxX - 2, y: center.y + 6))
        context.strokePath()
        let position = rect.minX + 12 + phase * 42
        let x = reverse ? rect.maxX - 12 - phase * 42 : position
        context.setFillColor(NSColor(calibratedRed: 0.54, green: 0.97, blue: 0.85, alpha: 0.95).cgColor)
        context.fillEllipse(in: CGRect(x: x - 4, y: center.y - 7, width: 8, height: 8))
    }

    static func drawText(_ text: String, at point: NSPoint, size: CGFloat, weight: NSFont.Weight, color: NSColor, tracking: CGFloat = 0, lineSpacing: CGFloat = 0) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color, .kern: tracking, .paragraphStyle: paragraph]
        NSAttributedString(string: text, attributes: attributes).draw(at: point)
    }

    static func writeGIF(_ images: [CGImage], to path: String) throws {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, images.count, nil) else { throw RenderError.gifFailed }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for (index, image) in images.enumerated() {
            let delay = index == 0 || index == 8 || index == 9 || index == 17 ? 0.8 : 0.07
            let properties: [CFString: Any] = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay, kCGImagePropertyGIFUnclampedDelayTime: delay]]
            CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw RenderError.gifFailed }
    }

    enum RenderError: Error { case invalidDate, previewFailed, canvasFailed, gifFailed }
}

struct Path {
    static func roundedRect(_ rect: CGRect, cornerRadius: CGFloat) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
    }
}
