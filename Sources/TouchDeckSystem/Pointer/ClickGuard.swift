import CoreGraphics
import Foundation
import os
import TouchDeckCore

/// Keeps the click macOS makes from a tap, and the scrolling it makes from several fingers,
/// away from the app in front when TouchDeck used that tap or gesture. Needs Accessibility.
///
/// An event tap sits in the path of every click on the Mac. So this one exists only while a
/// zone needs it, answers on a thread of its own, never asks for keyboard events, and leaves
/// as soon as macOS takes access away: a tap without access can hold up all input.
public final class ClickGuard: @unchecked Sendable {
    private struct State {
        var tap: CFMachPort?
        var loop: CFRunLoop?
        var includesScrolling = false
        /// Buttons whose press was kept back, so that their release is too.
        var buttons = Set<Int64>()
        /// The last click kept back, in case the app gets it after all, and when it arrived.
        var held: [CGEvent] = []
        var heldSince = 0.0
        var scroll = ScrollClaim()
        var timeouts: [TimeInterval] = []
        var watchdog: (any DispatchSourceTimer)?
    }

    private let owns: @Sendable (TimeInterval) -> Bool
    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let queue = DispatchQueue(label: "TouchDeck.clicks", qos: .userInitiated)
    private var accessObserver: (any NSObjectProtocol)?
    private static let mark: Int64 = 0x5444636C69636B

    /// `owns` tells whether a click arriving now came from a tap TouchDeck used. It is called
    /// on the guard's own thread and may take a few milliseconds.
    public init(owns: @escaping @Sendable (TimeInterval) -> Bool) {
        self.owns = owns
        // macOS posts this when any app's access changes, sometimes before the change is in force.
        accessObserver = DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: nil) { [weak self] _ in
            guard let self else { return }
            for delay in [0, 0.3, 1, 2.5] { queue.asyncAfter(deadline: .now() + delay) { [weak self] in self?.leaveWithoutAccess() } }
        }
    }

    deinit {
        if let accessObserver { DistributedNotificationCenter.default().removeObserver(accessObserver) }
        remove()
    }

    public var isInstalled: Bool { state.withLockUnchecked { $0.tap != nil } }

    /// Returns false when macOS refuses, which means Accessibility is not granted.
    @discardableResult public func install(includesScrolling: Bool = false) -> Bool {
        let current = state.withLockUnchecked { ($0.tap != nil, $0.includesScrolling) }
        if current == (true, includesScrolling) { return true }
        remove()
        var types: [CGEventType] = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .otherMouseDown, .otherMouseUp]
        if includesScrolling { types.append(.scrollWheel) }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: types.reduce(0) { $0 | 1 << CGEventMask($1.rawValue) },
                                          callback: { _, type, event, context in
            guard let context else { return Unmanaged.passUnretained(event) }
            let isHidden = Unmanaged<ClickGuard>.fromOpaque(context).takeUnretainedValue().hides(type, event)
            return isHidden ? nil : Unmanaged.passUnretained(event)
        }, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, tap, 0) else { return false }

        let watchdog = DispatchSource.makeTimerSource(queue: queue)
        // macOS announces changes of access; this is only for an announcement that never came.
        watchdog.schedule(deadline: .now() + 60, repeating: 60, leeway: .seconds(10))
        watchdog.setEventHandler { [weak self] in self?.leaveWithoutAccess() }
        watchdog.activate()
        state.withLockUnchecked {
            $0 = State()
            $0.tap = tap
            $0.includesScrolling = includesScrolling
            $0.watchdog = watchdog
        }
        let parts = Parts(tap: tap, source: source)
        let thread = Thread { [weak self] in
            let loop = CFRunLoopGetCurrent()
            CFRunLoopAddSource(loop, parts.source, .commonModes)
            // Removed again before this thread got to run.
            guard self?.adopt(loop, for: parts.tap) == true else { return }
            CGEvent.tapEnable(tap: parts.tap, enable: true)
            CFRunLoopRun()
        }
        thread.name = "TouchDeck clicks"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    public func remove() {
        let old = state.withLockUnchecked { state in
            defer { state = State() }
            return state
        }
        old.watchdog?.cancel()
        if let tap = old.tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let loop = old.loop { CFRunLoopStop(loop) }
    }

    // MARK: What the gesture engine decided

    /// A gesture with several fingers is in progress.
    public func claimScrolling() { state.withLockUnchecked { $0.scroll.begin() } }
    public func releaseScrolling() { state.withLockUnchecked { $0.scroll.end() } }

    /// The tap did something, so its click is not needed any more.
    public func dropClick() { state.withLockUnchecked { $0.held = [] } }

    /// Nothing came of a tap: the app gets the click macOS made from it in this span, a moment
    /// late instead of never.
    public func returnClick(from span: ClosedRange<TimeInterval>) {
        let events = state.withLockUnchecked { state -> [CGEvent] in
            defer { state.held = [] }
            guard span.contains(state.heldSince) else { return [] }
            // A release still to come belongs to the press that is now on its way.
            state.buttons = []
            return state.held
        }
        for event in events {
            event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
            event.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
            event.post(tap: .cgSessionEventTap)
        }
    }

    // MARK: On the tap's thread

    private func hides(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .leftMouseDown, .rightMouseDown, .otherMouseDown:
            let now = ProcessInfo.processInfo.systemUptime
            guard event.getIntegerValueField(.eventSourceUserData) != Self.mark, owns(now) else { return false }
            let button = event.getIntegerValueField(.mouseEventButtonNumber), copy = event.copy()
            state.withLockUnchecked {
                $0.buttons.insert(button)
                $0.held = copy.map { [$0] } ?? []
                $0.heldSince = now
            }
            return true
        case .leftMouseUp, .rightMouseUp, .otherMouseUp:
            guard event.getIntegerValueField(.eventSourceUserData) != Self.mark else { return false }
            let button = event.getIntegerValueField(.mouseEventButtonNumber), copy = event.copy()
            return state.withLockUnchecked {
                guard $0.buttons.remove(button) != nil else { return false }
                if let copy, !$0.held.isEmpty { $0.held.append(copy) }
                return true
            }
        case .scrollWheel:
            let phase = ScrollClaim.Phase(scroll: event.getIntegerValueField(.scrollWheelEventScrollPhase))
            let momentum = ScrollClaim.Phase(momentum: event.getIntegerValueField(.scrollWheelEventMomentumPhase))
            return state.withLockUnchecked { $0.scroll.hides(phase, momentum: momentum) }
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            queue.async { [weak self] in self?.resume() }
            return false
        default:
            return false
        }
    }

    private func adopt(_ loop: CFRunLoop?, for tap: CFMachPort) -> Bool {
        state.withLockUnchecked {
            guard $0.tap === tap else { return false }
            $0.loop = loop
            return true
        }
    }

    // MARK: Keeping out of the way

    /// macOS switched the tap off for answering too slowly. Back on, unless access has gone or
    /// it keeps happening, in which case clicks matter more than the guard does.
    private func resume() {
        let now = ProcessInfo.processInfo.systemUptime
        let (tap, count) = state.withLockUnchecked { state in
            state.buttons = []
            state.held = []
            state.timeouts = state.timeouts.filter { now - $0 < 10 } + [now]
            return (state.tap, state.timeouts.count)
        }
        guard let tap else { return }
        if count <= 3, AccessibilityAccess.current() != .none { CGEvent.tapEnable(tap: tap, enable: true) } else { remove() }
    }

    private func leaveWithoutAccess() {
        if isInstalled, AccessibilityAccess.current() == .none { remove() }
    }
}

/// Core Foundation objects on their way to the tap's thread.
private struct Parts: @unchecked Sendable {
    let tap: CFMachPort
    let source: CFRunLoopSource
}

private extension ScrollClaim.Phase {
    /// `CGScrollPhase`
    init(scroll value: Int64) {
        switch value {
        case 1: self = .began
        case 2: self = .changed
        case 4: self = .ended
        case 8: self = .cancelled
        case 128: self = .mayBegin
        default: self = .none
        }
    }

    /// `CGMomentumScrollPhase`
    init(momentum value: Int64) {
        switch value {
        case 1: self = .began
        case 2: self = .changed
        case 3: self = .ended
        default: self = .none
        }
    }
}
