import AppKit

// Comes first: the delegate makes panels and the icon in the menu bar.
_ = NSApplication.shared
// Versions 1.0 and 1.0.1 had another identifier. macOS keeps the place of the icon there too, and whether it is hidden.
// Without an app around it, as from an editor, QHold keeps its own settings elsewhere and leaves those alone.
if Bundle.main.bundleIdentifier != nil { UserDefaults.standard.takeOver("local.q-hold") }
let delegate = AppDelegate()
NSApp.delegate = delegate
// No Dock icon, also when started from an editor instead of as QHold.app.
NSApp.setActivationPolicy(.accessory)
NSApp.run()
