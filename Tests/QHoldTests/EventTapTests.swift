import CoreGraphics
import QHoldCore
import os
import Testing
@testable import QHold

private let safari = HoldGate.App(pid: 100, bundleID: "com.apple.Safari")
private let qKey: CGKeyCode = 12

/// A real keyboard event, never posted anywhere.
private func key(
    _ flags: CGEventFlags, code: CGKeyCode = qKey, down: Bool = true, isRepeat: Bool = false, types text: String? = nil
) throws -> CGEvent {
    let event = try #require(CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down))
    event.flags = flags
    event.setIntegerValueField(.keyboardEventAutorepeat, value: isRepeat ? 1 : 0)
    if let text {
        let units = Array(text.utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
    }
    return event
}

private func makeTap(onHoldChange: @escaping @Sendable () -> Void = {}) -> EventTap {
    let tap = EventTap(onHoldChange: onHoldChange)
    tap.update { $0.frontmostChanged(to: safari) }
    return tap
}

@Suite("Reading keyboard events")
struct EventTapTests {
    @Test("Plain ⌘Q is held back; Caps Lock and Fn make no difference", arguments: [
        CGEventFlags.maskCommand,
        [.maskCommand, .maskAlphaShift],
        [.maskCommand, .maskSecondaryFn],
    ])
    func plainCommandQ(flags: CGEventFlags) throws {
        let tap = makeTap()
        #expect(tap.handle(.keyDown, try key(flags)))
        #expect(tap.hold?.app == safari)
        #expect(tap.handle(.keyDown, try key(flags, isRepeat: true)))
        #expect(tap.handle(.keyUp, try key(flags, down: false)))
        #expect(tap.hold == nil)
    }

    @Test("⌘⇧Q, ⌃⌘Q, ⌥⌘Q and a typed q pass through", arguments: [
        [.maskCommand, .maskShift],
        [.maskCommand, .maskControl],
        [.maskCommand, .maskAlternate],
        CGEventFlags(),
    ])
    func otherCombinations(flags: CGEventFlags) throws {
        let tap = makeTap()
        #expect(!tap.handle(.keyDown, try key(flags)))
        #expect(!tap.handle(.keyUp, try key(flags, down: false)))
        #expect(tap.hold == nil)
    }

    @Test("The Q key counts whatever character the layout gives it")
    func thaiLayout() throws {
        let tap = makeTap()
        #expect(tap.handle(.keyDown, try key(.maskCommand, types: "ๆ")))
        #expect(tap.hold?.app == safari)
    }

    @Test("Another key is ignored even when it types a q, and does not disturb a hold")
    func otherKeys() throws {
        let tap = makeTap()
        #expect(!tap.handle(.keyDown, try key(.maskCommand, code: 7, types: "q")))
        #expect(tap.hold == nil)
        _ = tap.handle(.keyDown, try key(.maskCommand))
        #expect(!tap.handle(.keyDown, try key(.maskCommand, code: 13)))
        #expect(!tap.handle(.keyUp, try key(.maskCommand, code: 13, down: false)))
        #expect(tap.hold?.app == safari)
    }

    @Test("Releasing ⌘, or adding another modifier, cancels; the modifier event itself passes", arguments: [
        CGEventFlags(),
        [.maskCommand, .maskShift],
        [.maskCommand, .maskControl],
        [.maskCommand, .maskAlternate],
    ])
    func modifierChange(flags: CGEventFlags) throws {
        let tap = makeTap()
        _ = tap.handle(.keyDown, try key(.maskCommand))
        #expect(tap.hold != nil)
        #expect(!tap.handle(.flagsChanged, try key(flags, code: 55)))
        #expect(tap.hold == nil)
    }

    @Test("After ⌘Tab, Q is left to the app switcher until ⌘ comes up", arguments: [
        CGEventFlags.maskCommand, [.maskCommand, .maskShift],
    ])
    func appSwitcher(flags: CGEventFlags) throws {
        let tap = makeTap()
        #expect(!tap.handle(.keyDown, try key(flags, code: 48)))
        #expect(!tap.handle(.keyUp, try key(flags, code: 48, down: false)))
        // ⇧ going down or up while the switcher is open does not close it.
        #expect(!tap.handle(.flagsChanged, try key(.maskCommand, code: 56)))
        #expect(!tap.handle(.keyDown, try key(.maskCommand)))
        #expect(!tap.handle(.keyUp, try key(.maskCommand, down: false)))
        #expect(tap.hold == nil)
        _ = tap.handle(.flagsChanged, try key(CGEventFlags(), code: 55))
        _ = tap.handle(.flagsChanged, try key(.maskCommand, code: 55))
        #expect(tap.handle(.keyDown, try key(.maskCommand)))
        #expect(tap.hold?.app == safari)
    }

    @Test("Escape, period, Return, Space, ↑, ↓ and 1 close the app switcher while ⌘ stays down", arguments: [
        53, 47, 36, 49, 126, 125, 18,
    ])
    func keyClosesSwitcher(code: CGKeyCode) throws {
        let tap = makeTap()
        _ = tap.handle(.keyDown, try key(.maskCommand, code: 48))
        #expect(!tap.handle(.keyDown, try key(.maskCommand, code: code)))
        #expect(tap.handle(.keyDown, try key(.maskCommand)))
    }

    @Test("← and → leave the app switcher open", arguments: [123, 124])
    func arrowsKeepSwitcher(code: CGKeyCode) throws {
        let tap = makeTap()
        _ = tap.handle(.keyDown, try key(.maskCommand, code: 48))
        #expect(!tap.handle(.keyDown, try key(.maskCommand, code: code)))
        #expect(!tap.handle(.keyDown, try key(.maskCommand)))
    }

    @Test("Tab without ⌘, or with ⌥ or ⌃ as well, opens no switcher", arguments: [
        .maskControl, [.maskCommand, .maskAlternate], [.maskCommand, .maskControl],
    ] as [CGEventFlags])
    func otherTab(flags: CGEventFlags) throws {
        let tap = makeTap()
        #expect(!tap.handle(.keyDown, try key(flags, code: 48)))
        #expect(tap.handle(.keyDown, try key(.maskCommand)))
    }

    @Test("If the system disables the tap, the hold is cancelled", arguments: [
        CGEventType.tapDisabledByTimeout, .tapDisabledByUserInput,
    ])
    func disabledTapCancels(type: CGEventType) throws {
        let tap = makeTap()
        _ = tap.handle(.keyDown, try key(.maskCommand))
        #expect(tap.hold != nil)
        #expect(!tap.handle(type, try key(CGEventFlags())))
        #expect(tap.hold == nil)
    }

    @Test("Listeners hear about a hold starting and ending, and nothing else")
    func reportsChanges() throws {
        let count = OSAllocatedUnfairLock(initialState: 0)
        let tap = makeTap { count.withLock { $0 += 1 } }
        _ = tap.handle(.keyDown, try key(.maskCommand, code: 13))
        _ = tap.handle(.keyDown, try key(CGEventFlags()))
        _ = tap.handle(.keyUp, try key(CGEventFlags(), down: false))
        #expect(count.withLock { $0 } == 0)
        _ = tap.handle(.keyDown, try key(.maskCommand))
        #expect(count.withLock { $0 } == 1)
        _ = tap.handle(.keyDown, try key(.maskCommand, isRepeat: true))
        #expect(count.withLock { $0 } == 1)
        _ = tap.handle(.keyUp, try key(.maskCommand, down: false))
        #expect(count.withLock { $0 } == 2)
    }
}
