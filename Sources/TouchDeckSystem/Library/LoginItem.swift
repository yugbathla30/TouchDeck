import AppKit
import Observation
import ServiceManagement

/// Opening TouchDeck at login, as macOS sees it. The person can change it in System Settings
/// at any time, so the state is read back rather than remembered.
@MainActor @Observable public final class LoginItem {
    private var status = SMAppService.mainApp.status
    private var problem: String?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?

    public init() {
        observer = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    public var isEnabled: Bool { status == .enabled }

    /// One sentence on the current state, or on what stands in the way.
    public var explanation: String {
        if let problem { return problem }
        return switch status {
        case .enabled: "TouchDeck opens when you log in."
        case .requiresApproval: "macOS has this switched off. Allow TouchDeck in System Settings, General, Login Items."
        default: Self.isInstalled ? "TouchDeck opens only when you open it." : "Move TouchDeck to the Applications folder first."
        }
    }

    public func setEnabled(_ enabled: Bool) {
        problem = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else if status == .enabled || status == .requiresApproval {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            problem = "macOS did not accept the change: \(error.localizedDescription)"
        }
        refresh()
        if enabled, status == .requiresApproval {
            problem = nil
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    public func refresh() {
        let now = SMAppService.mainApp.status
        if now != status { status = now }
    }

    /// macOS forgets login items that run from a disk image or a temporary copy.
    private static var isInstalled: Bool {
        let path = Bundle.main.bundlePath
        return !path.hasPrefix("/Volumes/") && !path.contains("/AppTranslocation/")
    }
}
