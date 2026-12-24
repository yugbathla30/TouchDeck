import Foundation
import Testing
@testable import TouchDeckCore

/// Replays touches recorded on a real MacBook Air (M4, macOS 26.6.2) by the trackpad test.
@Suite struct RecordedTouchTests {
    struct Outcome { var story: [String] = []; var verdicts: [String] = []; var travel = 0.0 }

    static func replay(_ step: Int, zones: [Zone] = Defaults.configuration.everywhere, settings: GestureSettings = .default) throws -> Outcome {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/macbook-air-m4.json")
        let steps = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]])
        let frames = try #require(steps.first { $0["step"] as? Int == step }?["frames"] as? [[Any]])
        func number(_ value: Any) -> Double { (value as? NSNumber)?.doubleValue ?? 0 }
        var engine = GestureEngine(settings: settings, zones: zones)
        var outcome = Outcome()
        func note(_ events: [GestureEvent]) {
            for event in events {
                let word: String
                switch event {
                case .began(let s): word = "began \(s.zone)"
                case .moved(_, let m): word = "moved"; outcome.travel += abs(m.rawTravel)
                case .fired(let s): word = "fired \(s.zone)"
                case .ended: word = "ended"
                case .cancelled(_, let why): word = "cancelled \(why.rawValue)"
                }
                if word != "moved" || outcome.story.last != "moved" { outcome.story.append(word) }
            }
        }
        for frame in frames {
            let time = number(frame[0])
            while let next = engine.nextDeadline, next <= time { note(engine.advance(to: next) { TouchContext() }) }
            let contacts = frame.dropFirst().compactMap { $0 as? [Any] }.map {
                Contact(id: Int(number($0[0])), position: SurfacePoint(x: number($0[2]), y: number($0[3])), isTouching: number($0[1]) == 1, majorAxis: number($0[4]), minorAxis: number($0[5]))
            }
            note(engine.process(TouchFrame(time: time, contacts: contacts, surface: SurfaceSize(width: 142.67, height: 85.09))) { TouchContext() })
            let verdict = "\(engine.verdict)"
            if outcome.verdicts.last != verdict { outcome.verdicts.append(verdict) }
        }
        return outcome
    }

    /// Whoever recorded these started most slides in a corner, which belongs to the bottom edge.
    @Test(arguments: [(1, ZoneID.leftEdge), (2, .rightEdge), (3, .leftEdge), (4, .rightEdge)]) func slidesFromTheCornerReachTheirEdge(_ step: Int, _ edge: ZoneID) throws {
        let outcome = try Self.replay(step)
        #expect(outcome.story.contains("began \(edge)"))
        #expect(!outcome.story.contains("began edge.bottom"))
        #expect(!outcome.story.contains { $0.hasPrefix("cancelled") })
        #expect(outcome.travel > 80)
    }

    @Test func slidesAlongTheBottomScrub() throws {
        let outcome = try Self.replay(6)
        #expect(outcome.story.filter { $0.hasPrefix("began") } == ["began edge.bottom", "began edge.bottom"])
        #expect(outcome.travel > 200)
    }

    /// Along the top while the strip is off, two-finger scrolling, and a force click in the middle.
    @Test(arguments: [5, 8, 9]) func everythingElseIsLeftToMacOS(_ step: Int) throws { #expect(try Self.replay(step).story.isEmpty) }

    @Test func aSetupFromVersionOneGetsTheMeasuredLimits() throws {
        var old = Defaults.configuration
        old.version = 1
        old.gestures.palmWidth = 10
        old.gestures.tapMaxDuration = 0.24
        old.gestures.palmLength = 25
        let now = old.normalized().gestures
        #expect(now.palmWidth == 11 && now.tapMaxDuration == 0.35 && now.palmLength == 25)
        #expect(try JSONDecoder().decode([GestureSettings.Haptics].self, from: Data(#"["firm","off"]"#.utf8)) == [.light, .off])
    }
}
