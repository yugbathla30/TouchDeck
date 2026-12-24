import Foundation
import Testing
@testable import TouchDeckCore

/// SplitMix64: the same numbers on every machine, so a failure can be repeated.
private struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func chance(_ p: Double) -> Bool { Double.random(in: 0..<1, using: &self) < p }
    mutating func number(_ range: ClosedRange<Double>) -> Double { Double.random(in: range, using: &self) }
    mutating func pick<T>(_ items: [T]) -> T { items[Int.random(in: 0..<items.count, using: &self)] }
}

/// Checks what every consumer relies on, one event at a time.
private struct Ledger {
    var open: GestureSession?
    var hasFired = false
    var newest = 0
    var counts: [String: Int] = [:]
    var problems: [String] = []

    mutating func record(_ events: [GestureEvent]) {
        for event in events {
            switch event {
            case .began(let s):
                if open != nil { problems.append("began \(s.id) inside another gesture") }
                if s.id <= newest { problems.append("id \(s.id) used again") }
                newest = max(newest, s.id)
                open = s
                hasFired = false
                counts["began", default: 0] += 1
            case .moved(let s, let m):
                if open?.id != s.id { problems.append("moved outside a gesture") }
                if !s.binding.trigger.isContinuous { problems.append("\(s.binding.trigger) moved") }
                if ![m.travel, m.rawTravel, m.speed, m.position.x, m.position.y].allSatisfy(\.isFinite) || m.speed < 0 || m.rawTravel == 0 { problems.append("bad motion \(m)") }
                counts["moved", default: 0] += 1
            case .fired(let s):
                if let open {
                    if open.id != s.id || hasFired || s.binding.trigger.isContinuous { problems.append("fired \(s.binding.trigger) at the wrong time") }
                } else {
                    if s.binding.trigger != .tap && s.binding.trigger != .doubleTap { problems.append("\(s.binding.trigger) fired without a beginning") }
                    if s.id <= newest { problems.append("id \(s.id) used again") }
                }
                newest = max(newest, s.id)
                hasFired = true
                counts[s.binding.trigger.rawValue, default: 0] += 1
            case .ended(let s), .cancelled(let s, _):
                if open?.id != s.id { problems.append("ended a gesture that was not open") }
                open = nil
                if case .cancelled = event { counts["cancelled", default: 0] += 1 } else { counts["ended", default: 0] += 1 }
            }
        }
    }
}

@Suite struct GestureEngineInvariantTests {
    private static let zones: [Zone] = {
        var all: [Zone] = [
            .test("left", 0, 0, 10, 80, .slideVertical, .hold), .test("right", 120, 0, 10, 80, .slideVertical, .holdSlideVertical, .doubleTap),
            .test("top", 0, 0, 130, 10, .slideHorizontal, .tap), .test("bottom", 0, 70, 130, 10, .slideHorizontal, .doubleTap, .tap),
            .test("corner", 0, 0, 24, 14, .tap, .doubleTap, .hold), .test("pad", 40, 25, 50, 30, .swipeUp, .swipeDown, .swipeLeft, .swipeRight),
        ]
        all[1].set(GestureBinding(.slideVertical, fingers: 2, action: .init("two")))
        all[3].set(GestureBinding(.tap, fingers: 2, action: .init("two")))
        all[5].set(GestureBinding(.slideVertical, modifiers: .option, action: .init("option")))
        all[0].response = SlideResponse(curve: .strong, deadZone: 3, isReversed: true)
        return all
    }()

    @Test func randomTouchesNeverBreakTheRules() {
        var totals: [String: Int] = [:]
        for seed in 1...80 { run(seed: UInt64(seed), into: &totals) }
        for kind in ["began", "moved", "ended", "cancelled", "tap", "doubleTap", "hold", "swipeUp", "swipeLeft"] {
            #expect(totals[kind, default: 0] > 20, "the dice hardly ever produced \(kind): \(totals)")
        }
    }

    private func run(seed: UInt64, into totals: inout [String: Int]) {
        struct Finger { var id: Int; var x: Double; var y: Double; var vx: Double; var vy: Double; var shape: (Double, Double); var framesLeft: Int }
        var dice = Dice(state: seed)
        var engine = GestureEngine(settings: .default, zones: Self.zones)
        var ledger = Ledger()
        var fingers: [Finger] = []
        var time = 50.0, lastKey = -1e9, lastClick = -1e9
        var pause = 0
        var encore: Finger?

        func check(_ what: String) {
            if let problem = ledger.problems.first { Issue.record("seed \(seed), \(what) at \(time): \(problem)") }
            // A deadline that does not move forward would keep the app's timer firing.
            if let next = engine.nextDeadline {
                var copy = engine
                _ = copy.advance(to: next) { TouchContext() }
                if let later = copy.nextDeadline, later <= next { Issue.record("seed \(seed): stuck at deadline \(next)") }
            }
        }

        for _ in 0..<4000 {
            guard ledger.problems.isEmpty else { break }
            time += dice.chance(0.01) ? dice.number(0...1.5) : 1.0 / 120
            if dice.chance(0.002) { lastKey = time }
            if dice.chance(0.002) { lastClick = time }
            let context = TouchContext(modifiers: dice.chance(0.1) ? .option : [], sinceLastKey: time - lastKey, sinceLastClick: time - lastClick)
            var asked = 0
            let answer = { asked += 1; return context }

            if let next = engine.nextDeadline, next <= time { ledger.record(engine.advance(to: next, context: answer)); check("advance") }

            // Fingers land mostly on edges, then rest, creep or run for a while.
            if fingers.isEmpty { pause -= 1 }
            if (fingers.isEmpty && pause <= 0) || (fingers.count < 4 && dice.chance(0.004)) {
                let edge = dice.pick([(5.0, 40.0), (125, 40), (65, 5), (65, 75), (10, 6), (65, 40), (65, 40), (20, 30)])
                let speed = dice.pick([0.0, 0, 0, 2, 40, 120, 200, 300]), angle = dice.pick([0.0, 90, 180, 270, 270, 45, 20]) * .pi / 180
                let shape = dice.pick([Rig.fingertip, Rig.fingertip, Rig.fingertip, Rig.fingertip, (9.4, 8.2), Rig.palm, (0, 0)])
                let finger = Finger(id: Int.random(in: 1...4, using: &dice), x: edge.0 + dice.number(-4...4), y: edge.1 + dice.number(-4...4),
                                    vx: cos(angle) * speed, vy: sin(angle) * speed, shape: shape, framesLeft: Int(dice.pick([6.0, 8, 10, 30, 60, 200])))
                // People repeat themselves, and that is what makes a double tap.
                fingers.append(dice.chance(0.5) ? encore ?? finger : finger)
                encore = finger
            }
            for i in fingers.indices {
                fingers[i].x = min(130, max(0, fingers[i].x + fingers[i].vx / 120 + dice.number(-0.03...0.03)))
                fingers[i].y = min(80, max(0, fingers[i].y + fingers[i].vy / 120 + dice.number(-0.03...0.03)))
                fingers[i].framesLeft -= 1
                if dice.chance(0.005) { (fingers[i].vx, fingers[i].vy) = (-fingers[i].vy, fingers[i].vx) }
                if dice.chance(0.002) { fingers[i].shape = Rig.palm }
                if dice.chance(0.0005) { fingers[i].x = .nan }
            }
            fingers.removeAll { $0.framesLeft <= 0 }
            if fingers.isEmpty && pause <= 0 { pause = dice.pick([2, 8, 15, 20, 60]) }

            var contacts = fingers.map { finger in
                Contact(id: finger.id, position: SurfacePoint(x: finger.x / 130, y: finger.y / 80), majorAxis: finger.shape.0, minorAxis: finger.shape.1)
            }
            if dice.chance(0.01) { contacts.reverse() }
            if dice.chance(0.003), !contacts.isEmpty { contacts[0].isTouching = false }
            let stamp = dice.chance(0.004) ? time - dice.number(0...3) : dice.chance(0.001) ? .nan : time
            ledger.record(engine.process(TouchFrame(time: stamp, contacts: contacts, surface: Rig.surface), context: answer))
            #expect(asked <= 2)
            check("frame")

            if dice.chance(0.002) { engine.configure(settings: GestureSettings(overlap: dice.pick([.smallest, .listOrder])), zones: Self.zones.filter { _ in dice.chance(0.8) }) }
            if dice.chance(0.001) { ledger.record(engine.cancel(dice.pick([.paused, .interrupted]))); check("cancel") }
            _ = engine.takeUnusedTap()
        }
        time += 1
        ledger.record(engine.process(TouchFrame(time: time, contacts: [], surface: Rig.surface)) { TouchContext() })
        ledger.record(engine.advance(to: time + 10) { TouchContext() })
        #expect(ledger.open == nil && ledger.problems.isEmpty && engine.nextDeadline == nil, "seed \(seed)")
        #expect(ledger.counts["began", default: 0] == ledger.counts["ended", default: 0] + ledger.counts["cancelled", default: 0])
        totals.merge(ledger.counts, uniquingKeysWith: +)
    }

    /// The same frames with and without a palm elsewhere on the pad must do the same thing.
    @Test func aPalmElsewhereChangesNothing() {
        for seed in 1...20 {
            var dice = Dice(state: UInt64(seed))
            var alone = GestureEngine(settings: .default, zones: [.left, .right, .top, .bottom]), withPalm = alone
            var a: [GestureEvent] = [], b: [GestureEvent] = []
            var time = 10.0
            _ = withPalm.process(TouchFrame(time: 9, contacts: [Rig.contact(99, .init(65, 45), Rig.palm)], surface: Rig.surface)) { TouchContext() }
            for _ in 0..<30 {
                var x = dice.pick([5.0, 125, 60]), y = dice.pick([5.0, 75, 40])
                let vx = dice.number(-200...200), vy = dice.number(-200...200)
                for _ in 0..<Int(dice.number(5...60)) {
                    time += 1.0 / 120
                    x = min(130, max(0, x + vx / 120))
                    y = min(80, max(0, y + vy / 120))
                    let finger = Rig.contact(1, .init(x, y)), palm = Rig.contact(99, .init(65, 45), Rig.palm)
                    a += alone.process(TouchFrame(time: time, contacts: [finger], surface: Rig.surface)) { TouchContext() }
                    b += withPalm.process(TouchFrame(time: time, contacts: [palm, finger], surface: Rig.surface)) { TouchContext() }
                }
                time += 1.0 / 120
                a += alone.process(TouchFrame(time: time, contacts: [], surface: Rig.surface)) { TouchContext() }
                b += withPalm.process(TouchFrame(time: time, contacts: [Rig.contact(99, .init(65, 45), Rig.palm)], surface: Rig.surface)) { TouchContext() }
            }
            #expect(a == b && !a.isEmpty, "seed \(seed)")
        }
    }
}

@Suite struct ScrollClaimTests {
    private enum Step { case claim, release, scroll(ScrollClaim.Phase), momentum(ScrollClaim.Phase), wheel }

    /// Whether each scroll event was hidden, in order.
    private func hidden(_ steps: [Step]) -> [Bool] {
        var claim = ScrollClaim(), result: [Bool] = []
        for step in steps {
            switch step {
            case .claim: claim.begin()
            case .release: claim.end()
            case .scroll(let phase): result.append(claim.hides(phase, momentum: .none))
            case .momentum(let phase): result.append(claim.hides(.none, momentum: phase))
            case .wheel: result.append(claim.hides(.none, momentum: .none))
            }
        }
        return result
    }

    @Test func ordinaryScrollingPasses() {
        let all = hidden([.scroll(.mayBegin), .scroll(.began), .scroll(.changed), .scroll(.ended), .momentum(.began), .momentum(.changed), .momentum(.ended), .wheel])
        #expect(all == Array(repeating: false, count: 8))
    }

    @Test func aScrollThatStartsInsideAGestureNeverReachesTheApp() {
        #expect(hidden([.claim, .scroll(.began), .scroll(.changed), .release, .scroll(.changed), .scroll(.ended), .momentum(.began), .momentum(.changed), .momentum(.ended)])
            == Array(repeating: true, count: 7), "hidden until the last of its momentum")
        #expect(hidden([.claim, .scroll(.began), .release, .momentum(.ended), .momentum(.changed), .scroll(.began), .scroll(.changed)]) == [true, true, false, false, false])
    }

    @Test func aScrollTheAppSawBeginIsAlsoSeenToEnd() {
        #expect(hidden([.scroll(.began), .scroll(.changed), .claim, .scroll(.changed), .release, .scroll(.changed), .scroll(.ended), .momentum(.began), .momentum(.ended)])
            == [false, false, true, true, false, true, true])
    }

    @Test func mouseWheelsAreNeverTouched() {
        #expect(hidden([.claim, .scroll(.began), .wheel, .scroll(.changed)]) == [true, false, true])
    }

    @Test func aNewScrollForgetsTheLastOne() {
        #expect(hidden([.claim, .scroll(.began), .release, .scroll(.mayBegin), .scroll(.began), .momentum(.changed)]) == [true, false, false, false])
    }
}
