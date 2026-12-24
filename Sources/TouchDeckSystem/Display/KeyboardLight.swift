import Foundation
import TouchDeckCore

/// The light behind the keys.
@MainActor final class KeyboardLight: LevelAction {
    private let api = KeyboardLightAPI()
    private let writer: LatestWriter<Float>?
    private var requested: (value: Double, at: TimeInterval)?

    init() {
        writer = api.map { api in LatestWriter("keyboard-light", interval: 1.0 / 30) { _ = api.setBrightness($0) } }
    }

    var availability: ActionAvailability {
        api == nil ? .unavailable("TouchDeck cannot reach a keyboard light on this Mac.") : .available
    }

    var current: Double? {
        if let requested, ProcessInfo.processInfo.systemUptime - requested.at < 0.4 { return requested.value }
        return api?.brightness.map(Double.init)
    }

    func set(_ value: Double) throws -> Feedback {
        guard let writer else { throw ActionProblem("TouchDeck cannot reach a keyboard light on this Mac.") }
        let value = min(1, max(0, value))
        requested = (value, ProcessInfo.processInfo.systemUptime)
        writer.submit(Float(value))
        return .level(symbol: value == 0 ? "light.min" : "light.max", title: "Keyboard brightness", value: value)
    }

    func level(_ action: ActionReference) -> Double? { current }
    func setLevel(_ value: Double, _ action: ActionReference) throws -> Feedback { try set(value) }
}
