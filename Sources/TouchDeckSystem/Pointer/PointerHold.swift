import AppKit
import CoreGraphics
import os

/// Keeps the pointer where it was while a zone is in use. Every call it makes is public and
/// needs no permission.
///
/// Detaching the pointer from the trackpad does the holding. Putting it back after a drift
/// covers a macOS that ignores a background app's request to detach, and gestures that need
/// the pointer attached. Whatever happens, the pointer is let go: at the lift, after a second
/// without frames, and when the app quits.
public final class PointerHold: @unchecked Sendable {
    private struct State {
        var anchor: CGPoint?
        var lastFrame = 0.0
        var lastCheck = 0.0
    }

    /// Called when frames stopped and the pointer was let go without a lift.
    private let didTimeOut: @Sendable () -> Void
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let queue = DispatchQueue(label: "TouchDeck.pointer", qos: .userInteractive)
    private let quitObserver: any NSObjectProtocol

    private static let patience = 1.0

    public init(didTimeOut: @escaping @Sendable () -> Void = {}) {
        self.didTimeOut = didTimeOut
        // Quitting through exit() skips the notice, and quitting any other way skips exit().
        atexit { CGAssociateMouseAndMouseCursorPosition(1) }
        quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(quitObserver)
        end()
    }

    public var isHolding: Bool { state.withLock { $0.anchor != nil } }

    public static var location: CGPoint? { CGEvent(source: nil)?.location }

    /// Holds the pointer at `point`, or where it is now. The finger moved it a little before
    /// the slide was recognised, so the place to go back to is where it was at the landing.
    ///
    /// Scroll events that TouchDeck sends do not arrive while the pointer is detached. Pass
    /// false for `detaches` then, and the pointer is only put back whenever it moves.
    public func begin(at point: CGPoint? = nil, detaches: Bool = true) {
        guard let current = Self.location else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let started = state.withLock { state -> Bool in
            guard state.anchor == nil else { return false }
            state = State(anchor: point ?? current, lastFrame: now, lastCheck: now)
            // Inside the lock, so an end on another thread cannot be overtaken.
            if detaches { CGAssociateMouseAndMouseCursorPosition(0) }
            Self.restore(point ?? current, from: current)
            return true
        }
        if started { watch(after: Self.patience) }
    }

    /// Call on every frame while a zone is in use.
    public func keep() {
        let now = ProcessInfo.processInfo.systemUptime
        state.withLock { state in
            guard let anchor = state.anchor else { return }
            state.lastFrame = now
            // As often as the display can show it.
            guard now - state.lastCheck >= 1.0 / 60, let current = Self.location else { return }
            state.lastCheck = now
            Self.restore(anchor, from: current)
        }
    }

    public func end() {
        state.withLock { state in
            guard let anchor = state.anchor else { return }
            if let current = Self.location { Self.restore(anchor, from: current) }
            state.anchor = nil
            // Last, because macOS holds back movement for a moment after a warp and this ends that too.
            CGAssociateMouseAndMouseCursorPosition(1)
        }
    }

    private static func restore(_ anchor: CGPoint, from current: CGPoint) {
        if abs(current.x - anchor.x) > 1 || abs(current.y - anchor.y) > 1 { CGWarpMouseCursorPosition(anchor) }
    }

    /// Runs only while the pointer is held.
    private func watch(after delay: TimeInterval) {
        queue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            let (isHolding, silence) = state.withLock { ($0.anchor != nil, ProcessInfo.processInfo.systemUptime - $0.lastFrame) }
            guard isHolding else { return }
            if silence >= Self.patience {
                end()
                didTimeOut()
            } else {
                watch(after: Self.patience - silence)
            }
        }
    }
}
