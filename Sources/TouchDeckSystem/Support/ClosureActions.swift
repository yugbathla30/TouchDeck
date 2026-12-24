import TouchDeckCore

/// Small actions written as closures.
@MainActor final class Command: CommandAction {
    private let body: @MainActor (ActionReference) async throws -> Feedback?
    init(_ body: @escaping @MainActor (ActionReference) async throws -> Feedback?) { self.body = body }
    func run(_ action: ActionReference) async throws -> Feedback? { try await body(action) }
}

@MainActor final class Step: StepAction {
    private let body: @MainActor (Int, ActionReference) throws -> Feedback?
    init(_ body: @escaping @MainActor (Int, ActionReference) throws -> Feedback?) { self.body = body }
    func step(_ direction: Int, _ action: ActionReference) throws -> Feedback? { try body(direction, action) }
}
