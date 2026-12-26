import Foundation
import Testing
@testable import QHold

@Suite("Permission")
struct AccessTests {
    @Test("Each combination macOS can answer with means what it should", arguments: [
        (everyApp: false, anyApp: false, means: Access.none),
        (everyApp: true, anyApp: true, means: .full),
        // macOS 27.3, "Choose Apps": trusted, yet no key presses arrive.
        (everyApp: false, anyApp: true, means: .limited),
    ])
    func answers(everyApp: Bool, anyApp: Bool, means: Access) {
        #expect(Access(everyApp: everyApp, anyApp: anyApp) == means)
    }

    @Test("The setting has the name this macOS version uses", arguments: [
        (14, 0, "Accessibility"),
        (26, 6, "Accessibility"),
        (27, 0, "Device Control and Data Access"),
        (27, 2, "Device Control and Data Access"),
        (27, 3, "System & App Protection Override"),
        (28, 0, "System & App Protection Override"),
    ])
    func settingName(major: Int, minor: Int, name: String) {
        let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
        #expect(AccessGuide(version: version, isLimited: false).setting == name)
    }

    @Test("From 27.3 the steps name the choice that works, and a wrong first choice gets its own steps")
    func steps() {
        let new = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)
        let old = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
        #expect(AccessGuide(version: new, isLimited: false).steps.contains { $0.contains("Override System Protections") })
        #expect(!AccessGuide(version: old, isLimited: false).steps.contains { $0.contains("Override System Protections") })
        #expect(AccessGuide(version: new, isLimited: true).steps != AccessGuide(version: new, isLimited: false).steps)
    }

    @Test("The steps always say how to remove an entry that gives QHold nothing", arguments: [
        (27, 3, false), (27, 3, true), (26, 0, false),
    ])
    func removalStep(major: Int, minor: Int, isLimited: Bool) {
        let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
        #expect(AccessGuide(version: version, isLimited: isLimited).steps.contains { $0.contains("−") })
    }

    @Test("Its window opens on the side where System Settings has no switches", arguments: [
        ("en-TH", 24.0), ("th-TH", 24), (nil, 24), ("ar-SA", 936), ("he-IL", 936),
        // Written from right to left too, but System Settings does not speak it.
        ("fa-IR", 24),
    ])
    @MainActor
    func side(language: String?, x: Double) {
        let area = NSRect(x: 0, y: 60, width: 1400, height: 800)
        #expect(PermissionWindow.topLeft(width: 440, in: area, language: language) == NSPoint(x: x, y: 836))
    }
}
