import Foundation
import TouchDeckCore

/// Moves through a song or video as the finger moves. The position is read once, when the
/// slide begins; after that the target is kept here, so the display follows the finger and
/// the player catches up.
@MainActor final class SeekAction: ScrubAction {
    private final class Slide {
        let secondsPerMillimetre: Double
        /// Seconds the finger has asked for since the slide began.
        var offset = 0.0
        var player: (any MediaIntegration)?
        var state: MediaState?
        var start = 0.0
        var unsent: Double?
        var isSending = false
        var hasFailed = false
        /// Seconds per arrow key, for players that offer nothing better.
        var arrowStep: Double?

        init(secondsPerMillimetre: Double) { self.secondsPerMillimetre = secondsPerMillimetre }
    }

    /// The shortest time between two seeks: at most eight a second.
    private static let interval = 0.125
    private let router: MediaRouter
    private var slide: Slide?

    init(router: MediaRouter) { self.router = router }

    func begin(_ action: ActionReference, isFine: Bool) throws {
        let slide = Slide(secondsPerMillimetre: (action.number("secondsPerCentimetre") ?? 8) / 10)
        self.slide = slide
        // If the finger lifts before the player has answered, this still finishes the job.
        Task { await prepare(slide) }
    }

    func move(_ travel: Double, _ action: ActionReference) throws -> Feedback? {
        guard let slide, !slide.hasFailed else { return nil }
        slide.offset += travel * slide.secondsPerMillimetre
        return try follow(slide)
    }

    func end(_ action: ActionReference) {
        if let slide, !slide.hasFailed, let player = slide.player, let state = slide.state, let position = state.position {
            router.confirm(player, state, movedFrom: slide.start, to: position)
        }
        slide = nil
    }

    private func prepare(_ slide: Slide) async {
        do {
            switch await router.find() {
            case .player(let player, let state):
                if let position = state.position, state.canSeek, player.capabilities.contains(.seek) {
                    slide.player = player
                    slide.state = state
                    slide.start = position
                } else if let step = router.arrowStep(for: state) {
                    slide.arrowStep = step
                } else {
                    throw ActionProblem(MediaRouter.cannotMove(state))
                }
            case .needsPermission(let id):
                slide.hasFailed = true
                router.ask(for: id)
                return
            case .nothing:
                guard let step = router.arrowStep(for: nil) else { throw ActionProblem(router.nothingFound) }
                slide.arrowStep = step
            }
            if let feedback = try follow(slide) { router.present(feedback) }
        } catch {
            fail(slide, error)
        }
    }

    /// Turns the finger's movement so far into a position, or into arrow keys.
    private func follow(_ slide: Slide) throws -> Feedback? {
        if let step = slide.arrowStep {
            let presses = Int(slide.offset / step)
            guard presses != 0 else { return nil }
            slide.offset -= Double(presses) * step
            try router.pressArrows(max(-12, min(12, presses)))
            return .message(symbol: presses > 0 ? "goforward" : "gobackward", text: "Moving with the arrow keys")
        }
        guard slide.player != nil, var state = slide.state else { return nil }
        let target = min(max(0, slide.start + slide.offset), state.duration ?? .infinity)
        // Past either end the finger's extra movement is dropped, so turning back works at once.
        slide.offset = target - slide.start
        if target != (state.position ?? slide.start) {
            slide.unsent = target
            send(slide)
        }
        state.position = target
        slide.state = state
        return state.feedback
    }

    /// Sends the newest position, waits its turn, and goes on until nothing newer is left.
    /// The last position is therefore always sent.
    private func send(_ slide: Slide) {
        guard !slide.isSending, let player = slide.player else { return }
        slide.isSending = true
        Task {
            while let next = slide.unsent {
                slide.unsent = nil
                let began = ProcessInfo.processInfo.systemUptime
                do {
                    try await player.seek(to: next)
                } catch {
                    slide.unsent = nil
                    fail(slide, error)
                }
                let left = Self.interval - (ProcessInfo.processInfo.systemUptime - began)
                if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            }
            slide.isSending = false
        }
    }

    private func fail(_ slide: Slide, _ error: any Error) {
        guard !slide.hasFailed else { return }
        slide.hasFailed = true
        router.present(.problem((error as? ActionProblem)?.message ?? "\(slide.state?.source ?? "The player") did not answer."))
    }
}

/// Playback speed in quarters.
@MainActor final class SpeedAction: StepAction {
    private static let range = 0.25...4.0
    private let router: MediaRouter
    private var waiting = 0
    private var isWorking = false

    init(router: MediaRouter) { self.router = router }

    func step(_ direction: Int, _ action: ActionReference) throws -> Feedback? {
        waiting += direction
        guard !isWorking else { return nil }
        isWorking = true
        Task {
            do {
                let (player, state) = try await router.findSpeed()
                var speed = state.speed
                while waiting != 0 {
                    speed = min(Self.range.upperBound, max(Self.range.lowerBound, ((speed + Double(waiting) * 0.25) * 4).rounded() / 4))
                    waiting = 0
                    try await player.setSpeed(speed)
                    router.present(.message(symbol: "gauge.with.dots.needle.67percent", text: "\(speed.formatted(.number.precision(.fractionLength(0...2))))× speed"))
                }
            } catch {
                waiting = 0
                router.present(.problem((error as? ActionProblem)?.message ?? "The player did not answer."))
            }
            isWorking = false
        }
        return nil
    }
}
