import Foundation
import QHoldCore
import Testing

private let safari = HoldGate.App(pid: 100, bundleID: "com.apple.Safari")
private let notes = HoldGate.App(pid: 200, bundleID: "com.apple.Notes")
private let finder = HoldGate.App(pid: 300, bundleID: "com.apple.finder")

private func makeGate(front: HoldGate.App? = safari) -> HoldGate {
    var gate = HoldGate()
    gate.frontmostChanged(to: front)
    return gate
}

extension HoldGate {
    /// A fresh ⌘Q key down, as the keyboard sends it.
    fileprivate mutating func press(at now: TimeInterval) -> Bool {
        keyDown(plainCommand: true, isRepeat: false, now: now)
    }
    /// A ⌘Q key repeat, as the keyboard sends it while Q stays down. Some remote desktops do not flag it as one.
    fileprivate mutating func repeatKey(at now: TimeInterval, flagged: Bool = true) -> Bool {
        keyDown(plainCommand: true, isRepeat: flagged, now: now)
    }
}

@Suite("Holding and tapping")
struct HoldingTests {
    @Test("Holding to the threshold quits the app that was frontmost at the press")
    func holdQuits() {
        var gate = makeGate()
        let swallowed = gate.press(at: 10)
        #expect(swallowed)
        #expect(gate.hold?.app == safari)
        let app = gate.finishHold(now: 11)
        #expect(app == safari)
        #expect(gate.hold == nil)
    }

    @Test("Nothing quits before the threshold, and the hold keeps running")
    func notBeforeThreshold() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let early = gate.finishHold(now: 10.999)
        #expect(early == nil)
        #expect(gate.hold?.app == safari)
    }

    @Test("A tap released early does nothing, and neither key event reaches the app")
    func tapDoesNothing() {
        var gate = makeGate()
        let down = gate.press(at: 10)
        let up = gate.keyUp()
        #expect(down)
        #expect(up)
        #expect(gate.hold == nil)
        let late = gate.finishHold(now: 20)
        #expect(late == nil)
    }

    @Test("Each selectable duration is the time that has to pass", arguments: [0.5, 1, 1.5, 2])
    func usesDuration(duration: TimeInterval) {
        var gate = makeGate()
        gate.duration = duration
        _ = gate.press(at: 10)
        let early = gate.finishHold(now: 10 + duration - 0.01)
        let due = gate.finishHold(now: 10 + duration)
        #expect(early == nil)
        #expect(due == safari)
    }

    @Test("Changing the duration does not move the goalposts of a hold in progress")
    func durationIsFixedAtPress() {
        var gate = makeGate()
        gate.duration = 2
        _ = gate.press(at: 10)
        gate.duration = 0.5
        let early = gate.finishHold(now: 11)
        #expect(early == nil)
        #expect(gate.hold?.duration == 2)
    }
}

@Suite("One press quits at most one app")
struct OnePressTests {
    @Test("Key repeats during a hold are swallowed and do not restart it")
    func repeatsDoNotRestart() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let swallowed = gate.repeatKey(at: 10.5)
        #expect(swallowed)
        #expect(gate.hold?.start == 10)
    }

    @Test("Keys still held after a quit are swallowed and never start on the next app")
    func heldKeysDoNotReachNextApp() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let first = gate.finishHold(now: 11)
        gate.frontmostChanged(to: notes)
        let swallowed = gate.repeatKey(at: 11.1)
        let second = gate.finishHold(now: 99)
        #expect(first == safari)
        #expect(swallowed)
        #expect(gate.hold == nil)
        #expect(second == nil)
    }

    @Test("Repeats that arrive without the repeat flag still count as the same press")
    func unflaggedRepeats() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let duringHold = gate.press(at: 10.5)
        #expect(duringHold)
        #expect(gate.hold?.start == 10)
        _ = gate.finishHold(now: 11)
        gate.frontmostChanged(to: notes)
        let afterQuit = gate.press(at: 11.1)
        #expect(afterQuit)
        #expect(gate.hold == nil)
    }

    @Test("Releasing Q allows a new hold on the next app")
    func releaseAllowsNextHold() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        _ = gate.finishHold(now: 11)
        gate.frontmostChanged(to: notes)
        _ = gate.keyUp()
        _ = gate.press(at: 12)
        let app = gate.finishHold(now: 13)
        #expect(app == notes)
    }

    @Test("Letting go of ⌘ first does not type a stray q into the next app", arguments: [true, false])
    func noStrayQ(flagged: Bool) {
        var gate = makeGate()
        _ = gate.press(at: 10)
        _ = gate.finishHold(now: 11)
        gate.modifiersChanged(plainCommand: false)
        let stray = gate.keyDown(plainCommand: false, isRepeat: flagged, now: 11.1)
        #expect(stray)
        let up = gate.keyUp()
        #expect(up)
    }

    @Test("Pressing ⌘ while Q is already repeating neither quits nor starts a hold")
    func commandAddedToHeldQ() {
        var gate = makeGate()
        let typed = gate.keyDown(plainCommand: false, isRepeat: false, now: 10)
        gate.modifiersChanged(plainCommand: true)
        let swallowed = gate.repeatKey(at: 10.5)
        #expect(!typed)
        #expect(swallowed)
        #expect(gate.hold == nil)
    }

    @Test("A press still works after a key up that QHold never saw")
    func recoversFromMissedKeyUp() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        _ = gate.finishHold(now: 11)
        // The key up went to a password field, so no event arrived. Later: ⌘ goes down again, then Q.
        gate.modifiersChanged(plainCommand: true)
        _ = gate.press(at: 60)
        #expect(gate.hold?.start == 60)
    }

    @Test("Typing q after a missed key up is not eaten")
    func typingAfterMissedKeyUp() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let typed = gate.keyDown(plainCommand: false, isRepeat: false, now: 60)
        #expect(!typed)
        #expect(gate.hold == nil)
        let up = gate.keyUp()
        #expect(!up)
    }
}

@Suite("Cancelling a hold")
struct CancelTests {
    @Test("Releasing ⌘ cancels, and pressing it again does not resume", arguments: [true, false])
    func commandReleased(flagged: Bool) {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.modifiersChanged(plainCommand: false)
        #expect(gate.hold == nil)
        gate.modifiersChanged(plainCommand: true)
        let swallowed = gate.repeatKey(at: 10.5, flagged: flagged)
        #expect(swallowed)
        #expect(gate.hold == nil)
    }

    @Test("A modifier change that leaves plain ⌘ down, such as Caps Lock, does not cancel", arguments: [true, false])
    func otherModifierEvent(flagged: Bool) {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.modifiersChanged(plainCommand: true)
        _ = gate.repeatKey(at: 10.5, flagged: flagged)
        #expect(gate.hold?.app == safari)
        #expect(gate.hold?.start == 10)
    }

    @Test("A repeat without plain ⌘ cancels even if the modifier event was lost", arguments: [true, false])
    func repeatRevealsReleasedCommand(flagged: Bool) {
        var gate = makeGate()
        _ = gate.press(at: 10)
        let swallowed = gate.keyDown(plainCommand: false, isRepeat: flagged, now: 10.5)
        #expect(swallowed)
        #expect(gate.hold == nil)
    }

    @Test("Another app coming to the front cancels", arguments: [notes, nil])
    func frontmostChanges(to next: HoldGate.App?) {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.frontmostChanged(to: next)
        #expect(gate.hold == nil)
        gate.frontmostChanged(to: safari)
        let app = gate.finishHold(now: 11)
        #expect(app == nil)
    }

    @Test("The same app reporting itself frontmost again does not cancel")
    func sameAppAgain() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.frontmostChanged(to: safari)
        #expect(gate.hold?.app == safari)
    }

    @Test("A second instance of the same app is a different app")
    func otherInstance() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.frontmostChanged(to: HoldGate.App(pid: 101, bundleID: safari.bundleID))
        #expect(gate.hold == nil)
    }

    @Test("An interruption cancels, and the held keys start nothing until Q is released")
    func resetCancels() {
        var gate = makeGate()
        _ = gate.press(at: 10)
        gate.reset()
        #expect(gate.hold == nil)
        let swallowed = gate.repeatKey(at: 10.5)
        #expect(swallowed)
        #expect(gate.hold == nil)
        _ = gate.keyUp()
        _ = gate.press(at: 12)
        #expect(gate.hold?.app == safari)
    }
}

@Suite("Presses QHold leaves alone")
struct PassThroughTests {
    @Test("⌘⇧Q, ⌃⌘Q, ⌥⌘Q and a typed q pass through, repeats and release included")
    func notPlainCommand() {
        var gate = makeGate()
        let down = gate.keyDown(plainCommand: false, isRepeat: false, now: 10)
        let again = gate.keyDown(plainCommand: false, isRepeat: true, now: 10.5)
        let up = gate.keyUp()
        #expect(!down)
        #expect(!again)
        #expect(!up)
        #expect(gate.hold == nil)
    }

    @Test("Finder, and no frontmost app at all, are left alone", arguments: [finder, nil])
    func finderPasses(front: HoldGate.App?) {
        var gate = makeGate(front: front)
        let down = gate.press(at: 10)
        let up = gate.keyUp()
        #expect(!down)
        #expect(!up)
        #expect(gate.hold == nil)
    }

    @Test("While the app switcher is open, Q belongs to the switcher")
    func switcherOpen() {
        var gate = makeGate()
        gate.switcherOpen = true
        let first = gate.press(at: 10)
        let held = gate.repeatKey(at: 10.5)
        let up = gate.keyUp()
        let second = gate.press(at: 11)
        #expect(!first)
        #expect(held, "a held Q must not run through the switcher's apps")
        #expect(!up)
        #expect(!second)
        #expect(gate.hold == nil)
        _ = gate.keyUp()
        gate.switcherOpen = false
        _ = gate.press(at: 12)
        #expect(gate.hold?.app == safari)
    }

    @Test("Quitting the front app from the switcher leaves it open, so the next Q is not QHold's either")
    func switcherOutlivesFrontApp() {
        var gate = makeGate()
        gate.switcherOpen = true
        _ = gate.press(at: 10)
        _ = gate.keyUp()
        gate.frontmostChanged(to: notes)
        let next = gate.press(at: 11)
        #expect(!next)
        #expect(gate.hold == nil, "held, it would quit notes instead of the highlighted app")
    }

    @Test("An interruption also forgets an open app switcher")
    func resetClosesSwitcher() {
        var gate = makeGate()
        gate.switcherOpen = true
        gate.reset()
        _ = gate.press(at: 10)
        #expect(gate.hold?.app == safari)
    }

    @Test("An excluded app gets ⌘Q at once")
    func excludedPasses() {
        var gate = makeGate()
        gate.excluded = ["com.apple.Safari"]
        let down = gate.press(at: 10)
        #expect(!down)
        #expect(gate.hold == nil)
        let up = gate.keyUp()
        #expect(!up)
    }

    @Test("Keys still held after an excluded app quits do not reach the next app")
    func excludedThenNextApp() {
        var gate = makeGate()
        gate.excluded = ["com.apple.Safari"]
        _ = gate.press(at: 10)
        gate.frontmostChanged(to: notes)
        let flagged = gate.repeatKey(at: 10.5)
        let unflagged = gate.press(at: 10.6)
        #expect(flagged)
        #expect(unflagged)
        #expect(gate.hold == nil)
    }

    @Test("Excluding one app does not affect the others")
    func exclusionIsPerApp() {
        var gate = makeGate(front: notes)
        gate.excluded = ["com.apple.Safari"]
        let down = gate.press(at: 10)
        #expect(down)
        #expect(gate.hold?.app == notes)
    }

    @Test("An app without a bundle identifier can still be held to quit")
    func noBundleID() {
        let tool = HoldGate.App(pid: 400, bundleID: nil)
        var gate = makeGate(front: tool)
        _ = gate.press(at: 10)
        let app = gate.finishHold(now: 11)
        #expect(app == tool)
    }
}
