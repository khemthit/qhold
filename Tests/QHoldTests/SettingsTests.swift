import Foundation
import Testing
@testable import QHold

@Suite("Settings")
final class SettingsTests {
    /// A path, so that the file lands in the temporary folder and not among the Mac's own preferences.
    private let suite = NSTemporaryDirectory() + "qhold-tests-\(UUID().uuidString)"

    /// Settings as a freshly launched QHold would read them.
    private func launch() throws -> Settings {
        Settings(defaults: try #require(UserDefaults(suiteName: suite)))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    @Test("A first launch is enabled, holds for one second and excludes nothing")
    func firstLaunch() throws {
        let settings = try launch()
        #expect(settings.isEnabled)
        #expect(settings.duration == 1)
        #expect(settings.excluded.isEmpty)
        #expect(settings.panelStyle == .dial)
    }

    @Test("Every setting survives a relaunch")
    func persists() throws {
        let before = try launch()
        before.isEnabled = false
        before.duration = 1.5
        before.panelStyle = .shutter
        before.excluded = ["com.apple.Notes", "com.apple.Safari"]

        let after = try launch()
        #expect(!after.isEnabled)
        #expect(after.duration == 1.5)
        #expect(after.panelStyle == .shutter)
        #expect(after.excluded == ["com.apple.Notes", "com.apple.Safari"])
    }

    @Test("The settings of versions 1.0 and 1.0.1 move here once, and what is already set here stays")
    func takesOverOldSettings() throws {
        let old = suite + "-old"
        defer { UserDefaults.standard.removePersistentDomain(forName: old) }
        let before = Settings(defaults: try #require(UserDefaults(suiteName: old)))
        before.isEnabled = false
        before.duration = 2
        before.panelStyle = .shutter
        before.excluded = ["com.apple.Notes"]
        // Where macOS keeps that the person has hidden the icon.
        before.defaults.set(false, forKey: "NSStatusItem VisibleCC Item-0")
        var expected = try #require(UserDefaults.standard.persistentDomain(forName: old))
        expected["panelStyle"] = "dial"

        let settings = try launch()
        settings.panelStyle = .dial
        settings.defaults.takeOver(old)
        let stored = try #require(UserDefaults.standard.persistentDomain(forName: suite))
        #expect(stored as NSDictionary == expected as NSDictionary)
        #expect(stored.count == 5)

        // So that the next start does not bring back what has been changed or taken away since.
        #expect(UserDefaults.standard.persistentDomain(forName: old)?.isEmpty == true)
    }

    @Test("A stored duration that is not on the menu falls back to one second", arguments: [0, -1, 0.01, 3600])
    func invalidDuration(stored: TimeInterval) throws {
        let settings = try launch()
        settings.defaults.set(stored, forKey: "holdDuration")
        #expect(settings.duration == 1)
    }

    @Test("A stored panel style that QHold does not have falls back to Dial")
    func invalidPanelStyle() throws {
        let settings = try launch()
        settings.defaults.set("hologram", forKey: "panelStyle")
        #expect(settings.panelStyle == .dial)
    }
}
