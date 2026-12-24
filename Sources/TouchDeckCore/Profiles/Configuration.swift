import Foundation

/// Zones for one app, or a few apps that work alike.
public struct Profile: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var bundleIDs: [String]
    public var isEnabled: Bool
    /// Start from the zones used everywhere.
    public var inherits: Bool
    /// A zone with the same id as one used everywhere replaces it here. Any other is extra.
    public var zones: [Zone]
    /// Zones used everywhere that are switched off here.
    public var hidden: Set<ZoneID>

    public init(id: String = UUID().uuidString, name: String, bundleIDs: [String], isEnabled: Bool = true,
                inherits: Bool = true, zones: [Zone] = [], hidden: Set<ZoneID> = []) {
        self.id = id
        self.name = name
        self.bundleIDs = bundleIDs
        self.isEnabled = isEnabled
        self.inherits = inherits
        self.zones = zones
        self.hidden = hidden
    }
}

/// A zone as it applies right now, and where it came from.
public struct ResolvedZone: Hashable, Sendable, Identifiable {
    public enum Origin: String, Hashable, Sendable {
        /// The same as everywhere.
        case everywhere
        /// Changed for this app.
        case changed
        /// Exists only in this app.
        case added
        /// Used everywhere, switched off here.
        case hidden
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
    public static let currentVersion = 1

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

    /// Every zone a profile shows in the editor, hidden ones included. Extra zones come first.
    public func zones(in profile: Profile?) -> [ResolvedZone] {
        guard let profile else { return everywhere.map { ResolvedZone(zone: $0, origin: .everywhere) } }
        let shared = Set(everywhere.map(\.id))
        let own = Dictionary(profile.zones.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var result = profile.zones.filter { !profile.inherits || !shared.contains($0.id) }.map { ResolvedZone(zone: $0, origin: .added) }
        guard profile.inherits else { return result }
        for zone in everywhere {
            if profile.hidden.contains(zone.id) {
                result.append(ResolvedZone(zone: own[zone.id] ?? zone, origin: .hidden))
            } else if let replacement = own[zone.id] {
                result.append(ResolvedZone(zone: replacement, origin: .changed))
            } else {
                result.append(ResolvedZone(zone: zone, origin: .everywhere))
            }
        }
        return result
    }

    /// The zones the engine listens to while an app is in front.
    public func activeZones(for bundleID: String?) -> [Zone] {
        zones(in: profile(for: bundleID)).filter { $0.origin != .hidden && $0.zone.isEnabled && !$0.zone.bindings.isEmpty }.map(\.zone)
    }

    // MARK: Editing

    /// Saves a zone where it belongs: into the profile being edited, or everywhere.
    public mutating func update(_ zone: Zone, in profileID: String?) {
        var zone = zone
        zone.frame = zone.frame.clamped()
        zone.response = zone.response.normalized()
        if let i = profiles.firstIndex(where: { $0.id == profileID }) {
            if let j = profiles[i].zones.firstIndex(where: { $0.id == zone.id }) { profiles[i].zones[j] = zone } else { profiles[i].zones.append(zone) }
        } else if let j = everywhere.firstIndex(where: { $0.id == zone.id }) {
            everywhere[j] = zone
        } else {
            everywhere.append(zone)
        }
    }

    /// Everywhere: deletes the zone. In a profile: deletes an extra zone, or hides a shared one.
    public mutating func remove(_ zoneID: ZoneID, in profileID: String?) {
        if let i = profiles.firstIndex(where: { $0.id == profileID }) {
            profiles[i].zones.removeAll { $0.id == zoneID }
            if profiles[i].inherits, everywhere.contains(where: { $0.id == zoneID }) { profiles[i].hidden.insert(zoneID) }
        } else {
            everywhere.removeAll { $0.id == zoneID }
            for i in profiles.indices { profiles[i].hidden.remove(zoneID) }
        }
    }

    /// Drops a profile's own version of a shared zone.
    public mutating func reset(_ zoneID: ZoneID, in profileID: String) {
        guard let i = profiles.firstIndex(where: { $0.id == profileID }) else { return }
        profiles[i].zones.removeAll { $0.id == zoneID }
        profiles[i].hidden.remove(zoneID)
    }

    /// Repairs values a hand-edited or damaged file may hold.
    public func normalized() -> Configuration {
        func clean(_ zones: [Zone]) -> [Zone] {
            var seen = Set<ZoneID>()
            return zones.compactMap { zone in
                guard !zone.id.isEmpty, seen.insert(zone.id).inserted else { return nil }
                var z = zone
                z.frame = z.frame.clamped()
                z.response = z.response.normalized()
                var triggers = Set<String>()
                z.bindings = z.bindings.filter { (1...3).contains($0.fingers) && triggers.insert($0.id).inserted }
                return z
            }
        }
        var c = self
        c.version = Self.currentVersion
        c.everywhere = clean(everywhere)
        var ids = Set<String>()
        c.profiles = profiles.compactMap { profile in
            guard !profile.id.isEmpty, ids.insert(profile.id).inserted else { return nil }
            var p = profile
            p.zones = clean(profile.zones)
            return p
        }
        return c
    }

    /// Every shell command in the setup, for the import warning.
    public var shellCommands: [String] {
        allActions.filter { $0.id == .shell }.compactMap { $0.text("command") }
    }

    public var allActions: [ActionReference] {
        (everywhere + profiles.flatMap(\.zones)).flatMap(\.bindings).map(\.action)
    }
}
