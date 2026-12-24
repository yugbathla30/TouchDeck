import Foundation
import os

/// Writes the newest of a stream of values on a queue of its own. A slow device never
/// holds up the finger, and the last value always lands.
final class LatestWriter<Value: Sendable>: Sendable {
    private struct State {
        var pending: Value?
        var isBusy = false
    }

    private let state = OSAllocatedUnfairLock(initialState: State())
    private let queue: DispatchQueue
    private let interval: TimeInterval
    private let write: @Sendable (Value) -> Void

    init(_ label: String, interval: TimeInterval = 1.0 / 60, write: @escaping @Sendable (Value) -> Void) {
        queue = DispatchQueue(label: "TouchDeck.\(label)", qos: .userInteractive)
        self.interval = interval
        self.write = write
    }

    func submit(_ value: Value) {
        let starts = state.withLock { state in
            state.pending = value
            defer { state.isBusy = true }
            return !state.isBusy
        }
        if starts { queue.async { self.drain() } }
    }

    private func drain() {
        let next = state.withLock { state -> Value? in
            defer { state.pending = nil }
            if state.pending == nil { state.isBusy = false }
            return state.pending
        }
        guard let next else { return }
        write(next)
        queue.asyncAfter(deadline: .now() + interval) { self.drain() }
    }
}
