// Display connection control shared by the dispctl CLI and the menu bar app.
//
// macOS treats a display as connected while its hot-plug signal is high,
// and many monitors keep that signal high in standby. Disconnecting goes
// through SkyLight's CGSConfigureDisplayEnabled (the call BetterDisplay and
// Lunar use), so the Mac behaves as if the cable were unplugged. The change
// lasts for the login session.
//
// Displays are numbered 1, 2, 3, ... from left to right. A disconnected display
// keeps its number in the state file, and connected displays fill the remaining
// numbers in left-to-right order, so numbers stay put while a display is away.

import CoreGraphics
import Foundation

struct DisplayError: Error, CustomStringConvertible {
    let description: String
}

struct Display {
    let id: CGDirectDisplayID
    let number: Int
    let isConnected: Bool
    let isMain: Bool
    /// Desktop frame; nil while disconnected.
    let bounds: CGRect?
}

private typealias ConfigureEnabledFn = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError

private let stateURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".local/state/dispctl/disabled")

private func configureEnabledFn() throws -> ConfigureEnabledFn {
    let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    guard let sym = dlsym(handle ?? UnsafeMutableRawPointer(bitPattern: -2), "CGSConfigureDisplayEnabled") else {
        throw DisplayError(description: "CGSConfigureDisplayEnabled not found in SkyLight")
    }
    return unsafeBitCast(sym, to: ConfigureEnabledFn.self)
}

/// Active display ids sorted left to right.
private func activeIDs() -> [CGDirectDisplayID] {
    var count: UInt32 = 0
    CGGetActiveDisplayList(0, nil, &count)
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    CGGetActiveDisplayList(count, &ids, &count)
    return ids.prefix(Int(count)).sorted { CGDisplayBounds($0).minX < CGDisplayBounds($1).minX }
}

/// State file: one "<id> <number>" line per display disconnected by dispctl.
/// Entries whose display is active again (e.g. after logout) are dropped.
private func loadDisconnected(active: [CGDirectDisplayID]) -> [(id: CGDirectDisplayID, number: Int)] {
    guard let text = try? String(contentsOf: stateURL, encoding: .utf8) else { return [] }
    let activeSet = Set(active)
    return text.split(separator: "\n").compactMap { line in
        let parts = line.split(separator: " ")
        guard parts.count == 2, let id = UInt32(parts[0]), let n = Int(parts[1]), !activeSet.contains(id) else { return nil }
        return (id, n)
    }
}

private func saveDisconnected(_ entries: [Display]) {
    try? FileManager.default.createDirectory(at: stateURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    let text = entries.map { "\($0.id) \($0.number)\n" }.joined()
    try? text.write(to: stateURL, atomically: true, encoding: .utf8)
}

/// Every display dispctl knows about, connected or not, ordered by number.
func displays() -> [Display] {
    let active = activeIDs()
    let away = loadDisconnected(active: active)
    let taken = Set(away.map { $0.number })
    var result = away.map { Display(id: $0.id, number: $0.number, isConnected: false, isMain: false, bounds: nil) }
    var n = 1
    for id in active {
        while taken.contains(n) { n += 1 }
        result.append(Display(id: id, number: n, isConnected: true, isMain: CGDisplayIsMain(id) != 0, bounds: CGDisplayBounds(id)))
        n += 1
    }
    return result.sorted { $0.number < $1.number }
}

private func setEnabled(_ id: CGDirectDisplayID, _ enabled: Bool) throws {
    let configure = try configureEnabledFn()
    var config: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&config) == .success else {
        throw DisplayError(description: "CGBeginDisplayConfiguration failed")
    }
    let err = configure(config, id, enabled)
    guard err == .success else {
        CGCancelDisplayConfiguration(config)
        throw DisplayError(description: "CGSConfigureDisplayEnabled(\(id), \(enabled)) failed: \(err.rawValue)")
    }
    guard CGCompleteDisplayConfiguration(config, .forSession) == .success else {
        throw DisplayError(description: "CGCompleteDisplayConfiguration failed")
    }
}

/// Disconnects connected display `number`. The last connected display stays connected.
@discardableResult
func disconnect(_ number: Int) throws -> Display {
    let all = displays()
    guard let d = all.first(where: { $0.number == number && $0.isConnected }) else {
        throw DisplayError(description: "no connected display \(number)")
    }
    guard all.filter(\.isConnected).count > 1 else {
        throw DisplayError(description: "refusing to disconnect the last connected display")
    }
    try setEnabled(d.id, false)
    saveDisconnected(all.filter { !$0.isConnected } + [d])
    return d
}

/// Reconnects disconnected display `number`, or every disconnected display when nil.
@discardableResult
func reconnect(_ number: Int?) throws -> [Display] {
    let away = displays().filter { !$0.isConnected }
    let matches = away.filter { number == nil || $0.number == number }
    guard !matches.isEmpty else {
        throw DisplayError(description: number.map { "no disconnected display \($0)" } ?? "no disconnected displays")
    }
    var done = Set<CGDirectDisplayID>()
    defer { saveDisconnected(away.filter { !done.contains($0.id) }) }
    for d in matches {
        try setEnabled(d.id, true)
        done.insert(d.id)
    }
    return matches
}
