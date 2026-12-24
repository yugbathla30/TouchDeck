import Foundation

/// Turns a finger's millimetres into change: dead zone, speed curve, sensitivity, fine
/// mode and direction.
struct SlideShaper: Sendable {
    /// At this speed, in millimetres per second, every curve gives the same change as `even`.
    static let normalSpeed = 60.0
    /// How quickly the measured speed follows the finger, in seconds. Long enough to hide
    /// the sensor's jitter, short enough to feel immediate.
    private static let smoothing = 0.03

    private let curve: SlideResponse.Curve
    private let scale: Double
    private let isFine: Bool
    private let deadZone: Double
    /// Distance covered while still inside the dead zone. Nil once the finger has left it.
    private var held: Double?
    /// Smoothed, in millimetres per second.
    private(set) var speed = 0.0
    private var hasSpeed = false

    init(response: SlideResponse, isFine: Bool = false, fineRatio: Double = 1) {
        curve = response.curve
        scale = response.sensitivity * (isFine ? fineRatio : 1) * (response.isReversed ? -1 : 1)
        self.isFine = isFine
        deadZone = response.deadZone
        held = response.deadZone > 0 ? 0 : nil
    }

    /// The change for a finger that moved `raw` millimetres in `elapsed` seconds.
    mutating func move(_ raw: Double, over elapsed: TimeInterval) -> Double {
        let elapsed = max(elapsed, 0.001)
        let instant = abs(raw) / elapsed
        speed = hasSpeed ? speed + (instant - speed) * elapsed / (elapsed + Self.smoothing) : instant
        hasSpeed = true

        var usable = raw
        if let before = held {
            let total = before + raw
            guard abs(total) > deadZone else {
                held = total
                return 0
            }
            usable = total > 0 ? total - deadZone : total + deadZone
            held = nil
        }
        let gain = Self.gain(curve, at: speed)
        // Someone who rested first asked for precision: speed never takes it away again.
        return usable * scale * (isFine ? min(1, gain) : gain)
    }

    /// Rises smoothly from `slow` to `fast` and passes through 1 at `normalSpeed`.
    static func gain(_ curve: SlideResponse.Curve, at speed: Double) -> Double {
        let slow: Double, fast: Double
        switch curve {
        case .even: return 1
        case .gentle: (slow, fast) = (0.6, 1.6)
        case .strong: (slow, fast) = (0.35, 2.4)
        }
        let v = speed * speed
        let middle = normalSpeed * normalSpeed * (fast - 1) / (1 - slow)
        return slow + (fast - slow) * v / (v + middle)
    }
}
