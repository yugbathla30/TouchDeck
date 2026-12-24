import AudioToolbox
import CoreAudio
import Foundation
import os
import TouchDeckCore

/// What the current sound output is and what it lets apps change.
struct SoundOutput: Equatable, Sendable {
    var device: AudioObjectID
    var name: String
    /// Nil when the device has no volume an app can read, such as most HDMI displays.
    var level: Float?
    var canSetLevel: Bool
    var isMuted: Bool
    var canMute: Bool
}

/// Reads and writes the default sound output. All CoreAudio calls stay on one queue,
/// because Bluetooth devices can take their time. Everyone else sees a copy that the
/// system's own notices keep up to date.
final class OutputVolume: @unchecked Sendable {
    /// How a device is addressed: the balanced volume macOS offers for it, or its channels.
    private struct Controls {
        var device: AudioObjectID
        var volume: [AudioObjectPropertyAddress] = []
        var mute: [AudioObjectPropertyAddress] = []
        var canSetVolume = false
        var canSetMute = false
    }

    private let queue = DispatchQueue(label: "TouchDeck.sound", qos: .userInteractive)
    /// The outer level is nil until the first reading, the inner one when there is no output.
    private let shared = OSAllocatedUnfairLock<SoundOutput??>(initialState: nil)
    private var writer: LatestWriter<(AudioObjectID, Float)>!

    // Used only on `queue`.
    private var controls: Controls?
    private var watched: (device: AudioObjectID, block: AudioObjectPropertyListenerBlock)?

    init() {
        writer = LatestWriter("volume") { [weak self] device, level in
            guard let self else { return }
            queue.sync { self.write(level, to: device) }
        }
        queue.async { [self] in
            var address = Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue) { [weak self] _, _ in self?.reload() }
            reload()
        }
    }

    var current: SoundOutput? { shared.withLock { $0 ?? nil } }
    var isReady: Bool { shared.withLock { $0 != nil } }

    /// Waits for the first reading, or the next one. Used by the self-test.
    func refreshed() async -> SoundOutput? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                reload()
                continuation.resume(returning: current)
            }
        }
    }

    /// Whether any app is playing through the current output.
    func isInUse() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                let running = controls.flatMap { Self.get(UInt32.self, Self.address(kAudioDevicePropertyDeviceIsRunningSomewhere, scope: kAudioObjectPropertyScopeGlobal), on: $0.device) }
                continuation.resume(returning: running ?? 0 != 0)
            }
        }
    }

    func setLevel(_ level: Float, on device: AudioObjectID) {
        change(device) {
            $0.level = level
            if $0.canMute { $0.isMuted = level == 0 }
        }
        writer.submit((device, level))
    }

    func setMuted(_ muted: Bool, on device: AudioObjectID) {
        change(device) { $0.isMuted = muted }
        queue.async { [self] in
            guard let controls, controls.device == device else { return }
            for address in controls.mute { Self.set(UInt32(muted ? 1 : 0), address, on: device) }
            publish()
        }
    }

    /// Shows a change at once, before the device has confirmed it.
    private func change(_ device: AudioObjectID, _ body: @Sendable (inout SoundOutput) -> Void) {
        shared.withLock { shared in
            guard var output = shared ?? nil, output.device == device else { return }
            body(&output)
            shared = output
        }
    }

    // MARK: On the queue

    private func write(_ level: Float, to device: AudioObjectID) {
        guard let controls, controls.device == device, controls.canSetVolume else { return }
        for address in controls.volume { Self.set(level, address, on: device) }
        // The volume keys mute at the bottom and unmute on the way up. So do we.
        if controls.canSetMute {
            let silent: UInt32 = level == 0 ? 1 : 0
            for address in controls.mute where Self.get(UInt32.self, address, on: device) != silent { Self.set(silent, address, on: device) }
        }
    }

    private func reload() {
        let device = Self.get(AudioObjectID.self, Self.address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal),
                              on: AudioObjectID(kAudioObjectSystemObject)) ?? AudioObjectID(kAudioObjectUnknown)
        controls = device == kAudioObjectUnknown ? nil : Self.controls(of: device)
        watch(controls?.device)
        publish()
    }

    /// Changes made anywhere else: the volume keys, Control Center, a knob on the device.
    private static let levels: Set<AudioObjectPropertySelector> = [
        kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyVolumeDecibels, kAudioDevicePropertyMute, kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
    ]
    /// Changes to what the device offers.
    private static let layout: Set<AudioObjectPropertySelector> = [
        kAudioObjectPropertyControlList, kAudioDevicePropertyDataSource, kAudioDevicePropertyStreamConfiguration, kAudioDevicePropertyPreferredChannelsForStereo,
    ]

    private func watch(_ device: AudioObjectID?) {
        guard watched?.device != device else { return }
        var everything = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertySelectorWildcard, mScope: kAudioObjectPropertyScopeWildcard,
                                                    mElement: kAudioObjectPropertyElementWildcard)
        if let watched { AudioObjectRemovePropertyListenerBlock(watched.device, &everything, queue, watched.block) }
        watched = nil
        guard let device else { return }
        let block: AudioObjectPropertyListenerBlock = { [weak self] count, addresses in
            let changed = Set((0..<Int(count)).map { addresses[$0].mSelector })
            if !changed.isDisjoint(with: Self.layout) { self?.reload() } else if !changed.isDisjoint(with: Self.levels) { self?.publish() }
        }
        if AudioObjectAddPropertyListenerBlock(device, &everything, queue, block) == noErr { watched = (device, block) }
    }

    private func publish() {
        let new = controls.map { controls -> SoundOutput in
            let levels = controls.volume.compactMap { Self.get(Float32.self, $0, on: controls.device) }.filter(\.isFinite)
            let mutes = controls.mute.compactMap { Self.get(UInt32.self, $0, on: controls.device) }
            return SoundOutput(device: controls.device, name: Self.name(of: controls.device), level: levels.max().map { min(1, max(0, $0)) },
                               canSetLevel: controls.canSetVolume, isMuted: !mutes.isEmpty && mutes.allSatisfy { $0 != 0 }, canMute: controls.canSetMute)
        }
        shared.withLock { $0 = .some(new) }
    }

    private static func controls(of device: AudioObjectID) -> Controls {
        let main = kAudioObjectPropertyElementMain
        func usable(_ selector: AudioObjectPropertySelector, _ elements: [AudioObjectPropertyElement]) -> [AudioObjectPropertyAddress] {
            elements.map { address(selector, element: $0) }.filter { var a = $0; return AudioObjectHasProperty(device, &a) }
        }
        func settable(_ addresses: [AudioObjectPropertyAddress]) -> Bool {
            !addresses.isEmpty && addresses.allSatisfy {
                var a = $0, answer = DarwinBoolean(false)
                return AudioObjectIsPropertySettable(device, &a, &answer) == noErr && answer.boolValue
            }
        }
        var stereo = address(kAudioDevicePropertyPreferredChannelsForStereo), channels: [UInt32] = [1, 2]
        var size = UInt32(MemoryLayout<UInt32>.size * 2)
        if AudioObjectGetPropertyData(device, &stereo, 0, nil, &size, &channels) != noErr { channels = [1, 2] }

        var result = Controls(device: device)
        // First the volume macOS balances itself, then the device's own, then left and right.
        let choices = [usable(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, [main]),
                       usable(kAudioDevicePropertyVolumeScalar, [main]), usable(kAudioDevicePropertyVolumeScalar, channels)]
        result.volume = choices.first(where: settable) ?? choices.first { !$0.isEmpty } ?? []
        result.canSetVolume = settable(result.volume)
        let mutes = [usable(kAudioDevicePropertyMute, [main]), usable(kAudioDevicePropertyMute, channels)]
        result.mute = mutes.first(where: settable) ?? []
        result.canSetMute = !result.mute.isEmpty
        return result
    }

    private static func address(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput,
                                element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func get<T: BitwiseCopyable & ExpressibleByIntegerLiteral>(_ type: T.Type, _ address: AudioObjectPropertyAddress, on object: AudioObjectID) -> T? {
        var address = address, value: T = 0, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult private static func set<T: BitwiseCopyable>(_ value: T, _ address: AudioObjectPropertyAddress, on object: AudioObjectID) -> Bool {
        var address = address, value = value
        return AudioObjectSetPropertyData(object, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    private static func name(of device: AudioObjectID) -> String {
        var address = address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &name) == noErr, let name else { return "This sound output" }
        return name.takeRetainedValue() as String
    }
}
