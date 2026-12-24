import AppKit
import CoreGraphics
import Observation
import TouchDeckCore

public enum PermissionStatus: String, Hashable, Sendable {
    case granted, denied, notAsked
}

/// What macOS lets TouchDeck do. It never polls: macOS posts a notice whenever any app's
/// access changes. Nothing here shows a prompt until `request` is called.
@MainActor @Observable public final class PermissionCenter {
    private var accessibility: PermissionStatus = .notAsked
    private var screenRecording: PermissionStatus = .notAsked
    private var automation: [String: PermissionStatus]
    /// True when macOS 27.3 or later was told to let TouchDeck control chosen apps only.
    /// Shortcuts and windows then work in some apps and not in others.
    public private(set) var accessibilityIsLimited = false

    /// The apps TouchDeck may want to send Apple events to.
    @ObservationIgnored var automationTargets: [String] = [] { didSet { refresh() } }
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var checkAgain = false
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []
    @ObservationIgnored private let defaults: UserDefaults

    private static let queue = DispatchQueue(label: "TouchDeck.permissions", qos: .userInitiated)
    private static let memory = "automationAnswers"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // macOS can only answer for apps that are open, so the last answers are kept.
        automation = (defaults.dictionary(forKey: Self.memory) as? [String: String] ?? [:]).compactMapValues(PermissionStatus.init)
        observe()
        refresh()
    }

    public func status(for permission: Permission) -> PermissionStatus {
        switch permission {
        case .accessibility: accessibility
        case .screenRecording: screenRecording
        case .automation(let id): automation[id] ?? .notAsked
        }
    }

    func isGranted(_ permission: Permission) -> Bool { status(for: permission) == .granted }

    /// Asks macOS to ask the person, or opens the right page of System Settings when macOS
    /// would stay silent.
    public func request(_ permission: Permission) {
        switch permission {
        case .accessibility:
            if status(for: permission) == .notAsked, !AccessibilityAccess.isAddedByHand { AccessibilityAccess.prompt() } else { openSettings(for: permission) }
        case .screenRecording:
            if status(for: permission) == .notAsked { _ = CGRequestScreenCaptureAccess() } else { openSettings(for: permission) }
        case .automation(let id):
            if status(for: permission) == .denied { openSettings(for: permission) } else { Task { await askForAutomation(id) } }
        }
        refreshRepeatedly()
    }

    public func openSettings(for permission: Permission) {
        let page = switch permission {
        case .accessibility: "Privacy_Accessibility"
        case .screenRecording: "Privacy_ScreenCapture"
        case .automation: "Privacy_Automation"
        }
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: Reading

    private struct Reading: Sendable {
        var accessibility: AccessibilityAccess
        var accessibilityNeverAsked: Bool
        var canRecord: Bool
        var recordingNeverAsked: Bool
        var automation: [String: AutomationAccess]
    }

    /// Checks everything again, away from the main thread.
    public func refresh() {
        guard !isChecking else {
            checkAgain = true
            return
        }
        isChecking = true
        let targets = automationTargets.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty }
        Task {
            let reading = await withCheckedContinuation { continuation in
                Self.queue.async { continuation.resume(returning: Self.read(targets)) }
            }
            apply(reading)
            isChecking = false
            if checkAgain {
                checkAgain = false
                refresh()
            }
        }
    }

    private nonisolated static func read(_ targets: [String]) -> Reading {
        let tcc = TCCAPI()
        return Reading(accessibility: .current(), accessibilityNeverAsked: tcc?.wasNeverAsked("kTCCServiceAccessibility") ?? false,
                       canRecord: CGPreflightScreenCaptureAccess() || otherAppsShowTheirTitles(),
                       recordingNeverAsked: tcc?.wasNeverAsked("kTCCServiceScreenCapture") ?? false,
                       automation: Dictionary(uniqueKeysWithValues: Set(targets).map { ($0, AutomationAccess.check($0)) }))
    }

    /// The first check keeps saying no until TouchDeck is reopened. Window titles of other
    /// apps appear the moment recording is allowed.
    private nonisolated static func otherAppsShowTheirTitles() -> Bool {
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return false }
        let own = getpid()
        return windows.contains { window in
            window[kCGWindowOwnerPID as String] as? pid_t != own && window[kCGWindowLayer as String] as? Int == 0
                && (window[kCGWindowName as String] as? String)?.isEmpty == false
        }
    }

    private func apply(_ reading: Reading) {
        func update<T: Equatable>(_ path: ReferenceWritableKeyPath<PermissionCenter, T>, _ value: T) {
            if self[keyPath: path] != value { self[keyPath: path] = value }
        }
        update(\.accessibility, reading.accessibility == .wholeMac ? .granted : reading.accessibility == .none && reading.accessibilityNeverAsked ? .notAsked : .denied)
        update(\.accessibilityIsLimited, reading.accessibility == .someApps)
        update(\.screenRecording, reading.canRecord ? .granted : reading.recordingNeverAsked ? .notAsked : .denied)
        for (id, answer) in reading.automation { remember(answer, for: id) }
    }

    private func remember(_ answer: AutomationAccess, for id: String) {
        let status: PermissionStatus
        switch answer {
        case .granted: status = .granted
        case .denied: status = .denied
        case .notAsked: status = .notAsked
        case .notRunning, .unknown: return
        }
        guard automation[id] != status else { return }
        automation[id] = status
        defaults.set(automation.mapValues(\.rawValue), forKey: Self.memory)
    }

    /// macOS can only ask about an app that is open, so this opens it in the background first.
    private func askForAutomation(_ id: String) async {
        if NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
            let quietly = NSWorkspace.OpenConfiguration()
            quietly.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: quietly)
            try? await Task.sleep(for: .seconds(1))
        }
        let answer = await withCheckedContinuation { continuation in
            // Its own thread: this one waits for the person.
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(returning: AutomationAccess.check(id, asking: true)) }
        }
        remember(answer, for: id)
    }

    // MARK: Notices

    @MainActor private final class Listener {
        weak var center: PermissionCenter?
        init(_ center: PermissionCenter) { self.center = center }
    }

    private func observe() {
        // Posted right after any app's access changes, in either direction.
        // The box stays for good, because the callback cannot know when it is no longer needed.
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passRetained(Listener(self)).toOpaque(), { _, observer, _, _, _ in
            guard let observer else { return }
            let listener = Unmanaged<Listener>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in listener.center?.refreshRepeatedly() }
        }, "com.apple.tcc.access.changed" as CFString, nil, .deliverImmediately)

        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { if let self, let id, self.automationTargets.contains(id) { self.refresh() } }
        })
    }

    /// Some answers lag behind the notice, so the question is repeated a few times.
    private func refreshRepeatedly() {
        refresh()
        for delay in [0.5, 1.5, 4] {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                self?.refresh()
            }
        }
    }
}
