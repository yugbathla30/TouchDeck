import AppKit
import TouchDeckCore

/// Ticks under the finger, through AppKit. Driving the motor through the private framework
/// was tried on a MacBook Air: every call succeeded and nothing could be felt.
@MainActor public final class Haptics: HapticPlaying {
    public var level: GestureSettings.Haptics = .light

    private var lastPulse = 0.0

    public init() {}

    public func play(_ pulse: HapticPulse) {
        guard level != .off else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Closer together, ticks blur into a buzz. Reaching an end may follow a step sooner.
        guard now - lastPulse >= (pulse == .detent ? 0.05 : 0.03) else { return }
        lastPulse = now
        let pattern: NSHapticFeedbackManager.FeedbackPattern = switch pulse {
        case .detent: .alignment
        case .confirm: .generic
        case .limit: .levelChange
        }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
