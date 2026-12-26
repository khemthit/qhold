import AppKit
import Testing
@testable import QHold

@Suite("Which windows of an app a person sees")
struct AppWindowTests {
    private static let frame = CGRect(x: 10, y: 40, width: 800, height: 600)

    /// As the window server lists it.
    private static func window(
        _ number: Int, pid: pid_t = 7, layer: Int = 0, alpha: Double = 1, frame: CGRect = frame
    ) -> [CFString: Any] {
        [
            kCGWindowNumber: number, kCGWindowOwnerPID: pid, kCGWindowLayer: layer, kCGWindowAlpha: alpha,
            kCGWindowBounds: frame.dictionaryRepresentation,
        ]
    }

    @Test("All of them count, front to back, with their layer and place")
    func all() {
        let small = CGRect(x: -50, y: 0, width: 100, height: 100)
        let list = [
            Self.window(1, layer: 23), Self.window(2, pid: 8), Self.window(3), Self.window(4, alpha: 0.5, frame: small),
        ]
        #expect(AppWindow.visible(of: 7, in: list) == [
            AppWindow(number: 1, layer: 23, frame: Self.frame),
            AppWindow(number: 3, layer: 0, frame: Self.frame),
            AppWindow(number: 4, layer: 0, frame: small),
        ])
    }

    @Test("What nobody sees, and what floats above every window, does not", arguments: [
        ("invisible", 0, 0.0, frame),
        ("too narrow", 0, 1, CGRect(x: 0, y: 0, width: 99, height: 600)),
        ("too low", 0, 1, CGRect(x: 0, y: 0, width: 800, height: 99)),
        ("as high as the menu bar", 24, 1, frame),
        ("behind every window", -1, 1, frame),
    ])
    func none(_: String, layer: Int, alpha: Double, frame: CGRect) {
        let list = [Self.window(1, layer: layer, alpha: alpha, frame: frame), Self.window(2)]
        #expect(AppWindow.visible(of: 7, in: list).map(\.number) == [2])
    }

    @Test("An open menu is a window of the app too, on a layer of its own", arguments: [
        ("a menu", 7, 101, true), ("a menu of another app", 8, 101, false),
        ("a hint, which is higher", 7, 103, false), ("its icon in the menu bar", 7, 25, false),
    ])
    func menu(_: String, pid: pid_t, layer: Int, expected: Bool) {
        let list = [Self.window(1), Self.window(2, pid: pid, layer: layer), Self.window(3, pid: 9)]
        #expect(AppWindow.hasOpenMenu(7, in: list) == expected)
    }
}
