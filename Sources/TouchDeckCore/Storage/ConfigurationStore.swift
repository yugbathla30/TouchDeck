import Foundation

/// Reads and writes the setup as readable JSON. Every save keeps the previous file as
/// a backup, so a damaged file never costs more than the last change.
public struct ConfigurationStore: Sendable {
    public enum Source: Hashable, Sendable {
        case saved
        /// Nothing saved yet.
        case firstRun
        /// The file could not be read, the backup could.
        case backup
        /// Neither could be read. The damaged file was kept beside the new one.
        case reset
        /// The file was made by a later version. It was kept beside the new one, unchanged.
        case newer
    }

    public enum StoreError: Error, Equatable, Sendable {
        case notATouchDeckFile
        /// Made by a later version, whose number is given.
        case newerVersion(Int)
    }

    public let folder: URL
    public var file: URL { folder.appendingPathComponent("Setup.json") }
    public var backup: URL { folder.appendingPathComponent("Setup backup.json") }

    public init(folder: URL) { self.folder = folder }

    public func load() -> (Configuration, Source) {
        let files = FileManager.default
        guard files.fileExists(atPath: file.path) || files.fileExists(atPath: backup.path) else { return (Defaults.configuration, .firstRun) }
        func keep(as name: String) {
            guard files.fileExists(atPath: file.path) else { return }
            let kept = folder.appendingPathComponent(name)
            try? files.removeItem(at: kept)
            try? files.copyItem(at: file, to: kept)
        }
        if let data = try? Data(contentsOf: file) {
            do { return (try Self.decode(data), .saved) } catch StoreError.newerVersion {
                keep(as: "Setup from a newer version.json")
                return (Defaults.configuration, .newer)
            } catch {}
        }
        keep(as: "Setup damaged.json")
        if let data = try? Data(contentsOf: backup), let c = try? Self.decode(data) { return (c, .backup) }
        return (Defaults.configuration, .reset)
    }

    public func save(_ configuration: Configuration) throws {
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try Self.encode(configuration)
        if let old = try? Data(contentsOf: file), old != data, (try? Self.decode(old)) != nil { try old.write(to: backup, options: .atomic) }
        try data.write(to: file, options: .atomic)
    }

    public static func encode(_ configuration: Configuration) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(Document(kind: Document.kind, setup: configuration.normalized()))
    }

    public static func decode(_ data: Data) throws -> Configuration {
        struct Header: Decodable {
            struct Setup: Decodable { var version: Int }
            var kind: String
            var setup: Setup
        }
        guard let header = try? JSONDecoder().decode(Header.self, from: data), header.kind == Document.kind else { throw StoreError.notATouchDeckFile }
        guard header.setup.version <= Configuration.currentVersion else { throw StoreError.newerVersion(header.setup.version) }
        guard let document = try? JSONDecoder().decode(Document.self, from: data) else { throw StoreError.notATouchDeckFile }
        return document.setup.normalized()
    }

    private struct Document: Codable {
        static let kind = "touchdeck.setup"
        var kind: String
        var setup: Configuration
    }
}

/// What an imported file would bring in, shown before anything changes.
public struct ImportPreview: Hashable, Sendable {
    public var configuration: Configuration
    /// Commands, shortcuts and links the file would let gestures run. Each stays blocked
    /// until the person approves it.
    public var needsApproval: [ActionReference]
    /// Actions this version does not have.
    public var unknownActions: [ActionID]

    public init(data: Data) throws {
        configuration = try ConfigurationStore.decode(data)
        let actions = configuration.allBindings.map(\.action)
        var keys = Set<String>(), ids = Set<ActionID>()
        needsApproval = actions.filter { $0.approvalKey.map { keys.insert($0).inserted } ?? false }
        unknownActions = actions.map(\.id).filter { ActionCatalog.descriptor($0) == nil && ids.insert($0).inserted }
    }

    public var zoneCount: Int { configuration.everywhere.count }
    public var profileCount: Int { configuration.profiles.count }
}
