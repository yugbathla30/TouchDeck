import AppKit
import Observation

enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Match system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
    @MainActor func apply() {
        NSApp.appearance = switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum HUDPosition: String, CaseIterable, Identifiable {
    case bottom, top, pointer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .bottom: "Above the Dock"
        case .top: "Below the menu bar"
        case .pointer: "Next to the pointer"
        }
    }
}

/// Choices about the app itself. Zones and gestures live in the setup file instead.
@MainActor @Observable final class Preferences {
    @ObservationIgnored private let defaults: UserDefaults

    var isOn: Bool { didSet { defaults.set(isOn, forKey: "isOn") } }
    var hasFinishedOnboarding: Bool { didSet { defaults.set(hasFinishedOnboarding, forKey: "hasFinishedOnboarding") } }
    var showsMenuBarIcon: Bool { didSet { defaults.set(showsMenuBarIcon, forKey: "showsMenuBarIcon") } }
    var opensWindowAtLaunch: Bool { didSet { defaults.set(opensWindowAtLaunch, forKey: "opensWindowAtLaunch") } }
    var showsHUD: Bool { didSet { defaults.set(showsHUD, forKey: "showsHUD") } }
    var hudPosition: HUDPosition { didSet { defaults.set(hudPosition.rawValue, forKey: "hudPosition") } }
    var appearance: AppearanceChoice {
        didSet {
            defaults.set(appearance.rawValue, forKey: "appearance")
            appearance.apply()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: ["isOn": true, "showsMenuBarIcon": true, "opensWindowAtLaunch": false, "showsHUD": true])
        isOn = defaults.bool(forKey: "isOn")
        hasFinishedOnboarding = defaults.bool(forKey: "hasFinishedOnboarding")
        showsMenuBarIcon = defaults.bool(forKey: "showsMenuBarIcon")
        opensWindowAtLaunch = defaults.bool(forKey: "opensWindowAtLaunch")
        showsHUD = defaults.bool(forKey: "showsHUD")
        hudPosition = HUDPosition(rawValue: defaults.string(forKey: "hudPosition") ?? "") ?? .bottom
        appearance = AppearanceChoice(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
    }
}
