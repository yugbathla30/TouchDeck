import AppKit
import Observation

public struct InstalledApp: Hashable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    public var url: URL
    public var id: String { bundleID }
}

/// The apps on this Mac, for the pickers.
@MainActor @Observable public final class InstalledApps {
    /// Sorted by name. Empty until `load` has run.
    public private(set) var all: [InstalledApp] = []
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var icons: [String: NSImage] = [:]
    @ObservationIgnored private var names: [String: String] = [:]

    public init() {}

    /// Looks through the application folders, away from the main thread. Results are kept
    /// for a minute.
    public func load() async {
        if let loadedAt, Date().timeIntervalSince(loadedAt) < 60 { return }
        loadedAt = Date()
        // These two live where the folders below do not reach.
        let extra = ["com.apple.Safari", "com.apple.finder"].compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
        let found = await Task.detached(priority: .userInitiated) { Self.scan(extra) }.value
        if found != all { all = found }
    }

    public func name(for bundleID: String) -> String? {
        if let app = all.first(where: { $0.bundleID.caseInsensitiveCompare(bundleID) == .orderedSame }) { return app.name }
        if let known = names[bundleID] { return known }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let name = Self.name(of: url)
        names[bundleID] = name
        return name
    }

    public func icon(for bundleID: String) -> NSImage? {
        if let icon = icons[bundleID] { return icon }
        guard !bundleID.isEmpty, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        icons[bundleID] = icon
        return icon
    }

    private nonisolated static func scan(_ extra: [URL]) -> [InstalledApp] {
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"].map { URL(fileURLWithPath: $0) }
        var urls = extra
        for folder in folders { urls += apps(in: folder, depth: 2) }
        var seen: Set<String> = []
        return urls.compactMap { url -> InstalledApp? in
            guard let id = Bundle(url: url)?.bundleIdentifier, seen.insert(id.lowercased()).inserted else { return nil }
            return InstalledApp(bundleID: id, name: name(of: url), url: url)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Apps in a folder and in the folders inside it, such as "Adobe Photoshop 2026".
    private nonisolated static func apps(in folder: URL, depth: Int) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        return items.flatMap { item -> [URL] in
            if item.pathExtension == "app" { return [item] }
            guard depth > 1, (try? item.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [] }
            return apps(in: item, depth: depth - 1)
        }
    }

    private nonisolated static func name(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
