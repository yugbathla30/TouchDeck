import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// Shown when no zone is selected: every zone, in the order that decides ties.
struct ZoneList: View {
    @Bindable var model: AppModel
    var zones: [ResolvedZone]
    var profile: Profile?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Zones").padding(.horizontal, Space.l).padding(.top, Space.xl).padding(.bottom, Space.s)
            if zones.isEmpty {
                EmptyState(symbol: "rectangle.dashed", title: "No zones here", detail: "Drag on the glass to draw one, or choose Add Zone.")
            } else {
                ScrollView {
                    VStack(spacing: 1) {
                        ForEach(zones) { item in
                            HStack(spacing: Space.xs) {
                                Button { model.selectedZoneID = item.id } label: { row(item) }
                                    .buttonStyle(SelectableRow())
                                Toggle(item.zone.name, isOn: enabled(item))
                                    .labelsHidden().toggleStyle(.switch).controlSize(.mini)
                            }
                        }
                    }
                    .padding(.horizontal, Space.s)
                    .padding(.trailing, Space.xs)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ item: ResolvedZone) -> some View {
        let action = item.zone.bindings.first.flatMap { model.registry.descriptor($0.action.id) }
        return HStack(spacing: Space.s) {
            SymbolTile(symbol: action?.symbol ?? "plus", size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.zone.name).font(.label).lineLimit(1)
                Text(caption(item, action)).font(.small).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .opacity(item.zone.isEnabled ? 1 : 0.55)
    }

    private func caption(_ item: ResolvedZone, _ action: ActionDescriptor?) -> String {
        let what = action?.name ?? "No gesture yet"
        guard profile != nil else { return what }
        switch item.origin {
        case .everywhere: return what
        case .changed: return item.zone.isEnabled ? "\(what), changed here" : "Off here"
        case .added: return "\(what), only here"
        }
    }

    private func enabled(_ item: ResolvedZone) -> Binding<Bool> {
        Binding(get: { item.zone.isEnabled }, set: { model.setZone(item, enabled: $0) })
    }
}

extension AppModel {
    /// In a profile this changes the zone for that profile's apps only.
    func setZone(_ item: ResolvedZone, enabled: Bool) {
        var zone = item.zone
        zone.isEnabled = enabled
        update(zone, named: enabled ? "Turn On \(zone.name)" : "Turn Off \(zone.name)")
    }
}

struct ZoneInspector: View {
    @Bindable var model: AppModel
    var item: ResolvedZone
    var profile: Profile?
    @State private var openBinding: GestureBinding.ID?
    /// The gesture whose last choice was already taken by another one in this zone.
    @State private var clash: GestureBinding.ID?

    private var zone: Zone { item.zone }
    private var hasSlides: Bool { zone.bindings.contains { $0.trigger.isContinuous } }
    private var hasLevels: Bool { zone.bindings.contains { model.registry.descriptor($0.action.id)?.style == .level } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.l) {
                header
                if profile != nil { origin }
                gestures
                if hasSlides { feel }
                position
                Hairline()
                Button(role: .destructive) { remove() } label: {
                    Text(profile != nil && item.origin != .added ? "Turn off in \(profile?.name ?? "this profile")" : "Delete zone")
                }
                .controlSize(.small)
            }
            .padding(.horizontal, Space.l)
            .padding(.vertical, Space.l)
        }
        .onDeleteCommand(perform: remove)
    }

    /// A plain slide or tap in the middle of the trackpad looks exactly like pointing.
    private var isEasilyMistaken: Bool {
        let f = zone.frame
        guard f.x > 0.02, f.y > 0.02, f.maxX < 0.98, f.maxY < 0.98 else { return false }
        return zone.bindings.contains { $0.modifiers.isEmpty && $0.fingers == 1 && !$0.trigger.startsWithHold && $0.trigger != .doubleTap && $0.trigger != .hold }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: Space.s) {
            Button { model.selectedZoneID = nil } label: { Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold)) }
                .buttonStyle(.borderless)
                .help("All zones")
                .accessibilityLabel("All zones")
            CommitField(text: zone.name, prompt: "Name") { name in change("Rename Zone") { $0.name = name } }
                .font(.system(size: 14, weight: .semibold))
                .textFieldStyle(.plain)
            Toggle("On", isOn: Binding(get: { zone.isEnabled }, set: { model.setZone(item, enabled: $0) }))
                .labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }

    @ViewBuilder private var origin: some View {
        switch item.origin {
        case .everywhere:
            Text("Same as Everywhere. A change here applies only in \(profile?.name ?? "this profile").").font(.detail).foregroundStyle(.secondary)
        case .changed:
            HStack {
                Text(zone.isEnabled ? "Changed for \(profile?.name ?? "this profile")." : "Off in this profile.").font(.detail).foregroundStyle(.secondary)
                Spacer()
                Button("Use Everywhere’s") { if let id = profile?.id { model.edit("Reset Zone") { $0.reset(zone.id, in: id) } } }.controlSize(.small)
            }
        case .added:
            Text("Exists only in \(profile?.name ?? "this profile").").font(.detail).foregroundStyle(.secondary)
        }
    }

    // MARK: Gestures

    private var gestures: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack {
                SectionTitle("Gestures")
                Spacer()
                Menu("Add") {
                    ForEach(GestureTrigger.allCases, id: \.self) { trigger in
                        Button(trigger.title, systemImage: trigger.symbol) { add(trigger) }
                            .disabled(zone.binding(for: trigger) != nil && zone.binding(for: trigger, modifiers: .option) != nil)
                    }
                }
                .controlSize(.small).fixedSize()
            }
            if zone.bindings.isEmpty {
                Text("This zone does nothing yet. Add a gesture to choose what it does.").font(.detail).foregroundStyle(.secondary)
            }
            if isEasilyMistaken {
                Text("This zone is away from the edges, where you also move the pointer. Rest first, hold a key or use a double tap to avoid surprises.")
                    .font(.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(zone.bindings) { binding in
                    if binding.id != zone.bindings.first?.id { Hairline() }
                    BindingRow(model: model, binding: binding, isOpen: openBinding == binding.id, clashes: clash == binding.id) {
                        withAnimation(Motion.settle) { openBinding = openBinding == binding.id ? nil : binding.id }
                    } onChange: { edit in
                        changeBinding(binding.id, edit)
                    } onRemove: {
                        change("Remove Gesture") { $0.removeBinding(binding.id) }
                    }
                }
            }
        }
    }

    /// Applies an edit to the gesture as it is now, not as it was when the row was drawn.
    private func changeBinding(_ id: GestureBinding.ID, _ edit: (inout GestureBinding) -> Void) {
        clash = nil
        change("Change Gesture") { zone in
            guard let i = zone.bindings.firstIndex(where: { $0.id == id }) else { return }
            var new = zone.bindings[i]
            edit(&new)
            if new.id != id {
                guard !zone.bindings.contains(where: { $0.id == new.id }) else {
                    clash = id
                    return
                }
                if openBinding == id { openBinding = new.id }
            }
            zone.bindings[i] = new
        }
    }

    private func add(_ trigger: GestureTrigger) {
        let action: ActionReference = trigger.isContinuous ? .init(.volume) : .init(.playPause)
        let modifiers: Modifiers = zone.binding(for: trigger) == nil ? [] : .option
        let binding = GestureBinding(trigger, modifiers: modifiers, action: action)
        change("Add Gesture") { $0.set(binding) }
        withAnimation(Motion.settle) { openBinding = binding.id }
    }

    // MARK: Feel

    private var feel: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            SectionTitle("Slide")
            ValueSlider(title: "Sensitivity", value: response(\.sensitivity), range: SlideResponse.sensitivityRange, step: 0.05) { String(format: "%.2f×", $0) }
            HStack {
                Text("Acceleration").font(.label)
                Spacer()
                Picker("Acceleration", selection: response(\.curve)) {
                    Text("None").tag(SlideResponse.Curve.even)
                    Text("Gentle").tag(SlideResponse.Curve.gentle)
                    Text("Strong").tag(SlideResponse.Curve.strong)
                }
                .labelsHidden().fixedSize().controlSize(.small)
            }
            .padding(.vertical, 5)
            Toggle("Reverse direction", isOn: response(\.isReversed)).font(.label).toggleStyle(.checkbox).padding(.vertical, 5)
            ValueSlider(title: "Dead zone", value: response(\.deadZone), range: 0...10, step: 0.5) { String(format: "%.1f mm", $0) }
            if hasLevels {
                ValueSlider(title: "Lowest level", value: response(\.minimum), range: 0...0.9, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                ValueSlider(title: "Highest level", value: response(\.maximum), range: 0.1...1, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
            }
        }
    }

    private func response<T>(_ path: WritableKeyPath<SlideResponse, T>) -> Binding<T> {
        Binding(get: { zone.response[keyPath: path] }, set: { value in change("Change Slide") { $0.response[keyPath: path] = value } })
    }

    // MARK: Position

    private var position: some View {
        DisclosureGroup {
            Grid(horizontalSpacing: Space.m, verticalSpacing: Space.s) {
                GridRow { percent("Left", \.x); percent("Top", \.y) }
                GridRow { percent("Width", \.width); percent("Height", \.height) }
            }
            .padding(.top, Space.s)
        } label: {
            HStack {
                SectionTitle("Position")
                Spacer()
                Text(model.surface.describe(zone.frame)).font(.figure).foregroundStyle(.secondary)
            }
        }
    }

    private func percent(_ title: String, _ path: WritableKeyPath<SurfaceRect, Double>) -> some View {
        HStack(spacing: Space.s) {
            Text(title).font(.detail).foregroundStyle(.secondary).frame(width: 40, alignment: .leading)
            TextField(title, value: Binding(get: { (zone.frame[keyPath: path] * 100).rounded() }, set: { value in
                change("Move Zone") { $0.frame[keyPath: path] = value / 100 }
            }), format: .number.precision(.fractionLength(0)))
            .textFieldStyle(.roundedBorder).controlSize(.small).font(.figure).multilineTextAlignment(.trailing)
            Text("%").font(.detail).foregroundStyle(.secondary)
        }
    }

    // MARK: Changes

    /// A text field can save after the zone was deleted or another profile chosen, so this
    /// writes to the profile it was opened for, and only while the zone is still there.
    private func change(_ name: String, _ edit: (inout Zone) -> Void) {
        model.savePendingText()
        let owner = model.configuration.profile(id: profile?.id)
        guard profile == nil || owner != nil, var current = model.configuration.zones(in: owner).first(where: { $0.id == zone.id })?.zone else { return }
        edit(&current)
        model.update(current, in: profile?.id, named: name)
    }

    private func remove() {
        model.edit("Delete Zone") { $0.remove(zone.id, in: profile?.id) }
        model.selectedZoneID = nil
    }
}

/// One gesture: closed it reads as a sentence, open it shows every choice.
private struct BindingRow: View {
    var model: AppModel
    var binding: GestureBinding
    var isOpen: Bool
    var clashes: Bool
    var toggle: () -> Void
    var onChange: (_ edit: (inout GestureBinding) -> Void) -> Void
    var onRemove: () -> Void
    @State private var picksAction = false

    private var action: ActionDescriptor? { model.registry.descriptor(binding.action.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: Space.s) {
                    SymbolTile(symbol: action?.symbol ?? "questionmark", size: 26, isActive: isOpen)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(action?.name ?? "Unknown action").font(.label).lineLimit(1)
                        Text(sentence).font(.small).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if !model.registry.availability(of: binding.action).isReady {
                        Image(systemName: "exclamationmark.circle").foregroundStyle(.orange).help("Needs attention")
                    }
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
            }
            .buttonStyle(SelectableRow())
            .padding(.horizontal, -Space.s)
            .padding(.vertical, 2)
            if isOpen { editor.padding(.bottom, Space.m).transition(.opacity) }
        }
    }

    private var sentence: String {
        var s = binding.trigger.title
        if !binding.modifiers.isEmpty { s += " with \(binding.modifiers.symbols.trimmingCharacters(in: .whitespaces))" }
        if binding.fingers > 1 { s += ", \(binding.fingers) fingers" }
        return s
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            line("Gesture") {
                Picker("Gesture", selection: Binding(get: { binding.trigger }, set: { setTrigger($0) })) {
                    ForEach(GestureTrigger.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            }
            line("Keys held") {
                Picker("Keys held", selection: Binding(get: { binding.modifiers }, set: { m in onChange { $0.modifiers = m } })) {
                    Text("None").tag(Modifiers([]))
                    ForEach([Modifiers.option, .control, .shift, .command, .function, [.control, .option]], id: \.rawValue) { m in
                        Text(m.longName).tag(m)
                    }
                }
            }
            line("Fingers") {
                Picker("Fingers", selection: Binding(get: { binding.fingers }, set: { n in onChange { $0.fingers = n } })) {
                    Text("One").tag(1)
                    Text("Two").tag(2)
                }
            }
            if clashes { Text("Another gesture in this zone already uses that.").font(.small).foregroundStyle(.orange) }
            line("Action") {
                Button { picksAction = true } label: { Label(action?.name ?? "Choose", systemImage: action?.symbol ?? "bolt").lineLimit(1) }
                    .popover(isPresented: $picksAction, arrowEdge: .leading) {
                        ActionPicker(model: model, trigger: binding.trigger, selection: binding.action.id) { chosen in
                            picksAction = false
                            onChange { $0.action = chosen.defaultReference }
                        }
                    }
            }
            if let action {
                ActionFieldsForm(model: model, descriptor: action, reference: binding.action) { edit in
                    // A late save must not bring back an action that was just replaced.
                    onChange { if $0.action.id == action.id { edit(&$0.action) } }
                }
                ActionNotice(model: model, descriptor: action, reference: binding.action)
            }
            if binding.trigger.isStationary, model.services.permissions.status(for: .accessibility) != .granted, SystemTrackpad.tapToClick {
                Text("Tap to click is on, so macOS also clicks where the pointer is. Allow Accessibility to stop that.").font(.small).foregroundStyle(.secondary)
            }
            HStack {
                if action?.style == .command { Button("Try it") { model.runner.run(binding.action) }.controlSize(.small) }
                Spacer()
                Button("Remove", role: .destructive, action: onRemove).controlSize(.small)
            }
            .padding(.top, 2)
        }
    }

    private func line<C: View>(_ title: String, @ViewBuilder control: () -> C) -> some View {
        HStack {
            Text(title).font(.detail).foregroundStyle(.secondary).frame(width: 72, alignment: .leading)
            control().labelsHidden().controlSize(.small)
            Spacer(minLength: 0)
        }
    }

    /// Slides need an action that can follow the finger; taps need one that runs once.
    private func setTrigger(_ trigger: GestureTrigger) {
        onChange {
            $0.trigger = trigger
            if let action, !action.style.accepts(trigger) { $0.action = trigger.isContinuous ? .init(.volume) : .init(.playPause) }
        }
    }
}

extension Modifiers {
    var longName: String {
        switch self {
        case .option: "⌥ Option"
        case .control: "⌃ Control"
        case .shift: "⇧ Shift"
        case .command: "⌘ Command"
        case .function: "fn"
        default: symbols
        }
    }
}

/// A text field that saves when editing ends, so typing does not write the setup on every key.
struct CommitField: View {
    var text: String
    var prompt: String
    var isMultiline = false
    var commit: (String) -> Void
    @Environment(AppModel.self) private var model
    @State private var id = UUID()
    @State private var draft = ""
    /// What was last saved or shown.
    @State private var saved = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isMultiline {
                TextField(prompt, text: $draft, axis: .vertical).lineLimit(3...8)
            } else {
                TextField(prompt, text: $draft)
            }
        }
        .focused($isFocused)
        .onAppear {
            draft = text
            saved = text
        }
        .onChange(of: text) { old, new in
            guard !isFocused || draft == old else { return }
            draft = new
            saved = new
        }
        .onSubmit(save)
        .onChange(of: isFocused) { _, focused in
            if focused {
                model.pendingText = (id, save)
            } else {
                if model.pendingText?.id == id { model.pendingText = nil }
                save()
            }
        }
        .onDisappear { if model.pendingText?.id == id { model.savePendingText() } }
    }

    private func save() {
        guard draft != saved else { return }
        saved = draft
        commit(draft)
    }
}
