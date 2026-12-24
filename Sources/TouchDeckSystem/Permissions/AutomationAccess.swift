import AppKit
import CoreServices

/// Whether macOS lets TouchDeck send Apple events to one app.
enum AutomationAccess: Sendable {
    case granted, denied, notAsked, notRunning, unknown

    /// Blocks until macOS answers, and with `asking` until the person does. Never call
    /// it on the main thread.
    static func check(_ bundleID: String, asking: Bool = false) -> AutomationAccess {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let address = target.aeDesc else { return .unknown }
        let anything = AEEventClass(typeWildCard)
        return switch Int(AEDeterminePermissionToAutomateTarget(address, anything, AEEventID(typeWildCard), asking)) {
        case Int(noErr): .granted
        case Int(errAEEventNotPermitted): .denied
        case -1744: .notAsked // errAEEventWouldRequireUserConsent
        case Int(procNotFound): .notRunning
        default: .unknown
        }
    }
}
