import CoreGraphics
import TouchDeckCore

/// Locking, switching the display off, and sleep.
@MainActor struct Power {
    let keys: KeyPresser
    let permissions: PermissionCenter
    private let api = LockAPI()

    init(keys: KeyPresser, permissions: PermissionCenter) {
        self.keys = keys
        self.permissions = permissions
    }

    var lockAvailability: ActionAvailability {
        api != nil || permissions.isGranted(.accessibility) ? .available : .needsPermission(.accessibility)
    }

    func lock() async throws {
        if let api {
            api.lock()
            // Its answer is undocumented, so the session is asked whether it really is locked.
            for _ in 0..<8 {
                if Self.isLocked { return }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        guard permissions.isGranted(.accessibility) else { throw ActionProblem("macOS did not lock the screen. Allow Accessibility so TouchDeck can press ⌃⌘Q instead.") }
        try keys.press("q", [.maskCommand, .maskControl])
    }

    private static var isLocked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    func displayOff() async throws { try await pmset("displaysleepnow", "The display could not be switched off.") }
    func sleep() async throws { try await pmset("sleepnow", "The Mac could not be put to sleep.") }

    private func pmset(_ command: String, _ problem: String) async throws {
        // The finger is still on the trackpad, and lifting it would wake the display again.
        try? await Task.sleep(for: .milliseconds(600))
        guard let result = try? await Tool.run("/usr/bin/pmset", [command], timeout: 10), result.status == 0 else { throw ActionProblem(problem) }
    }
}
