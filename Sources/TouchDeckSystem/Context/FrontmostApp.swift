import AppKit
import Observation

/// The app the person is working in. TouchDeck itself never counts, so opening its window
/// does not change which profile applies.
@MainActor @Observable public final class FrontmostApp {
    public private(set) var bundleID: String?
    public private(set) var name: String?
    public private(set) var icon: NSImage?
    @ObservationIgnored private(set) var pid: pid_t?
    @ObservationIgnored private var observers: [any NSObjectProtocol] = []

    public init() {
        use(NSWorkspace.shared.frontmostApplication)
        let center = NSWorkspace.shared.notificationCenter
        observers = [
            center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated { self?.use(app) }
            },
            center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated { if let self, let app, app.processIdentifier == self.pid { self.forget() } }
            },
        ]
    }

    private func use(_ app: NSRunningApplication?) {
        guard let app, app.processIdentifier != getpid(), !app.isTerminated else { return }
        pid = app.processIdentifier
        guard app.bundleIdentifier != bundleID || app.localizedName != name else { return }
        bundleID = app.bundleIdentifier
        name = app.localizedName
        icon = app.icon
    }

    /// The app quit. Whatever comes to the front next will announce itself.
    private func forget() {
        pid = nil
        bundleID = nil
        name = nil
        icon = nil
        use(NSWorkspace.shared.frontmostApplication)
    }
}
