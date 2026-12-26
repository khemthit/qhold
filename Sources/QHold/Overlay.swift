import AppKit
import QHoldCore
import SwiftUI

/// The "Hold to quit" overlay, in front of everything.
@MainActor
final class Overlay {
    let panel = GlassPanel(cornerRadius: 28)
    let model = HoldModel()
    private var isShown = false

    init() {
        panel.level = .screenSaver
        if #available(macOS 26, *) {
            // Liquid Glass casts a shadow of its own.
            panel.hasShadow = false
            panel.contentView = NSHostingView(rootView: HoldView(model: model))
        } else {
            let content = NSHostingView(rootView: HoldView(model: model))
            content.translatesAutoresizingMaskIntoConstraints = false
            panel.glass.addSubview(content)
            NSLayoutConstraint.activate([
                content.topAnchor.constraint(equalTo: panel.glass.topAnchor),
                content.bottomAnchor.constraint(equalTo: panel.glass.bottomAnchor),
                content.leadingAnchor.constraint(equalTo: panel.glass.leadingAnchor),
                content.trailingAnchor.constraint(equalTo: panel.glass.trailingAnchor),
            ])
        }
    }

    func show(_ hold: HoldGate.Hold, style: PanelStyle, name: String, icon: NSImage?) {
        isShown = true
        model.style = style
        model.name = name
        model.icon = icon
        model.hold = hold
        model.releasedAt = nil

        if let screen = NSScreen.showing(hold.app.pid) ?? .main {
            let size = size
            // Whole points, or everything in it is blurred.
            let origin = NSPoint(
                x: (screen.frame.midX - size.width / 2).rounded(), y: (screen.frame.midY - size.height / 2).rounded())
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        }
        setAlpha(1, duration: 0)
        panel.orderFrontRegardless()
    }

    /// For VoiceOver.
    func announce() {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: model.title, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
    }

    /// As large as what it shows.
    var size: NSSize {
        panel.contentView?.layoutSubtreeIfNeeded()
        return panel.contentView?.fittingSize ?? .zero
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        model.releasedAt = ProcessInfo.processInfo.systemUptime
        setAlpha(0, duration: 0.2) { [weak self] in
            guard let self, !isShown else { return }
            panel.orderOut(nil)
            model.hold = nil
        }
    }

    /// Always goes through the animator, so a new value replaces a fade that is still running.
    private func setAlpha(_ alpha: CGFloat, duration: TimeInterval, then done: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { done?() }
        }
    }
}

@MainActor
@Observable
final class HoldModel {
    var style = PanelStyle.dial
    var name = ""
    var icon: NSImage?
    var hold: HoldGate.Hold?
    /// Set when the keys come up, so the panel stands still while the overlay fades.
    var releasedAt: TimeInterval?

    var title: String { "Hold to quit \(name)" }

    func progress(at now: TimeInterval) -> Double {
        guard let hold else { return 0 }
        return min(1, max(0, ((releasedAt ?? now) - hold.start) / hold.duration))
    }
}

extension NSScreen {
    /// The screen with the app's front window. `NSScreen.main` can name the wrong one when an app is full screen.
    fileprivate static func showing(_ pid: pid_t) -> NSScreen? {
        // Ordinary windows are on layer 0.
        guard let front = AppWindow.visible(of: pid).first(where: { $0.layer == 0 }) else { return nil }
        return index(showing: front.frame, in: screens.map(\.frame)).map { screens[$0] }
    }

    /// `window` as the window server measures it, the screens as AppKit does.
    static func index(showing window: CGRect, in screens: [CGRect]) -> Int? {
        guard let first = screens.first else { return nil }
        let areas = screens.map { screen in
            let shared = screen.intersection(window.flipped(on: first))
            return shared.width * shared.height
        }
        return areas.indices.filter { areas[$0] > 0 }.max { areas[$0] < areas[$1] }
    }
}

extension CGRect {
    /// The window server measures down from the top of the first screen, AppKit measures up from its bottom.
    func flipped(on first: CGRect) -> CGRect {
        CGRect(x: minX, y: first.maxY - maxY, width: width, height: height)
    }
}

/// Glass that is only there to be looked at. It never takes focus, lets clicks through, and shows on every space,
/// including other apps' full-screen spaces.
final class GlassPanel: NSPanel {
    /// Frosted glass. From macOS 26 on, the overlay has Liquid Glass in its place.
    let glass = NSVisualEffectView()

    init(cornerRadius: CGFloat) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        ignoresMouseEvents = true
        // A panel hides with its app by default, and QHold is never the active app.
        hidesOnDeactivate = false
        animationBehavior = .none
        isOpaque = false
        backgroundColor = .clear

        glass.material = .hudWindow
        // The panel is never key, and the default look for that is flat and grey.
        glass.state = .active
        glass.maskImage = .roundedMask(radius: cornerRadius)
        contentView = glass
    }

    /// macOS draws Liquid Glass as a flat grey pane, without its edge and its shadow, in a window that is not in use, and
    /// this one never is. There is no public way to ask for more, only this question that AppKit puts to the window.
    /// Should Apple drop it, the pane is flat again and nothing else happens.
    @objc(_hasActiveAppearance) var hasActiveAppearance: Bool { true }

    /// AppKit would move it out from under the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect { frameRect }
}

extension NSImage {
    /// A stretchable rounded rectangle. Used as a mask, it also gives the window's shadow its shape.
    fileprivate static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
