import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// What each edge does right now, in the app that is in front.
struct OverviewView: View {
    @Bindable var model: AppModel

    private var profile: Profile? { model.activeProfile }
    private var zones: [ResolvedZone] {
        model.configuration.zones(in: profile).filter { $0.zone.isEnabled && !$0.zone.bindings.isEmpty }
    }

    var body: some View {
        Page("Overview", controls: {
            HStack(spacing: Space.m) {
                StatusLabel(text: status.text, tone: status.tone)
                Toggle("TouchDeck", isOn: Binding(get: { model.preferences.isOn }, set: { model.setOn($0) }))
                    .labelsHidden().toggleStyle(.switch)
                    .accessibilityLabel("TouchDeck on or off")
            }
        }) {
            ScrollView {
                VStack(spacing: Space.xl) {
                    LabelledTrackpad(model: model, zones: zones).opacity(model.preferences.isOn ? 1 : 0.45)
                    VStack(spacing: 0) {
                        Hairline()
                        frontApp
                        Hairline()
                        if [.backup, .reset, .newer].contains(model.loadedFrom) { recovered; Hairline() }
                        if let problem = model.saveProblem { attention(problem, detail: nil) { Button("Try Again") { model.saveNow() } }; Hairline() }
                        ForEach(model.missingPermissions, id: \.key) { permission in
                            PermissionRow(model: model, permission: permission)
                            Hairline()
                        }
                    }
                }
                .padding(.horizontal, Space.page)
                .padding(.bottom, Space.page)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var status: (text: String, tone: StatusLabel.Tone) {
        guard model.preferences.isOn else { return ("Off", .off) }
        switch model.inputStatus {
        case .running(.system): return ("On", .good)
        case .running(.window): return ("On in this window only", .attention)
        case .noTrackpad: return ("No trackpad connected", .attention)
        case .failed: return ("Cannot read the trackpad", .attention)
        case .paused, .stopped: return ("Off", .off)
        }
    }

    private var frontApp: some View {
        Row(model.services.frontmost.name ?? "No app in front",
            detail: profile.map { "Uses the \($0.name) profile" } ?? "Uses the zones from Everywhere") {
            HStack(spacing: Space.s) {
                if let icon = model.services.frontmost.icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24).accessibilityHidden(true) }
                Button("Edit Zones") {
                    model.editedProfileID = profile?.id
                    model.selectedZoneID = nil
                    model.destination = .studio
                }
            }
        }
    }

    private var recovered: some View {
        let isNewer = model.loadedFrom == .newer
        return attention(isNewer ? "Your setup was made by a newer TouchDeck, so this one started from the default setup."
                  : model.loadedFrom == .backup ? "Your setup file was damaged, so TouchDeck used the backup." : "Your setup file was damaged, so TouchDeck started from the default setup.",
                  detail: isNewer ? "Your file is kept as “Setup from a newer version.json”." : "The damaged file is kept as “Setup damaged.json”.") {
            Button("Show in Finder") { NSWorkspace.shared.open(model.setupFolder) }
        }
    }

    private func attention<B: View>(_ title: String, detail: String?, @ViewBuilder button: () -> B) -> some View {
        Row(title, detail: detail) { button() }
    }
}

/// The drawing with its edges named beside it.
struct LabelledTrackpad: View {
    var model: AppModel
    var zones: [ResolvedZone]
    var padWidth: CGFloat = 400
    /// Clicking a zone opens it in the Studio.
    var opensStudio = true

    var body: some View {
        let height = padWidth / CGFloat(max(1.2, model.surface.aspectRatio)) + padWidth * 0.1
        VStack(spacing: Space.m) {
            HStack(alignment: .center, spacing: Space.l) {
                label(side { $0.x < 0.01 && $0.maxX < 0.5 && $0.height > 0.3 }, .trailing).frame(maxWidth: .infinity, alignment: .trailing)
                TrackpadView(surface: model.surface, zones: zones.reversed(), showsLabels: true, onSelect: opensStudio ? { id in
                    guard let id else { return }
                    model.editedProfileID = model.activeProfile?.id
                    model.selectedZoneID = id
                    model.destination = .studio
                } : nil)
                .frame(width: padWidth, height: height)
                label(side { $0.maxX > 0.99 && $0.x > 0.5 && $0.height > 0.3 }, .leading).frame(maxWidth: .infinity, alignment: .leading)
            }
            label(side { $0.maxY > 0.99 && $0.width > 0.5 }, .center)
        }
        .padding(.top, Space.s)
    }

    private func side(_ matches: (SurfaceRect) -> Bool) -> Zone? { zones.first { matches($0.zone.frame) }?.zone }

    @ViewBuilder private func label(_ zone: Zone?, _ alignment: HorizontalAlignment) -> some View {
        if let zone {
            VStack(alignment: alignment, spacing: 3) {
                ForEach(zone.bindings.prefix(3)) { binding in
                    let isMain = binding.id == zone.bindings.first?.id
                    VStack(alignment: alignment, spacing: 0) {
                        Text(model.registry.descriptor(binding.action.id)?.name ?? "").font(isMain ? .sectionTitle : .detail)
                        Text(sentence(binding)).font(.small).foregroundStyle(.secondary)
                    }
                    .multilineTextAlignment(alignment == .trailing ? .trailing : alignment == .leading ? .leading : .center)
                    .padding(.bottom, 3)
                }
            }
        } else {
            Color.clear.frame(height: 1)
        }
    }

    private func sentence(_ binding: GestureBinding) -> String {
        binding.trigger.title + (binding.modifiers.isEmpty ? "" : " with\u{00A0}\(binding.modifiers.symbols.trimmingCharacters(in: .whitespaces))")
    }
}

/// One kind of access: why, whether it is granted, and the button to change that.
struct PermissionRow: View {
    var model: AppModel
    var permission: Permission

    var body: some View {
        let status = model.services.permissions.status(for: permission)
        let isLimited = permission == .accessibility && model.services.permissions.accessibilityIsLimited
        Row(title, detail: [permission.reason, permission.limit, status == .granted ? nil : permission.steps].compactMap { $0 }.joined(separator: " ")) {
            HStack(spacing: Space.m) {
                StatusLabel(text: status == .granted ? "Allowed" : isLimited ? "Some apps only" : status == .denied ? "Not allowed" : "Not asked yet", tone: status == .granted ? .good : .attention)
                switch status {
                case .granted: EmptyView()
                case .denied: Button("Open Settings") { model.services.permissions.openSettings(for: permission) }
                case .notAsked: Button("Allow") { model.services.permissions.request(permission) }
                }
            }
        }
    }

    private var title: String {
        if case .automation(let id) = permission { return "Automation for \(model.services.installedApps.name(for: id) ?? id)" }
        return permission.title
    }
}
