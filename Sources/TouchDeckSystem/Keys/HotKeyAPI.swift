// Private API: CoreGraphics (CGSGetSymbolicHotKeyValue, CGSIsSymbolicHotKeyEnabled).
import CoreGraphics

/// The window server's own list of system shortcuts. Only read, never changed.
struct HotKeyAPI: @unchecked Sendable {
    private typealias GetValue = @convention(c) (Int32, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt32>) -> Int32
    private typealias IsEnabled = @convention(c) (Int32) -> Bool
    private let getValue: GetValue
    private let isEnabled: IsEnabled

    init?() {
        guard let library = SystemLibrary("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics"),
              let value = library.function("CGSGetSymbolicHotKeyValue", as: GetValue.self),
              let enabled = library.function("CGSIsSymbolicHotKeyEnabled", as: IsEnabled.self) else { return nil }
        getValue = value
        isEnabled = enabled
    }

    func isOn(_ id: Int) -> Bool { isEnabled(Int32(id)) }

    /// Nil when no key is assigned.
    func keys(_ id: Int) -> (code: CGKeyCode, flags: CGEventFlags)? {
        var character: UInt16 = 0, code: UInt16 = 0, flags: UInt32 = 0
        guard getValue(Int32(id), &character, &code, &flags) == 0 else { return nil }
        // 0xFFFF means cleared. Zero is the A key, so it only counts with a character.
        guard code != 0xFFFF, code != 0 || (character != 0xFFFF && character != 0) else { return nil }
        return (code, CGEventFlags(rawValue: UInt64(flags)))
    }
}
