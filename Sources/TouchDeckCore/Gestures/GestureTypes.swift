import Foundation

/// How gestures are told apart from ordinary pointing. All distances are millimetres,
/// all times seconds.
public struct GestureSettings: Codable, Hashable, Sendable {
    /// Which zone wins when several cover the same spot.
    public enum Overlap: String, Codable, CaseIterable, Sendable {
        /// The smaller zone, so a corner beats the edge it sits on.
        case smallest
        /// The zone nearest the top of the list.
        case listOrder
    }

    public enum Haptics: String, Codable, CaseIterable, Sendable {
        case off, light
        /// Version 1 also had "firm", which nobody could feel.
        public init(from decoder: any Decoder) throws {
            self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .light
        }
    }

    /// Travel along the zone's axis before a slide counts.
    public var activationDistance: Double
    /// How much further along the axis than across it a slide must travel.
    public var straightness: Double
    public var tapMaxDuration: Double
    public var tapMaxTravel: Double
    public var doubleTapGap: Double
    public var holdDuration: Double
    public var swipeDistance: Double
    /// Touches this soon after a key press are ignored.
    public var typingGuard: Double
    /// Minimum time between two taps, holds or swipes in one zone.
    public var cooldown: Double
    public var ignoresPalms: Bool
    /// A contact this wide is a palm.
    public var palmWidth: Double
    /// A contact this long that has barely moved is the side of a hand or a flat thumb.
    public var palmLength: Double
    public var overlap: Overlap
    /// Keep the pointer where it was while a zone is in use.
    public var holdsPointer: Bool
    /// Speed of a slide that began with a rest, compared with a normal one.
    public var fineRatio: Double
    public var haptics: Haptics

    public init(activationDistance: Double = 3, straightness: Double = 1.6, tapMaxDuration: Double = 0.35,
                tapMaxTravel: Double = 2.4, doubleTapGap: Double = 0.28, holdDuration: Double = 0.42,
                swipeDistance: Double = 10, typingGuard: Double = 0.4, cooldown: Double = 0.12,
                ignoresPalms: Bool = true, palmWidth: Double = 11, palmLength: Double = 17,
                overlap: Overlap = .smallest, holdsPointer: Bool = true, fineRatio: Double = 0.25,
                haptics: Haptics = .light) {
        self.activationDistance = activationDistance
        self.straightness = straightness
        self.tapMaxDuration = tapMaxDuration
        self.tapMaxTravel = tapMaxTravel
        self.doubleTapGap = doubleTapGap
        self.holdDuration = holdDuration
        self.swipeDistance = swipeDistance
        self.typingGuard = typingGuard
        self.cooldown = cooldown
        self.ignoresPalms = ignoresPalms
        self.palmWidth = palmWidth
        self.palmLength = palmLength
        self.overlap = overlap
        self.holdsPointer = holdsPointer
        self.fineRatio = fineRatio
        self.haptics = haptics
    }

    public static let `default` = GestureSettings()

    /// How sure TouchDeck must be before it takes a touch over from the pointer.
    public enum Caution: String, CaseIterable, Sendable { case quick, balanced, careful }

    public var caution: Caution? {
        Caution.allCases.first { let p = Self.preset($0); return p.0 == activationDistance && p.1 == straightness }
    }
    public mutating func apply(_ caution: Caution) { (activationDistance, straightness) = Self.preset(caution) }
    private static func preset(_ c: Caution) -> (Double, Double) {
        switch c {
        case .quick: (2, 1.3)
        case .balanced: (3, 1.6)
        case .careful: (5, 2.2)
        }
    }
}

/// What the engine needs to know about the outside world, asked only when a finger
/// lands in a zone.
public struct TouchContext: Hashable, Sendable {
    public var modifiers: Modifiers
    /// Seconds since the last key press anywhere, or `.infinity`.
    public var sinceLastKey: TimeInterval
    /// Seconds since the last physical mouse-down, or `.infinity`.
    public var sinceLastClick: TimeInterval

    public init(modifiers: Modifiers = [], sinceLastKey: TimeInterval = .infinity, sinceLastClick: TimeInterval = .infinity) {
        self.modifiers = modifiers
        self.sinceLastKey = sinceLastKey
        self.sinceLastClick = sinceLastClick
    }
}

/// One recognised gesture, from the moment TouchDeck takes the touch until it ends.
public struct GestureSession: Hashable, Sendable, Identifiable {
    public var id: Int
    public var zone: ZoneID
    public var binding: GestureBinding
    public var response: SlideResponse
    public var start: SurfacePoint
    /// The finger rested before it moved, so the slide runs at `fineRatio`.
    public var isFine: Bool

    public init(id: Int, zone: ZoneID, binding: GestureBinding, response: SlideResponse, start: SurfacePoint, isFine: Bool = false) {
        self.id = id
        self.zone = zone
        self.binding = binding
        self.response = response
        self.start = start
        self.isFine = isFine
    }
}

/// Movement since the previous event of the same slide.
public struct SlideMotion: Hashable, Sendable {
    /// Millimetres after sensitivity, curve, fine mode and direction are applied.
    /// Positive is up or right.
    public var travel: Double
    /// Millimetres the finger really moved along the axis. Positive is up or right.
    public var rawTravel: Double
    /// Millimetres per second along the axis.
    public var speed: Double
    public var position: SurfacePoint

    public init(travel: Double, rawTravel: Double, speed: Double, position: SurfacePoint) {
        self.travel = travel
        self.rawTravel = rawTravel
        self.speed = speed
        self.position = position
    }
}

public enum GestureEvent: Hashable, Sendable {
    /// TouchDeck owns this touch now: hold the pointer.
    case began(GestureSession)
    case moved(GestureSession, SlideMotion)
    /// A tap, double tap, hold or swipe happened. Arrives after `began` when the
    /// finger is still down, alone when it has already lifted.
    case fired(GestureSession)
    /// The touch is over: let the pointer go.
    case ended(GestureSession)
    /// Interrupted. Continuous actions keep what they reached.
    case cancelled(GestureSession, TouchRejection)
}

/// Why a touch was left to macOS. Shown while testing zones.
public enum TouchRejection: String, Codable, Hashable, Sendable {
    case outsideZones, noGestureForModifiers, tooManyFingers, palm, typing, wrongDirection, tooSlow
    case clicked, paused, interrupted, coolingDown
}

/// What the engine thinks of the current touch. For the live view only.
public enum TouchVerdict: Hashable, Sendable {
    case idle
    /// In a zone, not sure yet.
    case considering(ZoneID)
    case active(ZoneID, GestureTrigger)
    case ignored(TouchRejection)
}
