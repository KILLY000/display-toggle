// README screenshot: the Display Toggle status item with its menu open, over a plain wallpaper.
// The menu rows mirror ToggleSwitch and DisplayRow in Sources/app/main.swift; the displays are made up.
// Built only by scripts/screenshot.sh, which sets DISPLAY_TOGGLE_LANG (zh-Hans or en) and DISPLAY_TOGGLE_SHOT.
import AppKit

enum Demo {
    private static let logical = CGSize(width: 1000, height: 600)
    private static let scale: CGFloat = 2
    private static let H = logical.height

    private static let accent = NSColor(srgbRed: 0.0, green: 0.478, blue: 1.0, alpha: 1)
    private static let label = NSColor(white: 0, alpha: 0.9)
    private static let secondary = NSColor(white: 0, alpha: 0.52)
    private static let tertiary = NSColor(white: 0, alpha: 0.34)

    // Menu text matches Resources/<language>.lproj/Localizable.strings; the menu bar and clock imitate macOS.
    private static let language = ProcessInfo.processInfo.environment["DISPLAY_TOGGLE_LANG"] ?? "zh-Hans"
    private static let english = language == "en"
    private static let menuBarItems = english
        ? ["Finder", "File", "Edit", "View", "Go", "Window", "Help"]
        : ["访达", "文件", "编辑", "显示", "前往", "窗口", "帮助"]
    private static let clockText = english ? "Tue 16:41" : "周二 16:41"
    private static let displaysHeader = english ? "Displays" : "显示器"
    private static let quitTitle = english ? "Quit" : "退出"

    private static func screenName(_ number: Int) -> String {
        String(format: english ? "Screen %d" : "屏幕 %d", number)
    }

    private struct Row {
        let number: Int
        let isConnected: Bool
        let isMain: Bool
    }
    private static let rows = [
        Row(number: 1, isConnected: true, isMain: true),
        Row(number: 2, isConnected: false, isMain: false),
    ]

    static func start() {
        guard let ctx = CGContext(data: nil, width: Int(logical.width * scale), height: Int(logical.height * scale),
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { exit(1) }
        ctx.scaleBy(x: scale, y: scale)

        drawWallpaper(ctx)
        drawMenuBar(ctx)
        let iconCenterX = drawStatusItems(ctx)
        drawMenu(ctx, anchoredAt: iconCenterX)

        guard let final = ctx.makeImage(),
              let png = NSBitmapImageRep(cgImage: final).representation(using: .png, properties: [:]) else { exit(1) }
        let out = ProcessInfo.processInfo.environment["DISPLAY_TOGGLE_SHOT"] ?? "screenshot.png"
        try? png.write(to: URL(fileURLWithPath: out))
        print("wrote \(out)")
    }

    /// Top-left based rect to CoreGraphics bottom-left coordinates.
    private static func top(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: x, y: H - y - h, width: w, height: h)
    }

    private static func drawWallpaper(_ ctx: CGContext) {
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                  colors: [NSColor(srgbRed: 0.16, green: 0.36, blue: 0.62, alpha: 1).cgColor,
                                           NSColor(srgbRed: 0.45, green: 0.30, blue: 0.62, alpha: 1).cgColor,
                                           NSColor(srgbRed: 0.93, green: 0.55, blue: 0.45, alpha: 1).cgColor] as CFArray,
                                  locations: [0, 0.55, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: H), end: CGPoint(x: logical.width, y: 0), options: [])
    }

    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }

    private static func symbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight = .regular) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: pointSize, weight: weight))
    }

    private static func measure(_ string: String, font: NSFont) -> CGSize {
        NSAttributedString(string: string, attributes: [.font: font]).size()
    }

    @discardableResult
    private static func drawText(_ string: String, font: NSFont, color: NSColor,
                                 x: CGFloat, centerY: CGFloat, rightAligned: Bool = false, ctx: CGContext) -> CGFloat {
        let str = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color])
        let size = str.size()
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        str.draw(at: CGPoint(x: rightAligned ? x - size.width : x, y: H - centerY - size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
        return size.width
    }

    private static func drawImage(_ image: NSImage, centeredAtX cx: CGFloat, centerY cy: CGFloat, ctx: CGContext) {
        let rect = CGRect(x: cx - image.size.width / 2, y: H - cy - image.size.height / 2,
                          width: image.size.width, height: image.size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        image.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
    }

    private static func drawMenuBar(_ ctx: CGContext) {
        ctx.setFillColor(NSColor(white: 1, alpha: 0.22).cgColor)
        ctx.fill(top(0, 0, logical.width, 24))

        let white = NSColor.white
        if let apple = symbol("applelogo", pointSize: 13, weight: .medium) {
            drawImage(tinted(apple, white), centeredAtX: 20, centerY: 12, ctx: ctx)
        }
        var x: CGFloat = 44
        for (i, item) in menuBarItems.enumerated() {
            let font = NSFont.systemFont(ofSize: 13, weight: i == 0 ? .bold : .regular)
            x += drawText(item, font: font, color: white, x: x, centerY: 12, ctx: ctx) + 18
        }
    }

    /// Draws the right-hand status items and returns the centre x of the Display Toggle icon.
    private static func drawStatusItems(_ ctx: CGContext) -> CGFloat {
        let white = NSColor.white
        let clockFont = NSFont.systemFont(ofSize: 13)
        let clock = clockText
        let clockWidth = measure(clock, font: clockFont).width
        drawText(clock, font: clockFont, color: white, x: logical.width - 16, centerY: 12, rightAligned: true, ctx: ctx)
        var cursor = logical.width - 16 - clockWidth - 14

        for name in ["switch.2", "magnifyingglass", "wifi", "battery.75"] {
            guard let img = symbol(name, pointSize: 14, weight: .medium) else { continue }
            let w = img.size.width
            drawImage(tinted(img, white), centeredAtX: cursor - w / 2, centerY: 12, ctx: ctx)
            cursor -= w + 16
        }

        // The app's own status item, highlighted because its menu is open.
        let pill = top(cursor - 6 - 28, 2, 28, 20)
        ctx.addPath(CGPath(roundedRect: pill, cornerWidth: 5, cornerHeight: 5, transform: nil))
        ctx.setFillColor(NSColor(white: 1, alpha: 0.28).cgColor)
        ctx.fillPath()
        if let img = symbol("display.2", pointSize: 15, weight: .medium) {
            drawImage(tinted(img, white), centeredAtX: pill.midX, centerY: 12, ctx: ctx)
        }
        return pill.midX
    }

    private static func drawMenu(_ ctx: CGContext, anchoredAt iconCenterX: CGFloat) {
        let menuWidth: CGFloat = 240
        let topY: CGFloat = 29
        let headerHeight: CGFloat = 16
        let headerTop: CGFloat = 9
        let rowHeight: CGFloat = 30
        let rowTop = topY + headerTop + headerHeight + 4
        let separatorY = rowTop + rowHeight * CGFloat(rows.count) + 7
        let quitTop = separatorY + 7
        let quitHeight: CGFloat = 22
        let bottomPad: CGFloat = 8
        let menuHeight = quitTop + quitHeight + bottomPad - topY

        let panel = CGRect(x: iconCenterX + 14 - menuWidth, y: H - topY - menuHeight, width: menuWidth, height: menuHeight)
        let caret = CGMutablePath()
        caret.move(to: CGPoint(x: iconCenterX - 7, y: panel.maxY))
        caret.addLine(to: CGPoint(x: iconCenterX, y: panel.maxY + 5))
        caret.addLine(to: CGPoint(x: iconCenterX + 7, y: panel.maxY))
        caret.closeSubpath()

        // Translucent light menu panel with a caret pointing at the status item.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 18, color: NSColor(white: 0, alpha: 0.32).cgColor)
        ctx.addPath(CGPath(roundedRect: panel, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.addPath(caret)
        ctx.setFillColor(NSColor(white: 1, alpha: 0.86).cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        let left = panel.minX + 14
        let right = panel.maxX - 14
        let headerFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        drawText(displaysHeader, font: headerFont, color: secondary, x: left, centerY: topY + headerTop + headerHeight / 2, ctx: ctx)

        let menuFont = NSFont.menuFont(ofSize: 0)
        for (i, row) in rows.enumerated() {
            let centerY = rowTop + CGFloat(i) * rowHeight + rowHeight / 2
            let ink = row.isConnected ? label : tertiary
            if let img = symbol("display", pointSize: 15) {
                drawImage(tinted(img, ink), centeredAtX: left + 8, centerY: centerY, ctx: ctx)
            }
            let nameX = left + 16 + 8
            let nameWidth = drawText(screenName(row.number), font: menuFont, color: ink, x: nameX, centerY: centerY, ctx: ctx)
            if row.isMain, let star = symbol("star.fill", pointSize: 8, weight: .semibold) {
                drawImage(tinted(star, secondary), centeredAtX: nameX + nameWidth + 5 + star.size.width / 2, centerY: centerY, ctx: ctx)
            }
            drawSwitch(x: right - 32, topY: centerY - 9, isOn: row.isConnected, enabled: true, ctx: ctx)
        }

        ctx.setFillColor(NSColor(white: 0, alpha: 0.14).cgColor)
        ctx.fill(top(left - 4, separatorY, menuWidth - 20, 0.5))

        let quitCenterY = quitTop + quitHeight / 2
        drawText(quitTitle, font: menuFont, color: label, x: left, centerY: quitCenterY, ctx: ctx)
        drawText("⌘Q", font: menuFont, color: secondary, x: right, centerY: quitCenterY, rightAligned: true, ctx: ctx)
    }

    /// Same drawing as ToggleSwitch in Sources/app/main.swift.
    private static func drawSwitch(x: CGFloat, topY: CGFloat, isOn: Bool, enabled: Bool, ctx: CGContext) {
        let rect = top(x, topY, 32, 18)
        let track = rect.insetBy(dx: 0.5, dy: 0.5)
        let alpha: CGFloat = enabled ? 1 : 0.45
        let fill: NSColor = isOn ? accent.withAlphaComponent(alpha) : NSColor(white: 0, alpha: 0.2 * alpha)
        ctx.setFillColor(fill.cgColor)
        ctx.addPath(CGPath(roundedRect: track, cornerWidth: track.height / 2, cornerHeight: track.height / 2, transform: nil))
        ctx.fillPath()

        let d = track.height - 4
        let knob = CGRect(x: isOn ? track.maxX - d - 2 : track.minX + 2, y: track.minY + 2, width: d, height: d)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -0.5), blur: 1, color: NSColor.black.withAlphaComponent(0.25).cgColor)
        ctx.setFillColor(NSColor.white.withAlphaComponent(enabled ? 1 : 0.8).cgColor)
        ctx.fillEllipse(in: knob)
        ctx.restoreGState()
    }
}

Demo.start()