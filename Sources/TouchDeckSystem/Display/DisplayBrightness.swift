import CoreGraphics
import Foundation
import TouchDeckCore

/// The brightness of the built-in display.
@MainActor final class DisplayBrightness: LevelAction {
    private let api = DisplayServicesAPI()
    private let writer: LatestWriter<(CGDirectDisplayID, Float)>?
    /// The last request, trusted for a moment so a quick second slide does not start
    /// from a value the display has not reached yet.
    private var requested: (value: Double, at: TimeInterval)?

    init() {
        writer = api.map { api in LatestWriter("brightness") { _ = api.setBrightness($0.1, of: $0.0) } }
    }

    var availability: ActionAvailability {
        guard let api else { return .unavailable("This version of macOS no longer lets apps change the brightness.") }
        guard let display = Self.builtIn else { return .unavailable("The built-in display is off or missing. TouchDeck cannot dim other displays.") }
        return api.brightness(of: display) == nil ? .unavailable("macOS does not report a brightness for this display.") : .available
    }

    static var builtIn: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    var current: Double? {
        if let requested, ProcessInfo.processInfo.systemUptime - requested.at < 0.4 { return requested.value }
        guard let api, let display = Self.builtIn else { return nil }
        return api.brightness(of: display).map(Double.init)
    }

    func set(_ value: Double) throws -> Feedback {
        guard let writer, let display = Self.builtIn else { throw ActionProblem("The built-in display is off.") }
        let value = min(1, max(0, value))
        requested = (value, ProcessInfo.processInfo.systemUptime)
        writer.submit((display, Float(value)))
        return .level(symbol: value < 0.5 ? "sun.min.fill" : "sun.max.fill", title: "Brightness", value: value)
    }

    func level(_ action: ActionReference) -> Double? { current }
    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback { try set(value) }
}
