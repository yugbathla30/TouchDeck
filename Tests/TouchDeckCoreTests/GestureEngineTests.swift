import Foundation
import Testing
@testable import TouchDeckCore

private typealias Spot = Rig.Spot

@Suite struct GestureEngineLandingTests {
    @Test func touchesOutsideEveryZoneAreLeftAlone() {
        var rig = Rig([.left, .right])
        rig.move(from: Spot(60, 40), to: Spot(5, 40), seconds: 0.3)
        #expect(rig.engine.verdict == .ignored(.outsideZones))
        rig.move(from: Spot(5, 40), to: Spot(5, 10), seconds: 0.3)
        #expect(rig.events.isEmpty && rig.questions == 0, "drifting into an edge from the middle is pointing")
        rig.lift()
        #expect(rig.engine.verdict == .idle && rig.engine.nextDeadline == nil)
    }

    @Test func anIgnoredTouchStaysIgnoredUntilEveryFingerHasLifted() {
        var rig = Rig([.left])
        rig.rest(1, at: Spot(60, 40), seconds: 0.1)
        rig.resting = [Rig.contact(1, Spot(60, 40))]
        rig.move(2, from: Spot(5, 60), to: Spot(5, 20), seconds: 0.3)
        rig.frame([])
        rig.resting = []
        rig.move(2, from: Spot(5, 60), to: Spot(5, 59), seconds: 0.1)
        #expect(rig.events.isEmpty)
        rig.lift()
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.began.count == 1)
    }

    @Test func disabledAndEmptyZonesDoNothing() {
        var off = Zone.left
        off.isEnabled = false
        var empty = Zone.right
        empty.bindings = []
        var rig = Rig([off, empty])
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        rig.slide(from: Spot(125, 60), to: Spot(125, 20))
        #expect(rig.events.isEmpty && rig.questions == 0)
    }

    @Test func aFingerThatOnlyRestsBrieflyDoesNothing() {
        var rig = Rig([.left])
        rig.tap(Spot(5, 40))
        rig.wait(1)
        #expect(rig.events.isEmpty && rig.questions == 0, "a slide zone has no tap to look up")
        #expect(rig.engine.verdict == .idle)
    }
}

@Suite struct GestureEngineSlideTests {
    @Test(arguments: [
        ("left", Spot(5, 60), Spot(5, 20), 1.0), ("left", Spot(5, 20), Spot(5, 60), -1.0),
        ("right", Spot(125, 60), Spot(125, 20), 1.0), ("right", Spot(125, 20), Spot(125, 60), -1.0),
        ("top", Spot(40, 5), Spot(90, 5), 1.0), ("top", Spot(90, 5), Spot(40, 5), -1.0),
        ("bottom", Spot(40, 75), Spot(90, 75), 1.0), ("bottom", Spot(90, 75), Spot(40, 75), -1.0),
    ])
    fileprivate func everyEdgeInBothDirections(zone: ZoneID, from a: Spot, to b: Spot, sign: Double) throws {
        var rig = Rig([.left, .right, .top, .bottom])
        rig.slide(from: a, to: b)
        #expect(rig.story == ["began \(zone)", "moved", "ended"])
        #expect(rig.questions == 1)
        #expect(rig.travel * sign > 0 && rig.rawTravel * sign > 0, "up and right are positive")
        let session = try #require(rig.began.first)
        #expect(session.start == a.point && !session.isFine)
        #expect(rig.engine.verdict == .idle)
    }

    @Test func startsOnlyAfterTheActivationDistance() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 40), to: Spot(5, 37.2), seconds: 0.1)
        #expect(rig.events.isEmpty && rig.engine.verdict == .considering("left") && rig.questions == 0)
        rig.move(from: Spot(5, 37.2), to: Spot(5, 36.8), seconds: 0.02)
        #expect(rig.story == ["began left"])
        #expect(rig.engine.verdict == .active("left", .slideVertical))
    }

    @Test func theActivationDistanceIsNotReplayed() {
        var rig = Rig([.left])
        rig.slide(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.5)
        // 40 mm in 60 frames: recognised on the fifth, 3.33 mm in.
        #expect(abs(rig.rawTravel - (40 - 10.0 / 3)) < 0.1)
        #expect(abs(rig.travel - rig.rawTravel) < 1e-9, "even curve, sensitivity 1")
    }

    @Test func movementAcrossTheZoneIsPointing() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 40), to: Spot(9, 40), seconds: 0.1)
        #expect(rig.engine.verdict == .ignored(.wrongDirection) && rig.questions == 0)
        rig.move(from: Spot(9, 40), to: Spot(9, 10), seconds: 0.3)
        #expect(rig.events.isEmpty, "it does not get a second chance before the lift")
    }

    @Test(arguments: [(25.0, true), (31.0, true), (34.0, false), (45.0, false), (56.0, false)])
    func slidesMustBeStraight(degreesOffAxis: Double, isAccepted: Bool) {
        let angle = degreesOffAxis * .pi / 180
        var rig = Rig([.left])
        rig.move(from: Spot(2, 60), to: Spot(2 + 30 * sin(angle), 60 - 30 * cos(angle)), seconds: 0.4)
        #expect(!rig.began.isEmpty == isAccepted)
        #expect(isAccepted || rig.engine.verdict == .ignored(.wrongDirection))
    }

    @Test func anActiveSlideFollowsTheFingerAnywhere() {
        var rig = Rig([.left, .right, .top])
        rig.move(from: Spot(5, 60), to: Spot(5, 40), seconds: 0.2)
        rig.move(from: Spot(5, 40), to: Spot(100, 40), seconds: 0.5)
        rig.move(from: Spot(100, 40), to: Spot(125, 5), seconds: 0.4)
        rig.lift()
        #expect(rig.story == ["began left", "moved", "ended"])
        #expect(abs(rig.rawTravel - (55 - 10.0 / 3)) < 1.7, "only movement along the zone's axis counts")
    }

    @Test func aFingerThatStopsDoesNotFloodTheApp() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 60), to: Spot(5, 40), seconds: 0.2)
        let count = rig.events.count
        for i in 0..<240 { rig.frame([Rig.contact(1, Spot(5, 40 + (i % 2 == 0 ? 0.02 : -0.02)))]) }
        #expect(rig.events.count == count, "sensor noise is not movement")
        rig.lift()
        #expect(rig.ended.count == 1)
    }

    @Test func aSlowCreepIsPointing() {
        var rig = Rig([.left])
        // Past the reach of a tap, short of the distance that starts a slide.
        rig.move(from: Spot(5, 40), to: Spot(5, 37.4), seconds: 0.3)
        rig.move(from: Spot(5, 37.4), to: Spot(5, 37.2), seconds: 0.9)
        #expect(rig.events.isEmpty && rig.engine.verdict == .ignored(.tooSlow))
    }

    @Test func aZoneCanSlideBothWays() {
        let pad = Zone.test("pad", 40, 20, 50, 40, .slideVertical, .slideHorizontal)
        var rig = Rig([pad])
        rig.slide(from: Spot(60, 50), to: Spot(60, 30))
        rig.slide(from: Spot(50, 40), to: Spot(80, 40))
        #expect(rig.began.map(\.binding.trigger) == [.slideVertical, .slideHorizontal])
    }

    @Test func distancesAreMillimetresOnEveryTrackpad() {
        // The same 4 mm is a different share of a larger pad.
        for size in [SurfaceSize(width: 110, height: 68), SurfaceSize(width: 160, height: 100)] {
            for (distance, isEnough) in [(2.8, false), (3.4, true)] {
                var engine = GestureEngine(settings: .default, zones: [.left])
                var events: [GestureEvent] = []
                for i in 0...10 {
                    let y = 0.5 - distance / size.height * Double(i) / 10
                    let contact = Contact(id: 1, position: .init(x: 0.02, y: y), majorAxis: 8, minorAxis: 7)
                    events += engine.process(TouchFrame(time: Double(i) * Rig.step, contacts: [contact], surface: size)) { TouchContext() }
                }
                #expect(!events.isEmpty == isEnough)
            }
        }
    }
}

@Suite struct GestureEngineResponseTests {
    private func travel(_ response: SlideResponse, from a: Double = 60, to b: Double = 20, seconds: Double = 0.5) -> (travel: Double, raw: Double) {
        var zone = Zone.left
        zone.response = response
        var rig = Rig([zone])
        rig.slide(from: .init(5, a), to: .init(5, b), seconds: seconds)
        return (rig.travel, rig.rawTravel)
    }

    @Test func sensitivityScalesTheChange() {
        let one = travel(.init(sensitivity: 1, curve: .even)), two = travel(.init(sensitivity: 2, curve: .even))
        #expect(abs(two.travel - one.travel * 2) < 1e-9 && two.raw == one.raw)
    }

    @Test func reversingFlipsTheChangeButNotTheRawMovement() {
        let normal = travel(.init(curve: .gentle)), flipped = travel(.init(curve: .gentle, isReversed: true))
        #expect(abs(normal.travel + flipped.travel) < 1e-9 && normal.raw == flipped.raw && normal.travel > 0)
    }

    @Test func theDeadZoneIsTakenOffOnce() {
        let free = travel(.init(curve: .even)), dead = travel(.init(curve: .even, deadZone: 5))
        #expect(abs(free.travel - dead.travel - 5) < 1e-6)
        #expect(travel(.init(curve: .even, deadZone: 15), to: 45).travel == 0, "still inside it")
    }

    @Test func fastSlidesCoverMoreAndSlowOnesLess() {
        for curve in [SlideResponse.Curve.gentle, .strong] {
            let slow = travel(.init(curve: curve), seconds: 3), fast = travel(.init(curve: curve), seconds: 0.2)
            #expect(slow.travel < slow.raw && fast.travel > fast.raw)
        }
        let gentle = travel(.init(curve: .gentle), seconds: 0.2), strong = travel(.init(curve: .strong), seconds: 0.2)
        #expect(strong.travel > gentle.travel)
        #expect(abs(travel(.init(curve: .even), seconds: 3).travel - travel(.init(curve: .even), seconds: 0.2).travel) < 8, "even ignores speed, apart from where recognition falls")
    }

    @Test func curvesRiseSmoothlyThroughOne() {
        for curve in SlideResponse.Curve.allCases {
            #expect(abs(SlideShaper.gain(curve, at: SlideShaper.normalSpeed) - 1) < 1e-9)
            var last = SlideShaper.gain(curve, at: 0)
            for speed in stride(from: 1.0, through: 2000, by: 1) {
                let gain = SlideShaper.gain(curve, at: speed)
                #expect(gain >= last && gain - last < 0.05)
                last = gain
            }
            #expect(last < 2.5)
        }
    }

    @Test func nonsenseInAFileCannotBreakASlide() {
        let r = travel(.init(sensitivity: .nan, curve: .strong, deadZone: -.infinity, minimum: 7, maximum: .nan))
        #expect(r.travel.isFinite && r.travel > 0)
        var settings = GestureSettings(activationDistance: .nan, straightness: -4, tapMaxDuration: .infinity, tapMaxTravel: -1, doubleTapGap: .nan,
                                       holdDuration: -9, swipeDistance: .nan, typingGuard: .nan, cooldown: -.infinity, palmWidth: 0, palmLength: .nan, fineRatio: 40)
        settings.overlap = .listOrder
        var rig = Rig([.left], settings)
        rig.slide(from: .init(5, 60), to: .init(5, 20), seconds: 0.2)
        #expect(rig.began.count == 1 && rig.ended.count == 1 && rig.travel.isFinite)
    }
}

@Suite struct GestureEngineRestTests {
    @Test func aHoldFiresWhileTheFingerIsDownAndEndsAtTheLift() {
        var rig = Rig([.test("lock", 0, 0, 30, 10, .hold)])
        rig.rest(at: Spot(15, 5), seconds: 0.4)
        #expect(rig.events.isEmpty)
        rig.rest(at: Spot(15, 5), seconds: 0.5)
        #expect(rig.story == ["began lock", "hold lock"])
        #expect(rig.engine.verdict == .active("lock", .hold))
        rig.lift()
        rig.wait(1)
        #expect(rig.story == ["began lock", "hold lock", "ended"] && rig.questions == 1)
        #expect(rig.began.first?.id == rig.fired.first?.id && rig.fired.first?.id == rig.ended.first?.id)
    }

    @Test func aHoldNeedsNoFramesToFire() throws {
        var rig = Rig([.test("lock", 0, 0, 30, 10, .hold)])
        rig.rest(at: Spot(15, 5), seconds: 0.05)
        let landed = rig.time - 5 * Rig.step
        let deadline = try #require(rig.engine.nextDeadline)
        #expect(abs(deadline - landed - 0.42) < 1e-9)
        rig.wait(0.5)
        #expect(rig.story == ["began lock", "hold lock"])
        rig.lift()
        #expect(rig.story.last == "ended")
    }

    @Test func movingAfterAHoldDoesNotStartASlide() {
        var rig = Rig([.test("z", 0, 0, 10, 80, .hold, .slideVertical)])
        rig.rest(at: Spot(5, 60), seconds: 0.5)
        rig.move(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.3)
        rig.lift()
        #expect(rig.story == ["began z", "hold z", "ended"])
    }

    @Test func aRestTurnsTheNormalSlideIntoAFineOne() throws {
        var rig = Rig([.left])
        rig.rest(at: Spot(5, 60), seconds: 0.5)
        #expect(rig.events.isEmpty && rig.engine.verdict == .considering("left"))
        rig.slide(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.4)
        let session = try #require(rig.began.first)
        #expect(session.isFine && session.binding.trigger == .slideVertical && session.start == Spot(5, 60).point)
        #expect(abs(rig.travel - rig.rawTravel * 0.25) < 1e-9 && rig.rawTravel > 30)
        #expect(rig.questions == 1)
    }

    @Test func aFineSlideIsMeasuredFromWhereTheFingerRested() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 60), to: Spot(5, 58.5), seconds: 0.2)
        rig.rest(at: Spot(5, 58.5), seconds: 0.4)
        rig.move(from: Spot(5, 58.5), to: Spot(5, 56), seconds: 0.1)
        #expect(rig.events.isEmpty, "4 mm from the landing, but only 2.5 from the rest")
        rig.move(from: Spot(5, 56), to: Spot(5, 55), seconds: 0.1)
        #expect(rig.began.count == 1 && rig.began.first?.start == Spot(5, 60).point)
    }

    @Test func speedNeverUndoesFineMode() {
        var zone = Zone.left
        zone.response = SlideResponse(curve: .strong)
        var rig = Rig([zone])
        rig.rest(at: Spot(5, 70), seconds: 0.5)
        rig.slide(from: Spot(5, 70), to: Spot(5, 10), seconds: 0.15)
        #expect(rig.travel <= rig.rawTravel * 0.25 + 1e-9 && rig.travel > 0)
    }

    @Test func aGestureOfItsOwnForRestingFirstWins() {
        let zone = Zone.test("z", 0, 0, 10, 80, .slideVertical, .holdSlideVertical)
        var rig = Rig([zone])
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        rig.rest(at: Spot(5, 60), seconds: 0.5)
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.began.map(\.binding.trigger) == [.slideVertical, .holdSlideVertical])
        #expect(rig.began.map(\.isFine) == [false, true])
    }

    @Test func aGestureThatNeedsARestDoesNotStartWithoutOne() {
        var rig = Rig([.test("z", 0, 0, 10, 80, .holdSlideVertical)])
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.events.isEmpty)
    }

    @Test func aFingerParkedOnTheEdgeIsForgotten() {
        var rig = Rig([.bottom])
        rig.rest(at: Spot(60, 75), seconds: 4)
        #expect(rig.engine.verdict == .ignored(.tooSlow))
        rig.slide(from: Spot(60, 75), to: Spot(100, 75))
        #expect(rig.events.isEmpty)
    }

    @Test func restingWhereNothingRestsIsTooSlow() {
        var rig = Rig([.test("t", 0, 0, 30, 10, .tap)])
        rig.rest(at: Spot(15, 5), seconds: 0.6)
        #expect(rig.engine.verdict == .ignored(.tooSlow) && rig.questions == 0)
        rig.lift()
        #expect(rig.events.isEmpty && rig.engine.verdict == .idle)
    }

    @Test func aFingerThatWandersIsNotResting() {
        var rig = Rig([.test("lock", 0, 0, 30, 10, .hold)])
        rig.move(from: Spot(15, 5), to: Spot(15, 7.7), seconds: 0.3)
        rig.rest(at: Spot(15, 7.7), seconds: 1)
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite struct GestureEngineTapTests {
    private let cell = Zone.test("cell", 0, 0, 32, 10, .tap)
    private let both = Zone.test("both", 0, 0, 32, 10, .tap, .doubleTap)
    private let double = Zone.test("double", 0, 0, 32, 10, .doubleTap)

    @Test func aTapFiresAtTheLiftAndNotBefore() {
        var rig = Rig([cell])
        rig.rest(at: Spot(15, 5), seconds: 0.07)
        #expect(rig.events.isEmpty)
        rig.lift()
        #expect(rig.story == ["tap cell"] && rig.questions == 1)
        #expect(rig.engine.verdict == .active("cell", .tap), "the live view can only show a tap after the lift")
        #expect(rig.engine.nextDeadline == nil)
    }

    @Test func longAndWanderingTouchesAreNotTaps() {
        var rig = Rig([cell])
        rig.tap(Spot(15, 5), seconds: 0.3)
        #expect(rig.engine.verdict == .ignored(.tooSlow))
        rig.move(from: Spot(15, 5), to: Spot(17.7, 5), seconds: 0.08)
        rig.lift()
        #expect(rig.events.isEmpty)
        #expect(rig.engine.verdict == .idle)
    }

    @Test func aSingleTapWaitsOnlyWhereADoubleTapIsPossible() throws {
        var rig = Rig([both])
        rig.tap(Spot(15, 5))
        #expect(rig.events.isEmpty)
        let deadline = try #require(rig.engine.nextDeadline)
        #expect(abs(deadline - rig.time - 0.28) < 1e-9)
        rig.wait(0.27)
        #expect(rig.events.isEmpty)
        rig.wait(0.02)
        #expect(rig.story == ["tap both"] && rig.engine.nextDeadline == nil)
    }

    @Test func twoQuickTapsAreOneDoubleTap() {
        var rig = Rig([both])
        rig.tap(Spot(15, 5))
        rig.wait(0.2)
        rig.tap(Spot(16, 5))
        #expect(rig.story == ["doubleTap both"])
        rig.wait(1)
        #expect(rig.story == ["doubleTap both"] && rig.questions == 2)
    }

    @Test func theSecondTapMayStillBeDownWhenTheGapRunsOut() {
        var rig = Rig([both])
        rig.tap(Spot(15, 5))
        rig.wait(0.25)
        rig.tap(Spot(15, 5), seconds: 0.15)
        #expect(rig.story == ["doubleTap both"])
    }

    @Test func aLateSecondTapIsAnotherTap() {
        var rig = Rig([both])
        rig.tap(Spot(15, 5))
        rig.wait(0.4)
        rig.tap(Spot(15, 5))
        rig.wait(0.4)
        #expect(rig.story == ["tap both", "tap both"])
    }

    @Test func tapsInDifferentPlacesAreNotADoubleTap() {
        let other = Zone.test("other", 40, 0, 32, 10, .tap, .doubleTap)
        var rig = Rig([both, other])
        rig.tap(Spot(15, 5))
        rig.wait(0.05)
        rig.tap(Spot(50, 5))
        rig.wait(0.4)
        #expect(rig.story == ["tap both", "tap other"])

        rig = Rig([.test("long", 0, 70, 130, 10, .doubleTap)])
        rig.tap(Spot(20, 75))
        rig.wait(0.05)
        rig.tap(Spot(100, 75))
        rig.wait(0.4)
        #expect(rig.events.isEmpty, "two thumbs at opposite ends")
    }

    @Test func aLoneTapOnADoubleTapZoneIsGivenBack() {
        var rig = Rig([double])
        rig.tap(Spot(15, 5))
        let click = rig.time + 0.01
        #expect(rig.engine.ownsClick(at: click), "held back until it is clear")
        let early = rig.engine.takeUnusedTap()
        rig.wait(0.3)
        let first = rig.engine.takeUnusedTap(), second = rig.engine.takeUnusedTap()
        #expect(early == nil && second == nil)
        #expect(first?.contains(click) == true && first?.contains(click - 1) == false, "only this tap's own click")
        #expect(rig.events.isEmpty && rig.engine.verdict == .idle)
        #expect(!rig.engine.ownsClick(at: rig.time), "a click that comes this late passes")
        rig.tap(Spot(15, 5))
        rig.wait(0.1)
        rig.tap(Spot(15, 5))
        rig.wait(0.4)
        let afterDouble = rig.engine.takeUnusedTap()
        #expect(rig.story == ["doubleTap double"] && afterDouble == nil)
    }

    @Test func aTapFollowedByASlideKeepsBoth() {
        var rig = Rig([.test("z", 0, 0, 10, 80, .tap, .doubleTap, .slideVertical)])
        rig.tap(Spot(5, 60))
        rig.wait(0.1)
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.story == ["tap z", "began z", "moved", "ended"])
    }

    @Test func aTapFollowedByAHoldKeepsBoth() {
        var rig = Rig([.test("z", 0, 0, 10, 80, .tap, .doubleTap, .hold)])
        rig.tap(Spot(5, 60))
        rig.wait(0.1)
        rig.rest(at: Spot(5, 60), seconds: 0.5)
        rig.lift()
        #expect(rig.story == ["tap z", "began z", "hold z", "ended"])
    }

    @Test func aWaitingTapStillFiresWhileAnotherTouchIsIgnored() {
        var rig = Rig([both])
        rig.tap(Spot(15, 5))
        rig.rest(at: Spot(70, 40), seconds: 0.5)
        #expect(rig.story == ["tap both"])
        #expect(rig.engine.verdict == .ignored(.outsideZones))
    }

    @Test func tapsInOneZoneKeepTheirDistance() {
        let next = Zone.test("next", 40, 0, 32, 10, .tap)
        var rig = Rig([cell, next])
        rig.tap(Spot(15, 5), seconds: 0.05)
        rig.wait(0.03)
        rig.tap(Spot(15, 5), seconds: 0.05)
        #expect(rig.fired.count == 1 && rig.engine.verdict == .ignored(.coolingDown))
        rig.wait(0.03)
        rig.tap(Spot(50, 5), seconds: 0.05)
        #expect(rig.story == ["tap cell", "tap next"], "another zone is free")
        rig.wait(0.1)
        rig.tap(Spot(15, 5))
        #expect(rig.fired.count == 3)
    }

    @Test func aPhysicalClickIsNeverATap() {
        var rig = Rig([cell, .test("lock", 40, 0, 32, 10, .hold), .left])
        rig.rest(at: Spot(15, 5), seconds: 0.05)
        rig.click()
        rig.rest(at: Spot(15, 5), seconds: 0.06)
        rig.lift()
        #expect(rig.events.isEmpty && rig.engine.verdict == .ignored(.clicked))
        rig.rest(at: Spot(50, 5), seconds: 0.1)
        rig.click()
        rig.rest(at: Spot(50, 5), seconds: 0.5)
        rig.lift()
        #expect(rig.events.isEmpty, "nor a hold")
        rig.rest(at: Spot(5, 60), seconds: 0.1)
        rig.click()
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.events.isEmpty, "and dragging with the button down is not a slide")
    }

    @Test func aClickThatIsNotPartOfTheTouchDoesNotMatter() {
        var rig = Rig([cell])
        rig.click()
        rig.wait(0.02)
        rig.tap(Spot(15, 5))
        #expect(rig.fired.count == 1, "a click just before landing")
        rig.wait(0.3)
        rig.rest(at: Spot(15, 5), seconds: 0.07)
        rig.click()
        rig.lift()
        #expect(rig.fired.count == 2, "macOS may turn the tap into a click before the lift reaches us")
    }

    @Test func swipesFireOnceAndEndAtTheLift() {
        let zone = Zone.test("z", 0, 0, 40, 80, .swipeUp, .swipeDown, .swipeLeft, .swipeRight)
        for (to, trigger) in [(Spot(20, 15), "swipeUp"), (Spot(20, 65), "swipeDown"), (Spot(0, 40), "swipeLeft"), (Spot(45, 40), "swipeRight")] {
            var rig = Rig([zone])
            rig.slide(from: Spot(20, 40), to: to, seconds: 0.25)
            #expect(rig.story == ["began z", "\(trigger) z", "ended"])
        }
    }

    @Test func aShortSwipeDoesNothing() {
        var rig = Rig([.test("z", 0, 0, 40, 80, .swipeUp)])
        rig.slide(from: Spot(20, 40), to: Spot(20, 32), seconds: 0.1)
        #expect(rig.story == ["began z", "ended"])
        rig.clear()
        rig.move(from: Spot(20, 40), to: Spot(20, 34), seconds: 0.1)
        rig.move(from: Spot(20, 34), to: Spot(20, 60), seconds: 0.2)
        rig.lift()
        #expect(rig.story == ["began z", "cancelled wrongDirection"], "turning back calls it off")
        rig.clear()
        rig.slide(from: Spot(20, 40), to: Spot(20, 60), seconds: 0.1)
        #expect(rig.events.isEmpty, "no gesture for that direction")
    }
}

@Suite struct GestureEngineZoneTests {
    private let corner = Zone.test("corner", 0, 0, 20, 12, .tap, .doubleTap)

    @Test func aCornerThatOnlyTapsLeavesTheEdgeSlideAlone() {
        var rig = Rig([.left, corner])
        rig.slide(from: Spot(5, 6), to: Spot(5, 50))
        rig.tap(Spot(5, 6))
        rig.wait(0.4)
        #expect(rig.story == ["began left", "moved", "ended", "tap corner"])
        #expect(rig.engine.verdict == .active("corner", .tap))
    }

    @Test func eachGestureGoesToTheFirstZoneThatHasIt() {
        let big = Zone.test("big", 0, 0, 60, 60, .tap, .doubleTap, .hold, .slideVertical)
        let small = Zone.test("small", 0, 0, 30, 30, .tap)
        var rig = Rig([big, small])
        rig.tap(Spot(10, 10))
        rig.wait(0.1)
        rig.tap(Spot(10, 10))
        rig.wait(0.4)
        #expect(rig.story == ["doubleTap big"], "the small zone's tap waits, because a double tap is possible underneath")
        rig.clear()
        rig.tap(Spot(10, 10))
        rig.wait(0.4)
        rig.rest(at: Spot(10, 10), seconds: 0.5)
        rig.lift()
        rig.slide(from: Spot(10, 25), to: Spot(10, 5))
        #expect(rig.story == ["tap small", "began big", "hold big", "ended", "began big", "moved", "ended"])
    }

    @Test func theSmallerZoneOrTheHigherOneWins() {
        let big = Zone.test("big", 0, 0, 60, 60, .tap), small = Zone.test("small", 0, 0, 30, 30, .tap)
        var settings = GestureSettings.default
        for (overlap, zones, winner) in [(GestureSettings.Overlap.smallest, [big, small], "small"), (.smallest, [small, big], "small"),
                                         (.listOrder, [big, small], "big"), (.listOrder, [small, big], "small")] {
            settings.overlap = overlap
            var rig = Rig(zones, settings)
            rig.tap(Spot(10, 10))
            #expect(rig.story == ["tap \(winner)"])
        }
    }

    @Test func modifiersMustMatchExactly() {
        var zone = Zone.left
        zone.set(GestureBinding(.slideVertical, modifiers: .option, action: .init("test.option")))
        var rig = Rig([zone])
        for (keys, action) in [(Modifiers([]), "test.slideVertical"), (.option, "test.option"), ([.option, .shift], nil), (.command, nil)] as [(Modifiers, String?)] {
            rig.clear()
            rig.modifiers = keys
            rig.move(from: Spot(5, 60), to: Spot(5, 30), seconds: 0.3)
            #expect(rig.began.first?.binding.action.id.rawValue == action)
            #expect(action != nil || rig.engine.verdict == .ignored(.noGestureForModifiers))
            rig.lift()
        }
    }

    @Test func modifiersChooseBetweenOverlappingZones() {
        var top = Zone.test("top", 0, 0, 20, 80, .slideVertical)
        top.bindings[0].modifiers = .option
        var rig = Rig([top, .left], GestureSettings(overlap: .listOrder))
        rig.slide(from: Spot(5, 60), to: Spot(5, 30))
        rig.modifiers = .option
        rig.slide(from: Spot(5, 60), to: Spot(5, 30))
        #expect(rig.began.map(\.zone) == ["left", "top"])
    }

    @Test func typingKeepsZonesQuiet() {
        var rig = Rig([.left, .test("cell", 40, 0, 30, 10, .tap)])
        rig.typeKey()
        rig.wait(0.2)
        rig.move(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.4)
        #expect(rig.events.isEmpty && rig.engine.verdict == .ignored(.typing))
        rig.lift()
        rig.typeKey()
        rig.wait(0.35)
        rig.tap(Spot(50, 5), seconds: 0.1)
        #expect(rig.events.isEmpty && rig.engine.verdict == .ignored(.typing), "it counts from the landing, not from the lift")
        rig.rest(at: Spot(5, 60), seconds: 0.1)
        rig.typeKey()
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.events.isEmpty, "a key during the touch counts as typing too")
        rig.wait(0.5)
        rig.slide(from: Spot(5, 60), to: Spot(5, 20))
        #expect(rig.began.count == 1)
    }

    @Test func changesApplyFromTheNextTouch() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 60), to: Spot(5, 45), seconds: 0.2)
        rig.engine.configure(settings: .default, zones: [.test("new", 0, 0, 10, 80, .slideVertical, response: .init(curve: .even, isReversed: true))])
        rig.clear()
        rig.move(from: Spot(5, 45), to: Spot(5, 30), seconds: 0.2)
        #expect(rig.travel > 0, "the slide in progress keeps its own response")
        rig.lift()
        rig.clear()
        rig.slide(from: Spot(5, 60), to: Spot(5, 30))
        #expect(rig.began.first?.zone == "new" && rig.travel < 0)
        rig.engine.configure(settings: .default, zones: [])
        rig.clear()
        rig.slide(from: Spot(5, 60), to: Spot(5, 30))
        #expect(rig.events.isEmpty)
    }

    @Test func newSettingsWaitForTheNextTouchToo() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 60), to: Spot(5, 58), seconds: 0.1)
        rig.engine.configure(settings: GestureSettings(activationDistance: 1), zones: [.left])
        rig.move(from: Spot(5, 58), to: Spot(5, 57.2), seconds: 0.05)
        #expect(rig.events.isEmpty)
        rig.lift()
        rig.move(from: Spot(5, 60), to: Spot(5, 58.8), seconds: 0.1)
        #expect(rig.began.count == 1)
    }

    @Test func removingEveryZoneMidTouchStillEndsTheGesture() {
        var rig = Rig([.left, .test("t", 40, 0, 30, 10, .tap, .doubleTap)])
        rig.move(from: Spot(5, 60), to: Spot(5, 45), seconds: 0.2)
        rig.engine.configure(settings: .default, zones: [])
        rig.lift()
        #expect(rig.story == ["began left", "moved", "ended"])

        rig = Rig([.test("t", 40, 0, 30, 10, .tap, .doubleTap)])
        rig.tap(Spot(50, 5))
        rig.engine.configure(settings: .default, zones: [])
        rig.wait(0.4)
        #expect(rig.story == ["tap t"])
    }
}
