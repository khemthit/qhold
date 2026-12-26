import AppKit
import Carbon.HIToolbox
import QHoldCore

/// Connects the parts: settings and the frontmost app go into the event tap, holds come out of it.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let settings = Settings(defaults: .standard)
    private let overlay = Overlay()
    /// A new one for every hold: the last one may still wait for its app to go.
    private var veil: Veil?
    private let permissionWindow = PermissionWindow()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var holdTimer: Timer?
    private var frontmostObservation: NSKeyValueObservation?
    private var activity: NSObjectProtocol?

    private(set) lazy var tap = EventTap(
        onHoldChange: { [weak self] in DispatchQueue.main.async { self?.holdChanged() } },
        onStatusChange: { [weak self] in DispatchQueue.main.async { self?.statusChanged() } })

    private lazy var appMenu = AppMenu(
        settings: settings,
        needsAccess: { [unowned self] in needsAccess },
        requestAccess: { [unowned self] in showPermissionWindow() },
        // macOS remembers this, also for the next start.
        hideIcon: { [unowned self] in statusItem.isVisible = false },
        previewPanel: { [unowned self] in previewPanel() },
        onChange: { [unowned self] in applySettings() })

    func applicationDidFinishLaunching(_: Notification) {
        // Otherwise macOS may slow down the timers of an app without windows.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Timing how long ⌘Q is held")

        statusItem.button?.image = .menuBarIcon
        statusItem.menu = appMenu.menu
        statusChanged()

        frontmostObservation = NSWorkspace.shared.observe(\.frontmostApplication, options: .initial) { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateFrontmostApp() }
        }
        applySettings()
        tap.start()
    }

    /// QHold was opened again while it is running: the only way back to a hidden icon, and with it to the menu.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusItem.isVisible = true
        showPermissionWindow()
        return false
    }

    // MARK: Into the event tap

    private func applySettings() {
        let (duration, excluded) = (settings.duration, settings.excluded)
        tap.update {
            $0.duration = duration
            $0.excluded = excluded
        }
        tap.setEnabled(settings.isEnabled)
    }

    private func updateFrontmostApp() {
        let app = HoldGate.App(NSWorkspace.shared.frontmostApplication)
        tap.update { $0.frontmostChanged(to: app) }
    }

    // MARK: Out of the event tap

    private var needsAccess: Bool {
        if case .needsAccess = tap.status { true } else { false }
    }

    private func statusChanged() {
        statusItem.button?.appearsDisabled = tap.status != .on
        if case .needsAccess(let isLimited) = tap.status {
            permissionWindow.show(isLimited: isLimited)
        } else {
            permissionWindow.close()
        }
    }

    /// The person asked for it, so it takes the keyboard. Does nothing if QHold has its permission.
    private func showPermissionWindow() {
        statusChanged()
        permissionWindow.focus()
    }

    private func holdChanged() {
        holdTimer?.invalidate()
        veil?.lift()
        veil = nil
        guard let hold = tap.hold else { return overlay.hide() }

        let app = NSRunningApplication(processIdentifier: hold.app.pid)
        overlay.show(hold, style: settings.panelStyle, name: app?.localizedName ?? "this app", icon: app?.icon)
        overlay.announce()

        // Repeats, because a timer may fire a moment before the clock says that the time is up.
        let remaining = hold.start + hold.duration - ProcessInfo.processInfo.systemUptime
        let timer = Timer(fire: Date(timeIntervalSinceNow: remaining), interval: 0.01, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.finishHold() }
        }
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
        veil = Veil(hold)
    }

    /// Plays the chosen panel once, so that nobody has to risk an app to see it.
    private func previewPanel() {
        guard tap.hold == nil else { return }
        let hold = HoldGate.Hold(
            app: .init(pid: getpid(), bundleID: nil), start: ProcessInfo.processInfo.systemUptime, duration: settings.duration)
        overlay.show(hold, style: settings.panelStyle, name: "QHold", icon: NSApp.applicationIconImage)
        holdTimer?.invalidate()
        let timer = Timer(timeInterval: hold.duration + 0.4, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.overlay.hide() }
        }
        // Also while the menu is open again, to try the next style.
        RunLoop.main.add(timer, forMode: .common)
        holdTimer = timer
    }

    private func finishHold() {
        // While a password field has the keyboard, QHold does not see Q coming up.
        if IsSecureEventInputEnabled() { tap.update { $0.reset() } }
        updateFrontmostApp()
        let now = ProcessInfo.processInfo.systemUptime
        guard let quit = tap.update({ $0.finishHold(now: now) }),
            let app = NSRunningApplication(processIdentifier: quit.pid)
        else { return }
        // Before the app can answer.
        veil?.lift { Set(AppWindow.visible(of: quit.pid).map(\.number)) }
        veil = nil
        // Asks the app to quit, as its Quit command does, so it can still offer to save.
        app.terminate()
    }
}

extension HoldGate.App {
    /// Nil for the lock screen, the Dock and other helpers of macOS, whose ⌘Q is none of QHold's business.
    /// Nil for QHold too: once it had quit itself, the keys still held would quit the next app.
    init?(_ app: NSRunningApplication?) {
        guard let app, app != .current else { return nil }
        let isFromApple = app.bundleIdentifier?.hasPrefix("com.apple.") ?? false
        if isFromApple && app.activationPolicy != .regular { return nil }
        self.init(pid: app.processIdentifier, bundleID: app.bundleIdentifier)
    }
}
