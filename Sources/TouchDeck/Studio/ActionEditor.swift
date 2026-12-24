import AppKit
import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// Every action a gesture can use, searchable, grouped by category.
struct ActionPicker: View {
    var model: AppModel
    var trigger: GestureTrigger
    var selection: ActionID?
    var choose: (ActionDescriptor) -> Void
    @State private var query = ""

    private var results: [(ActionCategory, [ActionDescriptor])] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let all = model.registry.descriptors(accepting: trigger).filter {
            q.isEmpty || $0.name.localizedCaseInsensitiveContains(q) || $0.detail.localizedCaseInsensitiveContains(q)
        }
        return ActionCategory.allCases.compactMap { category in
            let items = all.filter { $0.category == category }
            return items.isEmpty ? nil : (category, items)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search actions", text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(Space.m)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(results, id: \.0) { category, items in
                        Text(category.title).font(.small.weight(.medium)).foregroundStyle(.secondary)
                            .padding(.horizontal, Space.s).padding(.top, Space.m).padding(.bottom, Space.xs)
                        ForEach(items) { action in
                            Button { choose(action) } label: { ActionLine(action: action, availability: model.registry.availability(of: action.defaultReference)) }
                                .buttonStyle(SelectableRow(isSelected: action.id == selection))
                        }
                    }
                    if results.isEmpty {
                        Text("No action matches “\(query)”.").font(.detail).foregroundStyle(.secondary).padding(Space.m)
                    }
                }
                .padding(.horizontal, Space.s)
                .padding(.bottom, Space.s)
            }
        }
        .frame(width: 330, height: 420)
    }
}

struct ActionLine: View {
    var action: ActionDescriptor
    var availability: ActionAvailability

    var body: some View {
        HStack(spacing: Space.s) {
            SymbolTile(symbol: action.symbol, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(action.name).font(.label).lineLimit(1)
                Text(action.detail).font(.small).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            switch availability {
            case .available: EmptyView()
            case .needsPermission(let p): Image(systemName: "lock").foregroundStyle(.tertiary).help("Needs \(p.title)")
            case .unavailable(let why): Image(systemName: "nosign").foregroundStyle(.tertiary).help(why)
            }
        }
        .opacity({ if case .unavailable = availability { 0.55 } else { 1 } }())
    }
}

/// Builds a form from the action's own description of its settings.
struct ActionFieldsForm: View {
    var model: AppModel
    var descriptor: ActionDescriptor
    var reference: ActionReference
    var onChange: (_ edit: (inout ActionReference) -> Void) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(descriptor.fields) { field in
                VStack(alignment: .leading, spacing: 3) {
                    if isWide(field) {
                        Text(field.label).font(.detail).foregroundStyle(.secondary)
                        control(field)
                    } else {
                        HStack {
                            Text(field.label).font(.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: Space.s)
                            control(field)
                        }
                    }
                    if let help = field.help { Text(help).font(.small).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
    }

    private func isWide(_ field: ActionField) -> Bool {
        switch field.kind {
        case .multilineText, .url, .text: true
        default: false
        }
    }

    @ViewBuilder private func control(_ field: ActionField) -> some View {
        switch field.kind {
        case .text(let placeholder):
            CommitField(text: reference.text(field.key) ?? "", prompt: placeholder) { set(field, .text($0)) }.textFieldStyle(.roundedBorder).controlSize(.small)
        case .url:
            CommitField(text: reference.text(field.key) ?? "", prompt: "https://example.com") { set(field, .text($0)) }.textFieldStyle(.roundedBorder).controlSize(.small)
        case .multilineText(let placeholder):
            CommitField(text: reference.text(field.key) ?? "", prompt: placeholder, isMultiline: true) { text in
                set(field, .text(text))
            }
            .font(descriptor.id == .shell ? .system(size: 12, design: .monospaced) : .detail)
            .textFieldStyle(.roundedBorder)
        case .number(let range, let step, let unit):
            let value = Binding(get: { reference.number(field.key) ?? number(field.defaultValue) }, set: { set(field, .number(min(range.upperBound, max(range.lowerBound, $0)))) })
            HStack(spacing: Space.xs) {
                TextField(field.label, value: value, format: .number.precision(.fractionLength(0...1)))
                    .textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).font(.figure).frame(width: 48)
                Text(unit).font(.detail).foregroundStyle(.secondary).frame(minWidth: 16, alignment: .leading)
                Stepper(field.label, value: value, in: range, step: step).labelsHidden()
            }
            .controlSize(.small)
        case .flag:
            Toggle(field.label, isOn: Binding(get: { reference.flag(field.key) ?? true }, set: { set(field, .flag($0)) })).labelsHidden().toggleStyle(.switch).controlSize(.mini)
        case .choice(let choices):
            Picker(field.label, selection: Binding(get: { reference.text(field.key) ?? choices.first?.value ?? "" }, set: { set(field, .text($0)) })) {
                ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
            }
            .labelsHidden().controlSize(.small).fixedSize()
        case .keys:
            KeyRecorder(combo: reference.keys(field.key)) { set(field, $0.map(ActionValue.keys) ?? .text("")) }
            .frame(width: 124, height: 22)
        case .application:
            AppPicker(apps: model.services.installedApps, bundleID: reference.text(field.key) ?? "") { set(field, .text($0)) }
        case .shortcut:
            ShortcutPicker(name: reference.text(field.key) ?? "") { set(field, .text($0)) }
        }
    }

    private func number(_ value: ActionValue) -> Double { if case .number(let n) = value { n } else { 0 } }

    /// Entering a command, link, shortcut or file here is the approval. Changing something
    /// beside it, such as the folder, only carries an approval over: an imported command stays
    /// blocked until it is read and allowed.
    private func set(_ field: ActionField, _ value: ActionValue) {
        let approvals = model.services.scriptApprovals
        onChange { action in
            let wasApproved = action.approvalKey.map(approvals.isApproved) ?? false
            action.values[field.key] = value
            if let key = action.approvalKey, wasApproved || isWhatRuns(field) { approvals.approve(key) }
        }
    }

    private func isWhatRuns(_ field: ActionField) -> Bool {
        switch (descriptor.id, field.key) {
        case (.shell, "command"), (.runShortcut, "name"), (.openURL, "url"), (.openProject, "folder"): true
        default: false
        }
    }
}

/// What stands between an action and working, with the button that fixes it.
struct ActionNotice: View {
    var model: AppModel
    var descriptor: ActionDescriptor
    var reference: ActionReference

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            switch model.registry.availability(of: reference) {
            case .available: EmptyView()
            case .needsPermission(let permission):
                notice("lock", "Needs \(permission.title). \(permission.reason)") {
                    Button("Allow") { model.services.permissions.request(permission) }.controlSize(.small)
                }
            case .unavailable(let why): notice("nosign", why) { EmptyView() }
            }
            if let key = reference.approvalKey, !model.services.scriptApprovals.isApproved(key) {
                notice("exclamationmark.triangle", "This came with an imported setup. Read it before you allow it.") {
                    Button("Allow") { model.services.scriptApprovals.approve(key) }.controlSize(.small)
                }
            } else if let caution = descriptor.caution {
                Text(caution).font(.small).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func notice<B: View>(_ symbol: String, _ text: String, @ViewBuilder button: () -> B) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(text).font(.small).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.xs)
            button()
        }
        .padding(Space.s)
        .background(Color.fillQuiet, in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
    }
}

/// Chooses an installed app.
struct AppPicker: View {
    var apps: InstalledApps
    var bundleID: String
    var choose: (String) -> Void
    @State private var isOpen = false

    var body: some View {
        Button { isOpen = true } label: {
            HStack(spacing: 6) {
                if let icon = apps.icon(for: bundleID) { Image(nsImage: icon).resizable().frame(width: 14, height: 14) }
                Text(bundleID.isEmpty ? "Choose" : apps.name(for: bundleID) ?? bundleID).lineLimit(1)
            }
        }
        .controlSize(.small)
        .popover(isPresented: $isOpen, arrowEdge: .leading) {
            AppList(apps: apps, selected: [bundleID]) { isOpen = false; choose($0) }.frame(width: 270, height: 340)
        }
    }
}

struct AppList: View {
    var apps: InstalledApps
    var selected: Set<String>
    var choose: (String) -> Void
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search apps", text: $query).textFieldStyle(.roundedBorder).padding(Space.m)
            Divider()
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(apps.all.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { app in
                        Button { choose(app.bundleID) } label: {
                            HStack(spacing: Space.s) {
                                if let icon = apps.icon(for: app.bundleID) { Image(nsImage: icon).resizable().frame(width: 20, height: 20) }
                                Text(app.name).font(.label).lineLimit(1)
                                Spacer(minLength: 0)
                                if selected.contains(app.bundleID) { Image(systemName: "checkmark").foregroundStyle(.secondary) }
                            }
                        }
                        .buttonStyle(SelectableRow())
                    }
                }
                .padding(Space.s)
            }
        }
        .task { await apps.load() }
    }
}

private struct ShortcutPicker: View {
    var name: String
    var choose: (String) -> Void
    @State private var names: [String] = []

    var body: some View {
        Menu(name.isEmpty ? "Choose" : name) {
            if names.isEmpty { Text("No shortcuts found in the Shortcuts app") }
            ForEach(names, id: \.self) { item in Button(item) { choose(item) } }
        }
        .controlSize(.small).fixedSize()
        .task { names = await Shortcuts.list() }
    }
}

/// Records one shortcut. Click, press the keys, done.
struct KeyRecorder: NSViewRepresentable {
    var combo: KeyCombo?
    var onChange: (KeyCombo?) -> Void

    func makeNSView(context: Context) -> KeyRecorderView {
        let view = KeyRecorderView()
        view.onChange = onChange
        view.combo = combo
        return view
    }

    func updateNSView(_ view: KeyRecorderView, context: Context) {
        view.onChange = onChange
        view.combo = combo
    }
}

final class KeyRecorderView: NSView {
    var combo: KeyCombo? { didSet { needsDisplay = true; setAccessibilityValue(combo?.display ?? "None") } }
    var onChange: ((KeyCombo?) -> Void)?
    private var isRecording = false { didSet { needsDisplay = true } }

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 124, height: 22) }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Shortcut")
    }
    required init?(coder: NSCoder) { nil }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
    }
    override func accessibilityPerformPress() -> Bool {
        window?.makeFirstResponder(self)
        isRecording = true
        return true
    }
    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) { if !record(event) { super.keyDown(with: event) } }
    /// Command combinations arrive here instead of keyDown.
    override func performKeyEquivalent(with event: NSEvent) -> Bool { isRecording && window?.firstResponder === self ? record(event) : false }

    private func record(_ event: NSEvent) -> Bool {
        guard isRecording else {
            if event.keyCode == 49 || event.keyCode == 36 { isRecording = true; return true }
            return false
        }
        let modifiers = Modifiers(event.modifierFlags)
        if event.keyCode == 53, modifiers.isEmpty { isRecording = false; return true }
        if event.keyCode == 51, modifiers.isEmpty { isRecording = false; onChange?(nil); return true }
        isRecording = false
        onChange?(KeyCombo(keyCode: event.keyCode, modifiers: modifiers, label: KeyNames.label(for: event)))
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        shape.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.18)).setStroke()
        shape.lineWidth = isRecording ? 1.5 : 1
        shape.stroke()
        let text = isRecording ? "Press keys" : combo?.display ?? "Record"
        let color: NSColor = isRecording || combo == nil ? .secondaryLabelColor : .labelColor
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: color])
        let size = string.size()
        string.draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2))
    }
}

extension Modifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        var m: Modifiers = []
        if flags.contains(.control) { m.insert(.control) }
        if flags.contains(.option) { m.insert(.option) }
        if flags.contains(.shift) { m.insert(.shift) }
        if flags.contains(.command) { m.insert(.command) }
        self = m
    }
}

enum KeyNames {
    static func label(for event: NSEvent) -> String {
        if let name = special[event.keyCode] { return name }
        let plain = event.characters(byApplyingModifiers: []) ?? event.charactersIgnoringModifiers ?? ""
        return plain.isEmpty ? "Key \(event.keyCode)" : plain.uppercased()
    }

    private static let special: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 71: "⌧", 76: "⌤", 115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12",
        105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19",
    ]
}
