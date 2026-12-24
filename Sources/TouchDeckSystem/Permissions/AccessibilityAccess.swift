import ApplicationServices
import IOKit.hid

/// How much of the Mac TouchDeck may control.
enum AccessibilityAccess: Equatable, Sendable {
    case none
    /// macOS 27.3 and later let people allow chosen apps only.
    case someApps
    case wholeMac

    /// New in macOS 27.3, so looked up by name. Nil on earlier versions.
    private static let scope: (key: String, wholeMac: String)? = {
        guard let library = SystemLibrary("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"),
              let key = library.string("kAXTrustedCheckOptionTargetBundleIdentifier"),
              let all = library.string("kAXTrustedCheckTargetAllApplications") else { return nil }
        return (key, all)
    }()

    /// From this version on macOS shows no prompt, and the person adds the app by hand.
    static var isAddedByHand: Bool { scope != nil }

    /// Asks macOS without prompting. Blocks for a moment, so not for the main thread.
    static func current() -> AccessibilityAccess {
        guard AXIsProcessTrusted() else { return .none }
        if let scope, !AXIsProcessTrustedWithOptions([scope.key: scope.wholeMac] as CFDictionary) { return .someApps }
        // On macOS 27 the first answer can stay yes for minutes after access is taken away.
        // This one notices at once.
        if #available(macOS 27, *), IOHIDCheckAccess(kIOHIDRequestTypePostEvent) != kIOHIDAccessTypeGranted { return .none }
        return .wholeMac
    }

    static func prompt() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
}
