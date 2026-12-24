import SwiftUI
import TouchDeckCore
import TouchDeckSystem

struct StudioView: View {
    @Bindable var model: AppModel
    @State private var isTesting = false
    /// A frame being dragged. Saved once, when the drag ends.
    @State private var draft: ZoneDraft?
    @Environment(\.undoManager) private var undoManager

    private var profile: Profile? { model.configuration.profile(id: model.editedProfileID) }

    private var zones: [ResolvedZone] {
        model.configuration.zones(in: profile).map { item in
            guard let draft, draft.id == item.id else { return item }
            var moved = item
            moved.zone.frame = draft.frame
            return moved
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            canvas
            Divider()
            inspector.frame(width: 312)
        }
        .onAppear { model.undoManager = undoManager }
        .onChange(of: isTesting) { _, testing in
            model.previewsEditedProfile = testing
            if testing { model.beginLive() } else { model.endLive() }
        }
        .onDisappear { if isTesting { isTesting = false; model.previewsEditedProfile = false; model.endLive() } }
    }

    // MARK: Canvas

    private var canvas: some View {
        Page("Trackpad Studio", controls: {
            Toggle("Test", isOn: $isTesting)
                .toggleStyle(.button)
                .help("See your fingers on the drawing and try the zones for real")
            AddZoneMenu(model: model)
        }) {
            ProfileMenu(model: model).padding(.horizontal, Space.page)
            GeometryReader { proxy in
                TrackpadView(
                    surface: model.surface, zones: zones.reversed(), appearance: appearance,
                    contacts: isTesting ? model.live.contacts : [], showsKeyboard: true, showsLabels: true, onSelect: nil
                ) { size in
                    if !isTesting {
                        ZoneEditingLayer(model: model, zones: zones, size: size, draft: $draft)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .padding(.horizontal, Space.page)
            .padding(.vertical, Space.m)
            .frame(maxWidth: 860)
            .frame(maxWidth: .infinity)
            StudioStatus(model: model, isTesting: isTesting, selected: zones.first { $0.id == model.selectedZoneID })
                .padding(.horizontal, Space.page)
                .padding(.bottom, Space.l)
        }
        .frame(minWidth: 440)
    }

    private func appearance(_ item: ResolvedZone) -> ZoneAppearance {
        var active = false
        if isTesting, case .active(let zone, _) = model.live.verdict { active = zone == item.id }
        return ZoneAppearance(isSelected: !isTesting && model.selectedZoneID == item.id, isActive: active,
                              isDimmed: !item.zone.isEnabled || item.origin == .hidden)
    }

    // MARK: Inspector

    @ViewBuilder private var inspector: some View {
        if let item = zones.first(where: { $0.id == model.selectedZoneID }) {
            ZoneInspector(model: model, item: item, profile: profile).id("\(model.editedProfileID ?? "")/\(item.id)")
        } else {
            ZoneList(model: model, zones: zones, profile: profile)
        }
    }
}

struct ZoneDraft: Equatable {
    var id: ZoneID
    var frame: SurfaceRect
}

/// Which setup is being edited.
struct ProfileMenu: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: Space.s) {
            Picker("Editing", selection: $model.editedProfileID) {
                Text("Everywhere").tag(String?.none)
                if !model.configuration.profiles.isEmpty {
                    Divider()
                    ForEach(model.configuration.profiles) { Text($0.name).tag(String?.some($0.id)) }
                }
            }
            .pickerStyle(.menu)
            .fixedSize()
            if let profile = model.configuration.profile(id: model.editedProfileID) {
                Text(profile.inherits ? "Starts from Everywhere. Changes here stay in \(profile.name)." : "Does not use the zones from Everywhere.")
                    .font(.detail).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .onChange(of: model.editedProfileID) { _, _ in model.selectedZoneID = nil }
    }
}

private struct AddZoneMenu: View {
    var model: AppModel

    var body: some View {
        Menu("Add Zone") {
            Section("Edges") {
                add(Defaults.leftEdge)
                add(Defaults.rightEdge)
                add(Defaults.bottomEdge)
            }
            Section("Sets") {
                Button("Shortcut strip along the top") { addAll(Defaults.strip(), named: "Add Shortcut Strip") }
                Button("Four corners") { addAll(Self.corners, named: "Add Corners") }
            }
            Section {
                Button("Zone in the middle") {
                    let zone = Zone(name: freshName, frame: .init(x: 0.38, y: 0.36, width: 0.24, height: 0.28))
                    model.update(zone, named: "Add Zone")
                    model.selectedZoneID = zone.id
                }
            }
        }
        .fixedSize()
    }

    private func add(_ zone: Zone) -> some View {
        Button(zone.name) {
            // Adding an edge that is hidden or off brings it back.
            addAll([zone], named: "Add \(zone.name)")
        }
    }

    private func addAll(_ zones: [Zone], named name: String) {
        model.edit(name) { setup in
            for var zone in zones {
                zone.isEnabled = true
                if let id = model.editedProfileID, let i = setup.profiles.firstIndex(where: { $0.id == id }) { setup.profiles[i].hidden.remove(zone.id) }
                let existing = setup.zones(in: setup.profile(id: model.editedProfileID)).first { $0.id == zone.id }
                if var kept = existing?.zone {
                    kept.isEnabled = true
                    zone = kept
                }
                setup.update(zone, in: model.editedProfileID)
            }
        }
        model.selectedZoneID = zones.first?.id
    }

    private var freshName: String {
        let names = Set(model.configuration.zones(in: model.configuration.profile(id: model.editedProfileID)).map(\.zone.name))
        return (1...).lazy.map { "Zone \($0)" }.first { !names.contains($0) } ?? "Zone"
    }

    static let corners: [Zone] = {
        let w = 0.11, h = 0.17
        func corner(_ id: String, _ name: String, _ x: Double, _ y: Double, _ action: ActionReference) -> Zone {
            Zone(id: "corner.\(id)", name: name, frame: .init(x: x, y: y, width: w, height: h), bindings: [.init(.doubleTap, action: action)])
        }
        return [
            corner("topLeft", "Top left corner", 0, 0, .init(.missionControl)),
            corner("topRight", "Top right corner", 1 - w, 0, .init(.showDesktop)),
            corner("bottomLeft", "Bottom left corner", 0, 1 - h, .init(.previousTrack)),
            corner("bottomRight", "Bottom right corner", 1 - w, 1 - h, .init(.nextTrack)),
        ]
    }()
}

/// One line under the drawing: what a test touch did, or how to use the editor.
private struct StudioStatus: View {
    var model: AppModel
    var isTesting: Bool
    var selected: ResolvedZone?

    var body: some View {
        HStack(spacing: Space.s) {
            Text(text).font(.detail).foregroundStyle(.secondary).lineLimit(2)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 32, alignment: .topLeading)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var text: String {
        guard isTesting else {
            guard let zone = selected?.zone else { return "Click a zone to change it. Drag on empty glass to draw a new one." }
            return "\(zone.name), \(model.surface.describe(zone.frame)). Drag to move it, or pull a handle to resize it."
        }
        switch model.inputStatus {
        case .running: break
        case .noTrackpad: return "No trackpad is connected."
        case .failed(let why): return why
        case .paused, .stopped: return "TouchDeck is off. Turn it on in the Overview to test."
        }
        switch model.live.verdict {
        case .idle: return "Touch the trackpad to try your zones. Actions run for real."
        case .considering(let id): return "\(name(id)): waiting to see what your finger does."
        case .active(let id, let trigger): return "\(name(id)): \(trigger.title.lowercased())."
        case .ignored(let reason): return reason.explanation
        }
    }

    private func name(_ id: ZoneID) -> String {
        model.configuration.zones(in: model.configuration.profile(id: model.editedProfileID)).first { $0.id == id }?.zone.name ?? "Zone"
    }
}

extension SurfaceSize {
    func describe(_ frame: SurfaceRect) -> String {
        "\(Int((frame.width * width).rounded())) × \(Int((frame.height * height).rounded())) mm"
    }
}

extension GestureTrigger {
    var title: String {
        switch self {
        case .slideVertical: "Slide up or down"
        case .slideHorizontal: "Slide left or right"
        case .holdSlideVertical: "Rest, then slide up or down"
        case .holdSlideHorizontal: "Rest, then slide left or right"
        case .swipeUp: "Swipe up"
        case .swipeDown: "Swipe down"
        case .swipeLeft: "Swipe left"
        case .swipeRight: "Swipe right"
        case .tap: "Tap"
        case .doubleTap: "Double tap"
        case .hold: "Hold"
        }
    }

    var symbol: String {
        switch self {
        case .slideVertical, .holdSlideVertical: "arrow.up.and.down"
        case .slideHorizontal, .holdSlideHorizontal: "arrow.left.and.right"
        case .swipeUp: "arrow.up"
        case .swipeDown: "arrow.down"
        case .swipeLeft: "arrow.left"
        case .swipeRight: "arrow.right"
        case .tap: "hand.tap"
        case .doubleTap: "2.circle"
        case .hold: "circle.circle"
        }
    }
}

extension TouchRejection {
    var explanation: String {
        switch self {
        case .outsideZones: "Outside every zone, so macOS handles this touch."
        case .noGestureForModifiers: "This zone has no gesture for the keys you are holding."
        case .tooManyFingers: "More than one finger, so macOS handles this touch."
        case .palm: "Ignored: the contact is as wide as a palm."
        case .typing: "Ignored: you typed a moment ago."
        case .wrongDirection: "Moved in a direction this zone does not use, so the pointer follows your finger."
        case .tooSlow: "Too slow for a tap, and this zone has no hold gesture."
        case .clicked: "That was a click, so TouchDeck left it alone."
        case .paused: "TouchDeck is off."
        case .interrupted: "The touch was interrupted."
        case .coolingDown: "Too soon after the last gesture in this zone."
        }
    }
}
