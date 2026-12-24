import AppKit
import TouchDeckCore

/// Ticks under the finger. Light ones come from AppKit. Firm ones drive the trackpad's motor
/// through the private framework, and fall back to AppKit where that does not answer.
@MainActor public final class Haptics: HapticPlaying {
    public var level: GestureSettings.Haptics = .light

    private var lastPulse = 0.0
    private var actuator: (device: UInt64, handle: MultitouchLibrary.Actuator)?
    /// A trackpad whose motor never opened, so it is not tried again on every tick.
    private var silent: UInt64?

    public init() {}

    public func play(_ pulse: HapticPulse) {
        guard level != .off else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Closer together, ticks blur into a buzz. Reaching an end may follow a step sooner.
        guard now - lastPulse >= (pulse == .detent ? 0.05 : 0.03) else { return }
        lastPulse = now
        if level == .firm, actuate(pulse) { return }
        let pattern: NSHapticFeedbackManager.FeedbackPattern = switch pulse {
        case .detent: .alignment
        case .confirm: .generic
        case .limit: .levelChange
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }

    private func actuate(_ pulse: HapticPulse) -> Bool {
        guard case .success(let library) = MultitouchLibrary.shared, let fire = library.actuate,
              let device = MultitouchProvider.hapticDeviceID, device != silent else { return false }
        // The motor's own waveforms: a light, a medium and a strong tap.
        let waveform: Int32 = switch pulse {
        case .detent: 4
        case .confirm: 5
        case .limit: 6
        }
        if let actuator, actuator.device == device, fire(actuator.handle, waveform, 0, 0, 0) == 0 { return true }
        // None yet, another trackpad, or one opened before sleep that no longer answers.
        close(library)
        guard let handle = library.createActuator?(device) else {
            silent = device
            return false
        }
        guard library.openActuator?(handle, 0) == 0 else {
            Unmanaged<AnyObject>.fromOpaque(handle).release()
            silent = device
            return false
        }
        actuator = (device, handle)
        return fire(handle, waveform, 0, 0, 0) == 0
    }

    private func close(_ library: MultitouchLibrary) {
        guard let handle = actuator?.handle else { return }
        actuator = nil
        _ = library.closeActuator?(handle)
        Unmanaged<AnyObject>.fromOpaque(handle).release()
    }
}
