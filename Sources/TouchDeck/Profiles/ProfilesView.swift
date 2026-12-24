import SwiftUI
import TouchDeckCore
import TouchDeckSystem

struct ProfilesView: View {
    @Bindable var model: AppModel
    @State private var selection: String?
    @State private var addsApp = false

    private var suggestions: [ProfileTemplate] {
        let installed = model.services.installedApps.all.map(\.bundleID)
        let used = Set(model.configuration.profiles.flatMap(\.bundleIDs).map { $0.lowercased() })
        return ProfileTemplate.all.filter { template in
            template.bundleIDs.contains { id in installed.contains { $0.caseInsensitiveCompare(id) == .orderedSame } && !used.contains(id.lowercased()) }
                && model.configuration.profile(id: "template.\(template.id)") == nil
        }
    }

    var body: some View {
        Page("App Profiles", subtitle: "Zones that change when a certain app is in front.", controls: {
            Button("Add App") { addsApp = true }
                .popover(isPresented: $addsApp, arrowEdge: .bottom) {
                    AppList(apps: model.services.installedApps, selected: Set(model.configuration.profiles.flatMap(\.bundleIDs))) { id in
                        addsApp = false
                        add(id)
                    }
                    .frame(width: 280, height: 360)
                }
        }) {
            Divider()
            HStack(spacing: 0) {
                list.frame(width: 300)
                Divider()
                if let profile = model.configuration.profile(id: selection) {
                    ProfileDetail(model: model, profile: profile) { selection = nil }.id(profile.id)
                } else {
                    EmptyState(symbol: "square.on.square", title: model.configuration.profiles.isEmpty ? "No profiles yet" : "No profile selected",
                               detail: "A profile starts from the zones you use everywhere and changes only what you choose.")
                }
            }
        }
        .task { await model.services.installedApps.load() }
        .onAppear { if selection == nil { selection = model.activeProfile?.id ?? model.configuration.profiles.first?.id } }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(model.configuration.profiles) { profile in
                    HStack(spacing: Space.xs) {
                        Button { selection = profile.id } label: { ProfileLine(model: model, profile: profile) }
                            .buttonStyle(SelectableRow(isSelected: selection == profile.id))
                        Toggle(profile.name, isOn: Binding(get: { profile.isEnabled }, set: { on in
                            model.edit(on ? "Turn On Profile" : "Turn Off Profile") { if let i = $0.profiles.firstIndex(where: { $0.id == profile.id }) { $0.profiles[i].isEnabled = on } }
                        }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                    }
                }
                if !suggestions.isEmpty {
                    SectionTitle("Ready-made for your apps").padding(.horizontal, Space.s).padding(.top, Space.l).padding(.bottom, Space.xs)
                    ForEach(suggestions) { template in
                        HStack(alignment: .top, spacing: Space.s) {
                            SymbolTile(symbol: template.symbol, size: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template.name).font(.label)
                                Text(template.detail).font(.small).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                            Button("Add") { add(template) }.controlSize(.small)
                        }
                        .padding(.horizontal, Space.s).padding(.vertical, 6)
                    }
                }
            }
            .padding(Space.m)
            .padding(.leading, Space.s)
        }
    }

    private func add(_ template: ProfileTemplate) {
        let profile = template.profile(for: model.services.installedApps.all.map(\.bundleID))
        model.edit("Add \(template.name) Profile") { setup in
            // Apps that already have a profile keep it.
            let taken = Set(setup.profiles.flatMap(\.bundleIDs).map { $0.lowercased() })
            var new = profile
            new.bundleIDs.removeAll { taken.contains($0.lowercased()) }
            setup.profiles.append(new)
        }
        selection = profile.id
    }

    private func add(_ bundleID: String) {
        if let existing = model.configuration.profiles.first(where: { $0.bundleIDs.contains(bundleID) }) {
            selection = existing.id
            return
        }
        let profile = Profile(name: model.services.installedApps.name(for: bundleID) ?? bundleID, bundleIDs: [bundleID])
        model.edit("Add Profile") { $0.profiles.append(profile) }
        selection = profile.id
    }
}

private struct ProfileLine: View {
    var model: AppModel
    var profile: Profile

    var body: some View {
        HStack(spacing: Space.s) {
            if let id = profile.bundleIDs.first, let icon = model.services.installedApps.icon(for: id) {
                Image(nsImage: icon).resizable().frame(width: 28, height: 28)
            } else {
                SymbolTile(symbol: "app.dashed", size: 28)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(profile.name).font(.label).lineLimit(1)
                Text(caption).font(.small).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .opacity(profile.isEnabled ? 1 : 0.55)
    }

    private var caption: String {
        if model.activeProfile?.id == profile.id { return "In use now" }
        let changes = profile.zones.count + profile.changes.count
        return changes == 0 ? "Same as Everywhere" : changes == 1 ? "1 zone changed" : "\(changes) zones changed"
    }
}

private struct ProfileDetail: View {
    @Bindable var model: AppModel
    var profile: Profile
    var onDelete: () -> Void
    @State private var addsApp = false

    private var changed: [ResolvedZone] { model.configuration.zones(in: profile).filter { $0.origin != .everywhere } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack {
                    CommitField(text: profile.name, prompt: "Name") { name in change("Rename Profile") { $0.name = name } }
                        .font(.system(size: 15, weight: .semibold)).textFieldStyle(.plain)
                    Button("Edit Zones") {
                        model.editedProfileID = profile.id
                        model.selectedZoneID = nil
                        model.destination = .studio
                    }
                }
                VStack(spacing: 0) {
                    Hairline()
                    Row("Start from Everywhere", detail: profile.inherits ? "Zones you did not change here follow Everywhere." : "Only the zones made for this profile are used.") {
                        Toggle("Start from Everywhere", isOn: Binding(get: { profile.inherits }, set: { v in change("Change Inheritance") { $0.inherits = v } }))
                            .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                    Hairline()
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack {
                        SectionTitle("Apps")
                        Spacer()
                        Button("Add App") { addsApp = true }.controlSize(.small)
                            .popover(isPresented: $addsApp, arrowEdge: .bottom) {
                                AppList(apps: model.services.installedApps, selected: Set(profile.bundleIDs)) { id in
                                    addsApp = false
                                    model.edit("Add App") { $0.assign(id, to: profile.id) }
                                }
                                .frame(width: 280, height: 360)
                            }
                    }
                    ForEach(profile.bundleIDs, id: \.self) { id in
                        HStack(spacing: Space.s) {
                            if let icon = model.services.installedApps.icon(for: id) { Image(nsImage: icon).resizable().frame(width: 22, height: 22) }
                            Text(model.services.installedApps.name(for: id) ?? id).font(.label)
                            Spacer()
                            Button { change("Remove App") { $0.bundleIDs.removeAll { $0 == id } } } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).foregroundStyle(.secondary).disabled(profile.bundleIDs.count == 1).help("Remove from this profile")
                        }
                        .padding(.vertical, 2)
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    SectionTitle("Zones changed here")
                    if changed.isEmpty { Text("None yet. Choose Edit Zones to change one for this app only.").font(.detail).foregroundStyle(.secondary) }
                    ForEach(changed) { item in
                        HStack(spacing: Space.s) {
                            let action = item.zone.bindings.first.flatMap { model.registry.descriptor($0.action.id) }
                            SymbolTile(symbol: action?.symbol ?? "plus", size: 24)
                            Text(item.zone.name).font(.label)
                            Text(item.zone.isEnabled ? action?.name ?? "No gesture yet" : "Off here").font(.detail).foregroundStyle(.secondary)
                            Spacer()
                            if item.origin != .added {
                                Button("Use Everywhere’s") { model.edit("Reset Zone") { $0.reset(item.id, in: profile.id) } }.controlSize(.small)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                Button("Delete Profile", role: .destructive) {
                    model.edit("Delete Profile") { $0.profiles.removeAll { $0.id == profile.id } }
                    if model.editedProfileID == profile.id { model.editedProfileID = nil }
                    onDelete()
                }
                .controlSize(.small)
            }
            .padding(Space.xl)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func change(_ name: String, _ edit: (inout Profile) -> Void) {
        model.edit(name) { setup in
            guard let i = setup.profiles.firstIndex(where: { $0.id == profile.id }) else { return }
            edit(&setup.profiles[i])
        }
    }
}
