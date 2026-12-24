import AppKit
import Observation
import TouchDeckCore

/// Decides which player a gesture means, and speaks to it in the best way available:
/// its own scripting when the person allowed it, otherwise whatever macOS calls now
/// playing, otherwise the media keys. It never starts a player that is not open.
@MainActor @Observable public final class MediaRouter {
    public let integrations: [any MediaIntegration]
    /// The player a gesture last reached.
    public private(set) var lastUsed: String?

    @ObservationIgnored private let system: SystemNowPlaying?
    @ObservationIgnored private let permissions: PermissionCenter
    @ObservationIgnored private let frontmost: FrontmostApp
    @ObservationIgnored private let keys: KeyPresser
    @ObservationIgnored private let notices = PlayerNotices()
    @ObservationIgnored private var problems: [String: ScriptProblem] = [:]
    @ObservationIgnored private var installed: [String]?
    /// macOS stopped answering what is playing, as it did for ordinary apps in 15.4.
    @ObservationIgnored private var systemIsSilent = false
    /// Apps that ignored a new position.
    @ObservationIgnored private var immovable: Set<String> = []
    @ObservationIgnored private var announcement: Task<Void, Never>?
    @ObservationIgnored private var confirmation: Task<Void, Never>?
    @ObservationIgnored private let sound: OutputVolume

    /// Shows something that became known after the gesture's own feedback.
    @ObservationIgnored var present: @MainActor (Feedback) -> Void = { _ in }
    @ObservationIgnored var onMissingPermission: (@MainActor (Permission) -> Void)?

    init(permissions: PermissionCenter, frontmost: FrontmostApp, keys: KeyPresser, sound: OutputVolume) {
        self.sound = sound
        self.permissions = permissions
        self.frontmost = frontmost
        self.keys = keys
        let runner = ScriptRunner()
        func player(_ id: String, _ name: String, _ dialect: PlayerIntegration.Dialect) -> any MediaIntegration {
            PlayerIntegration(id: id, name: name, dialect: dialect, runner: runner)
        }
        func browser(_ id: String, _ name: String, _ family: BrowserIntegration.Family = .chromium) -> any MediaIntegration {
            BrowserIntegration(id: id, name: name, family: family, runner: runner)
        }
        integrations = [
            player("com.spotify.client", "Spotify", .spotify), player("com.apple.Music", "Music", .music), player("com.apple.TV", "TV", .music),
            player("com.apple.QuickTimePlayerX", "QuickTime Player", .quickTime), player("org.videolan.vlc", "VLC", .vlc),
            browser("com.apple.Safari", "Safari", .safari), browser("com.google.Chrome", "Google Chrome"), browser("com.brave.Browser", "Brave"),
            browser("com.microsoft.edgemac", "Microsoft Edge"), browser("company.thebrowser.Browser", "Arc"),
        ]
        system = MediaRemoteAPI().map(SystemNowPlaying.init)
        permissions.automationTargets = integrations.map(\.id)
    }

    /// Installed apps whose player TouchDeck can control, by bundle identifier.
    public var knownApps: [String] {
        if let installed { return installed }
        let found = integrations.map(\.id).filter { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }
        installed = found
        return found
    }

    public func integration(for bundleID: String?) -> (any MediaIntegration)? {
        bundleID.flatMap { id in integrations.first { $0.bundleIDs.contains { $0.caseInsensitiveCompare(id) == .orderedSame } } }
    }

    // MARK: Availability

    /// Play, pause and skip work through macOS without permission. Media keys are the spare.
    var transportAvailability: ActionAvailability {
        system != nil || permissions.isGranted(.accessibility) || ready(frontmost.bundleID) != nil ? .available : .needsPermission(.accessibility)
    }

    var positionAvailability: ActionAvailability {
        blocked.map { .needsPermission(.automation(bundleID: $0)) } ?? .available
    }

    /// Speed is out of macOS's own reach: it takes the player's scripting.
    var speedAvailability: ActionAvailability {
        guard let front = integration(for: frontmost.bundleID), front.capabilities.contains(.speed), isRunning(front.id), ready(front.id) == nil else { return .available }
        return .needsPermission(.automation(bundleID: front.id))
    }

    // MARK: Finding the player

    enum Finding {
        case player(any MediaIntegration, MediaState)
        case needsPermission(String)
        case nothing
    }

    /// The front app if it has media, then whatever is playing, then the last one used.
    func find() async -> Finding {
        confirmation?.cancel()
        let front = frontmost.bundleID
        var paused: [(any MediaIntegration, MediaState)] = []
        var asked: Set<String> = []
        for id in [front, notices.playing].compactMap({ $0 }) where asked.insert(id).inserted {
            guard let player = ready(id), let state = await state(of: player) else { continue }
            if state.isPlaying || (id == front && (state.position ?? 0) > 0) { return use(player, state) }
            paused.append((player, state))
        }
        if let system {
            var state = await state(of: system)
            // Something can be heard, yet macOS reports nothing: this route is closed.
            systemIsSilent = state == nil ? await sound.isInUse() : false
            if let id = state?.bundleID {
                // The player's own scripting is quicker and more exact when it is allowed.
                if asked.insert(id).inserted, let player = ready(id), let own = await self.state(of: player) { return use(player, own) }
                if immovable.contains(id) { state?.canSeek = false }
            }
            if let state, state.isPlaying || state.bundleID == front || paused.isEmpty { return use(system, state) }
        }
        for player in integrations where asked.insert(player.id).inserted {
            guard ready(player.id) != nil, let state = await state(of: player) else { continue }
            if state.isPlaying { return use(player, state) }
            paused.append((player, state))
        }
        if let (player, state) = paused.first(where: { $0.0.id == lastUsed }) ?? paused.first { return use(player, state) }
        return blocked.map(Finding.needsPermission) ?? .nothing
    }

    private func use(_ player: any MediaIntegration, _ state: MediaState) -> Finding {
        lastUsed = state.bundleID ?? player.id
        return .player(player, state)
    }

    /// The player the person most likely means, if it can only be reached with a permission
    /// that is missing. Nil while macOS's own route works, which needs none.
    private var blocked: String? {
        guard system == nil || systemIsSilent else { return nil }
        return [frontmost.bundleID, notices.playing].compactMap { integration(for: $0)?.id }.first { isRunning($0) && ready($0) == nil }
    }

    func ask(for bundleID: String) {
        if let onMissingPermission { return onMissingPermission(.automation(bundleID: bundleID)) }
        present(.problem("Allow TouchDeck to control \(integration(for: bundleID)?.name ?? "this player") first, under Automation in Privacy & Security."))
    }

    private func isRunning(_ id: String) -> Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty }

    /// The integration for an app, if the app is open and TouchDeck may talk to it.
    private func ready(_ bundleID: String?) -> (any MediaIntegration)? {
        guard let player = integration(for: bundleID), isRunning(player.id), permissions.isGranted(.automation(bundleID: player.id)) else { return nil }
        return player
    }

    private func state(of player: any MediaIntegration) async -> MediaState? {
        do {
            let state = try await player.state()
            problems[player.id] = nil
            return state
        } catch {
            problems[player.id] = error as? ScriptProblem ?? .failed(0, error.localizedDescription)
            if problems[player.id] == .notAllowed { permissions.refresh() }
            return nil
        }
    }

    // MARK: Play, pause and skip

    /// Pauses what is heard before it starts anything: the front app if it is playing, then
    /// the player that is, and only then a paused one in front.
    func playPause() async throws -> Feedback? {
        let front = ready(frontmost.bundleID)
        if let front, let state = await state(of: front), state.isPlaying || (notices.playing == nil && (state.position ?? 0) > 0) {
            return try await toggle(front, state)
        }
        if let player = ready(notices.playing), let state = await state(of: player), state.isPlaying { return try await toggle(player, state) }
        return try await transport(symbol: "playpause.fill", "Play or pause", key: .play) { try await $0.playPause() }
    }

    private func toggle(_ player: any MediaIntegration, _ state: MediaState) async throws -> Feedback {
        try await player.playPause()
        lastUsed = player.id
        var state = state
        state.isPlaying.toggle()
        return state.feedback
    }

    func next() async throws -> Feedback? { try await skip(symbol: "forward.end.fill", "Next track", key: .next) { try await $0.next() } }
    func previous() async throws -> Feedback? { try await skip(symbol: "backward.end.fill", "Previous track", key: .previous) { try await $0.previous() } }

    private func skip(symbol: String, _ text: String, key: MediaKey, _ send: @Sendable (any MediaIntegration) async throws -> Void) async throws -> Feedback? {
        for id in [frontmost.bundleID, notices.playing] {
            guard let player = ready(id), player.capabilities.contains(.skip) else { continue }
            try await send(player)
            lastUsed = player.id
            announce(player)
            return .message(symbol: symbol, text: text)
        }
        return try await transport(symbol: symbol, text, key: key, send)
    }

    private func transport(symbol: String, _ text: String, key: MediaKey, _ send: @Sendable (any MediaIntegration) async throws -> Void) async throws -> Feedback? {
        if let system {
            try await send(system)
            announce(system)
        } else if permissions.isGranted(.accessibility) {
            try keys.press(key)
        } else {
            throw ActionProblem("macOS needs Accessibility before TouchDeck can press the media keys.")
        }
        return .message(symbol: symbol, text: text)
    }

    /// Players need a moment before they report the new song. After several quick commands
    /// only the last one is worth showing.
    private func announce(_ player: any MediaIntegration) {
        announcement?.cancel()
        announcement = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let state = await state(of: player), !state.title.isEmpty, !Task.isCancelled else { return }
            present(state.feedback)
        }
    }

    /// macOS passes a new position on without saying whether the app followed. This looks
    /// again, and says so if the player is still where it was.
    func confirm(_ player: any MediaIntegration, _ state: MediaState, movedFrom old: Double, to target: Double) {
        confirmation?.cancel()
        guard player.id == system?.id, let id = state.bundleID, abs(target - old) > 6 else { return }
        confirmation = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled, let now = await self.state(of: player), !Task.isCancelled, now.bundleID == id, now.title == state.title,
                  let position = now.position, abs(position - target) > 5, abs(position - old) < 5 else { return }
            immovable.insert(id)
            present(.problem("\(state.source) did not follow. It does not let other apps move its position."))
        }
    }

    // MARK: Jumping

    func jump(by seconds: Double) async throws -> Feedback? {
        let symbol = seconds > 0 ? "goforward" : "gobackward"
        switch await find() {
        case .player(let player, var state):
            if let position = state.position, state.canSeek, player.capabilities.contains(.seek) {
                let target = min(max(0, position + seconds), state.duration ?? .infinity)
                try await player.seek(to: target)
                confirm(player, state, movedFrom: position, to: target)
                state.position = target
                return state.feedback
            }
            guard let step = arrowStep(for: state) else { throw ActionProblem(Self.cannotMove(state)) }
            return try jumpWithArrows(seconds, step, symbol)
        case .needsPermission(let id):
            ask(for: id)
            return nil
        case .nothing:
            guard let step = arrowStep(for: nil) else { throw ActionProblem(nothingFound) }
            return try jumpWithArrows(seconds, step, symbol)
        }
    }

    private func jumpWithArrows(_ seconds: Double, _ step: Double, _ symbol: String) throws -> Feedback {
        let count = min(24, max(1, Int((abs(seconds) / step).rounded())))
        try pressArrows(seconds > 0 ? count : -count)
        return .message(symbol: symbol, text: "Skipped with the arrow keys")
    }

    // MARK: Arrow keys, for players that offer nothing else

    /// Seconds one press moves in players without scripting. Only apps where the arrow keys
    /// are known to mean this: anywhere else they would move a text cursor.
    private static let arrowSteps = ["com.colliderli.iina": 5.0, "io.mpv": 5, "com.amazon.aiv.AIVApp": 10]

    func arrowStep(for state: MediaState?) -> Double? {
        // Keys go to the app in front, so the player has to be that app.
        guard let front = frontmost.bundleID, state == nil || state?.bundleID == front else { return nil }
        if let step = Self.arrowSteps[front] { return step }
        // A site that forbids moving the video, such as Netflix, still listens to its arrow keys.
        return state != nil && integration(for: front) is BrowserIntegration ? 10 : nil
    }

    func pressArrows(_ count: Int) throws {
        guard permissions.isGranted(.accessibility) else {
            throw ActionProblem("This player only follows the arrow keys. Allow Accessibility so TouchDeck can press them.")
        }
        for _ in 0..<abs(count) { try keys.press(count > 0 ? Key.rightArrow : Key.leftArrow) }
    }

    // MARK: Speed

    /// The front app if it can change speed, else the last one used that can, else any that plays.
    func findSpeed() async throws -> (any MediaIntegration, MediaState) {
        let order = [frontmost.bundleID, lastUsed].compactMap { integration(for: $0)?.id } + integrations.map(\.id)
        var fallback: (any MediaIntegration, MediaState)?, seen: Set<String> = []
        for id in order where seen.insert(id).inserted {
            guard let player = ready(id), player.capabilities.contains(.speed) else { continue }
            if let state = await state(of: player) {
                if state.isPlaying || id == frontmost.bundleID { return (player, state) }
                fallback = fallback ?? (player, state)
            } else if id == frontmost.bundleID, problems[id] == .javaScriptIsOff, let browser = player as? BrowserIntegration {
                throw ActionProblem("Switch this on first: \(browser.settingPath).")
            }
        }
        if let fallback { return fallback }
        throw ActionProblem("Open a video in Safari, Chrome or QuickTime Player to change its speed.")
    }

    // MARK: Words

    static func cannotMove(_ state: MediaState) -> String {
        state.position == nil ? "\(state.source) does not say where it is, so TouchDeck can only play, pause and skip." : "\(state.source) does not let TouchDeck move the position."
    }

    var nothingFound: String {
        if let browser = integration(for: frontmost.bundleID) as? BrowserIntegration, problems[browser.id] == .javaScriptIsOff {
            return "TouchDeck cannot see this page's player. Switch this on: \(browser.settingPath)."
        }
        return "Nothing is playing. Start a song or video first."
    }

    // MARK: Self-test

    enum Probe: Sendable { case state(MediaState), empty, notAllowed, notRunning, failed(String) }

    /// Asks one player what it is doing. Never prompts and never starts it.
    func probe(_ player: any MediaIntegration) async -> Probe {
        guard isRunning(player.id) else { return .notRunning }
        guard permissions.isGranted(.automation(bundleID: player.id)) else { return .notAllowed }
        if let state = await state(of: player) { return .state(state) }
        switch problems[player.id] {
        case nil: return .empty
        case .notAllowed: return .notAllowed
        case .notRunning: return .notRunning
        case .timedOut: return .failed("It did not answer in time.")
        case .javaScriptIsOff: return .failed("Switch this on first: \((player as? BrowserIntegration)?.settingPath ?? "").")
        case .failed(_, let message): return .failed(message)
        }
    }

    func probeSystem() async -> Probe {
        guard let system else { return .failed("macOS no longer offers the media commands TouchDeck uses.") }
        if let state = await state(of: system) { return .state(state) }
        if case .failed(_, let message)? = problems[system.id] { return .failed(message) }
        return .empty
    }
}
