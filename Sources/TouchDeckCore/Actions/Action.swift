import Foundation

/// A stable name for an action, such as "display.brightness".
public struct ActionID: RawRepresentable, Codable, Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
    public init(from decoder: any Decoder) throws { rawValue = try decoder.singleValueContainer().decode(String.self) }
    public func encode(to encoder: any Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(rawValue) }
    public var description: String { rawValue }
}

/// A key with its modifiers. `label` is what the keyboard shows, so a setup made on
/// one layout still reads correctly on another.
public struct KeyCombo: Codable, Hashable, Sendable {
    public var keyCode: UInt16
    public var modifiers: Modifiers
    public var label: String

    public init(keyCode: UInt16, modifiers: Modifiers = [], label: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.label = label
    }

    public var display: String { modifiers.symbols + label }
}

public enum ActionValue: Codable, Hashable, Sendable {
    case text(String)
    case number(Double)
    case flag(Bool)
    case keys(KeyCombo)
}

/// An action chosen for a gesture, with its settings.
public struct ActionReference: Codable, Hashable, Sendable {
    public var id: ActionID
    public var values: [String: ActionValue]

    public init(_ id: ActionID, _ values: [String: ActionValue] = [:]) {
        self.id = id
        self.values = values
    }

    public func text(_ key: String) -> String? { if case .text(let v)? = values[key], !v.isEmpty { v } else { nil } }
    public func number(_ key: String) -> Double? { if case .number(let v)? = values[key], v.isFinite { v } else { nil } }
    public func flag(_ key: String) -> Bool? { if case .flag(let v)? = values[key] { v } else { nil } }
    public func keys(_ key: String) -> KeyCombo? { if case .keys(let v)? = values[key] { v } else { nil } }
}

/// One setting of an action. The editor builds its form from these.
public struct ActionField: Hashable, Sendable, Identifiable {
    public struct Choice: Hashable, Sendable {
        public var value: String
        public var label: String
        public init(_ value: String, _ label: String) { self.value = value; self.label = label }
    }
    public enum Kind: Hashable, Sendable {
        case text(placeholder: String)
        case multilineText(placeholder: String)
        case number(range: ClosedRange<Double>, step: Double, unit: String)
        case flag
        case choice([Choice])
        case keys
        /// A bundle identifier, picked from the installed apps.
        case application
        case url
        /// The name of a shortcut in the Shortcuts app.
        case shortcut
    }

    public var key: String
    public var label: String
    public var help: String?
    public var kind: Kind
    public var defaultValue: ActionValue
    public var id: String { key }

    public init(_ key: String, _ label: String, _ kind: Kind, default defaultValue: ActionValue, help: String? = nil) {
        self.key = key
        self.label = label
        self.help = help
        self.kind = kind
        self.defaultValue = defaultValue
    }
}

public enum ActionCategory: String, Codable, CaseIterable, Hashable, Sendable {
    case system, media, capture, windows, productivity, developer

    public var title: String {
        switch self {
        case .system: "System"
        case .media: "Media"
        case .capture: "Screenshots"
        case .windows: "Windows and spaces"
        case .productivity: "Apps and text"
        case .developer: "Developer"
        }
    }
}

/// How an action uses a gesture.
public enum ActionStyle: String, Codable, Hashable, Sendable {
    /// A 0 to 1 level that follows the finger, such as volume.
    case level
    /// Relative movement with no fixed ends, such as scrolling or seeking.
    case scrub
    /// Repeats in either direction, such as undo and redo.
    case step
    /// Runs once.
    case command

    /// Whether a gesture can drive this style.
    public func accepts(_ trigger: GestureTrigger) -> Bool {
        self == .command ? !trigger.isContinuous : trigger.isContinuous
    }
}

/// Access macOS asks the person to grant.
public enum Permission: Hashable, Sendable {
    /// Press keys, move windows, and stop a zone tap from also clicking.
    case accessibility
    /// Read the picture on the display, for screen recording.
    case screenRecording
    /// Send Apple events to one app.
    case automation(bundleID: String)

    public var key: String {
        switch self {
        case .accessibility: "accessibility"
        case .screenRecording: "screenRecording"
        case .automation(let id): "automation.\(id)"
        }
    }
}

public struct ActionDescriptor: Hashable, Sendable, Identifiable {
    public var id: ActionID
    public var name: String
    /// One sentence saying what happens.
    public var detail: String
    /// An SF Symbol name.
    public var symbol: String
    public var category: ActionCategory
    public var style: ActionStyle
    public var fields: [ActionField]
    public var permissions: [Permission]
    /// Shown before the action is first assigned, and asked before it runs when `asksFirst`.
    public var caution: String?
    public var asksFirst: Bool

    public init(_ id: ActionID, _ name: String, _ detail: String, symbol: String, _ category: ActionCategory,
                _ style: ActionStyle, fields: [ActionField] = [], permissions: [Permission] = [],
                caution: String? = nil, asksFirst: Bool = false) {
        self.id = id
        self.name = name
        self.detail = detail
        self.symbol = symbol
        self.category = category
        self.style = style
        self.fields = fields
        self.permissions = permissions
        self.caution = caution
        self.asksFirst = asksFirst
    }

    /// A reference with every field at its default.
    public var defaultReference: ActionReference {
        ActionReference(id, Dictionary(uniqueKeysWithValues: fields.map { ($0.key, $0.defaultValue) }))
    }
}

public enum ActionAvailability: Hashable, Sendable {
    case available
    case needsPermission(Permission)
    /// Cannot work here. The text says why, in a sentence.
    case unavailable(String)

    public var isReady: Bool { self == .available }
}

/// What the HUD shows after an action.
public enum Feedback: Hashable, Sendable {
    /// `detail` replaces the percentage, for example "Muted".
    case level(symbol: String, title: String, value: Double, detail: String? = nil)
    case message(symbol: String, text: String)
    case media(MediaFeedback)
    /// Nothing happened, and why.
    case problem(String)
}

public struct MediaFeedback: Hashable, Sendable {
    public var title: String
    public var source: String
    public var position: Double?
    public var duration: Double?
    public var isPlaying: Bool?

    public init(title: String, source: String, position: Double? = nil, duration: Double? = nil, isPlaying: Bool? = nil) {
        self.title = title
        self.source = source
        self.position = position
        self.duration = duration
        self.isPlaying = isPlaying
    }
}

/// An action that could not run. The message is shown to the person as it is.
public struct ActionProblem: Error, Hashable, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
}
