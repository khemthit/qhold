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
        // The window server lists them a moment later.
        try await Task.sleep(for: .seconds(0.1))
        var gate = HoldGate()
        gate.frontmostChanged(to: .init(pid: getpid(), bundleID: nil))
        _ = gate.keyDown(plainCommand: true, isRepeat: false, now: ProcessInfo.processInfo.systemUptime)
        veil = try Veil(#require(gate.hold))
    }

    private var glass: [NSWindow] { NSApplication.shared.windows.filter { $0 is GlassPanel && $0.isVisible } }

    /// Waits for it, because a machine at GitHub can stand still for seconds when it draws its first glass.
    private func soon(_ condition: () -> Bool) async throws -> Bool {
        let end = ContinuousClock.now + .seconds(10)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .seconds(0.02)) }
        return condition()
    }

    @Test("Lies on its window, clear at first, no window for VoiceOver, and goes when the keys come up early")
    func released() async throws {
        #expect(glass.map(\.frame) == [window.frame, behind.frame])
        let order = NSWindow.windowNumbers()?.compactMap { NSApplication.shared.window(withWindowNumber: $0.intValue) }
        #expect(order?.map { $0 is GlassPanel } == [true, false, true, false])
        #expect(glass.allSatisfy { $0.alphaValue < 1 })
        #expect(NSApplication.shared.accessibilityWindows()?.count == 2)
        veil.lift()
        #expect(try await soon { glass.isEmpty })
        window.orderOut(nil)
        behind.orderOut(nil)
    }

    @Test("Goes where the window goes, and goes with it")
    func follows() async throws {
        window.setFrame(window.frame.insetBy(dx: 20, dy: 30).offsetBy(dx: 20, dy: 90), display: false)
        #expect(try await soon { glass.contains { $0.frame == window.frame } })
        window.orderOut(nil)
        #expect(try await soon { glass.map(\.frame) == [behind.frame] })
        behind.orderOut(nil)
        #expect(try await soon { glass.isEmpty })
    }

    @Test("Goes when the app takes a window away, or shows another one to ask about unsaved work", arguments: [[1], [1, 2, 3]])
    func answered(windows: Set<Int>) async throws {
        var reads = 0
        veil.lift { reads += 1; return reads < 5 ? [1, 2] : windows }
        // Before the app can answer.
        #expect(reads == 1)
        #expect(try await soon { glass.isEmpty })
        // It saw the answer and did not go on looking until the second was over.
        #expect(reads <= 5)
        window.orderOut(nil)
        behind.orderOut(nil)
    }

    @Test("Goes after a second if the app does not answer")
    func unanswered() async throws {
        let start = ContinuousClock.now
        veil.lift { [1] }
        #expect(try await soon { glass.isEmpty })
        #expect(ContinuousClock.now - start >= .seconds(1))
        window.orderOut(nil)
        behind.orderOut(nil)
    }
}
