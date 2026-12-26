import AppKit
@preconcurrency import ApplicationServices

/// What macOS lets QHold do with the keyboard.
enum Access: Sendable {
    case none
    /// macOS 27.3, "Choose Apps": QHold counts as trusted and gets an event tap, but the tap stays silent.
    case limited
    case full

    init(everyApp: Bool, anyApp: Bool) {
        self = everyApp ? .full : anyApp ? .limited : .none
    }

    /// Waits for the system's permission service, which can take tens of milliseconds: not for the main thread.
    ///
    /// Some versions of macOS go on saying yes to a running app after its permission is gone, so `EventTap` asks
    /// the window server as well. IOHIDCheckAccess is no help: macOS remembers its first answer until QHold quits.
    static func current() -> Access {
        Access(everyApp: isTrustedForEveryApp, anyApp: AXIsProcessTrusted())
    }

    private static var isTrustedForEveryApp: Bool {
        guard #available(macOS 27.3, *) else { return AXIsProcessTrusted() }
        return AXIsProcessTrustedWithOptions([
            kAXTrustedCheckOptionTargetBundleIdentifier: kAXTrustedCheckTargetAllApplications,
        ] as CFDictionary)
    }

    /// Puts QHold on the list in System Settings and opens that list.
    @MainActor
    static func request() {
        // Before macOS 27.3 this shows the system's own dialog as well.
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
        NSWorkspace.shared.open(
            URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

/// How to give QHold its permission, in the words System Settings uses on this version of macOS.
struct AccessGuide {
    let version: OperatingSystemVersion
    let isLimited: Bool

    var setting: String {
        switch (version.majorVersion, version.minorVersion) {
        case (..<27, _): "Accessibility"
        case (27, ..<3): "Device Control and Data Access"
        default: "System & App Protection Override"
        }
    }

    var steps: [String] {
        let open = "Open System Settings › Privacy & Security › \(setting)."
        guard setting == "System & App Protection Override" else {
            return [
                open,
                "Turn on the switch next to QHold. If QHold is not in the list, add it with the + button.",
                "If the switch is already on, remove QHold with the − button and add it again.",
            ]
        }
        return [
            open,
            (isLimited ? "Select QHold" : "If QHold is already on the list, select it") + " and click − to remove it.",
            "Click + and choose QHold, under “Recently Requested” or with “Choose App…”.",
            "Choose “Override System Protections”, not “Choose Apps”.",
            "Click OK on each warning, then “Allow System & App Protection Override”, and enter an administrator's password. "
                + "The warnings list everything this permission covers, which is far more than QHold uses.",
        ]
    }
}
