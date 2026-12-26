import AppKit
import QHoldCore
import Testing
@testable import QHold

/// The panel is never put on the screen here.
@Suite("The panel shown while holding")
@MainActor
struct OverlayTests {
    @Test("AppKit still has the question whether a window looks in use, and the panel answers yes")
    @available(macOS 26, *)
    func looksInUse() {
        let question = "_hasActiveAppearance"
        #expect(NSPanel.instancesRespond(to: Selector(question)))
        #expect(Overlay().panel.value(forKey: question) as? Bool == true)
    }

    @Test("Every style has room for a long name, and keeps its size while the keys are held", arguments: PanelStyle.allCases)
    @available(macOS 26, *)
    func size(style: PanelStyle) {
        let overlay = Overlay(), now = ProcessInfo.processInfo.systemUptime
        overlay.model.style = style
        overlay.model.icon = NSImage(size: NSSize(width: 32, height: 32))
        overlay.model.name = "Notes"
        let short = overlay.size
        for progress in [0.0, 0.5, 1] {
            overlay.model.hold = .init(app: .init(pid: 0, bundleID: nil), start: now, duration: 1)
            overlay.model.releasedAt = now + progress
            #expect(overlay.size == short)
        }
        overlay.model.name = "An App with a Name That Is Too Long for One Line"
        let long = overlay.size
        // 48 points on each side belong to the shadow.
        #expect(short.width >= 160 + 96 && short.height >= 76 + 96)
        #expect(long.width > short.width || long.height > short.height)
        #expect(long.width <= 440 + 96 && long.height <= 280 + 96)
    }

    @Test("Goes from nothing to all in the time of the hold, and stands still when the keys come up")
    func progress() {
        let model = HoldModel()
        model.hold = .init(app: .init(pid: 0, bundleID: nil), start: 100, duration: 2)
        #expect([99, 100, 101, 102, 103].map(model.progress(at:)) == [0, 0, 0.5, 1, 1])
        model.releasedAt = 100.5
        #expect(model.progress(at: 103) == 0.25)
    }

    @Test("The drop hangs on until the end, and lets go when the time is up")
    @available(macOS 26, *)
    func dropLetsGo() {
        let plate = CGSize(width: 180, height: 42)
        /// Is there glass all the way down from the words to the app?
        func holds(_ progress: Double) -> Bool {
            let path = DropShape(plate: plate, progress: progress).path(in: CGRect(x: 0, y: 0, width: 180, height: 204))
            return stride(from: 1.0, to: 100, by: 1).allSatisfy { path.contains(CGPoint(x: 90, y: $0)) }
        }
        #expect(holds(0) && holds(0.5) && holds(0.93))
        #expect(!holds(1))
    }
}
