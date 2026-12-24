import Foundation
import Testing
@testable import TouchDeckCore

private typealias Spot = Rig.Spot

/// Palms, extra fingers and damaged input.
@Suite struct GestureEnginePalmTests {
    @Test func palmsNeverTriggerAnything() {
        let zones: [Zone] = [.left, .right, .top, .bottom, .test("corner", 0, 0, 20, 12, .tap, .doubleTap, .hold)]
        // Measured on a MacBook Air: landing, resting, brushing a corner, side of a hand, flat thumb.
        for shape in [(15.4, 10.6), Rig.palm, (22.0, 8.6), (17.5, 11.5)] {
            var rig = Rig(zones)
            rig.move(from: Spot(5, 60), to: Spot(5, 30), seconds: 0.5, shape: shape)
            #expect(rig.engine.verdict == .ignored(.palm))
            rig.lift()
            #expect(rig.engine.verdict == .idle)
            for _ in 0..<3 {
                rig.rest(at: Spot(8, 6), seconds: 0.06, shape: shape)
                rig.lift()
                rig.wait(0.1)
            }
            rig.rest(at: Spot(8, 6), seconds: 0.6, shape: shape)
            rig.lift()
            rig.wait(0.5)
            #expect(rig.events.isEmpty && rig.questions == 0, "a \(shape) contact is not a finger")
        }
    }

    @Test func realFingertipsAreNotPalms() {
        for shape in [(8.65, 7.67), (13.8, 7.65), (11.53, 8.45), (7.51, 5.86), (12.5, 10.13), (15.56, 9.09), (0.0, 0.0)] {
            var rig = Rig([.left])
            rig.move(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.3, shape: shape)
            rig.lift()
            #expect(rig.story == ["began left", "moved", "ended"], "\(shape)")
        }
    }

    @Test func aFastFingerMayLeaveALongSmear() {
        var rig = Rig([.left])
        var y = 70.0
        for i in 0..<24 {
            // 250 mm/s, with one frame that reports no movement.
            if i != 12 { y -= 2.1 }
            rig.frame([Rig.contact(1, Spot(5, y), i < 4 ? Rig.fingertip : (22, 7.7))])
        }
        #expect(rig.cancelled.isEmpty && rig.began.count == 1)
        rig.rest(at: Spot(5, y), seconds: 0.1, shape: (22, 7.7))
        #expect(rig.cancelled == [.palm], "the same shape at rest is the side of a hand")
    }

    @Test func aFingerThatSpreadsIntoAPalmStopsAtOnce() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 60), to: Spot(5, 40), seconds: 0.2)
        rig.move(from: Spot(5, 40), to: Spot(5, 20), seconds: 0.2, shape: Rig.palm)
        #expect(rig.story == ["began left", "moved", "cancelled palm"])
        rig.move(from: Spot(5, 20), to: Spot(5, 60), seconds: 0.2)
        rig.lift()
        #expect(rig.events.count(where: { if case .cancelled = $0 { true } else { false } }) == 1)
        #expect(rig.ended.isEmpty, "it stays a palm even when it looks small again")
    }

    @Test func aRestingPalmDoesNotBlockAFingertip() {
        var rig = Rig([.left, .right, .test("cell", 40, 0, 30, 10, .tap)])
        rig.resting = [Rig.contact(9, Spot(30, 60), Rig.palm)]
        rig.frame([])
        rig.move(from: Spot(125, 60), to: Spot(125, 30), seconds: 0.3)
        rig.frame([])
        rig.tap(Spot(50, 5))
        #expect(rig.story == ["began right", "moved", "ended", "tap cell"])
        #expect(rig.engine.verdict == .active("cell", .tap))
    }

    @Test func aPalmThatFirstLookedLikeAFingerFreesThePad() {
        var rig = Rig([.left])
        rig.rest(9, at: Spot(60, 60), seconds: 0.03, shape: (9.4, 8.2))
        #expect(rig.engine.verdict == .ignored(.outsideZones))
        rig.rest(9, at: Spot(60, 60), seconds: 0.05, shape: Rig.palm)
        rig.resting = [Rig.contact(9, Spot(60, 60), Rig.palm)]
        rig.move(from: Spot(5, 60), to: Spot(5, 30), seconds: 0.3)
        #expect(rig.began.count == 1)
    }

    @Test func aPalmLandingMidSlideDoesNotInterrupt() {
        // At once a palm, and one that lands on its edge and spreads within four frames.
        for landing in [[(15.4, 10.6)], [(8.0, 7.0), (9.4, 8.2), (12.0, 9.0), (12.9, 10.4)]] {
            var rig = Rig([.right])
            rig.move(from: Spot(125, 70), to: Spot(125, 50), seconds: 0.2)
            var y = 50.0
            for i in 0..<30 {
                y -= 1
                let shape = i < landing.count ? landing[i] : Rig.palm
                rig.frame([Rig.contact(1, Spot(125, y)), Rig.contact(2, Spot(40, 60), shape)])
            }
            rig.frame([Rig.contact(2, Spot(40, 60), Rig.palm)])
            #expect(rig.story == ["began right", "moved", "ended"])
            #expect(rig.rawTravel > 45)
        }
    }

    @Test func aPalmBesideACandidateIsNoSecondFinger() {
        var rig = Rig([.right])
        for i in 0..<40 {
            let shape = i < 3 ? (9.0, 8.0) : Rig.palm
            rig.frame([Rig.contact(1, Spot(125, 70 - Double(i))), Rig.contact(2, Spot(40, 60), shape)])
        }
        #expect(rig.began.count == 1)
    }

    @Test func palmsCountWhenTheSettingIsOff() {
        var rig = Rig([.left], GestureSettings(ignoresPalms: false))
        rig.move(from: Spot(5, 60), to: Spot(5, 30), seconds: 0.3, shape: Rig.palm)
        rig.lift()
        #expect(rig.story == ["began left", "moved", "ended"])
    }
}

@Suite struct GestureEngineFingerTests {
    private func pair(_ a: Spot, _ b: Spot) -> [Contact] { [Rig.contact(1, a), Rig.contact(2, b)] }

    private func twoFingers(_ trigger: GestureTrigger) -> Zone {
        Zone(id: "two", name: "two", frame: Zone.right.frame, bindings: [GestureBinding(trigger, fingers: 2, action: .init("test.two"))],
             response: SlideResponse(curve: .even))
    }

    @Test func scrollingThatStartsOnAnEdgeIsScrolling() {
        for skew in [0, 2, 6] {
            var rig = Rig([.right, .left])
            for i in 0..<60 {
                let y = 70.0 - Double(max(0, i - 8))
                rig.frame(i < skew ? [Rig.contact(1, Spot(124, y))] : pair(Spot(124, y), Spot(104, y)))
            }
            #expect(rig.events.isEmpty, "\(skew) frames apart")
            #expect(rig.engine.verdict == .ignored(.tooManyFingers))
            rig.lift()
        }
    }

    @Test func aTwoFingerTapIsNotAOneFingerTap() {
        var rig = Rig([.test("cell", 0, 0, 60, 10, .tap)])
        for frames in [3, 9] {
            for _ in 0..<frames { rig.frame(pair(Spot(20, 5), Spot(38, 5))) }
            rig.lift()
            #expect(rig.events.isEmpty)
            #expect(rig.engine.verdict == (frames == 3 ? .ignored(.tooManyFingers) : .idle))
            rig.wait(0.5)
        }
        for _ in 0..<4 { rig.frame(pair(Spot(20, 5), Spot(38, 5))) }
        rig.frame([Rig.contact(1, Spot(20, 5))])
        rig.lift()
        #expect(rig.events.isEmpty, "nor when they lift one after the other")
    }

    @Test func aSecondFingerEndsTheSlideForGood() {
        var rig = Rig([.right])
        rig.move(from: Spot(125, 70), to: Spot(125, 50), seconds: 0.2)
        for i in 0..<20 { rig.frame(pair(Spot(125, 50 - Double(i)), Spot(60, 40))) }
        #expect(rig.story == ["began right", "moved", "cancelled tooManyFingers"])
        rig.move(from: Spot(125, 30), to: Spot(125, 60), seconds: 0.3)
        #expect(rig.story.count == 3)
        rig.lift()
        rig.slide(from: Spot(125, 60), to: Spot(125, 30))
        #expect(rig.began.count == 2)
    }

    @Test func withoutShapesASecondFingerCountsAtOnce() {
        var rig = Rig([.right])
        rig.move(from: Spot(125, 70), to: Spot(125, 50), seconds: 0.2, shape: (0, 0))
        rig.frame([Rig.contact(1, Spot(125, 50), (0, 0)), Rig.contact(2, Spot(60, 40), (0, 0))])
        #expect(rig.cancelled == [.tooManyFingers])
    }

    @Test func aHoldIsOverWhenAnotherFingerLands() {
        var rig = Rig([.test("lock", 0, 0, 30, 10, .hold)])
        rig.rest(at: Spot(15, 5), seconds: 0.5)
        for _ in 0..<10 { rig.frame(pair(Spot(15, 5), Spot(60, 40))) }
        rig.lift()
        #expect(rig.story == ["began lock", "hold lock", "ended"])
    }

    @Test func twoFingersCanHaveASlideOfTheirOwn() {
        for skew in [0, 6] {
            var rig = Rig([twoFingers(.slideVertical)])
            for i in 0..<50 {
                let y = 70.0 - Double(max(0, i - 8))
                rig.frame(i < skew ? [Rig.contact(1, Spot(124, y))] : pair(Spot(124, y), Spot(104, y)))
            }
            rig.frame([Rig.contact(2, Spot(104, 28))])
            for _ in 0..<5 { rig.frame([Rig.contact(2, Spot(104, 28))]) }
            rig.lift()
            #expect(rig.story == ["began two", "moved", "ended"], "the first lift ends it")
            #expect(rig.began.first?.binding.fingers == 2 && rig.rawTravel > 30)
        }
    }

    @Test func oneAndTwoFingersCanDiffer() {
        var zone = Zone.right
        zone.set(GestureBinding(.slideVertical, fingers: 2, action: .init("test.two")))
        var rig = Rig([zone])
        for i in 0..<50 { rig.frame([Rig.contact(1, Spot(124, 70 - Double(i)))]) }
        rig.lift()
        for i in 0..<50 { rig.frame(pair(Spot(124, 70 - Double(i)), Spot(104, 70 - Double(i)))) }
        rig.lift()
        #expect(rig.began.map(\.binding.fingers) == [1, 2])
    }

    @Test func fingersThatDisagreeAreNotASlide() {
        var rig = Rig([twoFingers(.slideVertical)])
        for i in 0..<40 { rig.frame(pair(Spot(124, 40 - Double(i) * 0.5), Spot(104, 40 + Double(i) * 0.5))) }
        rig.lift()
        for i in 0..<40 { rig.frame(pair(Spot(124, 60 - Double(i)), Spot(104, 60))) }
        rig.lift()
        #expect(rig.events.isEmpty, "a pinch, and one finger passing another at rest")
    }

    @Test func twoFingerTapsWaitForBothFingers() {
        var rig = Rig([twoFingers(.tap)])
        for _ in 0..<6 { rig.frame(pair(Spot(124, 40), Spot(104, 40))) }
        for _ in 0..<4 { rig.frame([Rig.contact(2, Spot(104, 40))]) }
        #expect(rig.events.isEmpty)
        rig.lift()
        #expect(rig.story == ["tap two"])
        rig.wait(0.5)
        for _ in 0..<6 { rig.frame(pair(Spot(124, 40), Spot(104, 40))) }
        for i in 0..<30 { rig.frame([Rig.contact(2, Spot(104 - Double(i), 40))]) }
        rig.lift()
        #expect(rig.fired.count == 1, "one finger that stays to point is no tap")
    }

    @Test func threeFingersNeedAZoneThatWantsThree() {
        var zone = twoFingers(.slideVertical)
        zone.set(GestureBinding(.slideVertical, fingers: 3, action: .init("test.three")))
        for count in [2, 3, 4] {
            var rig = Rig([zone])
            for i in 0..<50 { rig.frame((1...count).map { Rig.contact($0, Spot(130 - Double($0) * 18 + 12, 70 - Double(i))) }) }
            rig.lift()
            #expect(rig.began.map(\.binding.fingers) == (count == 4 ? [] : [count]))
        }
    }
}

@Suite struct GestureEngineDamageTests {
    @Test func aJumpAcrossThePadIsNotMovement() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.frame([Rig.contact(1, Spot(100, 10))])
        #expect(rig.cancelled == [.interrupted])
        rig.move(from: Spot(100, 10), to: Spot(5, 10), seconds: 0.5)
        rig.lift()
        #expect(rig.story == ["began left", "moved", "cancelled interrupted"])
        rig.clear()
        rig.move(from: Spot(5, 40), to: Spot(5, 39), seconds: 0.05)
        rig.move(from: Spot(5, 5), to: Spot(5, 75), seconds: 0.3)
        #expect(rig.events.isEmpty, "an id used again without a lift in between")
    }

    @Test func aFastFingerIsStillAFinger() {
        var rig = Rig([.bottom])
        rig.slide(from: Spot(10, 75), to: Spot(120, 75), seconds: 0.08)
        #expect(rig.story == ["began bottom", "moved", "ended"])
    }

    @Test func aGapIsForgivenOnlyWhereTheFingerStayedPut() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.time += 1
        rig.move(from: Spot(5, 50), to: Spot(5, 40), seconds: 0.1)
        #expect(rig.cancelled.isEmpty && rig.rawTravel > 25)
        rig.time += 1
        rig.move(from: Spot(5, 30), to: Spot(5, 20), seconds: 0.1)
        #expect(rig.cancelled == [.interrupted])
    }

    @Test func lateFramesAreDroppedButALiftNeverIs() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        let travel = rig.rawTravel
        rig.send([Rig.contact(1, Spot(5, 10))], at: rig.time - 0.05)
        rig.send([Rig.contact(1, Spot(5, 10))], at: .nan)
        #expect(rig.rawTravel == travel && rig.cancelled.isEmpty)
        rig.send([], at: rig.time - 0.01)
        #expect(rig.ended.count == 1)
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.send([], at: .nan)
        #expect(rig.ended.count == 2)
    }

    @Test func anotherClockStartsAfresh() {
        var rig = Rig([.left, .test("cell", 40, 0, 30, 10, .tap)])
        rig.tap(Spot(50, 5))
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.time = 3
        rig.move(from: Spot(5, 60), to: Spot(5, 40), seconds: 0.2)
        rig.lift()
        rig.tap(Spot(50, 5))
        #expect(rig.story == ["tap cell", "began left", "moved", "cancelled interrupted", "began left", "moved", "ended", "tap cell"])
    }

    @Test func positionsThatAreNotNumbersStopTheTouch() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.frame([Rig.contact(1, Spot(.nan, 50))])
        #expect(rig.cancelled == [.interrupted])
        rig.lift()
        rig.frame([Rig.contact(1, Spot(5, .infinity))])
        #expect(rig.engine.verdict == .ignored(.interrupted))
        rig.lift()
        #expect(rig.engine.verdict == .idle)
    }

    @Test func positionsJustOffThePadStillCount() {
        var rig = Rig([.left])
        rig.slide(from: Spot(-0.4, 60), to: Spot(-0.4, 20))
        #expect(rig.story == ["began left", "moved", "ended"])
    }

    @Test func theSameIdTwiceInOneFrameIsNotOneFinger() {
        var rig = Rig([.left])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2, shape: (0, 0))
        rig.frame([Rig.contact(1, Spot(5, 50), (0, 0)), Rig.contact(1, Spot(5, 40), (0, 0))])
        #expect(rig.cancelled == [.tooManyFingers])
    }

    @Test func aReplacedFingerEndsTheSlide() {
        var rig = Rig([.left])
        rig.move(1, from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.move(2, from: Spot(5, 50), to: Spot(5, 30), seconds: 0.2)
        rig.lift()
        #expect(rig.story == ["began left", "moved", "ended"])
    }

    @Test func hoveringIsNotTouching() {
        var rig = Rig([.left])
        for i in 0..<40 {
            var contact = Rig.contact(1, Spot(5, 70 - Double(i)))
            contact.isTouching = false
            rig.frame([contact])
        }
        #expect(rig.events.isEmpty && rig.engine.verdict == .idle)
    }

    @Test func aPadWithoutASizeUsesATypicalOne() {
        var engine = GestureEngine(settings: .default, zones: [.left])
        var events: [GestureEvent] = []
        for i in 0..<30 {
            let contact = Contact(id: 1, position: .init(x: 0.02, y: 0.8 - Double(i) * 0.01))
            events += engine.process(TouchFrame(time: Double(i) * Rig.step, contacts: [contact], surface: .init(width: 0, height: .nan))) { TouchContext() }
        }
        #expect(!events.isEmpty)
    }
}

@Suite struct GestureEngineCancelTests {
    @Test func cancellingEndsWhateverIsGoingOn() {
        var rig = Rig([.left, .test("t", 40, 0, 30, 10, .tap, .doubleTap)])
        rig.move(from: Spot(5, 70), to: Spot(5, 50), seconds: 0.2)
        rig.events += rig.engine.cancel(.paused)
        #expect(rig.story == ["began left", "moved", "cancelled paused"] && rig.engine.verdict == .ignored(.paused))
        rig.move(from: Spot(5, 50), to: Spot(5, 20), seconds: 0.2)
        #expect(rig.story.count == 3, "the finger still down starts nothing")
        rig.lift()
        rig.clear()
        rig.tap(Spot(50, 5))
        rig.events += rig.engine.cancel(.paused)
        rig.wait(1)
        let returned = rig.engine.takeUnusedTap()
        #expect(rig.events.isEmpty && rig.engine.nextDeadline == nil && returned != nil)
        #expect(rig.engine.cancel(.paused).isEmpty && rig.engine.verdict == .idle)
    }

    @Test func aHoldThatFiredCanStillBeCancelled() {
        var rig = Rig([.test("lock", 0, 0, 30, 10, .hold)])
        rig.rest(at: Spot(15, 5), seconds: 0.5)
        rig.events += rig.engine.cancel(.interrupted)
        rig.lift()
        #expect(rig.story == ["began lock", "hold lock", "cancelled interrupted"])
    }
}

@Suite struct GestureEngineClickTests {
    private let cell = Zone.test("cell", 0, 0, 32, 10, .tap)

    @Test func theClickOfAUsedTapBelongsToTouchDeck() {
        var rig = Rig([cell, .left])
        #expect(!rig.engine.ownsClick(at: rig.time))
        rig.tap(Spot(15, 5))
        #expect(rig.engine.ownsClick(at: rig.time - 0.01) && rig.engine.ownsClick(at: rig.time + 0.1))
        #expect(!rig.engine.ownsClick(at: rig.time + 0.5) && !rig.engine.ownsClick(at: rig.time - 0.05))
    }

    @Test func clicksElsewhereAndRealPressesPass() {
        var rig = Rig([cell, .left])
        rig.tap(Spot(60, 40))
        #expect(!rig.engine.ownsClick(at: rig.time + 0.01), "outside every zone")
        rig.tap(Spot(5, 60))
        #expect(!rig.engine.ownsClick(at: rig.time + 0.01), "a tap this zone has no use for")
        rig.wait(1)
        rig.tap(Spot(15, 5))
        rig.wait(0.05)
        rig.rest(at: Spot(60, 40), seconds: 0.02)
        #expect(rig.engine.ownsClick(at: rig.time), "nobody presses this soon after landing")
        rig.rest(at: Spot(60, 40), seconds: 0.08)
        #expect(!rig.engine.ownsClick(at: rig.time), "a finger is down, so this is a press")
    }

    @Test func onlyAShortGestureCanLeaveAClickBehind() {
        var rig = Rig([.test("flick", 40, 20, 40, 40, .swipeUp), .left])
        rig.slide(from: Spot(60, 50), to: Spot(60, 35), seconds: 0.1)
        #expect(rig.fired.count == 1 && rig.engine.ownsClick(at: rig.time + 0.02), "macOS may take a flick for a tap")
        rig.wait(1)
        rig.slide(from: Spot(5, 60), to: Spot(5, 20), seconds: 0.8)
        #expect(rig.ended.count == 2 && !rig.engine.ownsClick(at: rig.time + 0.02), "after a real slide, a click comes from a mouse")
    }

    @Test func aTouchLeftToMacOSTakesItsClickWithIt() {
        var rig = Rig([.left])
        rig.slide(from: Spot(5, 60), to: Spot(5, 45), seconds: 0.2)
        rig.wait(0.1)
        rig.tap(Spot(60, 40))
        #expect(!rig.engine.ownsClick(at: rig.time + 0.01), "this click belongs to the tap in the middle, not to the slide before it")
    }

    @Test func aTapInProgressIsKnownToBePossible() {
        var rig = Rig([cell, .left])
        rig.rest(at: Spot(15, 5), seconds: 0.05)
        #expect(rig.engine.mayBeTap(at: rig.time) && !rig.engine.mayBeTap(at: rig.time + 0.4))
        rig.lift()
        #expect(!rig.engine.mayBeTap(at: rig.time))
        rig.rest(at: Spot(5, 60), seconds: 0.05)
        #expect(!rig.engine.mayBeTap(at: rig.time), "slides never wait for a click")
    }
}
