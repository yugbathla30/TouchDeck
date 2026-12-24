import Carbon.HIToolbox
import CoreGraphics
import Foundation

/// Which key types which character right now. A key code names a place on the keyboard, not
/// a letter: the Z of a German layout is the Y of an American one.
@MainActor final class KeyboardLayout: NSObject {
    /// Character to key, plain and with Command held. Some layouts change while it is.
    private var plain: [String: CGKeyCode] = [:]
    private var withCommand: [String: CGKeyCode] = [:]
    private var isKnown = false

    override init() {
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(changed), name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
                                                            object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc private func changed() { isKnown = false }

    /// The key that types a character without Shift or Option, if the layout has one.
    func code(for character: String, command: Bool) -> CGKeyCode? {
        if !isKnown { read() }
        return (command ? withCommand : plain)[character.lowercased()]
    }

    private func read() {
        isKnown = true
        // Input methods for Hindi or Japanese have no letters of their own. Shortcuts then
        // follow the Latin layout beside them, which is what this asks for.
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        plain = Self.characters(in: data, modifiers: 0)
        withCommand = Self.characters(in: data, modifiers: UInt32(cmdKey >> 8) & 0xFF)
    }

    private static func characters(in layout: Data, modifiers: UInt32) -> [String: CGKeyCode] {
        var result: [String: CGKeyCode] = [:]
        let keyboard = UInt32(LMGetKbdType())
        layout.withUnsafeBytes { bytes in
            guard let table = bytes.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return }
            // The typing keys, the extra key of ISO keyboards included.
            for code in UInt16(0)...50 where code != 36 && code != 48 && code != 49 {
                var dead: UInt32 = 0, length = 0
                var characters = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(table, code, UInt16(kUCKeyActionDown), modifiers, keyboard, OptionBits(kUCKeyTranslateNoDeadKeysMask),
                                            &dead, characters.count, &length, &characters)
                guard status == noErr, length > 0 else { continue }
                let text = String(utf16CodeUnits: characters, count: length).lowercased()
                if result[text] == nil { result[text] = CGKeyCode(code) }
            }
        }
        return result
    }
}
