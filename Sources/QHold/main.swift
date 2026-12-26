import AppKit

let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
// No Dock icon, also when started from an editor instead of as QHold.app.
NSApp.setActivationPolicy(.accessory)
NSApp.run()
