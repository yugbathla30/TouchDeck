import AppKit
import TouchDeckCore

/// Shortcuts that mean the same thing in nearly every app, with the few exceptions known.
@MainActor struct AppShortcuts {
    let keys: KeyPresser
    let frontmost: FrontmostApp

    private static let editors: Set<String> = ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.todesktop.230313mzl4w4u92", "com.vscodium"]
    private static let office: Set<String> = ["com.microsoft.Word", "com.microsoft.Excel", "com.microsoft.Powerpoint"]

    func undo() throws { try keys.press("z", .maskCommand) }

    func redo() throws {
        if let id = frontmost.bundleID, Self.office.contains(id) { try keys.press("y", .maskCommand) } else { try keys.press("z", [.maskCommand, .maskShift]) }
    }

    /// Command and plus. On layouts where plus needs Shift, apps accept the equals key too.
    func zoomIn() throws { try keys.press(keys.layout.code(for: "+", command: true) == nil ? "=" : "+", .maskCommand) }
    func zoomOut() throws { try keys.press("-", .maskCommand) }

    func tab(_ direction: Int) throws {
        // Control-Tab opens a list in VS Code. These go to the neighbouring tab.
        if let id = frontmost.bundleID, Self.editors.contains(id) {
            try keys.press(direction > 0 ? Key.rightArrow : Key.leftArrow, [.maskCommand, .maskAlternate])
        } else {
            try keys.press(Key.tab, direction > 0 ? .maskControl : [.maskControl, .maskShift])
        }
    }
}

/// Scrolls as the finger moves, in the direction set in System Settings.
@MainActor final class ScrollAction: ScrubAction {
    /// Points per millimetre at speed 1. At the default speed, a slide along the short side
    /// of the trackpad covers about one screen.
    private static let scale = 3.0
    private let keys: KeyPresser
    private var remainder = 0.0
    private var isNatural = true

    init(keys: KeyPresser) { self.keys = keys }

    func begin(_ action: ActionReference, isFine: Bool) throws {
        remainder = 0
        isNatural = CFPreferencesCopyAppValue("com.apple.swipescrolldirection" as CFString, kCFPreferencesAnyApplication) as? Bool ?? true
    }

    func move(_ travel: Double, _ action: ActionReference) throws -> Feedback? {
        remainder += travel * (action.number("speed") ?? 4) * Self.scale
        let points = remainder.rounded(.towardZero)
        guard points != 0 else { return nil }
        remainder -= points
        let amount = Int32(max(-2000, min(2000, points)))
        // Positive numbers scroll up and left. "Natural" means the content follows the finger.
        if action.text("axis") == "horizontal" {
            try keys.scroll(vertical: 0, horizontal: isNatural ? amount : -amount)
        } else {
            try keys.scroll(vertical: isNatural ? -amount : amount, horizontal: 0)
        }
        return nil
    }

    func end(_ action: ActionReference) {}
}

/// Holds the app switcher open while the finger slides. Command is let go when the finger
/// lifts, when TouchDeck quits, and after ten seconds without movement.
@MainActor final class AppSwitcherAction: ScrubAction {
    private let keys: KeyPresser
    private var isOpen = false
    private var remainder = 0.0
    private var timeout: Task<Void, Never>?

    init(keys: KeyPresser) { self.keys = keys }

    func begin(_ action: ActionReference, isFine: Bool) throws {
        close()
        remainder = 0
        try keys.holdCommand()
        isOpen = true
        watch()
        do { try keys.pressHeld(Key.tab, .maskCommand) } catch {
            close()
            throw error
        }
    }

    func move(_ travel: Double, _ action: ActionReference) throws -> Feedback? {
        guard isOpen else { return nil }
        let length = max(1, action.number("distance") ?? 9)
        remainder += travel
        while abs(remainder) >= length {
            let forward = remainder > 0
            remainder -= forward ? length : -length
            do { try keys.pressHeld(Key.tab, forward ? .maskCommand : [.maskCommand, .maskShift]) } catch {
                close()
                throw error
            }
            watch()
        }
        return nil
    }

    func end(_ action: ActionReference) { close() }

    func close() {
        timeout?.cancel()
        timeout = nil
        guard isOpen else { return }
        isOpen = false
        keys.releaseCommand()
    }

    private func watch() {
        timeout?.cancel()
        timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { self?.close() }
        }
    }
}
