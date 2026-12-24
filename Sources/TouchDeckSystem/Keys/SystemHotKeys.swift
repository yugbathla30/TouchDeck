import CoreGraphics
import Foundation

/// System shortcuts by their number in com.apple.symbolichotkeys.
enum SystemHotKey: Int, CaseIterable, Sendable {
    case saveDisplay = 28, saveArea = 30
    case missionControl = 32, appWindows = 33, showDesktop = 36
    case emoji = 50, spotlight = 64
    case spaceLeft = 79, spaceRight = 81
    case doNotDisturb = 175
}

/// The shortcuts the person set in System Settings, Keyboard. Changed keys are honoured,
/// and one that is switched off counts as missing.
struct SystemHotKeys: Sendable {
    struct Keys: Equatable, Sendable {
        var code: CGKeyCode
        var flags: CGEventFlags
    }

    private let api = HotKeyAPI()

    /// Apple's keys, for the time before anything was changed. The preference file lists
    /// only changes, so a missing entry means "as delivered".
    private static let delivered: [SystemHotKey: Keys] = [
        .saveDisplay: Keys(code: 20, flags: [.maskCommand, .maskShift]), .saveArea: Keys(code: 21, flags: [.maskCommand, .maskShift]),
        .missionControl: Keys(code: Key.upArrow, flags: .maskControl), .appWindows: Keys(code: Key.downArrow, flags: .maskControl),
        .showDesktop: Keys(code: 103, flags: []), .emoji: Keys(code: Key.space, flags: [.maskCommand, .maskControl]),
        .spotlight: Keys(code: Key.space, flags: .maskCommand),
        .spaceLeft: Keys(code: Key.leftArrow, flags: .maskControl), .spaceRight: Keys(code: Key.rightArrow, flags: .maskControl),
    ]

    /// The keys to press, or nil when the shortcut is off or has none.
    func keys(for hotKey: SystemHotKey) -> Keys? {
        if let api {
            guard api.isOn(hotKey.rawValue) else { return nil }
            if let keys = api.keys(hotKey.rawValue) { return Keys(code: keys.code, flags: keys.flags) }
        }
        CFPreferencesAppSynchronize("com.apple.symbolichotkeys" as CFString)
        let all = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, "com.apple.symbolichotkeys" as CFString) as? [String: Any]
        guard let entry = all?[String(hotKey.rawValue)] as? [String: Any] else { return Self.delivered[hotKey] }
        guard (entry["enabled"] as? NSNumber)?.boolValue ?? true else { return nil }
        // Character, key, modifiers.
        guard let numbers = (entry["value"] as? [String: Any])?["parameters"] as? [NSNumber], numbers.count == 3 else { return Self.delivered[hotKey] }
        guard numbers[1].intValue != 0xFFFF else { return nil }
        return Keys(code: numbers[1].uint16Value, flags: CGEventFlags(rawValue: numbers[2].uint64Value))
    }
}

extension KeyPresser {
    func press(_ keys: SystemHotKeys.Keys) throws { try press(keys.code, keys.flags) }
}
