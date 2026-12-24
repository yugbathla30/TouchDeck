import CoreGraphics
import TouchDeckCore

/// Keys that sit in the same place on every keyboard layout.
enum Key {
    static let returnKey: CGKeyCode = 36
    static let tab: CGKeyCode = 48
    static let space: CGKeyCode = 49
    static let leftArrow: CGKeyCode = 123
    static let rightArrow: CGKeyCode = 124
    static let downArrow: CGKeyCode = 125
    static let upArrow: CGKeyCode = 126
    static let command: CGKeyCode = 55
    static let shift: CGKeyCode = 56
    static let option: CGKeyCode = 58
    static let control: CGKeyCode = 59

    /// The system only recognises its own shortcuts when these keys carry the flags a real
    /// keyboard gives them.
    static func hardwareFlags(_ code: CGKeyCode) -> CGEventFlags {
        if (leftArrow...upArrow).contains(code) { return [.maskNumericPad, .maskSecondaryFn] }
        // F1 to F20, Home, End, Page Up, Page Down, Forward Delete, Help.
        let function: Set<CGKeyCode> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90, 115, 119, 116, 121, 117, 114]
        return function.contains(code) ? .maskSecondaryFn : []
    }
}

/// The media keys, numbered as in IOKit's ev_keymap.h.
enum MediaKey: Int, Sendable { case play = 16, next = 17, previous = 18 }

extension Modifiers {
    var eventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        if contains(.control) { flags.insert(.maskControl) }
        if contains(.option) { flags.insert(.maskAlternate) }
        if contains(.shift) { flags.insert(.maskShift) }
        if contains(.command) { flags.insert(.maskCommand) }
        if contains(.function) { flags.insert(.maskSecondaryFn) }
        return flags
    }
}
