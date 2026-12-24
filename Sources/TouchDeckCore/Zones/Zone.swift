import Foundation

public typealias ZoneID = String

/// Keys that may be held while touching.
public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let control = Modifiers(rawValue: 1 << 0)
    public static let option = Modifiers(rawValue: 1 << 1)
    public static let shift = Modifiers(rawValue: 1 << 2)
    public static let command = Modifiers(rawValue: 1 << 3)
    public static let function = Modifiers(rawValue: 1 << 4)

    public init(from decoder: any Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(Int.self)
    }
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }

    /// In the order macOS writes them.
    public var symbols: String {
        var s = ""
        if contains(.function) { s += "fn " }
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// What a finger does inside a zone.
public enum GestureTrigger: String, Codable, CaseIterable, Hashable, Sendable {
    /// Continuous: the action follows the finger.
    case slideVertical, slideHorizontal
    /// Rest first, then move. For slow, precise work such as fine scrubbing.
    case holdSlideVertical, holdSlideHorizontal
    /// One action per swipe.
    case swipeUp, swipeDown, swipeLeft, swipeRight
    case tap, doubleTap, hold

    public enum Axis: Sendable { case vertical, horizontal }

    public var axis: Axis? {
        switch self {
        case .slideVertical, .holdSlideVertical, .swipeUp, .swipeDown: .vertical
        case .slideHorizontal, .holdSlideHorizontal, .swipeLeft, .swipeRight: .horizontal
        case .tap, .doubleTap, .hold: nil
        }
    }

    public var isContinuous: Bool {
        switch self {
        case .slideVertical, .slideHorizontal, .holdSlideVertical, .holdSlideHorizontal: true
        default: false
        }
    }

    public var startsWithHold: Bool { self == .holdSlideVertical || self == .holdSlideHorizontal }
    /// Taps and holds can also land as a click when "Tap to click" is on.
    public var isStationary: Bool { axis == nil }
}

/// How a slide turns into change.
public struct SlideResponse: Codable, Hashable, Sendable {
    public enum Curve: String, Codable, CaseIterable, Sendable {
        /// Same change per millimetre at any speed.
        case even
        /// Slow slides are finer, fast slides cover more.
        case gentle
        case strong
    }

    /// 1 means one slide along the short side of the trackpad covers the full range.
    public var sensitivity: Double
    public var curve: Curve
    /// Millimetres ignored after the slide is recognised.
    public var deadZone: Double
    public var isReversed: Bool
    /// The lowest and highest level the slide may reach.
    public var minimum: Double
    public var maximum: Double

    public static let sensitivityRange = 0.25...3.0

    public init(sensitivity: Double = 1, curve: Curve = .gentle, deadZone: Double = 0,
                isReversed: Bool = false, minimum: Double = 0, maximum: Double = 1) {
        self.sensitivity = sensitivity
        self.curve = curve
        self.deadZone = deadZone
        self.isReversed = isReversed
        self.minimum = minimum
        self.maximum = maximum
    }

    /// Values from a file or a slider, forced into a usable range.
    public func normalized() -> SlideResponse {
        var r = self
        r.sensitivity = min(Self.sensitivityRange.upperBound, max(Self.sensitivityRange.lowerBound, sensitivity.isFinite ? sensitivity : 1))
        r.deadZone = min(15, max(0, deadZone.isFinite ? deadZone : 0))
        r.minimum = min(0.95, max(0, minimum.isFinite ? minimum : 0))
        r.maximum = min(1, max(r.minimum + 0.05, maximum.isFinite ? maximum : 1))
        return r
    }
}

/// One gesture and what it does.
public struct GestureBinding: Codable, Hashable, Sendable, Identifiable {
    public var trigger: GestureTrigger
    /// The keys that must be held, exactly.
    public var modifiers: Modifiers
    public var fingers: Int
    public var action: ActionReference

    public var id: String { "\(trigger.rawValue).\(modifiers.rawValue).\(fingers)" }

    public init(_ trigger: GestureTrigger, modifiers: Modifiers = [], fingers: Int = 1, action: ActionReference) {
        self.trigger = trigger
        self.modifiers = modifiers
        self.fingers = fingers
        self.action = action
    }
}

/// A region of the trackpad with its own gestures.
public struct Zone: Codable, Hashable, Sendable, Identifiable {
    public var id: ZoneID
    public var name: String
    public var frame: SurfaceRect
    public var isEnabled: Bool
    public var bindings: [GestureBinding]
    public var response: SlideResponse

    public init(id: ZoneID = UUID().uuidString, name: String, frame: SurfaceRect, isEnabled: Bool = true,
                bindings: [GestureBinding] = [], response: SlideResponse = SlideResponse()) {
        self.id = id
        self.name = name
        self.frame = frame
        self.isEnabled = isEnabled
        self.bindings = bindings
        self.response = response
    }

    public func binding(for trigger: GestureTrigger, modifiers: Modifiers = [], fingers: Int = 1) -> GestureBinding? {
        bindings.first { $0.trigger == trigger && $0.modifiers == modifiers && $0.fingers == fingers }
    }

    /// Adds the binding, replacing one with the same trigger, keys and fingers.
    public mutating func set(_ binding: GestureBinding) {
        if let i = bindings.firstIndex(where: { $0.id == binding.id }) { bindings[i] = binding } else { bindings.append(binding) }
    }

    public mutating func removeBinding(_ id: GestureBinding.ID) { bindings.removeAll { $0.id == id } }

    public var usesStationaryGestures: Bool { bindings.contains { $0.trigger.isStationary } }
}
