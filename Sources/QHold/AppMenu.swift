import AppKit
import QHoldCore
import ServiceManagement

/// The menu bar menu. It is rebuilt from the settings each time it opens.
@MainActor
final class AppMenu: NSObject, NSMenuDelegate {
    let menu = NSMenu()

    private let settings: Settings
    private let needsAccess: () -> Bool
    private let requestAccess: () -> Void
    private let hideIcon: () -> Void
    private let previewPanel: () -> Void
    private let onChange: () -> Void

    init(
        settings: Settings,
        needsAccess: @escaping () -> Bool,
        requestAccess: @escaping () -> Void,
        hideIcon: @escaping () -> Void,
        previewPanel: @escaping () -> Void,
        onChange: @escaping () -> Void
    ) {
        self.settings = settings
        self.needsAccess = needsAccess
        self.requestAccess = requestAccess
        self.hideIcon = hideIcon
        self.previewPanel = previewPanel
        self.onChange = onChange
        super.init()
        menu.delegate = self
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let permission = [ActionItem("Grant Permission…", run: requestAccess), .separator()]
        menu.items = (needsAccess() ? permission : []) + [
            ActionItem(settings.isEnabled ? "Disable QHold" : "Enable QHold") { [self] in
                settings.isEnabled.toggle()
                onChange()
            },
            .separator(),
            submenu("Hold Duration", durationItems()),
        ] + panelStyleItems() + [
            submenu("Excluded Apps", excludedAppItems()),
            .separator(),
            showInMenuBarItem(),
            ActionItem("Launch at Login", isOn: SMAppService.mainApp.status == .enabled, run: toggleLaunchAtLogin),
            .separator(),
            ActionItem("Quit QHold") { NSApp.terminate(nil) },
        ]
    }

    /// Always checked: whoever sees this menu sees the icon that it hangs on.
    private func showInMenuBarItem() -> NSMenuItem {
        let item = ActionItem("Show in Menu Bar", isOn: true, run: hideIcon)
        let hint = "To bring the icon back, open QHold again."
        if #available(macOS 14.4, *) { item.subtitle = hint } else { item.toolTip = hint }
        return item
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        submenu.items = items
        item.submenu = submenu
        return item
    }

    private func durationItems() -> [NSMenuItem] {
        Settings.durations.map { seconds in
            let title = "\(seconds.formatted(.number.locale(Locale(identifier: "en_US")))) second\(seconds == 1 ? "" : "s")"
            return ActionItem(title, isOn: seconds == settings.duration) { [self] in
                settings.duration = seconds
                onChange()
            }
        }
    }

    /// The styles are made of Liquid Glass, which came with macOS 26.
    private func panelStyleItems() -> [NSMenuItem] {
        guard #available(macOS 26, *) else { return [] }
        return [submenu("Panel Style", PanelStyle.allCases.map { style in
            ActionItem(style.title, isOn: style == settings.panelStyle) { [self] in
                settings.panelStyle = style
                previewPanel()
            }
        })]
    }

    // MARK: Excluded apps

    private struct Choice {
        let bundleID: String
        let name: String
        let icon: NSImage?
    }

    private func excludedAppItems() -> [NSMenuItem] {
        [.sectionHeader(title: "⌘Q quits these immediately")] + excludableApps().map { app in
            let item = ActionItem(app.name, isOn: settings.excluded.contains(app.bundleID)) { [self] in
                settings.excluded.formSymmetricDifference([app.bundleID])
                onChange()
            }
            let icon = app.icon?.copy() as? NSImage
            icon?.size = NSSize(width: 16, height: 16)
            item.image = icon
            // macOS 27 hides menu images unless asked not to.
            if #available(macOS 27, *) { item.preferredImageVisibility = .visible }
            return item
        }
    }

    /// Running apps with a Dock icon and the app in front, which can lack one, as far as QHold holds them back.
    /// Plus excluded apps that are not running, so that they can be removed again.
    private func excludableApps() -> [Choice] {
        var choices: [String: Choice] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular || app.isActive {
            guard HoldGate.App(app) != nil, let id = app.bundleIdentifier, id != "com.apple.finder" else { continue }
            choices[id] = Choice(bundleID: id, name: app.localizedName ?? id, icon: app.icon)
        }
        for id in settings.excluded where choices[id] == nil {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            choices[id] = Choice(
                bundleID: id,
                name: url?.deletingPathExtension().lastPathComponent ?? id,
                icon: url.map { NSWorkspace.shared.icon(forFile: $0.path) })
        }
        return choices.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // MARK: Launch at login

    private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch where service.status != .requiresApproval {
            NSApp.activate()
            NSAlert(error: error).runModal()
        } catch {}
        // The user once turned QHold off in System Settings, so only they can turn it on again.
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}

/// A menu item that runs a closure.
private final class ActionItem: NSMenuItem {
    private let run: () -> Void

    init(_ title: String, isOn: Bool = false, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = isOn ? .on : .off
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("not used") }

    @objc private func fire() { run() }
}
