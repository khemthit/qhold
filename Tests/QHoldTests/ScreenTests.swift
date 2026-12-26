import AppKit
import QHoldCore
import Testing
@testable import QHold

@Suite("Which screen, which app")
struct ScreenTests {
    // A laptop, with a taller display to its right whose top edge is 400 points higher.
    // AppKit counts up from the laptop's bottom edge, the window server down from its top edge.
    private let laptop = CGRect(x: 0, y: 0, width: 1800, height: 1000)
    private let display = CGRect(x: 1800, y: 0, width: 2560, height: 1400)

    @Test("The overlay goes to the screen that shows most of the app's window", arguments: [
        (CGRect(x: 100, y: 100, width: 800, height: 600), 0),
        (CGRect(x: 2000, y: 100, width: 800, height: 600), 1),
        // Full screen on the display, so it starts above the laptop's top edge.
        (CGRect(x: 1800, y: -400, width: 2560, height: 1400), 1),
        // Straddling the border, most of it on the laptop, then most of it on the display.
        (CGRect(x: 1100, y: 100, width: 1000, height: 600), 0),
        (CGRect(x: 1500, y: 100, width: 1000, height: 600), 1),
    ])
    func screen(window: CGRect, expected: Int) {
        #expect(NSScreen.index(showing: window, in: [laptop, display]) == expected)
    }

    @Test("A window above the laptop's screen counts as above, not below")
    func verticalAxis() {
        let above = CGRect(x: 0, y: 1000, width: 1800, height: 1000)
        let below = CGRect(x: 0, y: -1000, width: 1800, height: 1000)
        let window = CGRect(x: 100, y: -900, width: 800, height: 600)
        #expect(NSScreen.index(showing: window, in: [laptop, below, above]) == 2)
    }

    @Test("The window server's place for a window becomes AppKit's: up from the bottom of the first screen")
    func flipped() {
        let window = CGRect(x: 1900, y: -100, width: 800, height: 600)
        #expect(window.flipped(on: laptop) == CGRect(x: 1900, y: 500, width: 800, height: 600))
    }

    @Test("Glass stays where it is put, also under the menu bar, where AppKit moves windows away")
    @MainActor func glassUnderTheMenuBar() throws {
        let screen = try #require(NSScreen.screens.first).frame
        let strip = CGRect(x: screen.minX, y: screen.maxY - 200, width: 300, height: 200)
        #expect(GlassPanel(cornerRadius: 10).constrainFrameRect(strip, to: .screens.first) == strip)
    }

    @Test("A window on no screen at all picks none")
    func offScreen() {
        #expect(NSScreen.index(showing: CGRect(x: 9000, y: 9000, width: 10, height: 10), in: [laptop, display]) == nil)
    }

    @Test("macOS's own helpers, such as the lock screen, get ⌘Q untouched")
    func systemHelpers() throws {
        let dock = try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first)
        let lockScreen = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.loginwindow").first
        let finder = try #require(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first)
        #expect(HoldGate.App(dock) == nil)
        #expect(HoldGate.App(lockScreen) == nil)
        #expect(HoldGate.App(finder) == HoldGate.App(pid: finder.processIdentifier, bundleID: "com.apple.finder"))
        #expect(HoldGate.App(nil) == nil)
    }

    @Test("QHold holds nothing back for itself: once it had quit, keys still held would quit the next app")
    func itself() {
        #expect(HoldGate.App(.current) == nil)
    }
}
