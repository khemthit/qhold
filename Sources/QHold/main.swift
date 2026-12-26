import AppKit

// Comes first: the delegate makes panels and the icon in the menu bar.
_ = NSApplication.shared
let delegate = AppDelegate()
NSApp.delegate = delegate
// No Dock icon, also when started from an editor instead of as QHold.app.
NSApp.setActivationPolicy(.accessory)
NSApp.run()
