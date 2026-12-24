import AppKit
import CoreGraphics
import TouchDeckCore

/// Screenshots. The person's own macOS shortcuts come first: macOS then takes the picture
/// itself, and TouchDeck never needs to see the screen.
@MainActor struct Screenshots {
    let keys: KeyPresser
    let hotKeys: SystemHotKeys
    let permissions: PermissionCenter
    let frontmost: FrontmostApp

    private static let tool = "/usr/sbin/screencapture"

    /// Whichever permission is already there will do. Without either, the milder one is asked for.
    func availability(_ hotKey: SystemHotKey) -> ActionAvailability {
        if permissions.isGranted(.screenRecording) { return .available }
        guard hotKeys.keys(for: hotKey) != nil else { return .needsPermission(.screenRecording) }
        return permissions.isGranted(.accessibility) ? .available : .needsPermission(.accessibility)
    }

    var windowAvailability: ActionAvailability { permissions.isGranted(.screenRecording) ? .available : .needsPermission(.screenRecording) }

    func display() async throws -> Feedback? { try await capture(.saveDisplay, []) }
    func area() async throws -> Feedback? { try await capture(.saveArea, ["-i", "-s"]) }

    private func capture(_ hotKey: SystemHotKey, _ options: [String]) async throws -> Feedback? {
        if permissions.isGranted(.accessibility), let shortcut = hotKeys.keys(for: hotKey) {
            try keys.press(shortcut)
            // macOS shows its own thumbnail.
            return nil
        }
        return try await save(options, isInteractive: !options.isEmpty)
    }

    func frontWindow() async throws -> Feedback? {
        guard let pid = frontmost.pid, let id = Self.window(of: pid) else { throw ActionProblem("\(frontmost.name ?? "This app") has no window to capture.") }
        return try await save((ScreenshotFolder.hidesShadow ? ["-o"] : []) + ["-l\(id)"], isInteractive: false)
    }

    func openTools() async throws {
        let app = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
        do { _ = try await NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration()) } catch {
            throw ActionProblem("The macOS screenshot tools did not open.")
        }
    }

    private func save(_ options: [String], isInteractive: Bool) async throws -> Feedback? {
        let type = ScreenshotFolder.pictureType, file = ScreenshotFolder.newFile("Screenshot", type)
        // Dragging out an area takes as long as the person likes.
        let result = try? await Tool.run(Self.tool, options + ["-t", type, file.path], timeout: isInteractive ? 300 : 20)
        if ScreenshotFolder.hasContent(file) { return .message(symbol: "camera", text: "Saved to \(file.deletingLastPathComponent().lastPathComponent)") }
        // Escape cancels an area. That is a choice, not a failure.
        if isInteractive, result?.timedOut == false { return nil }
        throw ActionProblem("The screenshot was not saved. Check Screen Recording in Privacy & Security.")
    }

    /// The frontmost ordinary window of an app. The list runs from front to back.
    private static func window(of pid: pid_t) -> CGWindowID? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.first { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == pid, window[kCGWindowLayer as String] as? Int == 0,
                  let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }) else { return false }
            return bounds.width > 60 && bounds.height > 60 && (window[kCGWindowAlpha as String] as? Double ?? 1) > 0
        }?[kCGWindowNumber as String] as? CGWindowID
    }
}
