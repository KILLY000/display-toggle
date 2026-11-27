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

    init(display d: Display, canDisconnect: Bool, onToggle: @escaping (Bool) -> Void) {
        self.onToggle = onToggle
        toggle = ToggleSwitch(isOn: d.isConnected, isEnabled: !d.isConnected || canDisconnect)
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 30))

        let icon = NSImageView(image: NSImage(systemSymbolName: "display", accessibilityDescription: nil)!)
        icon.contentTintColor = d.isConnected ? .labelColor : .tertiaryLabelColor

        let name = NSTextField(labelWithString: "屏幕 \(d.number)")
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
        if d.isMain {
            let config = NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold)
            let star = NSImageView(image: NSImage(systemSymbolName: "star.fill", accessibilityDescription: "主屏")!
                .withSymbolConfiguration(config)!)
            star.contentTintColor = .secondaryLabelColor
            star.toolTip = "主屏"
            views.append(star)
            constraints += [
                star.leadingAnchor.constraint(equalTo: name.trailingAnchor, constant: 5),
                star.centerYAnchor.constraint(equalTo: name.centerYAnchor),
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
        menu.addItem(.sectionHeader(title: "显示器"))
        let all = displays()
        let canDisconnect = all.filter(\.isConnected).count > 1
        for d in all {
            let item = NSMenuItem()
            item.view = DisplayRow(display: d, canDisconnect: canDisconnect) { [weak self] on in
                self?.perform {
                    if on { try reconnect(d.number) } else { try disconnect(d.number) }
                }
            }
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func perform(_ body: () throws -> Void) {
        do { try body() } catch {
            menu.cancelTracking()
            let alert = NSAlert()
            alert.messageText = "操作失败"
            alert.informativeText = "\(error)"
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
