import Foundation
import Testing
@testable import TouchDeckCore

@Suite struct GeometryTests {
    @Test func clampsIntoTheSurface() {
        let r = SurfaceRect(x: 0.9, y: -0.4, width: 0.5, height: 0.01).clamped()
        #expect(r.maxX <= 1 && r.x >= 0 && r.y == 0)
        #expect(r.height == SurfaceRect.minimumSide)
    }

    @Test func repairsNonFiniteNumbers() {
        let r = SurfaceRect(x: .nan, y: .infinity, width: .nan, height: -.infinity).clamped()
        #expect(r.x == 0 && r.y == 0 && r.width == SurfaceRect.minimumSide && r.height == SurfaceRect.minimumSide)
    }

    @Test func snapsToNeighbours() {
        let left = SurfaceRect(x: 0, y: 0, width: 0.25, height: 0.12)
        let r = SurfaceRect(x: 0.258, y: 0.005, width: 0.25, height: 0.12).snapped(to: [left])
        #expect(abs(r.x - 0.25) < 1e-9 && r.y == 0)
    }

    @Test func boundariesBelongToTheZone() {
        let r = SurfaceRect(x: 0, y: 0, width: 0.1, height: 1)
        #expect(r.contains(.init(x: 0, y: 0)) && r.contains(.init(x: 0.1, y: 1)))
        #expect(!r.contains(.init(x: 0.1001, y: 0.5)))
    }

    @Test func distancesUseMillimetres() {
        let d = SurfaceSize(width: 100, height: 60).offset(from: .init(x: 0, y: 0), to: .init(x: 0.5, y: 0.5))
        #expect(d.dx == 50 && d.dy == 30)
    }
}

@Suite struct CatalogTests {
    @Test func identifiersAreUnique() {
        #expect(Set(ActionCatalog.all.map(\.id)).count == ActionCatalog.all.count)
    }

    @Test func everyActionIsDescribed() {
        for action in ActionCatalog.all {
            #expect(!action.name.isEmpty && !action.symbol.isEmpty)
            #expect(action.detail.hasSuffix("."), "\(action.id) needs a full sentence")
            #expect(Set(action.fields.map(\.key)).count == action.fields.count)
        }
    }

    @Test func defaultsUseGesturesTheirActionsAccept() throws {
        let zones = Defaults.configuration.everywhere + Defaults.strip() + ProfileTemplate.all.flatMap(\.zones)
        for zone in zones {
            for binding in zone.bindings {
                let action = try #require(ActionCatalog.descriptor(binding.action.id), "\(binding.action.id) is not in the catalog")
                #expect(action.style.accepts(binding.trigger), "\(zone.name): \(binding.trigger) cannot drive \(action.id)")
            }
            #expect(zone.frame == zone.frame.clamped())
        }
    }

    @Test func freshSetupNeedsNoPermission() {
        for zone in Defaults.configuration.everywhere where zone.isEnabled {
            for binding in zone.bindings {
                #expect(ActionCatalog.descriptor(binding.action.id)?.permissions.isEmpty == true, "\(binding.action.id) would ask for access on first run")
            }
        }
    }
}

@Suite struct ConfigurationTests {
    private var setup: Configuration {
        var c = Defaults.configuration
        c.profiles = [ProfileTemplate.editor.profile()]
        return c
    }

    @Test func matchesProfilesByBundleIdentifier() {
        #expect(setup.profile(for: "com.microsoft.vscode")?.name == "VS Code")
        #expect(setup.profile(for: "com.apple.Safari") == nil)
        #expect(setup.profile(for: nil) == nil)
    }

    @Test func disabledProfilesAreSkipped() {
        var c = setup
        c.profiles[0].isEnabled = false
        #expect(c.profile(for: "com.microsoft.VSCode") == nil)
        #expect(c.activeZones(for: "com.microsoft.VSCode") == c.activeZones(for: nil))
    }

    @Test func profileReplacesOneZoneAndInheritsTheRest() throws {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "p", name: "P", bundleIDs: ["x"])]
        var left = Defaults.leftEdge
        left.bindings = [.init(.slideVertical, action: Defaults.reference(.zoom))]
        c.update(left, in: "p")
        let zones = c.zones(in: c.profile(id: "p"))
        #expect(zones.first { $0.id == .leftEdge }?.origin == .changed)
        #expect(zones.first { $0.id == .rightEdge }?.origin == .everywhere)
        #expect(c.activeZones(for: "x").first { $0.id == .leftEdge }?.bindings.first?.action.id == .zoom)
        #expect(c.activeZones(for: nil).first { $0.id == .leftEdge }?.bindings.first?.action.id == .brightness)
        c.reset(.leftEdge, in: "p")
        #expect(c.zones(in: c.profile(id: "p")).allSatisfy { $0.origin == .everywhere })
    }

    @Test func profileKeepsOnlyWhatDiffers() throws {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "p", name: "P", bundleIDs: ["x"])]
        var left = Defaults.leftEdge
        left.bindings = [.init(.slideVertical, action: Defaults.reference(.zoom))]
        c.update(left, in: "p")
        let change = try #require(c.profiles[0].changes.first)
        #expect(change.frame == nil && change.name == nil && change.response == nil && change.bindings?.count == 1)
        // Widening the shared edge reaches the profile, whose action stays its own.
        var wide = Defaults.leftEdge
        wide.frame.width = 0.12
        c.update(wide, in: nil)
        let resolved = try #require(c.activeZones(for: "x").first { $0.id == .leftEdge })
        #expect(resolved.frame.width == 0.12 && resolved.bindings.first?.action.id == .zoom)
        // Putting everything back leaves nothing stored.
        c.update(wide, in: "p")
        #expect(c.profiles[0].changes.isEmpty)
    }

    @Test func removingASharedZoneInAProfileOnlySwitchesItOff() {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "p", name: "P", bundleIDs: ["x"])]
        c.remove(.leftEdge, in: "p")
        #expect(!c.activeZones(for: "x").contains { $0.id == .leftEdge })
        #expect(c.activeZones(for: nil).contains { $0.id == .leftEdge })
        #expect(c.zones(in: c.profile(id: "p")).contains { $0.id == .leftEdge && $0.origin == .changed && !$0.zone.isEnabled })
        c.remove(.leftEdge, in: nil)
        #expect(c.profiles[0].changes.isEmpty)
    }

    @Test func aZoneNeverAppearsTwice() throws {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "p", name: "P", bundleIDs: ["x"], inherits: false)]
        var left = Defaults.leftEdge
        left.name = "Mine"
        c.update(left, in: "p")
        c.profiles[0].inherits = true
        #expect(c.zones(in: c.profiles[0]).filter { $0.id == .leftEdge }.map(\.zone.name) == ["Mine"])
        left.name = "Still mine"
        c.update(left, in: "p")
        #expect(c.zones(in: c.profiles[0]).first { $0.id == .leftEdge }?.zone.name == "Still mine")
        // Removing its own version brings the shared one back.
        c.remove(.leftEdge, in: "p")
        #expect(c.zones(in: c.profiles[0]).first { $0.id == .leftEdge }?.origin == .everywhere)
    }

    @Test func anAppBelongsToOneProfile() {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "a", name: "A", bundleIDs: ["com.x"]), Profile(id: "b", name: "B", bundleIDs: [])]
        c.assign("COM.X", to: "b")
        #expect(c.profiles[0].bundleIDs.isEmpty && c.profile(for: "com.x")?.id == "b")
        c.assign("com.x", to: "b")
        #expect(c.profiles[1].bundleIDs.count == 1)
    }

    @Test func numbersStayInTheirRange() {
        let c = Configuration(everywhere: [Zone(name: "Z", frame: .full, bindings: [
            .init(.tap, action: .init(.skipForward, ["seconds": .number(1e300)])), .init(.hold, action: .init(.skipBack, ["seconds": .number(.nan)])),
        ])]).normalized()
        #expect(c.everywhere[0].bindings.map { $0.action.number("seconds") } == [120, 10])
    }

    @Test func profileCanStartFromNothing() {
        var c = Defaults.configuration
        c.profiles = [Profile(id: "p", name: "P", bundleIDs: ["x"], inherits: false)]
        #expect(c.activeZones(for: "x").isEmpty)
    }

    @Test func offZonesAndEmptyZonesStayQuiet() {
        #expect(!Defaults.configuration.activeZones(for: nil).contains { $0.id.hasPrefix("strip") })
        var c = Configuration(everywhere: [Zone(name: "Empty", frame: .full)])
        #expect(c.activeZones(for: nil).isEmpty)
        c.everywhere[0].bindings = [.init(.tap, action: .init(.mute))]
        #expect(c.activeZones(for: nil).count == 1)
    }

    @Test func normalizingDropsDuplicatesAndRepairsRanges() {
        var z = Defaults.leftEdge
        z.response.sensitivity = 90
        z.response.minimum = 0.9
        z.response.maximum = 0.2
        z.bindings += z.bindings
        let c = Configuration(everywhere: [z, z]).normalized()
        #expect(c.everywhere.count == 1)
        #expect(c.everywhere[0].bindings.count == 2)
        #expect(c.everywhere[0].response.sensitivity == SlideResponse.sensitivityRange.upperBound)
        #expect(c.everywhere[0].response.minimum < c.everywhere[0].response.maximum)
    }
}

@Suite struct StoreTests {
    private func temporaryStore() -> ConfigurationStore {
        ConfigurationStore(folder: FileManager.default.temporaryDirectory.appendingPathComponent("touchdeck-\(UUID().uuidString)"))
    }

    @Test func startsWithDefaults() {
        let (c, source) = temporaryStore().load()
        #expect(source == .firstRun && c == Defaults.configuration)
    }

    @Test func savesAndLoadsEverything() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        var c = Defaults.configuration
        c.profiles = ProfileTemplate.all.map { $0.profile() }
        c.gestures.apply(.careful)
        try store.save(c)
        let (loaded, source) = store.load()
        #expect(source == .saved && loaded == c.normalized())
    }

    @Test func fallsBackToTheBackupAndKeepsTheDamagedFile() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try store.save(Defaults.configuration)
        var changed = Defaults.configuration
        changed.everywhere[0].name = "Changed"
        try store.save(changed)
        try Data("{ not json".utf8).write(to: store.file)
        let (loaded, source) = store.load()
        #expect(source == .backup && loaded == Defaults.configuration)
        #expect(FileManager.default.fileExists(atPath: store.folder.appendingPathComponent("Setup damaged.json").path))
    }

    @Test func setupsFromANewerVersionAreKept() throws {
        let store = temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.folder) }
        try FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        let newer = Data(#"{"kind":"touchdeck.setup","setup":{"version":99}}"#.utf8)
        try newer.write(to: store.file)
        let (loaded, source) = store.load()
        #expect(source == .newer && loaded == Defaults.configuration)
        try store.save(loaded)
        #expect(try Data(contentsOf: store.folder.appendingPathComponent("Setup from a newer version.json")) == newer)
    }

    @Test func refusesOtherFilesAndNewerVersions() throws {
        #expect(throws: ConfigurationStore.StoreError.notATouchDeckFile) { try ConfigurationStore.decode(Data("{}".utf8)) }
        let newer = Data(#"{"kind":"touchdeck.setup","setup":{"version":99}}"#.utf8)
        #expect(throws: ConfigurationStore.StoreError.newerVersion(99)) { try ConfigurationStore.decode(newer) }
    }

    @Test func onlyActionsThatReachOutsideNeedApproval() {
        let here = Defaults.reference(.shell, ["command": .text("./run.sh")])
        let elsewhere = Defaults.reference(.shell, ["command": .text("./run.sh"), "folder": .text("~/Downloads")])
        #expect(here.approvalKey != nil && here.approvalKey != elsewhere.approvalKey)
        #expect(elsewhere.approvalText?.contains("~/Downloads") == true)
        #expect(Defaults.reference(.openProject, ["folder": .text("~/x.command")]).approvalKey != nil)
        #expect(Defaults.reference(.runShortcut, ["name": .text("Focus")]).approvalKey == "shortcut:Focus")
        #expect(Defaults.reference(.openURL, ["url": .text("https://example.com")]).approvalKey != nil)
        #expect(ActionReference(.volume).approvalKey == nil && Defaults.reference(.shell).approvalKey == nil)
    }

    @Test func importListsCommandsAndUnknownActions() throws {
        var c = Defaults.configuration
        c.everywhere[0].set(.init(.tap, action: Defaults.reference(.shell, ["command": .text("rm -rf ~/x")])))
        c.everywhere[0].set(.init(.hold, action: .init("future.action")))
        let preview = try ImportPreview(data: ConfigurationStore.encode(c))
        #expect(preview.needsApproval.compactMap { $0.text("command") } == ["rm -rf ~/x"])
        #expect(preview.unknownActions == ["future.action"])
    }
}
