import CoreGraphics
import Foundation
import QHoldCore
import notify
import os

/// Feeds ⌘Q to a `HoldGate` through an event tap that can swallow keys.
///
/// The tap has its own thread, so a busy main thread never delays the keyboard, and its callback
/// only compares a few fields. Nothing about a key is stored, logged or sent anywhere.
final class EventTap: Sendable {
    enum Status: Equatable, Sendable {
        /// Switched off by the user.
        case off
        case on
        /// Switched on, but macOS does not let QHold see and swallow keys. `limited` as in `Access.limited`.
        case needsAccess(limited: Bool)
    }

    /// Positions on the keyboard, not characters, so the keyboard layout makes no difference.
    private enum Key {
        static let q: Int64 = 12
        static let tab: Int64 = 48
        /// Escape, period, Return, Space, ↑, ↓ and 1 close the app switcher even while ⌘ stays down.
        ///
        /// ponytail: so does a click, which QHold does not see. A ⌘Q right after it, before ⌘ comes up, quits
        /// at once as it does without QHold. Watch mouse clicks as well if that ever matters.
        static let closeSwitcher: Set<Int64> = [53, 47, 36, 49, 126, 125, 18]
    }

    private struct State {
        var gate = HoldGate()
        var isEnabled = false
        var status = Status.off
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let onHoldChange: @Sendable () -> Void
    private let onStatusChange: @Sendable () -> Void

    /// The tap is installed, repaired and removed on this queue only, one step at a time.
    private let queue = DispatchQueue(label: "QHold.EventTap", qos: .userInitiated)
    /// Touched on `queue` only.
    nonisolated(unsafe) private var installed: (port: CFMachPort, runLoop: CFRunLoop)?

    /// Both closures are called on any thread. They carry no value: read `hold` or `status`, so that
    /// a late call can never act on old news.
    init(onHoldChange: @escaping @Sendable () -> Void, onStatusChange: @escaping @Sendable () -> Void = {}) {
        self.onHoldChange = onHoldChange
        self.onStatusChange = onStatusChange
    }

    var hold: HoldGate.Hold? { state.withLock { $0.gate.hold } }
    var status: Status { state.withLock { $0.status } }

    /// Reads or changes the gate, and reports it if that started or ended a hold.
    @discardableResult
    func update<T: Sendable>(_ body: @Sendable (inout HoldGate) -> T) -> T {
        let (result, changed) = state.withLock { state in
            let before = state.gate.hold
            let result = body(&state.gate)
            return (result, state.gate.hold != before)
        }
        if changed { onHoldChange() }
        return result
    }

    // MARK: Events

    /// Runs for every key press on the Mac, so it must stay this short. Returns true to swallow the event.
    func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            // Keys may have come up unseen. Whether to go on is decided off this thread.
            update { $0.reset() }
            queue.async { [self] in check() }
            return false
        }

        let modifiers = event.flags.intersection([.maskCommand, .maskShift, .maskControl, .maskAlternate])
        let plainCommand = modifiers == .maskCommand

        switch (type, event.getIntegerValueField(.keyboardEventKeycode)) {
        case (.keyDown, Key.q):
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            let now = ProcessInfo.processInfo.systemUptime
            return update { $0.keyDown(plainCommand: plainCommand, isRepeat: isRepeat, now: now) }
        case (.keyUp, Key.q):
            return update { $0.keyUp() }
        case (.keyDown, Key.tab) where modifiers.subtracting(.maskShift) == .maskCommand:
            update { $0.switcherOpen = true }
        case (.keyDown, let key) where Key.closeSwitcher.contains(key):
            update { $0.switcherOpen = false }
        case (.flagsChanged, _):
            update {
                $0.modifiersChanged(plainCommand: plainCommand)
                if !modifiers.contains(.maskCommand) { $0.switcherOpen = false }
            }
        default:
            break
        }
        return false
    }

    // MARK: Keeping the tap in place

    /// Switches QHold on or off. When on, it starts as soon as macOS allows it.
    func setEnabled(_ isEnabled: Bool) {
        state.withLock { $0.isEnabled = isEnabled }
        queue.async { [self] in check() }
    }

    /// Starts following the permission. Call once; the tap then lives as long as the app.
    func start() {
        // Posted by macOS after every permission change. It is not documented, so it only makes
        // QHold react sooner; the regular check finds the change anyway.
        var token: Int32 = 0
        notify_register_dispatch("com.apple.tcc.access.changed", &token, queue) { [self] _ in
            check()
            // The window server can learn of a new permission a moment later than QHold.
            queue.asyncAfter(deadline: .now() + 2) { self.check() }
        }
        checkRegularly()
    }

    private func checkRegularly() {
        queue.async { [self] in check() }
        queue.asyncAfter(deadline: .now() + 10) { [self] in checkRegularly() }
    }

    /// Installs, repairs or removes the tap, whichever the switch and the permission call for.
    private func check() {
        var status = Status.off
        if state.withLock({ $0.isEnabled }) {
            let access = Access.current()
            status = access == .full && install() ? .on : .needsAccess(limited: access == .limited)
        }
        // At once, and even while the main thread is busy: when the permission is gone, a tap that
        // stays behind blocks the keyboard and the mouse of the whole Mac.
        if status != .on { remove() }

        let changed = state.withLock { [status] state in
            defer { state.status = status }
            return state.status != status
        }
        if changed { onStatusChange() }
    }

    /// Makes sure a working tap is in place. Returns false if macOS refuses.
    private func install() -> Bool {
        if let port = installed?.port, CFMachPortIsValid(port), Self.canCreateTap() {
            // The system switches a tap off when it had to wait too long for an answer.
            if !CGEvent.tapIsEnabled(tap: port) {
                update { $0.reset() }
                CGEvent.tapEnable(tap: port, enable: true)
            }
            return true
        }
        remove()

        let events: [CGEventType] = [.keyDown, .keyUp, .flagsChanged]
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: events.reduce(0) { $0 | 1 << $1.rawValue },
            callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let tap = Unmanaged<EventTap>.fromOpaque(context).takeUnretainedValue()
                return tap.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }

        nonisolated(unsafe) let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        nonisolated(unsafe) var runLoop: CFRunLoop!
        let isReady = DispatchSemaphore(value: 0)
        let thread = Thread {
            runLoop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(runLoop, source, .commonModes)
            isReady.signal()
            CFRunLoopRun()
        }
        thread.name = "QHold event tap"
        thread.qualityOfService = .userInteractive
        thread.start()
        isReady.wait()
        installed = (port, runLoop)
        return true
    }

    /// Asks the window server itself, which decides whether keys get through, for a tap that receives nothing.
    /// Only while a tap is in place: each refusal costs this process a little memory that it never gets back.
    private static func canCreateTap() -> Bool {
        guard let probe = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.null.rawValue,
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil)
        else { return false }
        CFMachPortInvalidate(probe)
        return true
    }

    private func remove() {
        guard let (port, runLoop) = installed else { return }
        installed = nil
        CGEvent.tapEnable(tap: port, enable: false)
        CFMachPortInvalidate(port)
        CFRunLoopStop(runLoop)
        update { $0.reset() }
    }
}
