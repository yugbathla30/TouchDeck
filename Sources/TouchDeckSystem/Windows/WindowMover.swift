import AppKit
import ApplicationServices
import TouchDeckCore

enum WindowPlace: Sendable {
    case fill, leftHalf, rightHalf

    /// The place inside a display's usable area. Same coordinates in and out.
    func frame(in area: CGRect) -> CGRect {
        let half = (area.width / 2).rounded(.down)
        return switch self {
        case .fill: area
        case .leftHalf: CGRect(x: area.minX, y: area.minY, width: half, height: area.height)
        case .rightHalf: CGRect(x: area.minX + half, y: area.minY, width: area.width - half, height: area.height)
        }
    }
}

/// Moves and minimises the window in front, through Accessibility.
///
/// Accessibility measures down from the top left corner of the first display, AppKit up from
/// its bottom left. Everything below the first few lines uses Accessibility's way.
@MainActor struct WindowMover {
    let frontmost: FrontmostApp

    private struct Display: Sendable {
        var frame: CGRect
        var usable: CGRect
    }

    func move(to place: WindowPlace) async throws {
        let (pid, name) = try target()
        guard let first = NSScreen.screens.first else { throw ActionProblem("There is no display to arrange windows on.") }
        let height = first.frame.height
        func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: height - r.maxY, width: r.width, height: r.height) }
        let displays = NSScreen.screens.map { Display(frame: flip($0.frame), usable: flip($0.visibleFrame)) }
        let isChromium = frontmost.bundleID.map(Self.isChromium) ?? false
        // Off the main thread: an app that hangs may take a second to be given up on.
        try await Task.detached(priority: .userInitiated) { try Self.move(pid, name, to: place, displays, isChromium) }.value
    }

    func minimize() async throws {
        let (pid, name) = try target()
        try await Task.detached(priority: .userInitiated) {
            let window = try Self.window(of: AXUIElementCreateApplication(pid), name)
            guard AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success else {
                throw ActionProblem("This window cannot be minimised.")
            }
        }.value
    }

    private func target() throws -> (pid_t, String) {
        guard let pid = frontmost.pid else { throw ActionProblem("No app is in front.") }
        return (pid, frontmost.name ?? "The app in front")
    }

    // MARK: Accessibility

    private nonisolated static func window(of app: AXUIElement, _ name: String) throws -> AXUIElement {
        AXUIElementSetMessagingTimeout(app, 0.4)
        var value: CFTypeRef?
        switch AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) {
        case .success: break
        case .apiDisabled: throw ActionProblem("macOS does not let TouchDeck control \(name). Allow the whole Mac in Privacy & Security.")
        case .cannotComplete: throw ActionProblem("\(name) is not answering.")
        default: throw ActionProblem("\(name) has no window in front.")
        }
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { throw ActionProblem("\(name) has no window in front.") }
        return value as! AXUIElement
    }

    private nonisolated static func move(_ pid: pid_t, _ name: String, to place: WindowPlace, _ displays: [Display], _ isChromium: Bool) throws {
        let app = AXUIElementCreateApplication(pid)
        let window = try window(of: app, name)
        if flag("AXFullScreen", of: window) == true { throw ActionProblem("This window is full screen. Leave full screen first.") }
        guard let current = frame(of: window) else { throw ActionProblem("\(name) does not let its window be moved.") }
        let middle = CGPoint(x: current.midX, y: current.midY)
        guard let display = displays.first(where: { $0.frame.contains(middle) }) ?? displays.max(by: { overlap($0.frame, current) < overlap($1.frame, current) }) else { return }
        let goal = place.frame(in: display.usable)

        // While this mode is on, some apps animate every step and end up in the wrong place.
        let enhanced = "AXEnhancedUserInterface"
        let wasEnhanced = flag(enhanced, of: app) == true
        if wasEnhanced { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanFalse) }
        // Chromium turns on costly page support with it, so it stays off there.
        defer { if wasEnhanced, !isChromium { AXUIElementSetAttributeValue(app, enhanced as CFString, kCFBooleanTrue) } }

        // Size first, so the window fits the new place. Again at the end, because the old
        // place may have held the size back.
        let sized = set(goal.size, on: window)
        let placed = set(goal.origin, on: window)
        _ = set(goal.size, on: window)
        guard sized || placed else { throw ActionProblem("\(name) does not let its window be moved.") }

        // A window with a smallest size can be wider than half the display. Keep it visible.
        if let result = frame(of: window), result.maxX > display.usable.maxX + 1 {
            _ = set(CGPoint(x: max(display.usable.minX, display.usable.maxX - result.width), y: result.minY), on: window)
        }
    }

    private nonisolated static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let r = a.intersection(b)
        return r.isNull ? 0 : r.width * r.height
    }

    private nonisolated static func flag(_ name: String, of element: AXUIElement) -> Bool? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? Bool : nil
    }

    private nonisolated static func frame(of window: AXUIElement) -> CGRect? {
        var position: CFTypeRef?, size: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let position, let size, CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    private nonisolated static func set(_ size: CGSize, on window: AXUIElement) -> Bool {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return false }
        return AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) == .success
    }

    private nonisolated static func set(_ origin: CGPoint, on window: AXUIElement) -> Bool {
        var origin = origin
        guard let value = AXValueCreate(.cgPoint, &origin) else { return false }
        return AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) == .success
    }

    private static func isChromium(_ id: String) -> Bool {
        ["com.google.Chrome", "org.chromium.Chromium", "com.microsoft.edgemac", "com.brave.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "company.thebrowser."]
            .contains { id.hasPrefix($0) }
    }
}
