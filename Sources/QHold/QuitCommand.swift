import AppKit
@preconcurrency import ApplicationServices

extension NSRunningApplication {
    /// Asks the app to quit, as its own Quit command does, so it can still offer to save.
    func quit() {
        // Off the main thread, because it waits for the app to answer.
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            // While macOS offers a word to someone who is typing, the app hears a request only after the next key press or
            // click, and would then quit in the middle of a sentence. Its Quit command gets through. The offer itself cannot
            // be seen from here, so the cursor decides.
            // ponytail: an open menu keeps requests away too, so the app quits when the menu closes. The Quit command is no
            // help there: the menu stays over the app's question about unsaved work and takes every click. Closing the menu
            // first would do (kAXCancelAction).
            if AXUIElement.mayBeTyping(in: processIdentifier), !AppWindow.hasOpenMenu(processIdentifier),
                let command = AXUIElement.quitCommand(of: processIdentifier) {
                let answer = AXUIElementPerformAction(command, kAXPressAction as CFString)
                // An app that is slow to answer has heard it, and must not be asked twice.
                if answer == .success || answer == .cannotComplete { return }
            }
            terminate()
        }
    }
}

extension AXUIElement {
    /// Can the cursor be in a text of the app?
    static func mayBeTyping(in pid: pid_t) -> Bool {
        let focused: AXUIElement? = AXUIElementCreateApplication(pid).value(kAXFocusedUIElementAttribute)
        // Also yes if the app does not say it: Safari and Chrome often name nothing that has the keyboard, Firefox its window.
        guard let focused, focused.value(kAXRoleAttribute) != kAXWindowRole else { return true }
        // The second one is for a page that is a text as a whole, such as a message in Mail.
        let selection: AnyObject? = focused.value(kAXSelectedTextRangeAttribute) ?? focused.value(kAXSelectedTextMarkerRangeAttribute)
        return selection != nil
    }

    /// The Quit command in the menu of an app. Nil if there is none, or if the app does not allow it now.
    static func quitCommand(of pid: pid_t) -> AXUIElement? {
        let menuBar: AXUIElement? = AXUIElementCreateApplication(pid).value(kAXMenuBarAttribute)
        // Apple's menu comes first, and then the app's own.
        let commands = (menuBar?.children ?? []).prefix(2).flatMap(\.children).flatMap(\.children)
        // A busy app takes its time over each of these questions, and then a request is quicker.
        let end = ContinuousClock.now + .seconds(1)
        // By its keys, because its name depends on the language. ⌘ alone counts as no modifier.
        let quit = commands.first {
            ContinuousClock.now < end && $0.value(kAXMenuItemCmdCharAttribute) == "Q"
                && $0.value(kAXMenuItemCmdModifiersAttribute) == 0
        }
        return quit?.value(kAXEnabledAttribute) == true ? quit : nil
    }

    func value<T>(_ attribute: String) -> T? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(self, attribute as CFString, &value)
        // Without flatMap, a debug build turns no answer into an NSNull.
        return value.flatMap { $0 as? T }
    }

    private var children: [AXUIElement] { value(kAXChildrenAttribute) ?? [] }
}
