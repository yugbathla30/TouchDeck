import AppKit
import CMultitouch
import IOKit
import os
import TouchDeckCore

/// Raw contacts for the whole Mac, from Apple's private MultitouchSupport framework.
///
/// Trackpads are started and stopped on the main thread, as every app known to use the
/// framework does. Frames arrive on a thread that belongs to the framework.
public final class MultitouchProvider: TrackpadInputProvider, @unchecked Sendable {
    public let source = InputSource.system

    /// Called on the main thread when trackpads have come or gone.
    public var devicesDidChange: (@MainActor ([TrackpadDevice]) -> Void)?
    /// Called on the main thread when frames stop for a reason other than a lift, such as sleep.
    public var didInterrupt: (@MainActor () -> Void)?
    /// Called on the main thread when frames arrive but no longer make sense.
    public var didFail: (@MainActor () -> Void)?

    // Everything below is only touched on the main thread. What the frame callback needs is in `FrameLink`.
    private var isWanted = false
    private var isAsleep = false
    private var isSwitchedOut = false
    /// Keeps the devices alive while frames may arrive.
    private var owner: AnyObject?
    private var pendingConnect: DispatchWorkItem?
    private var attempts = 0
    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    private var observers: [any NSObjectProtocol] = []

    /// After waking, a trackpad can take a while to answer or come back as a new device.
    private static let retries: [TimeInterval] = [0.5, 1, 2, 3, 5, 8, 12]

    public init() {}

    deinit { unwatch() }

    public var devices: [TrackpadDevice] { FrameLink.shared.devices }

    /// The trackpad a finger touched last, so haptics can answer on the same one.
    public static var touchedDeviceID: UInt64? { FrameLink.shared.touchedDeviceID }

    /// The trackpad in use if it has a motor, otherwise one that does.
    static var hapticDeviceID: UInt64? {
        let able = FrameLink.shared.devices.filter { $0.supportsHaptics && $0.id != 0 }
        return (able.first { $0.id == touchedDeviceID } ?? able.first)?.id
    }

    /// Throws `noTrackpad` when none is connected, and still starts by itself once one appears.
    public func start(_ handler: @escaping @Sendable (TouchFrame) -> Void) throws {
        try Self.onMain {
            _ = try MultitouchLibrary.shared.get()
            FrameLink.shared.setHandler(handler) { [weak self] in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.didFail?() } }
            }
            if !isWanted {
                isWanted = true
                watch()
                connect()
            }
            if devices.isEmpty { throw InputError.noTrackpad }
        }
    }

    public func stop() {
        Self.onMain {
            isWanted = false
            pendingConnect?.cancel()
            pendingConnect = nil
            unwatch()
            disconnect()
            FrameLink.shared.setHandler(nil) {}
        }
    }

    // MARK: Connecting

    /// Listens to every trackpad present now. The list is always made afresh, because a
    /// device object from before sleep can be dead.
    private func connect() {
        disconnect()
        guard isWanted, !isAsleep, !isSwitchedOut, case .success(let library) = MultitouchLibrary.shared else { return }
        let found = library.trackpads()
        owner = found?.owner
        let trackpads = found?.trackpads ?? []
        FrameLink.shared.connect(trackpads)
        for (device, _) in trackpads {
            library.register(device, frameCallback)
            if library.start(device, 0) != 0 {
                library.unregister(device, frameCallback)
                FrameLink.shared.disconnect(device)
            }
        }
        if devices.isEmpty, attempts > 0, attempts <= Self.retries.count {
            connect(after: Self.retries[attempts - 1])
            attempts += 1
        } else {
            attempts = 0
            report(devices)
        }
    }

    /// Waits for things to settle. A later request replaces an earlier one.
    private func connect(after delay: TimeInterval) {
        pendingConnect?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.connect() }
        pendingConnect = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Something happened after which a trackpad is expected, so keep trying for half a minute.
    private func reconnect(after delay: TimeInterval) {
        guard isWanted else { return }
        attempts = 1
        connect(after: delay)
        // The framework's list can lag behind IOKit, so look once more when it has settled.
        DispatchQueue.main.asyncAfter(deadline: .now() + delay + 3) { [weak self] in self?.verify() }
    }

    private func verify() {
        guard isWanted, !isAsleep, !isSwitchedOut, attempts == 0, case .success(let library) = MultitouchLibrary.shared else { return }
        if Set((library.trackpads()?.trackpads ?? []).map(\.info.id)) != Set(devices.map(\.id)) { connect() }
    }

    private func disconnect() {
        guard case .success(let library) = MultitouchLibrary.shared else { return }
        let old = FrameLink.shared.disconnectAll()
        for device in old {
            library.unregister(device, frameCallback)
            _ = library.stop(device)
        }
        // A last callback may still be on its way with one of these devices.
        if let owner {
            let keep = Kept(value: owner)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { withExtendedLifetime(keep) {} }
        }
        owner = nil
        if !old.isEmpty { MainActor.assumeIsolated { didInterrupt?() } }
    }

    private func report(_ devices: [TrackpadDevice]) { MainActor.assumeIsolated { devicesDidChange?(devices) } }

    // MARK: Watching the system

    private func watch() {
        guard port == nil else { return }
        port = IONotificationPortCreate(kIOMainPortDefault)
        if let port {
            IONotificationPortSetDispatchQueue(port, .main)
            for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
                var iterator: io_iterator_t = 0
                let result = IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), { context, iterator in
                    MultitouchProvider.drain(iterator)
                    guard let context else { return }
                    Unmanaged<MultitouchProvider>.fromOpaque(context).takeUnretainedValue().reconnect(after: 0.6)
                }, Unmanaged.passUnretained(self).toOpaque(), &iterator)
                guard result == KERN_SUCCESS else { continue }
                // Notices only arrive once the devices already there have been read.
                Self.drain(iterator)
                iterators.append(iterator)
            }
        }
        func observe(_ name: Notification.Name, _ body: @escaping @Sendable (MultitouchProvider) -> Void) {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                if let self { body(self) }
            })
        }
        observe(NSWorkspace.willSleepNotification) { me in
            me.isAsleep = true
            me.disconnect()
        }
        observe(NSWorkspace.didWakeNotification) { me in
            me.isAsleep = false
            me.reconnect(after: 1)
        }
        // Two logged-in users reading the trackpad at once break it for both.
        observe(NSWorkspace.sessionDidResignActiveNotification) { me in
            me.isSwitchedOut = true
            me.disconnect()
        }
        observe(NSWorkspace.sessionDidBecomeActiveNotification) { me in
            me.isSwitchedOut = false
            me.reconnect(after: 0.5)
        }
    }

    private func unwatch() {
        for observer in observers { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observers = []
        for iterator in iterators { IOObjectRelease(iterator) }
        iterators = []
        if let port { IONotificationPortDestroy(port) }
        port = nil
        isAsleep = false
        isSwitchedOut = false
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    private static func onMain<T>(_ body: () throws -> T) rethrows -> T {
        if Thread.isMainThread { return try body() }
        return try DispatchQueue.main.sync(execute: body)
    }
}

private struct Kept<Value>: @unchecked Sendable { let value: Value }

/// One pointer for registering and unregistering, which must match.
private let frameCallback: CMTFrameCallback = { device, contacts, count, stamp, _ in
    FrameLink.shared.receive(device, contacts, count, stamp)
}

/// What the frame callback needs. The framework's callback carries no context of ours, so
/// this lives as long as the process.
private final class FrameLink: Sendable {
    static let shared = FrameLink()

    private struct Source {
        var device: UnsafeMutableRawPointer
        var info: TrackpadDevice
        /// A finger already down when listening starts must lift before it counts.
        var waitsForLift = true
        /// Whether the device's timestamps are on the same clock as `systemUptime`.
        var sharesClock: Bool?
    }

    private struct State {
        var sources: [Source] = []
        /// The trackpad in use. Another one waits until this one is clear.
        var owner: UnsafeMutableRawPointer?
        var touched: UInt64?
        var wasEmpty = true
        /// Frames in a row that made no sense.
        var nonsense = 0
        var handler: (@Sendable (TouchFrame) -> Void)?
        var didFail: @Sendable () -> Void = {}
    }

    /// A quarter of a second of touching: too many for a glitch.
    private static let tooMuchNonsense = 30

    private let state = OSAllocatedUnfairLock(uncheckedState: State())

    var devices: [TrackpadDevice] { state.withLockUnchecked { $0.sources.map(\.info).sorted { $0.isBuiltIn && !$1.isBuiltIn } } }
    var touchedDeviceID: UInt64? { state.withLockUnchecked { $0.touched } }

    func setHandler(_ handler: (@Sendable (TouchFrame) -> Void)?, didFail: @escaping @Sendable () -> Void) {
        state.withLockUnchecked {
            $0.handler = handler
            $0.didFail = didFail
            $0.nonsense = 0
        }
    }

    func connect(_ trackpads: [(device: UnsafeMutableRawPointer, info: TrackpadDevice)]) {
        state.withLockUnchecked {
            $0.sources = trackpads.map { Source(device: $0.device, info: $0.info) }
            $0.owner = nil
            $0.wasEmpty = true
        }
    }

    func disconnect(_ device: UnsafeMutableRawPointer) { state.withLockUnchecked { $0.sources.removeAll { $0.device == device } } }

    /// Frames that still arrive from these devices are ignored from here on.
    func disconnectAll() -> [UnsafeMutableRawPointer] {
        state.withLockUnchecked { state in
            defer {
                state.sources = []
                state.owner = nil
                state.touched = nil
            }
            return state.sources.map(\.device)
        }
    }

    func receive(_ device: UnsafeMutableRawPointer?, _ contacts: UnsafePointer<CMTContact>?, _ count: Int32, _ stamp: Double) {
        let records = UnsafeBufferPointer(start: contacts, count: contacts == nil ? 0 : Int(min(32, max(0, count))))
        let delivery = state.withLockUnchecked { state -> ((@Sendable (TouchFrame) -> Void), TouchFrame)? in
            guard let handler = state.handler, let i = state.sources.firstIndex(where: { $0.device == device }) else { return nil }
            var touching = 0, landing = 0
            for record in records {
                guard Self.makesSense(record) else {
                    state.nonsense += 1
                    if state.nonsense == Self.tooMuchNonsense { state.didFail() }
                    return nil
                }
                if record.state == 3 { landing += 1 }
                if record.state == 3 || record.state == 4 { touching += 1 }
            }
            state.nonsense = 0
            if state.sources[i].waitsForLift {
                guard touching == landing else { return nil }
                state.sources[i].waitsForLift = false
            }
            if let owner = state.owner, owner != device {
                state.sources[i].waitsForLift = touching > 0
                return nil
            }
            state.owner = touching > 0 ? device : nil
            if touching > 0 { state.touched = state.sources[i].info.id }
            // Whatever the sensor says while nobody touches it, it is said once.
            if records.isEmpty, state.wasEmpty { return nil }
            state.wasEmpty = records.isEmpty

            let now = ProcessInfo.processInfo.systemUptime
            let sharesClock = state.sources[i].sharesClock ?? (abs(now - stamp) < 1)
            state.sources[i].sharesClock = sharesClock
            return (handler, TouchFrame(time: sharesClock ? stamp : now, contacts: records.map(Self.contact), surface: state.sources[i].info.surface))
        }
        if let (handler, frame) = delivery { handler(frame) }
    }

    /// If Apple ever changes the record, its fields hold something else. Better no gestures than wrong ones.
    private static func makesSense(_ record: CMTContact) -> Bool {
        let near: ClosedRange<Float> = -0.5...1.5
        return (0...7).contains(record.state) && near.contains(record.normalized.position.x) && near.contains(record.normalized.position.y)
    }

    private static func contact(_ record: CMTContact) -> Contact {
        let x = Double(record.normalized.position.x), y = Double(record.normalized.position.y)
        func clean(_ value: Float) -> Double { value.isFinite && value > 0 ? Double(value) : 0 }
        // The sensor counts y from the edge nearest you. TouchDeck counts from the keyboard.
        return Contact(id: Int(record.identifier), position: SurfacePoint(x: x, y: 1 - y), isTouching: record.state == 3 || record.state == 4,
                       majorAxis: clean(record.majorAxis), minorAxis: clean(record.minorAxis), pressure: clean(record.pressure))
    }
}
