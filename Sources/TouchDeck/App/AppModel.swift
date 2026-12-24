import AppKit
import Observation
import TouchDeckCore
import TouchDeckSystem

enum Destination: String, CaseIterable, Identifiable, Hashable {
    case overview, studio, actions, profiles, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .studio: "Trackpad Studio"
        case .actions: "Actions"
        case .profiles: "App Profiles"
        case .settings: "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .overview: "rectangle.and.hand.point.up.left"
        case .studio: "rectangle.dashed"
        case .actions: "bolt"
        case .profiles: "square.on.square"
        case .settings: "gearshape"
        }
    }
}

/// Fingers and the engine's opinion of them, for the views that show them live.
@MainActor @Observable final class LiveTouch {
    private(set) var contacts: [Contact] = []
    private(set) var verdict: TouchVerdict = .idle
    /// Counts sessions seen since it was last reset, per trigger's zone.
    private(set) var usedZones: Set<ZoneID> = []

    func update(_ frame: TouchFrame, _ verdict: TouchVerdict) {
        if contacts != frame.contacts { contacts = frame.contacts }
        if self.verdict != verdict { self.verdict = verdict }
        if case .active(let zone, _) = verdict, !usedZones.contains(zone) { usedZones.insert(zone) }
    }
    func clear() {
        contacts = []
        verdict = .idle
        usedZones = []
    }
}

/// The app's state and the wiring between its parts. Everything else is handed what
/// it needs from here.
@MainActor @Observable final class AppModel {
    let preferences: Preferences
    let services: SystemServices
    let live = LiveTouch()
    @ObservationIgnored let registry = ActionRegistry()
    @ObservationIgnored let runtime: GestureRuntime
    @ObservationIgnored let hud: HUDController
    @ObservationIgnored let haptics = Haptics()
    @ObservationIgnored private(set) var runner: ActionRunner!
    @ObservationIgnored private let store: ConfigurationStore
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    /// Views showing fingers live. While there are any, the engine uses their zones whatever app is in front.
    enum Looker: Hashable { case studio, introduction }
    @ObservationIgnored private var lookers: Set<Looker> = []
    /// The text field being typed in. It saves itself when asked, so no other change can overtake it.
    @ObservationIgnored var pendingText: (id: UUID, save: @MainActor () -> Void)?

    private(set) var configuration: Configuration
    private(set) var loadedFrom: ConfigurationStore.Source
    private(set) var inputStatus: GestureRuntime.Status = .stopped
    /// The last thing a gesture did, for the Overview.
    private(set) var lastFeedback: Feedback?
    private(set) var saveProblem: String?

    var destination: Destination = .overview
    /// The profile open in the Studio. Nil means everywhere.
    var editedProfileID: String? {
        didSet { if editedProfileID != oldValue, lookers.contains(.studio) { applyZones() } }
    }
    var selectedZoneID: ZoneID?
    /// Problems shown since the start, for a live report.
    @ObservationIgnored private(set) var problems: [String] = []
    @ObservationIgnored weak var undoManager: UndoManager?
    /// Asks before a risky action. Set by the app delegate, which owns the windows.
    @ObservationIgnored var askToRun: @MainActor (ActionDescriptor, ActionReference) async -> Bool = { _, _ in false }

    init(store: ConfigurationStore, preferences: Preferences, services: SystemServices) {
        self.store = store
        self.preferences = preferences
        self.services = services
        (configuration, loadedFrom) = store.load()
        runtime = GestureRuntime()
        hud = HUDController(preferences: preferences)
        runner = ActionRunner(registry: registry, feedback: self, haptics: haptics)
        do { try services.register(into: registry) } catch { assertionFailure("Action registration failed: \(error)") }
        runner.confirm = { [weak self] descriptor, action in await self?.askToRun(descriptor, action) ?? false }
        runner.needsApproval = { [weak services] action in
            guard let key = action.approvalKey else { return false }
            return services?.scriptApprovals.isApproved(key) != true
        }
        runner.onMissingPermission = { [weak self] permission, descriptor in
            self?.explain(permission, for: descriptor.name)
        }
        services.present = { [weak self] feedback in self?.show(feedback) }
        services.onMissingPermission = { [weak self] permission in self?.explain(permission, for: "This gesture") }
        runtime.onEvents = { [weak self] events in
            guard let self else { return }
            for event in events { runner.handle(event) }
        }
        runtime.statusDidChange = { [weak self] status in self?.inputStatus = status }
        haptics.level = configuration.gestures.haptics
        observeFrontApp()
        observePermissions()
    }

    /// A gesture ran into something macOS has not allowed. macOS asks about a player only at
    /// the moment it is used, so for Automation this is that moment.
    private func explain(_ permission: Permission, for name: String) {
        if case .automation(let id) = permission, services.permissions.status(for: permission) == .notAsked {
            hud.show(.message(symbol: "hand.raised", text: "macOS is asking about \(services.installedApps.name(for: id) ?? "this app")"))
            services.permissions.request(permission)
            return
        }
        if case .automation(let id) = permission {
            show(.problem("TouchDeck is not allowed to control \(services.installedApps.name(for: id) ?? "this app"). Open TouchDeck to allow it."))
            return
        }
        let limited = permission == .accessibility && services.permissions.accessibilityIsLimited
        show(.problem(limited ? "\(name) needs Accessibility for the whole Mac, not only for chosen apps." : "\(name) needs \(permission.title). Open TouchDeck to allow it."))
    }

    // MARK: Engine

    var activeProfile: Profile? { configuration.profile(for: services.frontmost.bundleID) }

    func startEngineIfNeeded() {
        applyZones()
        if preferences.isOn { runtime.start() } else { runtime.stop() }
    }

    func setOn(_ on: Bool) {
        preferences.isOn = on
        startEngineIfNeeded()
    }

    /// The zones for the app in front, or for whichever view is trying some out.
    private func applyZones() {
        let zones = lookers.contains(.introduction) ? configuration.activeZones(in: nil)
            : lookers.contains(.studio) ? configuration.activeZones(in: configuration.profile(id: editedProfileID))
            : configuration.activeZones(for: services.frontmost.bundleID)
        runtime.configure(settings: configuration.gestures, zones: zones)
        runtime.guardsClicks = services.permissions.status(for: .accessibility) == .granted
    }

    private func observeFrontApp() {
        withObservationTracking { _ = services.frontmost.bundleID } onChange: { [weak self] in
            Task { @MainActor in
                self?.applyZones()
                self?.observeFrontApp()
            }
        }
    }

    private func observePermissions() {
        withObservationTracking { _ = services.permissions.status(for: .accessibility) } onChange: { [weak self] in
            Task { @MainActor in
                self?.applyZones()
                self?.observePermissions()
            }
        }
    }

    /// Live fingers cost nothing unless a view is showing them.
    func startLooking(_ who: Looker) {
        guard lookers.insert(who).inserted else { return }
        if lookers.count == 1 {
            live.clear()
            runtime.observe { [weak self] frame, verdict in self?.live.update(frame, verdict) }
        }
        applyZones()
    }

    func stopLooking(_ who: Looker) {
        guard lookers.remove(who) != nil else { return }
        if lookers.isEmpty {
            runtime.observe(nil)
            live.clear()
        }
        applyZones()
    }

    /// The connected trackpad's size, or a typical one.
    var surface: SurfaceSize { runtime.surface ?? .fallback }

    // MARK: Editing

    /// Every change to the setup goes through here: applied at once, saved shortly after, undoable.
    func edit(_ name: String, _ change: (inout Configuration) -> Void) {
        savePendingText()
        var next = configuration
        change(&next)
        replace(with: next, named: name)
    }

    func savePendingText() {
        let pending = pendingText
        pendingText = nil
        pending?.save()
    }

    func replace(with next: Configuration, named name: String) {
        guard next != configuration else { return }
        let previous = configuration
        configuration = next
        // An undo or an import may have taken away what the Studio was showing.
        if editedProfileID != nil, next.profile(id: editedProfileID) == nil { editedProfileID = nil }
        if let zone = selectedZoneID, !next.zones(in: next.profile(id: editedProfileID)).contains(where: { $0.id == zone }) { selectedZoneID = nil }
        undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.replace(with: previous, named: name) }
        }
        undoManager?.setActionName(name)
        haptics.level = next.gestures.haptics
        applyZones()
        scheduleSave()
    }

    /// Saves a zone into the setup being edited.
    func update(_ zone: Zone, named name: String = "Change Zone") { update(zone, in: editedProfileID, named: name) }

    func update(_ zone: Zone, in profileID: String?, named name: String) { edit(name) { $0.update(zone, in: profileID) } }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try store.save(configuration)
            saveProblem = nil
        } catch {
            saveProblem = "Your changes could not be saved: \(error.localizedDescription)"
        }
    }

    var setupFolder: URL { store.folder }

    // MARK: Permissions

    /// Permissions that zones switched on right now would use, without duplicates.
    var neededPermissions: [Permission] {
        var seen = Set<String>(), result: [Permission] = []
        let zones = configuration.activeZones(in: nil) + configuration.profiles.filter(\.isEnabled).flatMap { configuration.activeZones(in: $0) }
        for zone in zones {
            for binding in zone.bindings {
                for permission in ActionCatalog.descriptor(binding.action.id)?.permissions ?? [] where seen.insert(permission.key).inserted {
                    result.append(permission)
                }
            }
        }
        return result
    }

    /// What to ask for in the Overview. Players are listed once the person has refused one that a
    /// media gesture would use; until then macOS asks by itself at the right moment.
    var missingPermissions: [Permission] {
        let usesMedia = configuration.allBindings.contains { ActionCatalog.descriptor($0.action.id)?.category == .media }
        let refused = usesMedia ? services.media.knownApps.map { Permission.automation(bundleID: $0) }.filter { services.permissions.status(for: $0) == .denied } : []
        return neededPermissions.filter { services.permissions.status(for: $0) != .granted } + refused
    }
}

extension AppModel: FeedbackPresenting {
    func show(_ feedback: Feedback) {
        if case .problem(let text) = feedback, problems.count < 50, problems.last != text { problems.append(text) }
        lastFeedback = feedback
        hud.show(feedback)
    }
}

extension Permission {
    var title: String {
        switch self {
        case .accessibility: "Accessibility"
        case .screenRecording: "Screen Recording"
        case .automation: "Automation"
        }
    }

    /// What System Settings calls it. macOS 27 renamed Accessibility twice.
    var settingsName: String {
        guard self == .accessibility else { return title }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        if os.majorVersion > 27 || (os.majorVersion == 27 && os.minorVersion >= 3) { return "System & App Protection Override" }
        return os.majorVersion == 27 ? "Device Control and Data Access" : title
    }

    /// How to switch it on where macOS no longer asks by itself.
    var steps: String? {
        guard self == .accessibility, settingsName != title else { return nil }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let addByHand = os.majorVersion > 27 || os.minorVersion >= 3
        return "System Settings calls it “\(settingsName)”." + (addByHand ? " Press + there, choose TouchDeck and allow the whole Mac." : "")
    }

    /// Why TouchDeck would want it, in one sentence.
    var reason: String {
        switch self {
        case .accessibility: "Lets TouchDeck press keyboard shortcuts, move windows and stop a zone tap from also clicking."
        case .screenRecording: "Lets TouchDeck save window screenshots and screen recordings when you ask for one."
        case .automation: "Lets TouchDeck read the position of what is playing and move it."
        }
    }

    /// What it does not do, for the same list.
    var limit: String {
        switch self {
        case .accessibility: "TouchDeck does not read what you type."
        case .screenRecording: "Nothing is captured unless you use a capture gesture."
        case .automation: "macOS asks once for each player or browser."
        }
    }
}
