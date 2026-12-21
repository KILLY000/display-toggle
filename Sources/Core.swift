// Display connection control shared by the dispctl CLI and the menu bar app.
//
// macOS treats a display as connected while its hot-plug signal is high,
// and many monitors keep that signal high in standby. Disconnecting goes
// through SkyLight's CGSConfigureDisplayEnabled (the call BetterDisplay uses),
// so the Mac behaves as if the cable were unplugged. The change lasts for the
// login session.
//
// Displays are numbered 1, 2, 3, ... from left to right. A disconnected display
// keeps its number in the state file, and connected displays fill the remaining
// numbers in left-to-right order, so numbers stay put while a display is away.

import CoreGraphics
import Foundation
import IOKit.pwr_mgt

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

// Transactions run one at a time on this queue with a settle gap between them.
private let transactionQueue = DispatchQueue(label: "io.github.killy000.display-toggle.transactions")
private var lastTransactionEnd = Date.distantPast
private let transactionGap: TimeInterval = 0.15

// Readback and retry timing for a display transaction.
private let readbackTimeout: TimeInterval = 3.0
private let readbackInterval: TimeInterval = 0.5
private let retryDelay: TimeInterval = 0.5
private let maxEnableAttempts = 3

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

private func cgErrorName(_ err: CGError) -> String {
    switch err.rawValue {
    case 0: return "kCGErrorSuccess"
    case 1000: return "kCGErrorFailure"
    case 1001: return "kCGErrorIllegalArgument"
    case 1002: return "kCGErrorInvalidConnection"
    case 1003: return "kCGErrorInvalidContext"
    case 1004: return "kCGErrorCannotComplete"
    case 1006: return "kCGErrorNotImplemented"
    case 1007: return "kCGErrorRangeCheck"
    case 1008: return "kCGErrorTypeCheck"
    case 1010: return "kCGErrorInvalidOperation"
    case 1011: return "kCGErrorNoneAvailable"
    default: return "unknown"
    }
}

/// Display flags included in completion failures for diagnosis. The boolean_t
/// accessors can return values other than 0/1 for an invalid ID, so compare == 1.
private func stateSummary(_ id: CGDirectDisplayID) -> String {
    let online = CGDisplayIsOnline(id) == 1 ? 1 : 0
    let asleep = CGDisplayIsAsleep(id) == 1 ? 1 : 0
    let active = CGDisplayIsActive(id) == 1 ? 1 : 0
    return "online=\(online) asleep=\(asleep) active=\(active)"
}

private func displayMatches(_ id: CGDirectDisplayID, enabled: Bool) -> Bool {
    enabled ? CGDisplayIsActive(id) == 1 : CGDisplayIsActive(id) == 0
}

/// Polls until the display reaches the requested state or the timeout elapses.
private func waitForDisplayState(_ id: CGDirectDisplayID, enabled: Bool) -> Bool {
    let deadline = Date().addingTimeInterval(readbackTimeout)
    while true {
        if displayMatches(id, enabled: enabled) { return true }
        if Date() >= deadline { return false }
        Thread.sleep(forTimeInterval: readbackInterval)
    }
}

/// Asks the system to wake displays and waits for this display to leave sleep.
private func wakeDisplayIfAsleep(_ id: CGDirectDisplayID) {
    guard CGDisplayIsAsleep(id) == 1 else { return }
    var assertionID: IOPMAssertionID = 0
    _ = IOPMAssertionDeclareUserActivity("Display Toggle" as CFString, kIOPMUserActiveLocal, &assertionID)
    let deadline = Date().addingTimeInterval(readbackTimeout)
    while CGDisplayIsAsleep(id) == 1 && Date() < deadline {
        Thread.sleep(forTimeInterval: 0.2)
    }
}

/// Runs one Begin -> Configure -> Complete transaction after the settle gap and
/// returns Complete's CGError. Complete consumes the config on success and failure.
private func runTransaction(_ id: CGDirectDisplayID, _ enabled: Bool) throws -> CGError {
    let configure = try configureEnabledFn()
    let sinceLast = Date().timeIntervalSince(lastTransactionEnd)
    if sinceLast < transactionGap {
        Thread.sleep(forTimeInterval: transactionGap - sinceLast)
    }
    var config: CGDisplayConfigRef?
    guard CGBeginDisplayConfiguration(&config) == .success else {
        throw DisplayError(description: "CGBeginDisplayConfiguration failed")
    }
    let err = configure(config, id, enabled)
    guard err == .success else {
        CGCancelDisplayConfiguration(config)
        lastTransactionEnd = Date()
        throw DisplayError(description: "CGSConfigureDisplayEnabled(\(id), \(enabled)) failed: \(err.rawValue)")
    }
    let rc = CGCompleteDisplayConfiguration(config, .forSession)
    lastTransactionEnd = Date()
    return rc
}

private func setEnabled(_ id: CGDirectDisplayID, _ enabled: Bool) throws {
    try transactionQueue.sync {
        let attempts = enabled ? maxEnableAttempts : 1
        var lastError: DisplayError?
        for attempt in 0..<attempts {
            if attempt > 0 {
                wakeDisplayIfAsleep(id)
                if displayMatches(id, enabled: enabled) { return }
                Thread.sleep(forTimeInterval: retryDelay)
            }
            do {
                let rc = try runTransaction(id, enabled)
                if rc == .success { return }
                let context = stateSummary(id)
                // Complete can report an error after the change was applied, so
                // poll the real display state before deciding the attempt failed.
                if waitForDisplayState(id, enabled: enabled) { return }
                lastError = DisplayError(description: "CGCompleteDisplayConfiguration failed: \(rc.rawValue) (\(cgErrorName(rc))) [\(context)]")
            } catch let error as DisplayError {
                guard enabled else { throw error }
                lastError = error
            }
        }
        throw lastError ?? DisplayError(description: "CGCompleteDisplayConfiguration failed")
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
