import Foundation
import QHoldCore
import Testing

/// Drives the gate with random but physically possible keyboard and app-switch sequences, and
/// checks every answer against the rules, restated here without looking at the implementation.
@Suite("Random key sequences")
struct RandomSequenceTests {
    private static let ordinary = [
        HoldGate.App(pid: 1, bundleID: "a"),
        HoldGate.App(pid: 2, bundleID: "b"),
        HoldGate.App(pid: 3, bundleID: nil),
    ]
    private static let untouched = [
        HoldGate.App(pid: 4, bundleID: "excluded"),
        HoldGate.App(pid: 5, bundleID: "com.apple.finder"),
    ]

    /// What the rules say about the press in progress.
    private struct Press {
        let start: TimeInterval
        let swallowed: Bool
        /// The app that may still be quit by this press; nil once anything cancelled it.
        var target: HoldGate.App?
    }

    @Test("No sequence quits twice, early, or the wrong app, or leaks ⌘Q")
    func rulesAlwaysHold() {
        var quits = 0, cancels = 0, passed = 0, typed = 0
        for seed in UInt64(0)..<600 {
            var rng = SplitMix64(state: seed)
            // Some sources, such as remote desktops, repeat keys without setting the repeat flag.
            let flagsRepeats = seed % 4 != 0
            var gate = HoldGate()
            gate.duration = 1
            gate.excluded = ["excluded"]
            var now: TimeInterval = 0
            var front: HoldGate.App?
            var plain = false
            var switcherOpen = false
            var qDown = false
            var lastQ: TimeInterval = 0
            var press: Press?

            for step in 0..<300 {
                let at: Comment = "seed \(seed), step \(step)"
                now += Double.random(in: 0...0.4, using: &rng)
                // A key that stays down repeats at least this often.
                if qDown { now = min(now, lastQ + 1.9) }
                switch Int.random(in: 0..<10, using: &rng) {
                case 0, 1:
                    if qDown {
                        let swallowed = gate.keyUp()
                        #expect(swallowed == (press?.swallowed ?? false), at)
                        qDown = false
                        press = nil
                    } else {
                        let swallowed = gate.keyDown(plainCommand: plain, isRepeat: false, now: now)
                        qDown = true
                        lastQ = now
                        let holdable = !switcherOpen && Self.ordinary.contains { $0 == front }
                        #expect(swallowed == (plain && holdable), at)
                        press = plain
                            ? Press(start: now, swallowed: holdable, target: holdable ? front : nil)
                            : nil
                        if plain && !holdable { passed += 1 }
                        if !plain { typed += 1 }
                    }
                case 2:
                    plain.toggle()
                    gate.modifiersChanged(plainCommand: plain)
                    if !plain, press?.target != nil {
                        press?.target = nil
                        cancels += 1
                    }
                case 3 where !qDown || Bool.random(using: &rng):
                    let next = (Self.ordinary + Self.untouched).randomElement(using: &rng)
                    if next != front, press?.target != nil {
                        press?.target = nil
                        cancels += 1
                    }
                    front = next
                    gate.frontmostChanged(to: next)
                case 4...7 where qDown && (flagsRepeats || press != nil):
                    let swallowed = gate.keyDown(plainCommand: plain, isRepeat: flagsRepeats, now: now)
                    lastQ = now
                    // Only a q that began as ordinary typing, and still is, may repeat into an app.
                    #expect(swallowed == (press != nil || plain), at)
                case 8:
                    switcherOpen.toggle()
                    gate.switcherOpen = switcherOpen
                default:
                    let due = press.flatMap { now - $0.start >= 1 ? $0.target : nil }
                    let app = gate.finishHold(now: now)
                    #expect(app == due, at)
                    if app != nil {
                        press?.target = nil
                        quits += 1
                    }
                }
                #expect(gate.hold?.app == press?.target, at)
            }
        }
        // The sequences really did exercise each outcome.
        #expect(quits > 100)
        #expect(cancels > 100)
        #expect(passed > 100)
        #expect(typed > 100)
    }
}

private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
