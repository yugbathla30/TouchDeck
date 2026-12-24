import Foundation

/// Runs once.
@MainActor public protocol CommandAction: AnyObject {
    func run(_ action: ActionReference) async throws -> Feedback?
}

/// A 0 to 1 level that follows the finger.
@MainActor public protocol LevelAction: AnyObject {
    /// The current level, or nil when it cannot be read.
    func level(_ action: ActionReference) -> Double?
    /// Sets the level and reports what to show. Called up to 120 times a second.
    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback
}

/// Relative movement: seeking, scrolling, zooming.
@MainActor public protocol ScrubAction: AnyObject {
    func begin(_ action: ActionReference, isFine: Bool) throws
    /// `travel` is in millimetres, positive up or right.
    func move(_ travel: Double, _ action: ActionReference) throws -> Feedback?
    func end(_ action: ActionReference)
}

/// One step in either direction: undo and redo, previous and next tab.
@MainActor public protocol StepAction: AnyObject {
    /// `direction` is +1 for up or right, -1 for down or left.
    func step(_ direction: Int, _ action: ActionReference) throws -> Feedback?
}

public enum ActionImplementation {
    case command(any CommandAction)
    case level(any LevelAction)
    case scrub(any ScrubAction)
    case step(any StepAction)

    public var style: ActionStyle {
        switch self {
        case .command: .command
        case .level: .level
        case .scrub: .scrub
        case .step: .step
        }
    }
}

/// Every action the app knows, with the code that runs it. Gesture code never names
/// an action; it only passes references here.
@MainActor public final class ActionRegistry {
    private struct Entry {
        var descriptor: ActionDescriptor
        var implementation: ActionImplementation
        var availability: @MainActor (ActionReference) -> ActionAvailability
    }

    private var entries: [ActionID: Entry] = [:]
    private var order: [ActionID] = []

    public init() {}

    public enum RegistrationError: Error, Equatable {
        case duplicate(ActionID)
        case styleMismatch(ActionID)
    }

    public func register(_ descriptor: ActionDescriptor, _ implementation: ActionImplementation,
                         availability: @escaping @MainActor (ActionReference) -> ActionAvailability = { _ in .available }) throws {
        guard entries[descriptor.id] == nil else { throw RegistrationError.duplicate(descriptor.id) }
        guard descriptor.style == implementation.style else { throw RegistrationError.styleMismatch(descriptor.id) }
        entries[descriptor.id] = Entry(descriptor: descriptor, implementation: implementation, availability: availability)
        order.append(descriptor.id)
    }

    public var descriptors: [ActionDescriptor] { order.compactMap { entries[$0]?.descriptor } }
    public func descriptor(_ id: ActionID) -> ActionDescriptor? { entries[id]?.descriptor }
    public func implementation(_ id: ActionID) -> ActionImplementation? { entries[id]?.implementation }

    public func availability(of action: ActionReference) -> ActionAvailability {
        guard let entry = entries[action.id] else { return .unavailable("This version of TouchDeck does not have the action “\(action.id)”.") }
        return entry.availability(action)
    }

    public func descriptors(accepting trigger: GestureTrigger) -> [ActionDescriptor] {
        descriptors.filter { $0.style.accepts(trigger) }
    }
}
