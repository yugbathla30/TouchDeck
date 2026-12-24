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
    @ObservationIgnored private var liveUsers = 0

    private(set) var configuration: Configuration
    private(set) var loadedFrom: ConfigurationStore.Source
    private(set) var inputStatus: GestureRuntime.Status = .stopped
    /// The last thing a gesture did, for the Overview.
    private(set) var lastFeedback: Feedback?
    private(set) var saveProblem: String?

    var destination: Destination = .overview
    /// The profile open in the Studio. Nil means everywhere.
    var editedProfileID: String?
    var selectedZoneID: ZoneID?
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
        services.onMissingPermission = { [weak self] permission in self?.explain(permission, for: "This") }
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
        let limited = permission == .accessibility && services.permissions.accessibilityIsLimited
        hud.show(.problem(limited ? "\(name) needs Accessibility for the whole Mac, not only for chosen apps." : "\(name) needs \(permission.title). Open TouchDeck to allow it."))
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

    /// The zones for the app in front, or for the profile open in the Studio while testing it.
    private func applyZones() {
        let zones = previewsEditedProfile
            ? configuration.activeZones(in: configuration.profile(id: editedProfileID))
            : configuration.activeZones(for: services.frontmost.bundleID)
        runtime.configure(settings: configuration.gestures, zones: zones)
        runtime.guardsClicks = services.permissions.status(for: .accessibility) == .granted
    }

    /// While true, the engine uses the profile being edited whatever app is in front.
    var previewsEditedProfile = false { didSet { if previewsEditedProfile != oldValue { applyZones() } } }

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
    func beginLive() {
        liveUsers += 1
        guard liveUsers == 1 else { return }
        live.clear()
        runtime.observe { [weak self] frame, verdict in self?.live.update(frame, verdict) }
    }

    func endLive() {
        liveUsers = max(0, liveUsers - 1)
        guard liveUsers == 0 else { return }
        runtime.observe(nil)
        live.clear()
    }

    /// Ends every live view at once, for when a window closes under them.
    func stopLooking() {
        liveUsers = 0
        runtime.observe(nil)
        live.clear()
        previewsEditedProfile = false
    }

    /// The connected trackpad's size, or a typical one.
    var surface: SurfaceSize { runtime.surface ?? .fallback }

    // MARK: Editing

    /// Every change to the setup goes through here: applied at once, saved shortly after, undoable.
    func edit(_ name: String, _ change: (inout Configuration) -> Void) {
        var next = configuration
        change(&next)
        replace(with: next, named: name)
    }

    func replace(with next: Configuration, named name: String) {
        guard next != configuration else { return }
        let previous = configuration
        configuration = next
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

    var missingPermissions: [Permission] { neededPermissions.filter { services.permissions.status(for: $0) != .granted } }
}

extension AppModel: FeedbackPresenting {
    func show(_ feedback: Feedback) {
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
