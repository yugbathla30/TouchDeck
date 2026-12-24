import AppKit
import SwiftUI
import TouchDeckCore
import TouchDeckSystem

/// Checks a build on a real Mac without disturbing the person's own setup.
@MainActor final class DiagnosticsDelegate: NSObject, NSApplicationDelegate {
    enum Mode { case selfTest, render }
    private let mode: Mode
    private let output: URL
    private var windows: [NSWindow] = []

    init(mode: Mode, output: URL) {
        self.mode = mode
        self.output = output
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Task { @MainActor in
            do {
                try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
                switch mode {
                case .selfTest: try await selfTest()
                case .render: try await render()
                }
                exit(0)
            } catch {
                print("Failed: \(error)")
                exit(1)
            }
        }
    }

    // MARK: Self-test

    private func selfTest() async throws {
        // Its own preferences, so that nothing it learns about players or approvals is kept.
        let suite = "touchdeck.selftest.\(UUID().uuidString)"
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let results = await SelfTest().run(services: SystemServices(defaults: UserDefaults(suiteName: suite) ?? .standard))
        var lines = ["# TouchDeck self-test", "", "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)", ""]
        for result in results {
            let line = "- \(result.outcome.rawValue.uppercased()) \(result.title): \(result.detail)"
            print(line)
            lines.append(line)
        }
        try lines.joined(separator: "\n").write(to: output.appendingPathComponent("self-test.md"), atomically: true, encoding: .utf8)
        if results.contains(where: { $0.outcome == .fail }) { exit(2) }
    }

    // MARK: Pictures of every screen

    private func render() async throws {
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("touchdeck-render-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: scratch) }
        let suite = "touchdeck.render.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let model = AppModel(store: ConfigurationStore(folder: scratch), preferences: Preferences(defaults: defaults), services: SystemServices(defaults: defaults))
        await model.services.installedApps.load()
        let installed = model.services.installedApps.all.map(\.bundleID)
        let nothing = SetupFileActions(importSetup: {}, exportSetup: {}, resetSetup: {}, showOnboarding: {})

        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            for page in Destination.allCases {
                model.destination = page
                model.selectedZoneID = nil
                model.editedProfileID = nil
                try await picture("\(name)-\(page.rawValue)", MainView(model: model, actions: nothing), NSSize(width: 1120, height: 700))
            }
            model.destination = .studio
            model.edit("Render") { setup in
                for i in setup.everywhere.indices { setup.everywhere[i].isEnabled = true }
                setup.profiles = [ProfileTemplate.browser.profile(for: installed), ProfileTemplate.editor.profile(for: installed)]
            }
            model.selectedZoneID = .leftEdge
            try await picture("\(name)-studio-zone", MainView(model: model, actions: nothing), NSSize(width: 1120, height: 700))
            model.editedProfileID = "template.editor"
            try await picture("\(name)-studio-profile", MainView(model: model, actions: nothing), NSSize(width: 1120, height: 700))
            model.destination = .profiles
            try await picture("\(name)-profiles-filled", MainView(model: model, actions: nothing), NSSize(width: 1120, height: 700))
            model.edit("Render") { $0 = Defaults.configuration }
            for step in 0...3 { try await picture("\(name)-onboarding-\(step + 1)", OnboardingView(model: model, finish: {}, step: step), NSSize(width: 660, height: 560)) }
            let hud: [(String, Feedback)] = [
                ("level", .level(symbol: "sun.max.fill", title: "Brightness", value: 0.62)),
                ("muted", .level(symbol: "speaker.slash.fill", title: "Volume", value: 0.4, detail: "Muted")),
                ("media", .media(.init(title: "Everything in Its Right Place", source: "Spotify", position: 83, duration: 251, isPlaying: true))),
                ("message", .message(symbol: "camera.viewfinder", text: "Drag out an area")),
                ("problem", .problem("Spotlight needs Accessibility. Open TouchDeck to allow it.")),
            ]
            for (kind, feedback) in hud {
                let state = HUDState()
                state.feedback = feedback
                try await picture("\(name)-hud-\(kind)", HUDView(state: state), HUDView.size(for: feedback), titled: false)
            }
        }
        print("Pictures saved.")
    }

    private func picture(_ name: String, _ view: some View, _ size: NSSize, titled: Bool = true) async throws {
        let host = NSHostingController(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: titled ? [.titled, .closable, .fullSizeContentView] : [.borderless], backing: .buffered, defer: false)
        window.contentViewController = host
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        if !titled {
            window.isOpaque = false
            window.backgroundColor = .clear
        }
        window.setContentSize(size)
        // Off to the side, so nothing flashes in front of the person.
        window.setFrameOrigin(NSPoint(x: -12_000, y: 200))
        window.orderFrontRegardless()
        windows.append(window)
        try await Task.sleep(for: .milliseconds(450))
        guard let content = window.contentView?.superview ?? window.contentView, let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { return }
        content.cacheDisplay(in: content.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent("\(name).png"))
        window.orderOut(nil)
        window.contentViewController = nil
    }
}
