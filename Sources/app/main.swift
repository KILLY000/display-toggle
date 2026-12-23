// Display Toggle: menu bar app with one switch per display to disconnect or reconnect it.

import AppKit

/// Capsule switch drawn in the accent color when on. The system NSSwitch renders
/// grey inside a menu because a menu bar app is never the active app.
final class ToggleSwitch: NSView {
    var isOn: Bool { didSet { needsDisplay = true } }
    var isEnabled: Bool { didSet { needsDisplay = true } }

    init(isOn: Bool, isEnabled: Bool) {
        self.isOn = isOn
        self.isEnabled = isEnabled
        super.init(frame: NSRect(x: 0, y: 0, width: 32, height: 18))
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: 32, height: 18) }

    // Clicks go to the row, which flips the switch.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: 0.5, dy: 0.5)
        let alpha: CGFloat = isEnabled ? 1 : 0.45
        (isOn ? NSColor.controlAccentColor.withAlphaComponent(alpha)
              : NSColor.labelColor.withAlphaComponent(0.2 * alpha)).setFill()
        NSBezierPath(roundedRect: track, xRadius: track.height / 2, yRadius: track.height / 2).fill()

        let d = track.height - 4
        let knob = NSRect(x: isOn ? track.maxX - d - 2 : track.minX + 2, y: track.minY + 2, width: d, height: d)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1
        shadow.set()
        NSColor.white.withAlphaComponent(isEnabled ? 1 : 0.8).setFill()
        NSBezierPath(ovalIn: knob).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}

/// One menu row: display icon, "屏幕 n", a small star on the main display, and a switch.
/// Clicking anywhere on the row flips the switch.
final class DisplayRow: NSView {
    private let toggle: ToggleSwitch
    private let onToggle: (Bool) -> Void

    init(display d: Display, switchEnabled: Bool, status: String?, onToggle: @escaping (Bool) -> Void) {
        self.onToggle = onToggle
        toggle = ToggleSwitch(isOn: d.isConnected, isEnabled: switchEnabled)
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 30))

        let icon = NSImageView(image: NSImage(systemSymbolName: "display", accessibilityDescription: nil)!)
        icon.contentTintColor = d.isConnected ? .labelColor : .tertiaryLabelColor

        let name = NSTextField(labelWithString: String(format: NSLocalizedString("屏幕 %d", comment: "Name of a display row in the menu"), d.number))
        name.font = .menuFont(ofSize: 0)
        name.textColor = d.isConnected ? .labelColor : .tertiaryLabelColor

        var views: [NSView] = [icon, name, toggle]
        var constraints = [
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            name.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            name.centerYAnchor.constraint(equalTo: centerYAnchor),
            toggle.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            toggle.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]
        var trail: NSView = name
        if d.isMain {
            let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
            let mainDisplay = NSLocalizedString("主屏", comment: "Accessibility label and tooltip of the main display star")
            let star = NSImageView(image: NSImage(systemSymbolName: "star.fill", accessibilityDescription: mainDisplay)!
                .withSymbolConfiguration(config)!)
            star.contentTintColor = .secondaryLabelColor
            star.toolTip = mainDisplay
            views.append(star)
            constraints += [
                star.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 5),
                star.centerYAnchor.constraint(equalTo: name.centerYAnchor),
            ]
            trail = star
        }
        if let status {
            let label = NSTextField(labelWithString: status)
            label.font = .menuFont(ofSize: 0)
            label.textColor = .secondaryLabelColor
            views.append(label)
            constraints += [
                label.leadingAnchor.constraint(equalTo: trail.trailingAnchor, constant: 6),
                label.centerYAnchor.constraint(equalTo: centerYAnchor),
            ]
        }
        for v in views {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate(constraints)
        addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(rowClicked)))
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func rowClicked() {
        guard toggle.isEnabled else { return }
        toggle.isOn.toggle()
        onToggle(toggle.isOn)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let operationQueue = DispatchQueue(label: "io.github.killy000.display-toggle.operations")

    /// Display number and progress label of the operation in flight; nil when idle.
    private var pending: (number: Int, status: String)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "Display Toggle")
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
    }

    // Rebuilt on every open and after every switch, so the menu reflects the current displays.
    private func rebuild() {
        menu.removeAllItems()
        let headerTitle = NSLocalizedString("显示器", comment: "Header above the display rows in the menu")
        if #available(macOS 14.0, *) {
            menu.addItem(.sectionHeader(title: headerTitle))
        } else {
            let header = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
        }
        let all = displays()
        let canDisconnect = all.filter(\.isConnected).count > 1
        let busy = pending != nil
        for d in all {
            var status: String?
            if let pending, pending.number == d.number { status = pending.status }
            let switchEnabled = !busy && (!d.isConnected || canDisconnect)
            let item = NSMenuItem()
            item.view = DisplayRow(display: d, switchEnabled: switchEnabled, status: status) { [weak self] on in
                self?.perform(number: d.number, status: on
                    ? NSLocalizedString("正在启用…", comment: "Status shown while a display is being reconnected")
                    : NSLocalizedString("正在断开…", comment: "Status shown while a display is being disconnected")) {
                    if on { try reconnect(d.number) } else { try disconnect(d.number) }
                }
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: NSLocalizedString("退出", comment: "Quit menu item"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    /// Runs the whole operation on a serial background queue so the menu stays
    /// responsive, with one operation in flight at a time.
    private func perform(number: Int, status: String, _ body: @escaping () throws -> Void) {
        guard pending == nil else { return }
        pending = (number, status)
        rebuild()
        operationQueue.async { [weak self] in
            var failure: Error?
            do { try body() } catch { failure = error }
            DispatchQueue.main.async {
                self?.finish(failure: failure)
            }
        }
    }

    private func finish(failure: Error?) {
        pending = nil
        if let failure {
            menu.cancelTracking()
            let alert = NSAlert()
            alert.messageText = NSLocalizedString("操作失败", comment: "Title of the alert shown when a toggle fails")
            alert.informativeText = "\(failure)"
            alert.runModal()
        }
        rebuild()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
