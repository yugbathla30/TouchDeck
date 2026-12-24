import CoreGraphics
import Foundation
import os
import TouchDeckCore

/// A light with a level: the built-in display, or the one behind the keys.
@MainActor final class LightLevel: LevelAction {
    private let title: String
    private let symbol: (Double) -> String
    private let read: () -> Float?
    /// Why it cannot work here, or nil when it can.
    private let obstacle: () -> String?
    private let writer: LatestWriter<Float>
    /// Writes macOS turned down since the last one it took.
    private let refusals: OSAllocatedUnfairLock<Int>
    /// The last request, trusted for a moment so a quick second slide does not start from
    /// a value the light has not reached yet.
    private var requested: (value: Double, at: TimeInterval)?

    private init(_ title: String, symbol: @escaping (Double) -> String, obstacle: @escaping () -> String?,
                 read: @escaping () -> Float?, write: @escaping @Sendable (Float) -> Bool) {
        self.title = title
        self.symbol = symbol
        self.obstacle = obstacle
        self.read = read
        let refusals = OSAllocatedUnfairLock(initialState: 0)
        self.refusals = refusals
        writer = LatestWriter(title) { value in
            let worked = write(value)
            refusals.withLock { $0 = worked ? 0 : $0 + 1 }
        }
    }

    var availability: ActionAvailability { obstacle().map(ActionAvailability.unavailable) ?? .available }

    var current: Double? {
        if let requested, ProcessInfo.processInfo.systemUptime - requested.at < 0.4 { return requested.value }
        return read().map(Double.init)
    }

    func set(_ value: Double) throws -> Feedback {
        if let why = obstacle() { throw ActionProblem(why) }
        let isRefused = refusals.withLock { count in
            defer { if count >= 3 { count = 0 } }
            return count >= 3
        }
        if isRefused { throw ActionProblem("macOS did not accept the change to the \(title.lowercased()).") }
        let value = min(1, max(0, value))
        requested = (value, ProcessInfo.processInfo.systemUptime)
        writer.submit(Float(value))
        return .level(symbol: symbol(value), title: title, value: value)
    }

    func level(_ action: ActionReference) -> Double? { current }
    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback { try set(value) }

    // MARK: The two lights

    static func display() -> LightLevel {
        let api = DisplayServicesAPI()
        return LightLevel("Display brightness", symbol: { $0 < 0.5 ? "sun.min.fill" : "sun.max.fill" }, obstacle: {
            guard let api else { return "This version of macOS no longer lets apps change the brightness." }
            guard let display = builtInDisplay() else { return "The built-in display is off or missing. TouchDeck cannot dim other displays." }
            return api.brightness(of: display) == nil ? "macOS does not report a brightness for this display." : nil
        }, read: { builtInDisplay().flatMap { api?.brightness(of: $0) } }, write: { value in
            builtInDisplay().flatMap { api?.setBrightness(value, of: $0) } ?? false
        })
    }

    static func keyboard() -> LightLevel {
        let api = KeyboardLightAPI()
        return LightLevel("Keyboard brightness", symbol: { $0 == 0 ? "light.min" : "light.max" },
                          obstacle: { api == nil ? "TouchDeck cannot reach a keyboard light on this Mac." : nil },
                          read: { api?.brightness }, write: { api?.setBrightness($0) ?? false })
    }

    /// Nil while the lid is closed.
    private nonisolated static func builtInDisplay() -> CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(UInt32(ids.count), &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
