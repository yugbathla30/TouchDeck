import Foundation
import Testing
@testable import TouchDeckCore

@MainActor private final class Recorder: FeedbackPresenting, HapticPlaying, LevelAction, StepAction, ScrubAction, CommandAction {
    var shown: [Feedback] = []
    var pulses: [HapticPulse] = []
    var current: Double? = 0.5
    var steps: [Int] = []
    var scrubs: [String] = []
    var axes: [String?] = []
    var runs = 0
    var failure: ActionProblem?

    func show(_ feedback: Feedback) { shown.append(feedback) }
    func play(_ pulse: HapticPulse) { pulses.append(pulse) }
    func level(_ action: ActionReference) -> Double? { current }
    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback {
        if let failure { throw failure }
        current = value
        return .level(symbol: "x", title: "Level", value: value)
    }
    func step(_ direction: Int, _ action: ActionReference) throws -> Feedback? { steps.append(direction); return nil }
    func begin(_ action: ActionReference, isFine: Bool) throws {
        scrubs.append(isFine ? "begin fine" : "begin")
        axes.append(action.text("axis"))
    }
    func move(_ travel: Double, _ action: ActionReference) throws -> Feedback? { scrubs.append("move"); return nil }
    func end(_ action: ActionReference) { scrubs.append("end") }
    func run(_ action: ActionReference) async throws -> Feedback? {
        if let failure { throw failure }
        runs += 1
        return .message(symbol: "x", text: "Done")
    }
}

@MainActor @Suite struct ActionRunnerTests {
    private let recorder = Recorder()
    private let registry = ActionRegistry()

    private func runner(_ availability: @escaping @MainActor (ActionReference) -> ActionAvailability = { _ in .available }) throws -> ActionRunner {
        for (id, style, implementation) in [("level", ActionStyle.level, ActionImplementation.level(recorder)), ("step", .step, .step(recorder)),
                                            ("scrub", .scrub, .scrub(recorder)), ("command", .command, .command(recorder))] {
            try registry.register(ActionDescriptor(ActionID(rawValue: id), id, "Test.", symbol: "x", .system, style, asksFirst: false), implementation, availability: availability)
        }
        return ActionRunner(registry: registry, feedback: recorder, haptics: recorder)
    }

    private func session(_ id: String, _ trigger: GestureTrigger = .slideVertical, response: SlideResponse = .init(), fine: Bool = false, number: Int = 1) -> GestureSession {
        GestureSession(id: number, zone: "z", binding: .init(trigger, action: .init(ActionID(rawValue: id))), response: response, start: .init(x: 0, y: 0.5), isFine: fine)
    }

    private func motion(_ mm: Double) -> SlideMotion { SlideMotion(travel: mm, rawTravel: mm, speed: 40, position: .init(x: 0, y: 0.5)) }

    /// Lets the runner's task finish.
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func fullRangeIsOneSlide() throws {
        let runner = try runner()
        recorder.current = 0
        let s = session("level")
        runner.handle(.began(s))
        runner.handle(.moved(s, motion(ActionRunner.fullRange / 2)))
        #expect(abs((recorder.current ?? 0) - 0.5) < 1e-9)
        runner.handle(.moved(s, motion(ActionRunner.fullRange * 3)))
        #expect(recorder.current == 1 && recorder.pulses.last == .limit)
    }

    @Test func limitsHoldButNeverPullALevelIn() throws {
        let runner = try runner()
        recorder.current = 0.1
        let s = session("level", response: .init(minimum: 0.3, maximum: 0.8))
        runner.handle(.began(s))
        #expect(recorder.current == 0.1, "starting a slide must not change anything")
        runner.handle(.moved(s, motion(-30)))
        #expect(recorder.current == 0.1)
        runner.handle(.moved(s, motion(500)))
        #expect(recorder.current == 0.8)
    }

    @Test func ticksOncePerTenth() throws {
        let runner = try runner()
        recorder.current = 0.42
        let s = session("level")
        runner.handle(.began(s))
        for _ in 0..<40 { runner.handle(.moved(s, motion(0.5))) }
        // 0.42 rises to about 0.706, passing 0.5, 0.6 and 0.7.
        #expect(recorder.pulses == [.detent, .detent, .detent])
    }

    @Test func unreadableLevelExplainsItself() throws {
        let runner = try runner()
        recorder.current = nil
        let s = session("level")
        runner.handle(.began(s))
        runner.handle(.moved(s, motion(20)))
        #expect(recorder.shown == [.problem("level cannot be read right now.")])
    }

    @Test func failureStopsTheSlideAfterOneMessage() throws {
        let runner = try runner()
        recorder.failure = ActionProblem("Nope.")
        let s = session("level")
        runner.handle(.began(s))
        runner.handle(.moved(s, motion(10)))
        runner.handle(.moved(s, motion(10)))
        #expect(recorder.shown == [.problem("Nope.")])
    }

    @Test func stepsKeepTheRemainder() throws {
        let runner = try runner()
        let s = session("step")
        runner.handle(.began(s))
        for _ in 0..<5 { runner.handle(.moved(s, motion(4))) }
        #expect(recorder.steps == [1, 1])
        runner.handle(.moved(s, motion(-20)))
        #expect(recorder.steps == [1, 1, -1, -1])
    }

    @Test func restingFirstDoesNotSlowStepsDown() throws {
        let runner = try runner()
        let s = session("step", response: .init(isReversed: true), fine: true)
        runner.handle(.began(s))
        runner.handle(.moved(s, SlideMotion(travel: 2.5, rawTravel: 10, speed: 40, position: .init(x: 0, y: 0.5))))
        #expect(recorder.steps == [-1])
    }

    @Test func horizontalSlidesTellScrubActions() throws {
        let runner = try runner()
        runner.handle(.began(session("scrub", .slideHorizontal)))
        runner.handle(.ended(session("scrub", .slideHorizontal)))
        #expect(recorder.axes == ["horizontal"])
    }

    @Test func scrubsAlwaysEnd() throws {
        let runner = try runner()
        let s = session("scrub", fine: true)
        runner.handle(.began(s))
        runner.handle(.moved(s, motion(4)))
        runner.handle(.cancelled(s, .tooManyFingers))
        #expect(recorder.scrubs == ["begin fine", "move", "end"])
        runner.handle(.ended(s))
        #expect(recorder.scrubs.count == 3, "a slide ends once")
    }

    @Test func aNewSlideEndsAForgottenOne() throws {
        let runner = try runner()
        runner.handle(.began(session("scrub", number: 1)))
        runner.handle(.began(session("scrub", number: 2)))
        #expect(recorder.scrubs == ["begin", "end", "begin"])
    }

    @Test func commandsRunOnceAndReport() async throws {
        let runner = try runner()
        runner.handle(.fired(session("command", .tap)))
        await settle()
        #expect(recorder.runs == 1 && recorder.pulses == [.confirm] && recorder.shown == [.message(symbol: "x", text: "Done")])
    }

    @Test func missingPermissionIsReportedAndNothingRuns() async throws {
        let runner = try runner { _ in .needsPermission(.accessibility) }
        var asked: [Permission] = []
        runner.onMissingPermission = { permission, _ in asked.append(permission) }
        runner.handle(.fired(session("command", .tap)))
        runner.handle(.began(session("level")))
        await settle()
        #expect(asked == [.accessibility, .accessibility] && recorder.runs == 0 && recorder.current == 0.5)
    }

    @Test func unapprovedActionsAskFirst() async throws {
        let runner = try runner()
        runner.needsApproval = { _ in true }
        runner.confirm = { _, _ in false }
        runner.handle(.fired(session("command", .tap)))
        await settle()
        #expect(recorder.runs == 0)
        runner.confirm = { _, _ in true }
        runner.handle(.fired(session("command", .tap)))
        await settle()
        #expect(recorder.runs == 1)
    }

    @Test func registryRefusesDuplicatesAndMismatches() throws {
        _ = try runner()
        let again = ActionDescriptor("level", "level", "Test.", symbol: "x", .system, .level)
        #expect(throws: ActionRegistry.RegistrationError.duplicate("level")) { try registry.register(again, .level(recorder)) }
        let wrong = ActionDescriptor("new", "new", "Test.", symbol: "x", .system, .command)
        #expect(throws: ActionRegistry.RegistrationError.styleMismatch("new")) { try registry.register(wrong, .level(recorder)) }
        #expect(registry.descriptors(accepting: .tap).map(\.id) == ["command"])
        if case .unavailable = registry.availability(of: .init("missing")) {} else { Issue.record("unknown actions must be unavailable") }
    }
}
