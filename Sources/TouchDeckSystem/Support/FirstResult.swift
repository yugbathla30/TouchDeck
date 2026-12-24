import os

/// Resumes a waiting task once, with whichever answer comes first.
final class FirstResult<Value: Sendable>: Sendable {
    private let waiting: OSAllocatedUnfairLock<CheckedContinuation<Value, any Error>?>

    init(_ continuation: CheckedContinuation<Value, any Error>) {
        waiting = OSAllocatedUnfairLock(uncheckedState: continuation)
    }

    func finish(_ result: Result<Value, any Error>) {
        let continuation = waiting.withLock { waiting in
            defer { waiting = nil }
            return waiting
        }
        continuation?.resume(with: result)
    }
}
