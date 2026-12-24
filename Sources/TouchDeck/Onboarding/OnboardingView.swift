import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// Four short steps: what it is, what to switch on, try it, done. Access is asked for
/// only when the person switches on something that needs it.
struct OnboardingView: View {
    @Bindable var model: AppModel
    var finish: () -> Void
    @State var step = 0

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case 0: intro
                case 1: choose
                case 2: TryItStep(model: model)
                default: done
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack {
                Text("Step \(step + 1) of 4").font(.detail).foregroundStyle(.secondary)
                Spacer()
                if step > 0 { Button("Back") { step -= 1 } }
                Button(step == 3 ? "Open TouchDeck" : step == 2 ? "Continue" : "Next") { if step == 3 { finish() } else { step += 1 } }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, Space.xl)
            .padding(.vertical, Space.l)
        }
        .environment(model)
        .frame(width: 660, height: 560)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: Space.s) {
            Text(title).font(.system(size: 22, weight: .semibold))
            Text(detail).font(.label).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var intro: some View {
        VStack(spacing: Space.xl) {
            heading("The edges of your trackpad become controls",
                    "Slide a finger along an edge to change brightness, volume or what is playing. The rest of the trackpad works as it always has.")
            LabelledTrackpad(model: model, zones: model.configuration.zones(in: nil).filter { $0.zone.isEnabled }, padWidth: 330, opensStudio: false)
        }
        .padding(.horizontal, Space.xl)
        .padding(.top, Space.xl)
    }

    // MARK: Choosing

    private var choose: some View {
        VStack(spacing: Space.xl) {
            heading("Choose what to switch on", "You can change all of this later in Trackpad Studio.")
            VStack(spacing: 0) {
                Hairline()
                choice("Left edge: display brightness", "Slide up or down. Works without any permission.", [.leftEdge])
                Hairline()
                choice("Right edge: volume", "Slide up or down, double tap to mute. Works without any permission.", [.rightEdge])
                Hairline()
                choice("Bottom edge: scrub media", "Slide left or right in Spotify, Music, QuickTime Player, Safari or Chrome. macOS asks once for each app.", [.bottomEdge])
                Hairline()
                choice("Top edge: shortcut strip", "Tap for a screenshot, Mission Control or Spotlight, hold to lock. Needs Accessibility, because TouchDeck presses the shortcuts for you.", (1...Defaults.stripCells).map { .strip($0) })
                Hairline()
                if stripIsOn, model.services.permissions.status(for: .accessibility) != .granted { PermissionRow(model: model, permission: .accessibility) }
            }
            .frame(maxWidth: 540)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.xl)
        .padding(.top, Space.xl)
    }

    private var stripIsOn: Bool { model.configuration.everywhere.contains { $0.id.hasPrefix("strip.") && $0.isEnabled } }

    private func choice(_ title: String, _ detail: String, _ ids: [ZoneID]) -> some View {
        Row(title, detail: detail) {
            Toggle(title, isOn: Binding(
                get: { model.configuration.everywhere.contains { ids.contains($0.id) && $0.isEnabled } },
                set: { on in
                    model.edit("Choose Zones") { setup in
                        for i in setup.everywhere.indices where ids.contains(setup.everywhere[i].id) { setup.everywhere[i].isEnabled = on }
                    }
                }))
            .labelsHidden().toggleStyle(.switch)
        }
    }

    // MARK: Done

    private var done: some View {
        VStack(spacing: Space.xl) {
            heading("TouchDeck runs in the menu bar", "Click its icon to pause it, change an edge or open the Studio.")
            VStack(spacing: 0) {
                Hairline()
                Row("Open TouchDeck at login", detail: model.services.loginItem.explanation) {
                    Toggle("Open TouchDeck at login", isOn: Binding(get: { model.services.loginItem.isEnabled }, set: { model.services.loginItem.setEnabled($0) })).labelsHidden().toggleStyle(.switch)
                }
                Hairline()
                Row("Rest your finger, then slide", detail: "Brightness, volume and scrubbing run at a quarter of their speed when your finger rests first.") { SymbolTile(symbol: "tortoise") }
                Hairline()
                Row("Hold Option on the left edge", detail: "Changes the keyboard light instead of the display.") { SymbolTile(symbol: "option") }
                Hairline()
            }
            .frame(maxWidth: 540)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.xl)
        .padding(.top, Space.xl)
    }
}

/// Real gestures, real actions. A step is ticked only when the action reported a change.
private struct TryItStep: View {
    var model: AppModel
    @State private var done: Set<ZoneID> = []

    private struct Task: Identifiable {
        var id: ZoneID
        var title: String
    }

    private var tasks: [Task] {
        let on = Set(model.configuration.everywhere.filter(\.isEnabled).map(\.id))
        let edges = [Task(id: .leftEdge, title: "Slide up and down the left edge"), Task(id: .rightEdge, title: "Slide up and down the right edge"),
                     Task(id: .bottomEdge, title: "Slide along the bottom edge")].filter { on.contains($0.id) }
        return edges + (on.contains { $0.hasPrefix("strip.") } ? [Task(id: Self.strip, title: "Tap a place on the top edge")] : [])
    }
    private static let strip = "strip"

    var body: some View {
        VStack(spacing: Space.l) {
            VStack(spacing: Space.s) {
                Text("Try your edges").font(.system(size: 22, weight: .semibold))
                Text(hint).font(.label).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 460, minHeight: 34, alignment: .top)
            }
            TrackpadView(surface: model.surface, zones: model.configuration.zones(in: nil).filter { $0.zone.isEnabled }.reversed(), contacts: model.live.contacts, appearance: { item in
                if case .active(let id, _) = model.live.verdict { return ZoneAppearance(isActive: id == item.id) }
                return ZoneAppearance()
            })
            .frame(width: 360, height: 262)
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(tasks) { task in
                    HStack(spacing: Space.s) {
                        Image(systemName: done.contains(task.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(done.contains(task.id) ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary))
                        Text(task.title).font(.label)
                        if done.contains(task.id), let result = results[task.id] { Text(result).font(.detail).foregroundStyle(.secondary) }
                    }
                }
            }
            .frame(width: 360, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.top, Space.xl)
        .onAppear { model.startLooking(.introduction) }
        .onDisappear { model.stopLooking(.introduction) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in model.stopLooking(.introduction) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.startLooking(.introduction) }
        .onChange(of: model.live.verdict) { _, verdict in
            guard case .active(let id, _) = verdict else { return }
            lastZone = id
            // Places on the strip open something instead of reporting a level.
            if id.hasPrefix("strip.") { done.insert(Self.strip) }
        }
        .onChange(of: model.lastFeedback) { _, feedback in record(feedback) }
    }

    @State private var lastZone: ZoneID?
    @State private var results: [ZoneID: String] = [:]

    private func record(_ feedback: Feedback?) {
        guard let zone = lastZone, let feedback else { return }
        switch feedback {
        case .level(_, _, let value, let detail): results[zone] = detail ?? "\(Int((value * 100).rounded()))%"
        case .media(let m): results[zone] = m.position.map(HUDView.time) ?? m.source
        case .message(_, let text): results[zone] = text
        case .problem(let text):
            results[zone] = text
            return
        }
        done.insert(zone)
    }

    private var hint: String {
        switch model.inputStatus {
        case .running:
            if done.count == tasks.count, !tasks.isEmpty { return "Everything you switched on works." }
            if case .ignored(let why) = model.live.verdict { return why.explanation }
            return "Your finger appears on the drawing. Start on an edge and slide along it."
        case .noTrackpad: return "No trackpad is connected."
        case .failed(let why): return why
        case .paused, .stopped: return "TouchDeck is off."
        }
    }
}
