import Foundation

@MainActor public protocol FeedbackPresenting: AnyObject {
    func show(_ feedback: Feedback)
}

public enum HapticPulse: Hashable, Sendable {
    /// A level passed a round number, or a step ran.
    case detent
    /// A level reached its lowest or highest point.
    case limit
    /// A tap, hold or swipe was accepted.
    case confirm
}

@MainActor public protocol HapticPlaying: AnyObject {
    func play(_ pulse: HapticPulse)
}

/// Turns gestures into actions. Knows nothing about particular actions: it looks them
/// up in the registry and treats them by style.
@MainActor public final class ActionRunner {
    private struct Slide {
        var session: GestureSession
        var action: ActionReference
        var implementation: ActionImplementation
        var level = 0.0
        var lower = 0.0
        var upper = 1.0
        var remainder = 0.0
        var failed = false
    }

    private let registry: ActionRegistry
    private weak var feedback: (any FeedbackPresenting)?
    private weak var haptics: (any HapticPlaying)?
    private var slide: Slide?

    /// Asked before an action marked `asksFirst`, or a shell command nobody approved.
    public var confirm: @MainActor (ActionDescriptor, ActionReference) async -> Bool = { _, _ in false }
    /// True when the action must be confirmed even though its descriptor does not ask.
    public var needsApproval: @MainActor (ActionReference) -> Bool = { _ in false }
    public var onMissingPermission: @MainActor (Permission, ActionDescriptor) -> Void = { _, _ in }

    /// Millimetres of slide that cover a level's full range at sensitivity 1.
    public static let fullRange = 70.0

    public init(registry: ActionRegistry, feedback: any FeedbackPresenting, haptics: any HapticPlaying) {
        self.registry = registry
        self.feedback = feedback
        self.haptics = haptics
    }

    public func handle(_ event: GestureEvent) {
        switch event {
        case .began(let session): if session.binding.trigger.isContinuous { beginSlide(session) }
        case .moved(let session, let motion): move(session, motion)
        case .fired(let session): run(session.binding.action)
        case .ended(let session), .cancelled(let session, _): endSlide(session)
        }
    }

    /// Runs a command outside a gesture: the Test button and the menu bar.
    public func run(_ action: ActionReference) {
        guard let descriptor = registry.descriptor(action.id), case .command(let command)? = registry.implementation(action.id) else {
            show(.problem("This gesture has no action."))
            return
        }
        guard isReady(action, descriptor) else { return }
        Task { @MainActor in
            if descriptor.asksFirst || needsApproval(action) {
                guard await confirm(descriptor, action) else { return }
            }
            do {
                let result = try await command.run(action)
                haptics?.play(.confirm)
                if let result { show(result) }
            } catch {
                show(.problem(Self.message(for: error)))
            }
        }
    }

    private func isReady(_ action: ActionReference, _ descriptor: ActionDescriptor) -> Bool {
        switch registry.availability(of: action) {
        case .available: return true
        case .needsPermission(let permission):
            onMissingPermission(permission, descriptor)
            return false
        case .unavailable(let why):
            show(.problem(why))
            return false
        }
    }

    private func beginSlide(_ session: GestureSession) {
        if let slide { endSlide(slide.session) }
        var action = session.binding.action
        // Scrolling is the one action that differs with the direction of the slide.
        if session.binding.trigger.axis == .horizontal { action.values["axis"] = .text("horizontal") }
        guard let descriptor = registry.descriptor(action.id), let implementation = registry.implementation(action.id) else { return }
        var new = Slide(session: session, action: action, implementation: implementation)
        new.failed = !isReady(action, descriptor)
        if !new.failed {
            do {
                switch implementation {
                case .level(let level):
                    guard let current = level.level(action), current.isFinite else { throw ActionProblem("\(descriptor.name) cannot be read right now.") }
                    let response = session.response.normalized()
                    // A level already outside the limits may come back, but not go further out.
                    new.level = min(1, max(0, current))
                    new.lower = min(response.minimum, new.level)
                    new.upper = max(response.maximum, new.level)
                case .scrub(let scrub): try scrub.begin(action, isFine: session.isFine)
                case .step: break
                case .command: new.failed = true
                }
            } catch {
                new.failed = true
                show(.problem(Self.message(for: error)))
            }
        }
        slide = new
    }

    private func move(_ session: GestureSession, _ motion: SlideMotion) {
        guard var current = slide, current.session.id == session.id, !current.failed else { return }
        let action = current.action
        do {
            switch current.implementation {
            case .level(let level):
                let before = current.level
                current.level = min(current.upper, max(current.lower, before + motion.travel / Self.fullRange))
                if current.level != before {
                    show(try level.setLevel(current.level, action))
                    pulse(from: before, to: current.level, lower: current.lower, upper: current.upper)
                }
            case .scrub(let scrub):
                if let result = try scrub.move(motion.travel, action) { show(result) }
            case .step(let step):
                let length = max(1, action.number("distance") ?? 9)
                // Slowing a step action down after a rest would only make it feel stuck.
                current.remainder += session.isFine ? motion.rawTravel * (session.response.isReversed ? -1 : 1) : motion.travel
                while abs(current.remainder) >= length {
                    let direction = current.remainder > 0 ? 1 : -1
                    current.remainder -= Double(direction) * length
                    let result = try step.step(direction, action)
                    haptics?.play(.detent)
                    if let result { show(result) }
                }
            case .command: break
            }
        } catch {
            current.failed = true
            show(.problem(Self.message(for: error)))
        }
        slide = current
    }

    /// A tick at every tenth, and a firmer one on arriving at either end.
    private func pulse(from a: Double, to b: Double, lower: Double, upper: Double) {
        if b <= lower || b >= upper {
            haptics?.play(.limit)
        } else if Int((a * 10).rounded(.down)) != Int((b * 10).rounded(.down)) {
            haptics?.play(.detent)
        }
    }

    private func endSlide(_ session: GestureSession) {
        guard let current = slide, current.session.id == session.id else { return }
        slide = nil
        if case .scrub(let scrub) = current.implementation, !current.failed { scrub.end(current.action) }
    }

    private func show(_ value: Feedback) { feedback?.show(value) }

    private static func message(for error: any Error) -> String {
        (error as? ActionProblem)?.message ?? "That did not work: \(error.localizedDescription)"
    }
}
