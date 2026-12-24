import CoreAudio
import TouchDeckCore

/// Volume and mute, with the feedback for both.
@MainActor final class VolumeAction: LevelAction {
    let output: OutputVolume
    /// The device a slide began on. If another one takes over, the slide stops instead
    /// of carrying one device's volume over to the next.
    private var slideDevice: AudioObjectID?
    /// The level to come back to on devices that cannot mute.
    private var levelBeforeMute: [AudioObjectID: Float] = [:]

    init(output: OutputVolume) { self.output = output }

    var levelAvailability: ActionAvailability {
        guard output.isReady else { return .available }
        guard let sound = output.current else { return .unavailable("macOS reports no sound output.") }
        return sound.canSetLevel ? .available : .unavailable("“\(sound.name)” has no volume that apps can change. Use the buttons on the device.")
    }

    var muteAvailability: ActionAvailability {
        guard output.isReady else { return .available }
        guard let sound = output.current else { return .unavailable("macOS reports no sound output.") }
        return sound.canMute || sound.canSetLevel ? .available : .unavailable("“\(sound.name)” cannot be muted by apps. Use the buttons on the device.")
    }

    func level(_ action: ActionReference) -> Double? {
        guard let sound = output.current, sound.canSetLevel else { return nil }
        slideDevice = sound.device
        return sound.level.map(Double.init)
    }

    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback {
        guard let sound = output.current, sound.device == slideDevice else {
            throw ActionProblem("The sound output changed. Lift your finger and slide again.")
        }
        return try set(value)
    }

    func set(_ value: Double) throws -> Feedback {
        guard let sound = output.current else { throw ActionProblem("macOS reports no sound output.") }
        guard sound.canSetLevel else { throw ActionProblem("“\(sound.name)” has no volume that apps can change.") }
        let value = min(1, max(0, value))
        output.setLevel(Float(value), on: sound.device)
        return Self.feedback(value, muted: value == 0)
    }

    func toggleMute() throws -> Feedback {
        guard let sound = output.current else { throw ActionProblem("macOS reports no sound output.") }
        let level = sound.level.map(Double.init) ?? 1
        if sound.canMute {
            output.setMuted(!sound.isMuted, on: sound.device)
            return Self.feedback(level, muted: !sound.isMuted)
        }
        guard sound.canSetLevel, let now = sound.level else { throw ActionProblem("“\(sound.name)” cannot be muted by apps.") }
        if now > 0 {
            levelBeforeMute[sound.device] = now
            output.setLevel(0, on: sound.device)
            return Self.feedback(Double(now), muted: true)
        }
        let back = levelBeforeMute[sound.device] ?? 0.3
        output.setLevel(back, on: sound.device)
        return Self.feedback(Double(back), muted: false)
    }

    private static func feedback(_ value: Double, muted: Bool) -> Feedback {
        let symbol = muted ? "speaker.slash.fill" : value < 0.34 ? "speaker.wave.1.fill" : value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        return .level(symbol: symbol, title: "Volume", value: value, detail: muted ? "Muted" : nil)
    }
}
