import AppKit
import Testing
@testable import QHold

/// Opens the real menu against throwaway settings and clicks its items. Nothing is shown on screen.
@MainActor
@Suite("Menu")
final class AppMenuTests {
    /// A path, so that the file lands in the temporary folder and not among the Mac's own preferences.
    private let suite = NSTemporaryDirectory() + "q-hold-tests-\(UUID().uuidString)"
    private let settings: Settings
    private var needsAccess = false
    private var changes = 0
    private var accessRequests = 0
    private var timesHidden = 0
    private var previews = 0

    private lazy var appMenu = AppMenu(
        settings: settings,
        needsAccess: { [unowned self] in needsAccess },
        requestAccess: { [unowned self] in accessRequests += 1 },
        hideIcon: { [unowned self] in timesHidden += 1 },
        previewPanel: { [unowned self] in previews += 1 },
        onChange: { [unowned self] in changes += 1 })

    init() throws {
        // Menu actions are sent through the application object, which a test process lacks.
        _ = NSApplication.shared
        settings = Settings(defaults: try #require(UserDefaults(suiteName: suite)))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private func open() -> NSMenu {
        appMenu.menuNeedsUpdate(appMenu.menu)
        return appMenu.menu
    }

    private func submenu(_ title: String) throws -> NSMenu {
        try #require(open().item(withTitle: title)?.submenu)
    }

    private func click(_ title: String, in menu: NSMenu) throws {
        let index = menu.indexOfItem(withTitle: title)
        try #require(index >= 0, "no item titled \(title)")
        menu.performActionForItem(at: index)
    }

    @Test("The first item disables QHold, then offers to enable it again")
    func enableDisable() throws {
        try click("Disable QHold", in: open())
        #expect(!settings.isEnabled)
        #expect(open().item(withTitle: "Disable QHold") == nil)
        try click("Enable QHold", in: open())
        #expect(settings.isEnabled)
        #expect(changes == 2)
    }

    @Test("Hold Duration offers the four choices and checks the current one", arguments: [
        ("0.5 seconds", 0.5), ("1 second", 1), ("1.5 seconds", 1.5), ("2 seconds", 2),
    ])
    func duration(title: String, seconds: TimeInterval) throws {
        settings.duration = seconds == 1 ? 2 : 1
        #expect(try submenu("Hold Duration").items.map(\.title) == ["0.5 seconds", "1 second", "1.5 seconds", "2 seconds"])
        try click(title, in: submenu("Hold Duration"))
        #expect(settings.duration == seconds)
        #expect(changes == 1)
        #expect(try submenu("Hold Duration").items.filter { $0.state == .on }.map(\.title) == [title])
    }

    @Test("Panel Style offers all styles, checks the current one, and shows a new choice once", arguments: PanelStyle.allCases)
    @available(macOS 26, *)
    func panelStyle(style: PanelStyle) throws {
        settings.panelStyle = style == .drop ? .dial : .drop
        #expect(try submenu("Panel Style").items.map(\.title) == ["Drop", "Merge", "Lyrics", "Fill", "Dial", "Shutter", "Card", "Lens", "Capsule", "Edge", "Water"])
        try click(style.title, in: submenu("Panel Style"))
        #expect(settings.panelStyle == style)
        #expect(previews == 1)
        #expect(try submenu("Panel Style").items.filter { $0.state == .on }.map(\.title) == [style.title])
    }

    @Test("An excluded app stays listed when it is not running, so it can be removed again")
    func excludedAppNotRunning() throws {
        settings.excluded = ["com.example.gone", "com.example.other"]
        let gone = try #require(try submenu("Excluded Apps").item(withTitle: "com.example.gone"))
        #expect(gone.state == .on)
        try click("com.example.gone", in: submenu("Excluded Apps"))
        #expect(settings.excluded == ["com.example.other"])
        #expect(changes == 1)
        #expect(try submenu("Excluded Apps").item(withTitle: "com.example.gone") == nil)
    }

    private static var appWithDockIcon: NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first {
            $0.activationPolicy == .regular && $0.localizedName != nil
                && $0.bundleIdentifier != nil && $0.bundleIdentifier != "com.apple.finder"
        }
    }

    @Test(
        "Running apps can be excluded; Finder is not offered, because QHold ignores it anyway",
        .enabled("a build machine may run no app but Finder") { await appWithDockIcon != nil })
    func runningApps() throws {
        let app = try #require(Self.appWithDockIcon)
        let name = try #require(app.localizedName)
        #expect(try submenu("Excluded Apps").item(withTitle: name)?.state == .off)
        try click(name, in: submenu("Excluded Apps"))
        #expect(settings.excluded == [try #require(app.bundleIdentifier)])
        #expect(try submenu("Excluded Apps").item(withTitle: name)?.state == .on)
        #expect(try submenu("Excluded Apps").item(withTitle: "Finder") == nil)
    }

    @Test("The permission item appears only while access is missing")
    func permissionItem() throws {
        #expect(open().item(withTitle: "Grant Permission…") == nil)
        needsAccess = true
        try click("Grant Permission…", in: open())
        #expect(accessRequests == 1)
    }

    @Test("Show in Menu Bar is checked, says how to undo it, and hides the icon")
    func showInMenuBar() throws {
        let item = try #require(open().item(withTitle: "Show in Menu Bar"))
        #expect(item.state == .on)
        let hint = if #available(macOS 14.4, *) { item.subtitle } else { item.toolTip }
        #expect(hint == "To bring the icon back, open QHold again.")
        #expect(timesHidden == 0)
        try click("Show in Menu Bar", in: open())
        #expect(timesHidden == 1)
        #expect(changes == 0)
    }

    @Test("Launch at Login and Quit QHold are on the menu")
    func otherItems() {
        #expect(open().item(withTitle: "Launch at Login") != nil)
        #expect(open().item(withTitle: "Quit QHold") != nil)
    }
}
