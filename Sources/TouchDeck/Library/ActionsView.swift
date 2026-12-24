import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// Everything a gesture can do, where it is used, and what it needs.
struct ActionsView: View {
    @Bindable var model: AppModel
    @State private var query = ""
    @State private var selection: ActionID? = .brightness

    private var groups: [(ActionCategory, [ActionDescriptor])] {
        let all = model.registry.descriptors.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.detail.localizedCaseInsensitiveContains(query)
        }
        return ActionCategory.allCases.compactMap { c in
            let items = all.filter { $0.category == c }
            return items.isEmpty ? nil : (c, items)
        }
    }

    var body: some View {
        Page("Actions", controls: {
            TextField("Search", text: $query).textFieldStyle(.roundedBorder).frame(width: 180)
        }) {
            Divider()
            HStack(spacing: 0) {
                list.frame(width: 330)
                Divider()
                if let action = selection.flatMap(model.registry.descriptor) {
                    ActionDetail(model: model, action: action).id(action.id)
                } else {
                    EmptyState(symbol: "bolt", title: "No action selected", detail: "Choose an action to see what it does and where it is used.")
                }
            }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 1) {
                ForEach(groups, id: \.0) { category, items in
                    SectionTitle(category.title).padding(.horizontal, Space.s).padding(.top, Space.l).padding(.bottom, Space.xs)
                    ForEach(items) { action in
                        Button { selection = action.id } label: { ActionLine(action: action, availability: model.registry.availability(of: action.defaultReference)) }
                            .buttonStyle(SelectableRow(isSelected: selection == action.id))
                    }
                }
                if groups.isEmpty { Text("No action matches “\(query)”.").font(.detail).foregroundStyle(.secondary).padding(Space.l) }
            }
            .padding(.horizontal, Space.m)
            .padding(.leading, Space.s)
            .padding(.bottom, Space.l)
        }
    }
}

private struct ActionDetail: View {
    var model: AppModel
    var action: ActionDescriptor

    private struct Use: Identifiable {
        var id: String
        var zone: Zone
        var profile: Profile?
        var binding: GestureBinding
    }

    private var uses: [Use] {
        func find(_ zones: [Zone], _ profile: Profile?) -> [Use] {
            zones.flatMap { zone in
                zone.bindings.filter { $0.action.id == action.id }.map { Use(id: "\(profile?.id ?? "")/\(zone.id)/\($0.id)", zone: zone, profile: profile, binding: $0) }
            }
        }
        return find(model.configuration.everywhere, nil) + model.configuration.profiles.flatMap { find($0.zones, $0) }
    }

    /// Actions that still need a choice, such as a link, cannot be tried from here.
    private var canTry: Bool {
        action.style == .command && !action.fields.contains { if case .text(let v) = $0.defaultValue { v.isEmpty } else { false } }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack(spacing: Space.m) {
                    SymbolTile(symbol: action.symbol, size: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(action.name).font(.system(size: 15, weight: .semibold))
                        Text(action.detail).font(.label).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: Space.s)
                    if canTry { Button("Try It") { model.runner.run(action.defaultReference) } }
                }
                VStack(spacing: 0) {
                    Hairline()
                    Row("Works with") { Text(gestures).font(.label).foregroundStyle(.secondary) }
                    Hairline()
                    if case .unavailable(let why) = model.registry.availability(of: action.defaultReference) {
                        Row("Not available", detail: why) { EmptyView() }
                        Hairline()
                    }
                    ForEach(action.permissions, id: \.key) { permission in
                        PermissionRow(model: model, permission: permission)
                        Hairline()
                    }
                    if let caution = action.caution {
                        Row("Before you use it", detail: caution) { EmptyView() }
                        Hairline()
                    }
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    SectionTitle("Used by")
                    if uses.isEmpty {
                        Text("No zone uses this yet. Select a zone in Trackpad Studio, add a gesture and choose this action.").font(.detail).foregroundStyle(.secondary)
                        Button("Open Trackpad Studio") { model.destination = .studio }.padding(.top, Space.xs)
                    }
                    ForEach(uses) { use in
                        Button {
                            model.editedProfileID = use.profile?.id
                            model.destination = .studio
                            // The profile menu clears the selection when it changes, so select afterwards.
                            DispatchQueue.main.async { model.selectedZoneID = use.zone.id }
                        } label: {
                            HStack {
                                Image(systemName: use.binding.trigger.symbol).font(.system(size: 11)).frame(width: 18).foregroundStyle(.secondary)
                                Text(use.zone.name).font(.label)
                                Text(use.binding.trigger.title + (use.binding.modifiers.isEmpty ? "" : " " + use.binding.modifiers.symbols)).font(.detail).foregroundStyle(.secondary)
                                Spacer()
                                Text(use.profile?.name ?? "Everywhere").font(.detail).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(SelectableRow())
                        .padding(.horizontal, -Space.s)
                    }
                }
            }
            .padding(Space.xl)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var gestures: String {
        switch action.style {
        case .level, .scrub: "Slides, following your finger"
        case .step: "Slides, one step at a time"
        case .command: "Taps, holds and swipes"
        }
    }
}
