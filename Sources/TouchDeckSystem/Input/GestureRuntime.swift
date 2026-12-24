import AppKit
import CoreGraphics
import os
import TouchDeckCore

/// From fingers to gestures: reads the trackpad, runs the engine, holds the pointer, and
/// hands finished events to the main thread. Nothing here wakes up while nobody touches the
/// trackpad, apart from one timer when a hold or a second tap is awaited.
@MainActor public final class GestureRuntime {
    public enum Status: Hashable, Sendable {
        case stopped, paused, noTrackpad
        case running(InputSource)
        /// With a sentence that says why.
        case failed(String)
    }

    public struct Statistics: Hashable, Sendable {
        public var framesSeen = 0
        /// Touches left to macOS, by reason.
        public var ignored: [TouchRejection: Int] = [:]
        /// How often each zone was used.
        public var gestures: [ZoneID: Int] = [:]
        /// From the sensor's time stamp until the action had run, in seconds.
        public var deliveries = 0
        public var totalDelay = 0.0
        public var longestDelay = 0.0
    }

    public var onEvents: @MainActor ([GestureEvent]) -> Void = { _ in }
    public var statusDidChange: @MainActor (Status) -> Void = { _ in }

    public private(set) var status = Status.stopped { didSet { if status != oldValue { statusDidChange(status) } } }

    /// Set while Accessibility is granted. The event tap itself exists only when a zone needs it.
    public var guardsClicks = false { didSet { if guardsClicks != oldValue { updateGuard() } } }

    private let system = MultitouchProvider()
    private let window = WindowTouchProvider()
    private let core = RuntimeCore()
    private var observer: (@MainActor (TouchFrame, TouchVerdict) -> Void)?
    private var zones: [Zone] = []
    /// Keeps macOS from slowing TouchDeck's timers while it has no window. The Mac may still sleep.
    private var activity: (any NSObjectProtocol)?

    public init() {
        core.deliverEvents = { [weak self] in self?.onEvents($0) }
        core.deliverFrame = { [weak self] in self?.observer?($0, $1) }
        system.devicesDidChange = { [weak self] devices in
            guard let self, status == .noTrackpad || status == .running(.system) else { return }
            status = devices.isEmpty ? .noTrackpad : .running(.system)
            updateGuard()
        }
        system.didInterrupt = { [core] in core.interrupt(.interrupted, isClear: true) }
        system.didFail = { [weak self] in
            guard let self, status == .running(.system) else { return }
            system.stop()
            startInWindow()
            updateGuard()
        }
    }

    // MARK: On and off

    public func start() {
        switch status {
        case .running, .noTrackpad: return
        case .stopped, .paused, .failed: break
        }
        if activity == nil { activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Reading trackpad gestures") }
        do {
            try system.start { [core] in core.receive($0) }
            status = .running(.system)
        } catch InputError.noTrackpad {
            // It starts by itself when one is connected.
            status = .noTrackpad
        } catch {
            startInWindow()
        }
        updateGuard()
    }

    /// What is left when macOS keeps the trackpad to itself.
    private func startInWindow() {
        do {
            try window.start { [core] in core.receive($0) }
            status = .running(.window)
        } catch {
            status = .failed("TouchDeck cannot read the trackpad on this version of macOS.")
        }
    }

    public func stop() { stop(as: .stopped) }

    /// Off for now. `start` picks up again.
    public func pause() { stop(as: .paused) }

    private func stop(as next: Status) {
        system.stop()
        window.stop()
        core.interrupt(.paused, isClear: true)
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        status = next
        updateGuard()
    }

    /// Applies from the next touch.
    public func configure(settings: GestureSettings, zones: [Zone]) {
        self.zones = zones.filter(\.isEnabled)
        core.configure(settings, zones)
        updateGuard()
    }

    private func updateGuard() {
        let wantsScrolling = zones.contains { $0.bindings.contains { $0.fingers > 1 } }
        let wantsClicks = zones.contains(where: \.usesStationaryGestures) && SystemTrackpad.tapToClick
        if guardsClicks, status == .running(.system), wantsClicks || wantsScrolling {
            core.clicks.install(includesScrolling: wantsScrolling)
        } else {
            core.clicks.remove()
        }
    }

    // MARK: Looking in

    /// Shows fingers live, at most 60 times a second. Pass nil when nobody is looking.
    public func observe(_ handler: (@MainActor (TouchFrame, TouchVerdict) -> Void)?) {
        observer = handler
        core.setObserved(handler != nil)
    }

    public var statistics: Statistics { core.statistics }

    /// Only of use while the status is `running(.window)`: put it where the pointer should rest
    /// while zones are tried. The rest of the key window is read as well.
    public var windowTouchView: NSView { window.view }

    public var devices: [TrackpadDevice] { status == .running(.window) ? window.devices : system.devices }

    /// The size of the trackpad in use, or of the built-in one.
    public var surface: SurfaceSize? {
        let devices = devices
        return (devices.first { $0.id == MultitouchProvider.touchedDeviceID } ?? devices.first)?.surface
    }
}

/// The part that runs on the trackpad's callback thread and the timer's queue. Everything
/// happens inside one lock, so that a hold begun by the timer can never overtake the lift
/// that ends it.
private final class RuntimeCore: @unchecked Sendable {
    private struct State {
        var engine = GestureEngine(settings: .default, zones: [])
        var holdsPointer = true
        /// Where the pointer was when the finger landed.
        var landing: CGPoint?
        var deadline: TimeInterval?
        /// While TouchDeck may be pressing keys itself, for a gesture.
        var ownKeys: ClosedRange<TimeInterval>?
        var statistics = GestureRuntime.Statistics()

        var isObserved = false
        var latest: (frame: TouchFrame, verdict: TouchVerdict)?
        var isDelivering = false
        var lastDelivery = 0.0
        var deliveries = 0
    }

    // Set once, before anything runs.
    var deliverEvents: @MainActor ([GestureEvent]) -> Void = { _ in }
    var deliverFrame: @MainActor (TouchFrame, TouchVerdict) -> Void = { _, _ in }

    private let state = OSAllocatedUnfairLock(uncheckedState: State())
    private let timer: any DispatchSourceTimer
    private(set) lazy var pointer = PointerHold { [weak self] in self?.interrupt(.interrupted, isClear: false) }
    private(set) lazy var clicks = ClickGuard { [weak self] in self?.ownsClick(at: $0) ?? false }

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    init() {
        timer = DispatchSource.makeTimerSource(flags: .strict, queue: DispatchQueue(label: "TouchDeck.gestures", qos: .userInteractive))
        timer.setEventHandler { [weak self] in self?.tick() }
        timer.schedule(deadline: .distantFuture)
        timer.activate()
        // Made here, so that two threads can never be the first to ask for them.
        _ = (pointer, clicks)
    }

    var statistics: GestureRuntime.Statistics { state.withLockUnchecked { $0.statistics } }

    func configure(_ settings: GestureSettings, _ zones: [Zone]) {
        state.withLockUnchecked {
            $0.engine.configure(settings: settings, zones: zones)
            $0.holdsPointer = settings.holdsPointer
        }
    }

    // MARK: Input

    func receive(_ frame: TouchFrame) {
        state.withLockUnchecked { state in
            state.statistics.framesSeen += 1
            let before = state.engine.verdict, ownKeys = state.ownKeys
            let events = state.engine.process(frame) { Self.context(ownKeys) }
            let after = state.engine.verdict
            if before != after {
                if case .considering = after, state.holdsPointer { state.landing = PointerHold.location }
                if case .ignored(let reason) = after { if case .ignored = before {} else { state.statistics.ignored[reason, default: 0] += 1 } }
            }
            finish(&state, events, frame)
            if case .active = after { pointer.keep() }
        }
    }

    private func tick() {
        state.withLockUnchecked { state in
            state.deadline = nil
            let ownKeys = state.ownKeys
            let events = state.engine.advance(to: Self.now) { Self.context(ownKeys) }
            finish(&state, events, nil)
        }
    }

    /// Calls off whatever is going on. `isClear` means no lift will be reported, because the
    /// trackpad itself has stopped.
    func interrupt(_ reason: TouchRejection, isClear: Bool) {
        state.withLockUnchecked { state in
            var events = state.engine.cancel(reason)
            let frame = TouchFrame(time: Self.now, contacts: [])
            if isClear { events += state.engine.process(frame) { TouchContext() } }
            finish(&state, events, isClear ? frame : nil)
        }
    }

    private func finish(_ state: inout State, _ events: [GestureEvent], _ frame: TouchFrame?) {
        for event in events {
            switch event {
            case .began(let session):
                state.statistics.gestures[session.zone, default: 0] += 1
                if session.binding.fingers > 1 {
                    clicks.claimScrolling()
                } else if state.holdsPointer {
                    pointer.begin(at: state.landing, detaches: session.binding.action.id != .scroll)
                }
            case .ended, .cancelled:
                pointer.end()
                clicks.releaseScrolling()
            case .fired(let session):
                // Everything else was counted when it began.
                if [.tap, .doubleTap].contains(session.binding.trigger) { state.statistics.gestures[session.zone, default: 0] += 1 }
                if session.binding.trigger.isStationary { clicks.dropClick() }
            case .moved: break
            }
        }
        if let span = state.engine.takeUnusedTap() { clicks.returnClick(from: span) }
        if !events.isEmpty {
            let now = Self.now
            let start = state.ownKeys.map { now - $0.upperBound < 1 ? $0.lowerBound : now } ?? now
            state.ownKeys = start...(now + 0.3)
            let stamp = frame?.time
            DispatchQueue.main.async { [self] in
                MainActor.assumeIsolated { deliverEvents(events) }
                guard let stamp else { return }
                let delay = Self.now - stamp
                self.state.withLockUnchecked {
                    $0.statistics.deliveries += 1
                    $0.statistics.totalDelay += delay
                    $0.statistics.longestDelay = max($0.statistics.longestDelay, delay)
                }
            }
        }
        let next = state.engine.nextDeadline
        if next != state.deadline {
            state.deadline = next
            timer.schedule(deadline: next.map { DispatchTime(uptimeNanoseconds: UInt64(max(0, $0) * 1e9)) } ?? .distantFuture, leeway: .milliseconds(1))
        }
        if state.isObserved, let frame = frame ?? state.latest?.frame { show(&state, frame) }
    }

    /// Keys and clicks as the hardware reported them. Neither needs a permission.
    private static func context(_ ownKeys: ClosedRange<TimeInterval>?) -> TouchContext {
        let hardware = CGEventSourceStateID.hidSystemState
        var sinceKey = CGEventSource.secondsSinceLastEventType(hardware, eventType: .keyDown)
        // A shortcut TouchDeck pressed for the last gesture must not make the next one wait.
        if let ownKeys, ownKeys.contains(now - sinceKey) { sinceKey = .infinity }
        let sinceClick = [CGEventType.leftMouseDown, .rightMouseDown, .otherMouseDown].map { CGEventSource.secondsSinceLastEventType(hardware, eventType: $0) }.min() ?? .infinity
        return TouchContext(modifiers: Modifiers(CGEventSource.flagsState(hardware)), sinceLastKey: sinceKey, sinceLastClick: sinceClick)
    }

    /// The click macOS makes from a tap can get here before the frame that reports the lift.
    /// While the finger may still be a tap it is worth waiting a frame or two for the answer.
    private func ownsClick(at time: TimeInterval) -> Bool {
        for _ in 0..<5 {
            let (isOurs, isOpen) = state.withLockUnchecked { ($0.engine.ownsClick(at: time), $0.engine.mayBeTap(at: time)) }
            if isOurs { return true }
            guard isOpen else { return false }
            usleep(4_000)
        }
        return false
    }

    // MARK: Live view

    func setObserved(_ isObserved: Bool) {
        state.withLockUnchecked {
            $0.isObserved = isObserved
            $0.latest = nil
        }
    }

    private func show(_ state: inout State, _ frame: TouchFrame) {
        state.latest = (frame, state.engine.verdict)
        guard !state.isDelivering else { return }
        state.isDelivering = true
        let wait = max(0, 1.0 / 60 - (Self.now - state.lastDelivery))
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in MainActor.assumeIsolated { deliverLatest() } }
    }

    @MainActor private func deliverLatest() {
        let (latest, number) = state.withLockUnchecked { state in
            state.isDelivering = false
            state.lastDelivery = Self.now
            state.deliveries += 1
            return (state.isObserved ? state.latest : nil, state.deliveries)
        }
        guard let latest else { return }
        deliverFrame(latest.frame, latest.verdict)
        guard latest.verdict != .idle, latest.frame.touching.isEmpty else { return }
        // What became of a tap is known after the lift. Show it for a moment, then clear.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [self] in
            let isCurrent = state.withLockUnchecked { $0.isObserved && $0.deliveries == number }
            if isCurrent { MainActor.assumeIsolated { deliverFrame(latest.frame, .idle) } }
        }
    }
}

private extension Modifiers {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskShift) { insert(.shift) }
        if flags.contains(.maskCommand) { insert(.command) }
        if flags.contains(.maskSecondaryFn) { insert(.function) }
    }
}
