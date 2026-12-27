import Foundation

/// User settings. UserDefaults is the only copy, so there is nothing to keep in sync.
/// Launch at Login is not here: the system stores it.
struct Settings {
    /// The Hold Duration menu, in seconds.
    static let durations: [TimeInterval] = [0.5, 1, 1.5, 2]
    private static let defaultDuration: TimeInterval = 1

    let defaults: UserDefaults

    var isEnabled: Bool {
        get { defaults.object(forKey: "enabled") as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: "enabled") }
    }

    var duration: TimeInterval {
        get {
            let stored = defaults.double(forKey: "holdDuration")
            return Self.durations.contains(stored) ? stored : Self.defaultDuration
        }
        nonmutating set { defaults.set(newValue, forKey: "holdDuration") }
    }

    var panelStyle: PanelStyle {
        get { defaults.string(forKey: "panelStyle").flatMap(PanelStyle.init(rawValue:)) ?? .dial }
        nonmutating set { defaults.set(newValue.rawValue, forKey: "panelStyle") }
    }

    /// Bundle identifiers of apps that ⌘Q quits immediately.
    var excluded: Set<String> {
        get { Set(defaults.stringArray(forKey: "excludedApps") ?? []) }
        nonmutating set { defaults.set(newValue.sorted(), forKey: "excludedApps") }
    }
}

extension UserDefaults {
    /// Moves everything that is stored under another identifier to here. What is already here stays as it is.
    func takeOver(_ identifier: String) {
        let old = persistentDomain(forName: identifier) ?? [:]
        for (key, value) in old where object(forKey: key) == nil { set(value, forKey: key) }
        if !old.isEmpty { removePersistentDomain(forName: identifier) }
    }
}
