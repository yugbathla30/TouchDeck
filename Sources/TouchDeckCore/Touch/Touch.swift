import Foundation

/// A position on the trackpad. Both axes run from 0 to 1 with the origin at the
/// top left (the corner nearest Esc): x grows to the right, y grows toward you.
public struct SurfacePoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

/// The trackpad's touch area in millimetres. Gestures are judged in millimetres so
/// they feel the same on every trackpad.
public struct SurfaceSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    /// Used until a device reports its own size.
    public static let fallback = SurfaceSize(width: 130, height: 81)

    public var aspectRatio: Double { height > 0 ? width / height : 1.6 }

    /// The vector from one point to another, in millimetres.
    public func offset(from a: SurfacePoint, to b: SurfacePoint) -> (dx: Double, dy: Double) {
        ((b.x - a.x) * width, (b.y - a.y) * height)
    }
}

/// One finger (or palm) on the glass.
public struct Contact: Hashable, Sendable {
    /// Stable from touch-down to lift.
    public var id: Int
    public var position: SurfacePoint
    /// False while the sensor reports a finger hovering or lifting off.
    public var isTouching: Bool
    /// The contact's ellipse in millimetres. Zero when the device reports no shape.
    public var majorAxis: Double
    public var minorAxis: Double
    /// Relative force. Zero when the device reports none.
    public var pressure: Double

    public init(id: Int, position: SurfacePoint, isTouching: Bool = true,
                majorAxis: Double = 0, minorAxis: Double = 0, pressure: Double = 0) {
        self.id = id
        self.position = position
        self.isTouching = isTouching
        self.majorAxis = majorAxis
        self.minorAxis = minorAxis
        self.pressure = pressure
    }
}

/// Everything the sensor reported at one instant. An empty `contacts` means every
/// finger has lifted.
public struct TouchFrame: Hashable, Sendable {
    /// Seconds on a monotonic clock.
    public var time: TimeInterval
    public var contacts: [Contact]
    public var surface: SurfaceSize

    public init(time: TimeInterval, contacts: [Contact], surface: SurfaceSize = .fallback) {
        self.time = time
        self.contacts = contacts
        self.surface = surface
    }

    public var touching: [Contact] { contacts.filter(\.isTouching) }
}

public struct TrackpadDevice: Hashable, Sendable, Identifiable {
    public var id: UInt64
    public var isBuiltIn: Bool
    public var surface: SurfaceSize
    public var supportsForce: Bool
    public var supportsHaptics: Bool

    public init(id: UInt64, isBuiltIn: Bool, surface: SurfaceSize, supportsForce: Bool, supportsHaptics: Bool) {
        self.id = id
        self.isBuiltIn = isBuiltIn
        self.surface = surface
        self.supportsForce = supportsForce
        self.supportsHaptics = supportsHaptics
    }
}

/// Where touch data can come from.
public enum InputSource: String, Codable, Sendable {
    /// Raw contacts for the whole Mac, through Apple's private MultitouchSupport.
    case system
    /// Public AppKit touches. Only reaches TouchDeck's own window while it is in front.
    case window
}

public enum InputError: Error, Equatable, Sendable {
    case frameworkUnavailable(String)
    case noTrackpad
}

/// A source of touch frames. The rest of the app sees only this protocol, so the
/// private framework stays behind one adapter.
public protocol TrackpadInputProvider: AnyObject, Sendable {
    var source: InputSource { get }
    var devices: [TrackpadDevice] { get }
    /// Frames may arrive on any thread, one at a time.
    func start(_ handler: @escaping @Sendable (TouchFrame) -> Void) throws
    func stop()
}
