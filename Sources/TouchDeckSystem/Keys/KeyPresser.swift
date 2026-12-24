import AppKit
import CoreGraphics
import TouchDeckCore

/// Presses keys as a keyboard would. Everything here needs Accessibility.
@MainActor final class KeyPresser {
    let layout = KeyboardLayout()
    /// Marks events made here, so that nothing in TouchDeck takes them for the person's own.
    static let mark: Int64 = 0x546F756368
    /// Made once: macOS never gives back the memory behind a private source.
    private let source = CGEventSource(stateID: .privateState)

    private static let modifierKeys: [(CGEventFlags, CGKeyCode)] = [
        (.maskShift, Key.shift), (.maskAlternate, Key.option), (.maskControl, Key.control), (.maskCommand, Key.command),
    ]

    /// Presses and releases one key.
    func press(_ code: CGKeyCode, _ flags: CGEventFlags = []) throws {
        let all = flags.union(Key.hardwareFlags(code))
        // All events exist before the first is posted, so a key can never stay down.
        var events = [try event(code, down: true, all), try event(code, down: false, all)]
        // The up event above still says "with Command". Without this last one, macOS would
        // believe the key is held until the person presses it. Keys really held are left alone.
        let held = CGEventSource.flagsState(.hidSystemState)
        for (flag, key) in Self.modifierKeys where flags.contains(flag) && !held.contains(flag) {
            let release = try event(key, down: false, held)
            release.type = .flagsChanged
            events.append(release)
        }
        events.forEach { $0.post(tap: .cghidEventTap) }
    }

    /// Presses a recorded shortcut. If the layout has changed since, the letter counts, not
    /// the place it had.
    func press(_ combo: KeyCombo) throws {
        var code = CGKeyCode(combo.keyCode)
        if combo.label.count == 1, let now = layout.code(for: combo.label, command: combo.modifiers.contains(.command)) { code = now }
        try press(code, combo.modifiers.eventFlags)
    }

    /// Presses the key that types a character, wherever the layout has it.
    func press(_ character: String, _ flags: CGEventFlags) throws {
        guard let code = layout.code(for: character, command: flags.contains(.maskCommand)) else {
            throw ActionProblem("The current keyboard layout has no “\(character)” key.")
        }
        try press(code, flags)
    }

    /// Types text directly, a few characters per event, without the clipboard.
    func type(_ text: String) throws {
        var events: [CGEvent] = [], piece: [UniChar] = []
        func flush() throws {
            guard !piece.isEmpty else { return }
            for down in [true, false] {
                let key = try event(0, down: down, [])
                key.keyboardSetUnicodeString(stringLength: piece.count, unicodeString: piece)
                events.append(key)
            }
            piece = []
        }
        for character in text {
            // One event carries up to 20 units, and a character must not be cut in two.
            if piece.count + character.utf16.count > 20 { try flush() }
            piece += character.utf16
        }
        try flush()
        events.forEach { $0.post(tap: .cghidEventTap) }
    }

    /// Holds Command down until `releaseCommand`.
    func holdCommand() throws { try post(modifier: Key.command, down: true, .maskCommand) }

    func releaseCommand() {
        let held = CGEventSource.flagsState(.hidSystemState)
        try? post(modifier: Key.command, down: false, held.subtracting(.maskCommand))
    }

    /// A key while Command is already held by `holdCommand`.
    func pressHeld(_ code: CGKeyCode, _ flags: CGEventFlags) throws {
        let events = [try event(code, down: true, flags), try event(code, down: false, flags)]
        events.forEach { $0.post(tap: .cghidEventTap) }
    }

    func press(_ key: MediaKey) throws {
        let events = try [0xA, 0xB].map { state -> CGEvent in
            guard let event = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
                                                 windowNumber: 0, context: nil, subtype: 8, data1: key.rawValue << 16 | state << 8, data2: -1)?.cgEvent else { throw Self.refused }
            event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
            return event
        }
        events.forEach { $0.post(tap: .cghidEventTap) }
    }

    /// Scrolls whatever is under the pointer, in points.
    func scroll(vertical: Int32, horizontal: Int32) throws {
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2, wheel1: vertical, wheel2: horizontal, wheel3: 0) else { throw Self.refused }
        event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
        event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
        event.post(tap: .cghidEventTap)
    }

    private static let refused = ActionProblem("macOS did not let TouchDeck press a key.")

    private func post(modifier: CGKeyCode, down: Bool, _ flags: CGEventFlags) throws {
        let event = try event(modifier, down: down, flags)
        event.type = .flagsChanged
        event.post(tap: .cghidEventTap)
    }

    private func event(_ code: CGKeyCode, down: Bool, _ flags: CGEventFlags) throws -> CGEvent {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down) else { throw Self.refused }
        event.flags = flags
        event.setIntegerValueField(.eventSourceUserData, value: Self.mark)
        return event
    }
}
