import Foundation

/// What a profile changes about a zone used everywhere. A nil part still follows the
/// shared zone, so moving an edge moves it in every app.
public struct ZoneChange: Codable, Hashable, Sendable, Identifiable {
    public var id: ZoneID
    public var name: String?
    public var frame: SurfaceRect?
    public var isEnabled: Bool?
    public var bindings: [GestureBinding]?
    public var response: SlideResponse?

    public init(from shared: Zone, to zone: Zone) {
        id = shared.id
        name = zone.name == shared.name ? nil : zone.name
        frame = zone.frame == shared.frame ? nil : zone.frame
        isEnabled = zone.isEnabled == shared.isEnabled ? nil : zone.isEnabled
        bindings = zone.bindings == shared.bindings ? nil : zone.bindings
        response = zone.response == shared.response ? nil : zone.response
    }

    public var isEmpty: Bool { name == nil && frame == nil && isEnabled == nil && bindings == nil && response == nil }

    public func applied(to shared: Zone) -> Zone {
        Zone(id: shared.id, name: name ?? shared.name, frame: frame ?? shared.frame, isEnabled: isEnabled ?? shared.isEnabled,
             bindings: bindings ?? shared.bindings, response: response ?? shared.response)
    }
}

/// Zones for one app, or a few apps that work alike.
public struct Profile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var bundleIDs: [String]
    public var isEnabled: Bool
    /// Start from the zones used everywhere.
    public var inherits: Bool
    public var changes: [ZoneChange]
    /// Zones that exist only here.
    public var zones: [Zone]

    public init(id: String = UUID().uuidString, name: String, bundleIDs: [String], isEnabled: Bool = true,
                inherits: Bool = true, changes: [ZoneChange] = [], zones: [Zone] = []) {
        self.id = id
        self.name = name
        self.bundleIDs = bundleIDs
        self.isEnabled = isEnabled
        self.inherits = inherits
        self.changes = changes
        self.zones = zones
    }
}

/// A zone as it applies right now, and where it came from.
public struct ResolvedZone: Hashable, Sendable, Identifiable {
    public enum Origin: String, Hashable, Sendable {
        /// The same as everywhere.
        case everywhere
        /// Shared, with something changed for this app.
        case changed
        /// Exists only in this app.
        case added
    }
    public var zone: Zone
    public var origin: Origin
    public var id: ZoneID { zone.id }

    public init(zone: Zone, origin: Origin) {
        self.zone = zone
        self.origin = origin
    }
}

/// The whole setup. This is what is saved, exported and imported.
public struct Configuration: Codable, Hashable, Sendable {
    public static let currentVersion = 2

    public var version: Int
    /// Zones used in every app unless its profile says otherwise.
    public var everywhere: [Zone]
    public var profiles: [Profile]
    public var gestures: GestureSettings

    public init(version: Int = Configuration.currentVersion, everywhere: [Zone] = [], profiles: [Profile] = [], gestures: GestureSettings = .default) {
        self.version = version
        self.everywhere = everywhere
        self.profiles = profiles
        self.gestures = gestures
    }

    // MARK: Resolving

    /// The profile in charge while an app is in front.
    public func profile(for bundleID: String?) -> Profile? {
        guard let bundleID else { return nil }
        return profiles.first { $0.isEnabled && $0.bundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame } }
    }

    public func profile(id: String?) -> Profile? { id.flatMap { id in profiles.first { $0.id == id } } }

    /// Every zone a profile shows in the editor, those switched off included. Zones that
    /// exist only there come first.
    public func zones(in profile: Profile?) -> [ResolvedZone] {
        guard let profile else { return everywhere.map { ResolvedZone(zone: $0, origin: .everywhere) } }
        let own = profile.zones.map { ResolvedZone(zone: $0, origin: .added) }
        guard profile.inherits else { return own }
        let changes = Dictionary(profile.changes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // A profile that once stood alone may have its own version of a shared zone.
        let replaced = Set(profile.zones.map(\.id))
        return own + everywhere.filter { !replaced.contains($0.id) }.map { zone in
            changes[zone.id].map { ResolvedZone(zone: $0.applied(to: zone), origin: .changed) } ?? ResolvedZone(zone: zone, origin: .everywhere)
        }
    }

    /// The zones the engine listens to while an app is in front.
    public func activeZones(for bundleID: String?) -> [Zone] { activeZones(in: profile(for: bundleID)) }

    public func activeZones(in profile: Profile?) -> [Zone] {
        zones(in: profile).map(\.zone).filter { $0.isEnabled && !$0.bindings.isEmpty }
    }

    // MARK: Editing

    /// Saves a zone where it belongs: into the profile being edited, or everywhere. A
    /// profile keeps only the parts that differ.
    public mutating func update(_ zone: Zone, in profileID: String?) {
        var zone = zone
        zone.frame = zone.frame.clamped()
        zone.response = zone.response.normalized()
        guard let i = profiles.firstIndex(where: { $0.id == profileID }) else {
            if let j = everywhere.firstIndex(where: { $0.id == zone.id }) { everywhere[j] = zone } else { everywhere.append(zone) }
            return
        }
        if let j = profiles[i].zones.firstIndex(where: { $0.id == zone.id }) {
            profiles[i].zones[j] = zone
        } else if profiles[i].inherits, let shared = everywhere.first(where: { $0.id == zone.id }) {
            let change = ZoneChange(from: shared, to: zone)
            profiles[i].changes.removeAll { $0.id == zone.id }
            if !change.isEmpty { profiles[i].changes.append(change) }
        } else {
            profiles[i].zones.append(zone)
        }
    }

    /// Deletes a zone. In a profile a shared zone is only switched off.
    public mutating func remove(_ zoneID: ZoneID, in profileID: String?) {
        guard let i = profiles.firstIndex(where: { $0.id == profileID }) else {
            everywhere.removeAll { $0.id == zoneID }
            for i in profiles.indices { profiles[i].changes.removeAll { $0.id == zoneID } }
            return
        }
        let isOwn = profiles[i].zones.contains { $0.id == zoneID }
        profiles[i].zones.removeAll { $0.id == zoneID }
        if !isOwn, profiles[i].inherits, var zone = zones(in: profiles[i]).first(where: { $0.id == zoneID })?.zone {
            zone.isEnabled = false
            update(zone, in: profileID)
        }
    }

    /// Gives an app to one profile and takes it from any other, because only one can apply.
    public mutating func assign(_ bundleID: String, to profileID: String) {
        for i in profiles.indices where profiles[i].id != profileID { profiles[i].bundleIDs.removeAll { $0.caseInsensitiveCompare(bundleID) == .orderedSame } }
        guard let i = profiles.firstIndex(where: { $0.id == profileID }),
              !profiles[i].bundleIDs.contains(where: { $0.caseInsensitiveCompare(bundleID) == .orderedSame }) else { return }
        profiles[i].bundleIDs.append(bundleID)
    }

    /// Makes a shared zone follow Everywhere again.
    public mutating func reset(_ zoneID: ZoneID, in profileID: String) {
        guard let i = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[i].changes.removeAll { $0.id == zoneID }
    }

    /// Repairs values a hand-edited or damaged file may hold.
    public func normalized() -> Configuration {
        func clean(_ bindings: [GestureBinding]) -> [GestureBinding] {
            var seen = Set<String>()
            return bindings.filter { (1...3).contains($0.fingers) && seen.insert($0.id).inserted }.map {
                var binding = $0
                binding.action = binding.action.normalized()
                return binding
            }
        }
        func clean(_ zones: [Zone]) -> [Zone] {
            var seen = Set<ZoneID>()
            return zones.compactMap { zone in
                guard !zone.id.isEmpty, seen.insert(zone.id).inserted else { return nil }
                var z = zone
                z.frame = z.frame.clamped()
                z.response = z.response.normalized()
                z.bindings = clean(z.bindings)
                return z
            }
        }
        var c = self
        if version < 2 {
            // Too strict for real fingers, as a recording on a MacBook Air showed. Values somebody chose stay.
            let old = (tap: 0.24, width: 10.0), new = GestureSettings.default
            if gestures.tapMaxDuration == old.tap { c.gestures.tapMaxDuration = new.tapMaxDuration }
            if gestures.palmWidth == old.width { c.gestures.palmWidth = new.palmWidth }
        }
        c.version = Self.currentVersion
        c.everywhere = clean(everywhere)
        let shared = Set(c.everywhere.map(\.id))
        var ids = Set<String>()
        c.profiles = profiles.compactMap { profile in
            guard !profile.id.isEmpty, ids.insert(profile.id).inserted else { return nil }
            var p = profile
            p.zones = clean(profile.zones)
            var changed = Set<ZoneID>()
            p.changes = profile.changes.compactMap { change in
                guard shared.contains(change.id), !change.isEmpty, changed.insert(change.id).inserted else { return nil }
                var fixed = change
                fixed.frame = change.frame?.clamped()
                fixed.response = change.response?.normalized()
                fixed.bindings = change.bindings.map(clean)
                return fixed
            }
            return p
        }
        return c
    }

    public var allBindings: [GestureBinding] {
        everywhere.flatMap(\.bindings) + profiles.flatMap { $0.zones.flatMap(\.bindings) + $0.changes.flatMap { $0.bindings ?? [] } }
    }
}

public extension ActionReference {
    /// Numbers forced into the range their setting allows.
    func normalized() -> ActionReference {
        guard let fields = ActionCatalog.descriptor(id)?.fields else { return self }
        var new = self
        for field in fields {
            guard case .number(let range, _, _) = field.kind, case .number(let value)? = values[field.key] else { continue }
            new.values[field.key] = value.isFinite ? .number(min(range.upperBound, max(range.lowerBound, value))) : field.defaultValue
        }
        return new
    }

    /// What must be approved before this action runs, or nil when it can only do what
    /// its name says. An imported setup never brings approvals with it.
    var approvalKey: String? {
        switch id {
        // The folder counts: the same words can run a different file elsewhere.
        case .shell: text("command").map { "command:\(text("folder") ?? "~/")\n\($0)" }
        // An editor could be any app, and any app can be told to open any file.
        case .openProject: text("folder").map { "open:\(text("app") ?? "")\n\($0)" }
        case .runShortcut: text("name").map { "shortcut:\($0)" }
        case .openURL: text("url").map { "link:\($0)" }
        default: nil
        }
    }

    /// The part a person should read before approving.
    var approvalText: String? {
        switch id {
        case .shell: text("command").map { "\($0)\n\nIn the folder \(text("folder") ?? "~/")" }
        case .openProject: text("folder").map { "\($0)\n\nWith the app \(text("app") ?? "")" }
        case .runShortcut: text("name").map { "The shortcut “\($0)”" }
        case .openURL: text("url")
        default: nil
        }
    }
}
