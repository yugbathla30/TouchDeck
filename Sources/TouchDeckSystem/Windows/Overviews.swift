import AppKit
import TouchDeckCore

/// Mission Control, the windows of one app, the desktop, and moving between spaces.
@MainActor struct Overviews {
    let keys: KeyPresser
    let hotKeys: SystemHotKeys
    let permissions: PermissionCenter
    private let dock = DockAPI()

    init(keys: KeyPresser, hotKeys: SystemHotKeys, permissions: PermissionCenter) {
        self.keys = keys
        self.hotKeys = hotKeys
        self.permissions = permissions
    }

    /// The Dock is asked directly. If a macOS update removes that, the person's own shortcut
    /// is the way in.
    func availability(_ hotKey: SystemHotKey) -> ActionAvailability {
        if dock != nil || hotKey == .missionControl { return .available }
        guard hotKeys.keys(for: hotKey) != nil else { return .unavailable(Self.switchedOff) }
        return permissions.isGranted(.accessibility) ? .available : .needsPermission(.accessibility)
    }

    func show(_ request: DockAPI.Request, _ hotKey: SystemHotKey) throws {
        if let dock { return dock.send(request) }
        if permissions.isGranted(.accessibility), let shortcut = hotKeys.keys(for: hotKey) { return try keys.press(shortcut) }
        if request == .missionControl, NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app")) { return }
        throw ActionProblem("macOS did not open it. Allow Accessibility so TouchDeck can press the shortcut instead.")
    }

    var spacesAvailability: ActionAvailability {
        guard hotKeys.keys(for: .spaceLeft) != nil, hotKeys.keys(for: .spaceRight) != nil else { return .unavailable(Self.switchedOff) }
        return permissions.isGranted(.accessibility) ? .available : .needsPermission(.accessibility)
    }

    func moveSpace(_ direction: Int) throws {
        guard let shortcut = hotKeys.keys(for: direction > 0 ? .spaceRight : .spaceLeft) else { throw ActionProblem(Self.switchedOff) }
        try keys.press(shortcut)
    }

    private static let switchedOff = "The shortcut for this is off. Switch it on in System Settings, Keyboard, Keyboard Shortcuts, Mission Control."
}
