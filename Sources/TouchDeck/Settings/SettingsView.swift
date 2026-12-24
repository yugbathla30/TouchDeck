import SwiftUI
import TouchDeckCore
import TouchDeckSystem

struct SettingsView: View {
    @Bindable var model: AppModel
    var actions: SetupFileActions
    private var preferences: Bindable<Preferences> { Bindable(model.preferences) }

    var body: some View {
        Page("Settings") {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    general
                    trackpad
                    feedback
                    permissions
                    setup
                    about
                }
                .padding(.horizontal, Space.page)
                .padding(.bottom, Space.page)
                .frame(maxWidth: 680, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            SectionTitle(title)
            VStack(spacing: 0) { content() }
        }
    }

    // MARK: General

    private var general: some View {
        section("General") {
            Hairline()
            Row("Open at login", detail: model.services.loginItem.explanation) {
                Toggle("Open at login", isOn: Binding(get: { model.services.loginItem.isEnabled }, set: { model.services.loginItem.setEnabled($0) }))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Hairline()
            Row("Show in the menu bar", detail: model.preferences.showsMenuBarIcon ? nil : "Open TouchDeck from the Applications folder to get this window back.") {
                Toggle("Show in the menu bar", isOn: preferences.showsMenuBarIcon).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Hairline()
            Row("Open this window when TouchDeck starts") {
                Toggle("Open this window when TouchDeck starts", isOn: preferences.opensWindowAtLaunch).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Hairline()
            Row("Appearance") {
                Picker("Appearance", selection: preferences.appearance) { ForEach(AppearanceChoice.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
            }
            Hairline()
        }
    }

    // MARK: Trackpad

    private var trackpad: some View {
        section("Trackpad") {
            Hairline()
            Row("Recognise slides", detail: cautionDetail) {
                Picker("Recognise slides", selection: Binding(get: { model.configuration.gestures.caution }, set: { c in
                    if let c { model.edit("Change Recognition") { $0.gestures.apply(c) } }
                })) {
                    Text("Quickly").tag(GestureSettings.Caution?.some(.quick))
                    Text("Balanced").tag(GestureSettings.Caution?.some(.balanced))
                    Text("Carefully").tag(GestureSettings.Caution?.some(.careful))
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            Hairline()
            Row("Keep the pointer still", detail: "The pointer stays where it was while a zone is in use.") { toggle("Keep the pointer still", \.holdsPointer) }
            Hairline()
            Row("Ignore palms", detail: "Contacts wider than a fingertip never trigger a zone.") { toggle("Ignore palms", \.ignoresPalms) }
            Hairline()
            Row("When zones overlap") {
                Picker("When zones overlap", selection: gesture(\.overlap)) {
                    Text("The smaller zone wins").tag(GestureSettings.Overlap.smallest)
                    Text("The zone higher in the list wins").tag(GestureSettings.Overlap.listOrder)
                }
                .labelsHidden().fixedSize()
            }
            Hairline()
            DisclosureGroup {
                VStack(spacing: Space.xs) {
                    ValueSlider(title: "Distance before a slide starts", value: gesture(\.activationDistance), range: 1.5...8, step: 0.5) { String(format: "%.1f mm", $0) }
                    ValueSlider(title: "How straight a slide must be", value: gesture(\.straightness), range: 1...3, step: 0.1) { String(format: "%.1f : 1", $0) }
                    ValueSlider(title: "Longest tap", value: gesture(\.tapMaxDuration), range: 0.12...0.4, step: 0.02) { "\(Int(($0 * 1000).rounded())) ms" }
                    ValueSlider(title: "How far a tap may wander", value: gesture(\.tapMaxTravel), range: 1...4, step: 0.2) { String(format: "%.1f mm", $0) }
                    ValueSlider(title: "Pause between two taps", value: gesture(\.doubleTapGap), range: 0.15...0.5, step: 0.01) { "\(Int(($0 * 1000).rounded())) ms" }
                    ValueSlider(title: "Hold time", value: gesture(\.holdDuration), range: 0.25...1, step: 0.05) { "\(Int(($0 * 1000).rounded())) ms" }
                    ValueSlider(title: "Swipe length", value: gesture(\.swipeDistance), range: 6...25, step: 1) { "\(Int($0)) mm" }
                    ValueSlider(title: "Speed after resting first", value: gesture(\.fineRatio), range: 0.1...0.6, step: 0.05) { "\(Int(($0 * 100).rounded()))%" }
                    ValueSlider(title: "Shortest time between two gestures", value: gesture(\.cooldown), range: 0...0.6, step: 0.02) { "\(Int(($0 * 1000).rounded())) ms" }
                    ValueSlider(title: "Treat as a palm from", value: gesture(\.palmWidth), range: 8...16, step: 0.5) { String(format: "%.1f mm wide", $0) }
                    ValueSlider(title: "Ignore touches after typing for", value: gesture(\.typingGuard), range: 0...1, step: 0.05) { "\(Int(($0 * 1000).rounded())) ms" }
                    HStack {
                        Spacer()
                        Button("Use the Defaults") { model.edit("Reset Recognition") { $0.gestures = .default } }.controlSize(.small)
                    }
                    .padding(.top, Space.s)
                }
                .padding(.vertical, Space.s)
            } label: { Text("Fine tuning").font(.label).padding(.vertical, 11) }
            Hairline()
        }
    }

    private var cautionDetail: String {
        switch model.configuration.gestures.caution {
        case .quick: "Reacts after 2 mm. The pointer may be taken over now and then."
        case .balanced: "Reacts after 3 mm along the edge."
        case .careful: "Waits for 5 mm in a straight line."
        case nil: "Uses the values in Fine tuning."
        }
    }

    private func gesture<T>(_ path: WritableKeyPath<GestureSettings, T>) -> Binding<T> {
        Binding(get: { model.configuration.gestures[keyPath: path] }, set: { v in model.edit("Change Recognition") { $0.gestures[keyPath: path] = v } })
    }

    private func toggle(_ title: String, _ path: WritableKeyPath<GestureSettings, Bool>) -> some View {
        Toggle(title, isOn: gesture(path)).labelsHidden().toggleStyle(.switch).controlSize(.small)
    }

    // MARK: Feedback

    private var feedback: some View {
        section("Feedback") {
            Hairline()
            Row("Show what a gesture did", detail: "Problems are always shown.") {
                Toggle("Show what a gesture did", isOn: preferences.showsHUD).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            Hairline()
            Row("Position on the display") {
                HStack(spacing: Space.s) {
                    Picker("Position on the display", selection: preferences.hudPosition) { ForEach(HUDPosition.allCases) { Text($0.title).tag($0) } }.labelsHidden().fixedSize()
                    Button("Show") { model.hud.show(.level(symbol: "speaker.wave.2.fill", title: "Volume", value: 0.6)) }.disabled(!model.preferences.showsHUD)
                }
            }
            Hairline()
            Row("Taps under your finger", detail: "A light tap at every step and at both ends.") {
                Picker("Taps under your finger", selection: gesture(\.haptics)) {
                    Text("Off").tag(GestureSettings.Haptics.off)
                    Text("Light").tag(GestureSettings.Haptics.light)
                    Text("Firm").tag(GestureSettings.Haptics.firm)
                }
                .labelsHidden().pickerStyle(.segmented).fixedSize()
            }
            Hairline()
        }
    }

    // MARK: Permissions

    private var permissions: some View {
        section("Privacy and permissions") {
            Hairline()
            Row("Reading the trackpad", detail: "Needs no permission. Touch positions are used in memory and never saved or sent.") { StatusLabel(text: "No permission needed", tone: .good) }
            Hairline()
            PermissionRow(model: model, permission: .accessibility)
            Hairline()
            PermissionRow(model: model, permission: .screenRecording)
            Hairline()
            ForEach(model.services.media.knownApps, id: \.self) { id in
                PermissionRow(model: model, permission: .automation(bundleID: id))
                Hairline()
            }
            Row("Input Monitoring", detail: "TouchDeck does not use it and does not read the keyboard.") { StatusLabel(text: "Not used", tone: .off) }
            Hairline()
        }
    }

    // MARK: Setup file

    private var setup: some View {
        section("Setup file") {
            Hairline()
            Row("Zones, profiles and gestures", detail: "One readable file you can keep or share. It holds no approvals and no permissions.") {
                HStack(spacing: Space.s) {
                    Button("Import") { actions.importSetup() }
                    Button("Export") { actions.exportSetup() }
                }
            }
            Hairline()
            Row("Folder") { Button("Show in Finder") { NSWorkspace.shared.open(model.setupFolder) } }
            Hairline()
            Row("Default setup", detail: "Replaces every zone and profile. You can undo it.") { Button("Reset") { actions.resetSetup() } }
            Hairline()
        }
    }

    private var about: some View {
        section("About") {
            Hairline()
            Row("TouchDeck \(Bundle.main.shortVersion)", detail: "Works offline: no account, no analytics, no network requests of its own.") {
                Button("Show the Introduction") { actions.showOnboarding() }
            }
            Hairline()
        }
    }
}

/// Panels and windows belong to the app delegate; views only ask for them.
@MainActor struct SetupFileActions {
    var importSetup: () -> Void
    var exportSetup: () -> Void
    var resetSetup: () -> Void
    var showOnboarding: () -> Void
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "development build" }
}
