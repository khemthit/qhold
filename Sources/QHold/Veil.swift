import AppKit
import QHoldCore

/// Frosted glass over the windows of the app that is about to quit. It gets denser the longer the keys are held.
///
/// macOS lets no app fade the windows of another one, so a sheet of QHold's own lies on each of them.
@MainActor
final class Veil {
    /// As macOS rounds an ordinary window. It does not tell how another app's window is cut.
    private static let cornerRadius: CGFloat = if #available(macOS 26, *) { 16 } else { 10 }

    /// By the number of the window underneath.
    private var sheets: [Int: GlassPanel] = [:]

    /// Clear at first, and dense when the hold is over.
    init(_ hold: HoldGate.Hold) {
        for window in AppWindow.visible(of: hold.app.pid) {
            let sheet = GlassPanel(cornerRadius: Self.cornerRadius)
            sheet.hasShadow = false
            sheet.alphaValue = 0
            // For VoiceOver it would be one more dialog.
            sheet.setAccessibilityElement(false)
            // A window can only be placed among those of its own level.
            sheet.level = NSWindow.Level(window.layer)
            sheet.cover(window)
            sheet.order(.above, relativeTo: window.number)
            sheets[window.number] = sheet
        }
        NSAnimationContext.runAnimationGroup { context in
            // In step with the panel, which has started already.
            context.duration = max(0, hold.start + hold.duration - ProcessInfo.processInfo.systemUptime)
            context.timingFunction = CAMediaTimingFunction(name: .linear)
            sheets.values.forEach { $0.animator().alphaValue = 1 }
        }
        Task {
            while !sheets.isEmpty {
                try? await Task.sleep(for: .seconds(0.02))
                follow(AppWindow.visible(of: hold.app.pid))
            }
        }
    }

    /// Each sheet keeps the place and size of its window, and goes with it. Stage Manager takes two thirds of a second to
    /// bring a window onto the stage, so it can still be on its way when the keys go down.
    private func follow(_ windows: [AppWindow]) {
        for (number, sheet) in sheets {
            if let window = windows.first(where: { $0.number == number }) {
                sheet.cover(window)
            } else {
                sheets[number] = nil
                sheet.lift()
            }
        }
    }

    /// Clears the view again.
    func lift() {
        sheets.values.forEach { $0.lift() }
        sheets = [:]
    }

    /// The app is about to be asked to quit. Clears the view as soon as `windows` changes: the app takes its windows
    /// away, or it asks about unsaved work, and the question must not stay behind the glass. Waits for a second at most.
    func lift(onceChanged windows: @escaping @MainActor () -> Set<Int>) {
        let before = windows()
        let end = ContinuousClock.now + .seconds(1)
        Task {
            while windows() == before, ContinuousClock.now < end { try? await Task.sleep(for: .seconds(0.02)) }
            lift()
        }
    }
}

extension GlassPanel {
    fileprivate func cover(_ window: AppWindow) {
        guard let first = NSScreen.screens.first?.frame else { return }
        setFrame(window.frame.flipped(on: first), display: true)
    }

    fileprivate func lift() {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = 0
        }
        Task {
            // Does not wait for the animation to end: it stands still while the display sleeps.
            try? await Task.sleep(for: .seconds(0.3))
            orderOut(nil)
        }
    }
}

/// A window of any app, as the window server lists it: `frame` is measured down from the top of the first screen.
struct AppWindow: Equatable {
    let number: Int
    let layer: Int
    let frame: CGRect

    /// What a person sees of an app, front to back.
    static func visible(of pid: pid_t, in list: [[CFString: Any]] = onScreen()) -> [AppWindow] {
        list.compactMap { window in
            // Tiny windows and invisible ones are not for the person. From the menu bar's layer up, nothing is
            // part of an app's own windows any more.
            guard window[kCGWindowOwnerPID] as? pid_t == pid, let number = window[kCGWindowNumber] as? Int,
                let layer = window[kCGWindowLayer] as? Int, (0..<NSWindow.Level.mainMenu.rawValue).contains(layer),
                let alpha = window[kCGWindowAlpha] as? Double, alpha > 0.01,
                let bounds = window[kCGWindowBounds] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds), frame.width >= 100, frame.height >= 100
            else { return nil }
            return AppWindow(number: number, layer: layer, frame: frame)
        }
    }

    static func hasOpenMenu(_ pid: pid_t, in list: [[CFString: Any]] = onScreen()) -> Bool {
        list.contains {
            $0[kCGWindowOwnerPID] as? pid_t == pid && $0[kCGWindowLayer] as? Int == NSWindow.Level.popUpMenu.rawValue
        }
    }

    private static func onScreen() -> [[CFString: Any]] {
        CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
    }
}
