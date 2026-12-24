import AppKit
import TouchDeckCore

/// Opens apps, links and folders. No permission needed.
@MainActor enum Opener {
    static func app(_ bundleID: String?) async throws {
        guard let bundleID else { throw ActionProblem("Choose an app for this gesture first.") }
        try await open([], with: bundleID)
    }

    static func settings() async throws { try await open([], with: "com.apple.systempreferences") }

    /// A terminal opens a new window in a folder it is given, as if the folder were dropped on it.
    static func terminal(_ bundleID: String?, folder: String?) async throws {
        try await open([try Self.folder(folder ?? "~/")], with: bundleID ?? "com.apple.Terminal")
    }

    static func project(_ bundleID: String?, folder: String?) async throws {
        guard let folder else { throw ActionProblem("Choose a folder for this gesture first.") }
        guard let bundleID else { throw ActionProblem("Choose an editor for this gesture first.") }
        // Workspace files count too, so this accepts any file that exists.
        try await open([try existing(folder)], with: bundleID)
    }

    static func link(_ text: String?) throws {
        let url = try link(from: text)
        guard NSWorkspace.shared.urlForApplication(toOpen: url) != nil else { throw ActionProblem("No app on this Mac opens “\(url.scheme ?? "")” links.") }
        guard NSWorkspace.shared.open(url) else { throw ActionProblem("The link did not open.") }
    }

    /// Web addresses and the links of installed apps. Links that reach into files or run code
    /// are refused, because a shared setup could carry them.
    static func link(from text: String?) throws -> URL {
        let text = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw ActionProblem("Add a link to this gesture first.") }
        let hasScheme = text.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:(?![0-9]+(/|$))", options: .regularExpression) != nil
        // A server on this Mac rarely has a certificate.
        let isLocal = text.range(of: "^(localhost|127\\.0\\.0\\.1|0\\.0\\.0\\.0|\\[::1\\])([:/]|$)", options: [.regularExpression, .caseInsensitive]) != nil
        guard let url = URL(string: hasScheme ? text : (isLocal ? "http://" : "https://") + text), let scheme = url.scheme?.lowercased() else { throw ActionProblem("“\(text)” is not a link.") }
        guard !["file", "javascript", "data", "vbscript", "applescript", "about", "blob"].contains(scheme) else {
            throw ActionProblem("TouchDeck does not open “\(scheme)” links.")
        }
        if ["http", "https"].contains(scheme), url.host()?.isEmpty != false { throw ActionProblem("“\(text)” is not a web address.") }
        return url
    }

    static func folder(_ text: String) throws -> URL {
        let url = try existing(text)
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { throw ActionProblem("“\(text)” is not a folder.") }
        return url
    }

    private static func existing(_ text: String) throws -> URL {
        let path = (text.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else { throw ActionProblem("“\(text)” does not exist.") }
        return URL(fileURLWithPath: path)
    }

    private static func open(_ items: [URL], with bundleID: String) async throws {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { throw ActionProblem("The app “\(bundleID)” is not installed.") }
        let options = NSWorkspace.OpenConfiguration()
        do {
            if items.isEmpty { _ = try await NSWorkspace.shared.openApplication(at: app, configuration: options) }
            else { _ = try await NSWorkspace.shared.open(items, withApplicationAt: app, configuration: options) }
        } catch {
            throw ActionProblem("\(app.deletingPathExtension().lastPathComponent) did not open.")
        }
    }
}
