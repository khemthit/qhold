import AppKit
import QHoldCore
import Testing
@testable import QHold

/// Over two windows of the test's own, one right behind the other. They are almost transparent and lie beside the leftmost
/// screen but for one column of points. No other suite may show a window: it would get glass too.
@MainActor
@Suite("The glass over a window", .serialized)
struct VeilTests {
    private let window = Self.panel(), behind = Self.panel()
    private let veil: Veil
    private let pressed: TimeInterval

    private static func panel() -> NSPanel {
        NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 200), styleMask: .nonactivatingPanel, backing: .buffered,
            defer: false)
    }

    init() async throws {
        let screen = try #require(NSScreen.screens.map(\.frame).min { $0.minX < $1.minX })
        for panel in [behind, window] {
            panel.setFrameOrigin(NSPoint(x: screen.minX - 199, y: screen.midY))
            panel.alphaValue = 0.02
            // The glass has to take on this level, and to come along into a full-screen space.
            panel.level = .floating
            panel.collectionBehavior = GlassPanel(cornerRadius: 0).collectionBehavior
            panel.ignoresMouseEvents = true
            panel.hidesOnDeactivate = false
            panel.animationBehavior = .none
            panel.orderFrontRegardless()
        }
        // The window server lists them a moment later, and those of the last test a moment longer.
        let numbers = [window.windowNumber, behind.windowNumber]
        try #require(await looks { AppWindow.visible(of: getpid()).map(\.number) == numbers } < 500)
        var gate = HoldGate()
        gate.frontmostChanged(to: .init(pid: getpid(), bundleID: nil))
        pressed = ProcessInfo.processInfo.systemUptime
        _ = gate.keyDown(plainCommand: true, isRepeat: false, now: pressed)
        veil = try Veil(#require(gate.hold))
    }

    private var glass: [NSWindow] { NSApplication.shared.windows.filter { $0 is GlassPanel && $0.isVisible } }

    @Test("Lies on its window, clear at first, out of reach for mouse and VoiceOver, and goes when the keys come up early")
    func released() async throws {
        // No denser than the hold is old, however long the first glass took.
        #expect(glass.allSatisfy { $0.alphaValue <= ProcessInfo.processInfo.systemUptime - pressed + 0.1 })
        #expect(glass.allSatisfy { $0.ignoresMouseEvents })
        // At once, unless somebody is changing to another space.
        #expect(try await looks { glass.map(\.frame) == [window.frame, behind.frame] } < 500)
        let order = NSWindow.windowNumbers()?.compactMap { NSApplication.shared.window(withWindowNumber: $0.intValue) }
        #expect(order?.map { $0 is GlassPanel } == [true, false, true, false])
        #expect(NSApplication.shared.accessibilityWindows()?.count == 2)
        veil.lift()
        #expect(try await looks { glass.isEmpty } < 30)
        window.orderOut(nil)
        behind.orderOut(nil)
    }

    @Test("Goes where the window goes, and goes with it")
    func follows() async throws {
        window.setFrame(window.frame.insetBy(dx: 20, dy: 30).offsetBy(dx: 20, dy: 90), display: false)
        #expect(try await looks { glass.contains { $0.frame == window.frame } } < 500)
        window.orderOut(nil)
        #expect(try await looks { glass.map(\.frame) == [behind.frame] } < 500)
        behind.orderOut(nil)
        #expect(try await looks { glass.isEmpty } < 500)
    }

    @Test("Goes when the app takes a window away, or shows another one to ask about unsaved work", arguments: [[1], [1, 2, 3]])
    func answered(windows: Set<Int>) async throws {
        var reads = 0
        veil.lift { reads += 1; return reads < 5 ? [1, 2] : windows }
        // Before the app can answer.
        #expect(reads == 1)
        // Without waiting until the second is over.
        #expect(try await looks { glass.isEmpty } < 40)
        #expect(reads <= 5)
        window.orderOut(nil)
        behind.orderOut(nil)
    }

    @Test("Goes after a second if the app does not answer")
    func unanswered() async throws {
        let start = ContinuousClock.now
        var densest = 0.0
        veil.lift { [1] }
        let looks = try await looks {
            densest = max(densest, glass.map(\.alphaValue).min() ?? 0)
            return glass.isEmpty
        }
        #expect(looks < 100)
        // The second, and the fade after it.
        #expect(ContinuousClock.now - start >= .seconds(1.3))
        // The fade stands still while the display sleeps, and nobody looked while the machine stood still.
        if looks > 40, CGDisplayIsAsleep(CGMainDisplayID()) == 0 { #expect(densest > 0.5) }
        window.orderOut(nil)
        behind.orderOut(nil)
    }
}

/// Looks every 20 ms, 500 times at most, and returns how often it had to. Times are measured in looks, because a machine at
/// GitHub can stand still for seconds when it draws its first glass.
@MainActor
private func looks(until condition: () -> Bool) async throws -> Int {
    for look in 0..<500 {
        if condition() { return look }
        try await Task.sleep(for: .seconds(0.02))
    }
    return 500
}
