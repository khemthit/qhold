import Foundation

/// The hold-to-quit rules: which ⌘Q events to swallow, and when a hold has lasted long enough.
///
/// Pure logic. The caller supplies the time and the frontmost app, so every rule can be tested
/// without a keyboard, a clock or an event tap.
public struct HoldGate: Sendable {
    public struct App: Equatable, Sendable {
        public let pid: Int32
        public let bundleID: String?

        public init(pid: Int32, bundleID: String?) {
            self.pid = pid
            self.bundleID = bundleID
        }
    }

    public struct Hold: Equatable, Sendable {
        public let app: App
        public let start: TimeInterval
        public let duration: TimeInterval

        public init(app: App, start: TimeInterval, duration: TimeInterval) {
            self.app = app
            self.start = start
            self.duration = duration
        }
    }

    /// Seconds the keys must stay down. Applies from the next press on.
    public var duration: TimeInterval = 1
    /// Bundle identifiers of apps that get ⌘Q untouched.
    public var excluded: Set<String> = []
    /// True while ⌘Tab's app switcher may be open. Q then quits the highlighted app, not the frontmost one.
    public var switcherOpen = false
    /// The hold in progress, if any.
    public private(set) var hold: Hold?

    /// Where the key down that began the current ⌘Q press went.
    private enum Press { case none, swallowed, passed }
    private var press = Press.none
    /// When Q last went down or repeated.
    private var lastDown = -TimeInterval.infinity
    private var frontmost: App?

    private static let finder = "com.apple.finder"

    public init() {}

    // MARK: Keyboard

    /// Q went down, or repeated. `plainCommand` means ⌘ without ⇧, ⌃ or ⌥.
    /// Returns true if the event must be swallowed.
    public mutating func keyDown(plainCommand: Bool, isRepeat: Bool, now: TimeInterval) -> Bool {
        // Some remote desktops repeat a key without setting the repeat flag, so Q going down again without
        // a release in between is the same press too. After two seconds it is not: a held key repeats
        // sooner, so the release was missed.
        let samePress = isRepeat || (press != .none && now - lastDown < 2)
        lastDown = now
        if samePress {
            if !plainCommand { hold = nil }
            // A repeat never reaches an app as ⌘Q: the app it was meant for may be gone.
            return press != .none || plainCommand
        }

        endPress()
        guard plainCommand else { return false }
        guard !switcherOpen, let app = frontmost, app.bundleID != Self.finder, !isExcluded(app) else {
            press = .passed
            return false
        }
        press = .swallowed
        hold = Hold(app: app, start: now, duration: duration)
        return true
    }

    /// Q was released. Returns true if the event must be swallowed.
    public mutating func keyUp() -> Bool {
        defer { endPress() }
        return press == .swallowed
    }

    /// A modifier key changed. `plainCommand` means ⌘ is now down without ⇧, ⌃ or ⌥.
    public mutating func modifiersChanged(plainCommand: Bool) {
        if !plainCommand { hold = nil }
    }

    // MARK: Everything else

    public mutating func frontmostChanged(to app: App?) {
        frontmost = app
        if hold?.app != app { hold = nil }
    }

    /// Ends the hold and returns the app to quit, once the threshold is reached.
    public mutating func finishHold(now: TimeInterval) -> App? {
        guard let hold, now - hold.start >= hold.duration else { return nil }
        self.hold = nil
        return hold.app
    }

    /// Forgets what the keyboard was doing. Call when key events may have been missed.
    public mutating func reset() {
        endPress()
        switcherOpen = false
    }

    private mutating func endPress() {
        press = .none
        hold = nil
    }

    private func isExcluded(_ app: App) -> Bool {
        app.bundleID.map(excluded.contains) ?? false
    }
}
