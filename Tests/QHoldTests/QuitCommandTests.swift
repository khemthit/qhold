import AppKit
import ApplicationServices
import Testing
@testable import QHold

/// Looks into a menu of the test's own, which an app may do without a permission. Nothing is chosen here: that can end
/// the run loop of the tests, and with it all tests, as if they had passed.
@MainActor
@Suite("The Quit command of an app")
struct QuitCommandTests {
    init() {
        // Until then an app has no menu bar for Accessibility.
        NSApplication.shared.finishLaunching()
    }

    /// The name of the command that QHold would choose if the app's own menu had these.
    private func quitCommand(among commands: [(String, String, NSEvent.ModifierFlags)], isEnabled: Bool = true) -> String? {
        let bar = NSMenu()
        for (title, commands) in [("App", commands), ("File", [("Exit", "q", .command)])] {
            let menu = NSMenu(title: title)
            menu.autoenablesItems = false
            for (name, key, modifiers) in commands {
                let item = NSMenuItem(title: name, action: nil, keyEquivalent: key)
                item.keyEquivalentModifierMask = modifiers
                item.isEnabled = isEnabled
                menu.addItem(item)
            }
            bar.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
        }
        NSApplication.shared.mainMenu = bar
        defer { NSApplication.shared.mainMenu = nil }
        return AXUIElement.quitCommand(of: getpid())?.value(kAXTitleAttribute)
    }

    @Test("Is the one with ⌘Q alone, whatever its name")
    func name() {
        let commands: [(String, String, NSEvent.ModifierFlags)] = [
            ("Hide", "h", .command), ("Lock", "q", [.control, .command]), ("Log Out", "q", [.shift, .command]),
            ("Quit and Keep Windows", "q", [.option, .command]), ("Q", "q", []), ("ออก", "q", .command),
        ]
        #expect(quitCommand(among: commands) == "ออก")
        #expect(quitCommand(among: commands.dropLast()) == nil)
    }

    @Test("Is none while the app does not allow it, as when it is already asking about unsaved work")
    func notAllowed() {
        #expect(quitCommand(among: [("Quit", "q", .command)]) == "Quit")
        #expect(quitCommand(among: [("Quit", "q", .command)], isEnabled: false) == nil)
    }

    /// Behind a locked screen, macOS says of every app that it has the keyboard as a whole.
    private nonisolated static let isLocked =
        (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false

    @Test(
        "Is chosen if the cursor may be in a text, also if the app names only its window, or nothing",
        .enabled(if: !isLocked))
    func typing() {
        func mayBeTyping(_ focused: Any?) -> Bool {
            NSApplication.shared.setAccessibilityApplicationFocusedUIElement(focused)
            return AXUIElement.mayBeTyping(in: getpid())
        }
        defer { NSApplication.shared.setAccessibilityApplicationFocusedUIElement(nil) }
        let window = NSWindow(), text = NSTextView(), button = NSButton()
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(text)
        window.contentView?.addSubview(button)
        #expect(mayBeTyping(text))
        #expect(mayBeTyping(window))
        #expect(mayBeTyping(nil))
        #expect(!mayBeTyping(button))
    }
}

/// Only counts how often it is asked.
private final class AskedApp: NSRunningApplication, @unchecked Sendable {
    let asked = DispatchSemaphore(value: 0)
    override var processIdentifier: pid_t { -1 }
    override func terminate() -> Bool { asked.signal(); return true }
}

@Suite("Quitting an app")
struct QuitTests {
    @Test("One without a Quit command is asked, and only once")
    func request() {
        let app = AskedApp()
        app.quit()
        #expect(app.asked.wait(timeout: .now() + 5) == .success)
        #expect(app.asked.wait(timeout: .now() + 0.3) == .timedOut)
    }

    @Test("An attribute without an answer is nil")
    func noAnswer() {
        let selection: AnyObject? = AXUIElementCreateApplication(-1).value(kAXSelectedTextRangeAttribute)
        #expect(selection == nil)
    }
}
