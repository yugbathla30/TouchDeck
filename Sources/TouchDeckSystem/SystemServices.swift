import AppKit
import CoreGraphics
import Foundation
import TouchDeckCore

/// Everything TouchDeck can do to the Mac, made once and shared. Creating it changes nothing
/// and asks for nothing.
@MainActor public final class SystemServices {
    public let permissions: PermissionCenter
    public let frontmost: FrontmostApp
    public let installedApps = InstalledApps()
    public let loginItem = LoginItem()
    public let scriptApprovals: ScriptApprovals
    public let media: MediaRouter
    public let recorder = ScreenRecorder()

    /// Shows something that became known after a gesture's own feedback, such as the title of
    /// the next song or the end of a recording.
    public var present: @MainActor (Feedback) -> Void = { _ in } {
        didSet {
            media.present = present
            recorder.present = present
        }
    }

    /// Called when a gesture finds out, while running, that a player needs the person's
    /// consent. Without it, a sentence goes to `present`.
    public var onMissingPermission: (@MainActor (Permission) -> Void)? {
        didSet { media.onMissingPermission = onMissingPermission }
    }

    let brightness = LightLevel.display()
    let keyboardLight = LightLevel.keyboard()
    let sound = OutputVolume()
    let volume: VolumeAction
    let keys = KeyPresser()
    let hotKeys = SystemHotKeys()
    private let switcher: AppSwitcherAction
    private let paster: TextPaster

    public init(defaults: UserDefaults = .standard) {
        permissions = PermissionCenter(defaults: defaults)
        frontmost = FrontmostApp()
        scriptApprovals = ScriptApprovals(defaults: defaults)
        volume = VolumeAction(output: sound)
        media = MediaRouter(permissions: permissions, frontmost: frontmost, keys: keys, sound: sound)
        switcher = AppSwitcherAction(keys: keys)
        paster = TextPaster(keys: keys)
    }

    /// Lets go of held keys and finishes a recording. Call it before the app quits.
    public func stop() {
        switcher.close()
        recorder.finishBeforeQuitting()
    }

    public enum RegistrationProblem: Error { case missing(ActionID) }

    private struct Entry {
        var implementation: ActionImplementation
        var availability: @MainActor (ActionReference) -> ActionAvailability
    }

    /// Registers the code behind every action in the catalog, and throws if one has none.
    public func register(into registry: ActionRegistry) throws {
        let entries = self.entries()
        for descriptor in ActionCatalog.all {
            guard let entry = entries[descriptor.id] else { throw RegistrationProblem.missing(descriptor.id) }
            try registry.register(descriptor, entry.implementation, availability: entry.availability)
        }
    }

    private func entries() -> [ActionID: Entry] {
        var all: [ActionID: Entry] = [:]
        let always: @MainActor (ActionReference) -> ActionAvailability = { _ in .available }
        func command(_ id: ActionID, _ availability: @escaping @MainActor (ActionReference) -> ActionAvailability, _ body: @escaping @MainActor (ActionReference) async throws -> Feedback?) {
            all[id] = Entry(implementation: .command(Command(body)), availability: availability)
        }
        func step(_ id: ActionID, _ availability: @escaping @MainActor (ActionReference) -> ActionAvailability, _ body: @escaping @MainActor (Int, ActionReference) throws -> Feedback?) {
            all[id] = Entry(implementation: .step(Step(body)), availability: availability)
        }
        let permissions = permissions, brightness = brightness, keyboardLight = keyboardLight, volume = volume, keys = keys
        let media = media, hotKeys = hotKeys, recorder = recorder, paster = paster, frontmost = frontmost
        let needsKeys: @MainActor (ActionReference) -> ActionAvailability = { _ in permissions.isGranted(.accessibility) ? .available : .needsPermission(.accessibility) }

        // System
        let power = Power(keys: keys, permissions: permissions)
        all[.brightness] = Entry(implementation: .level(brightness), availability: { _ in brightness.availability })
        command(.brightnessSet, { _ in brightness.availability }) { try brightness.set(($0.number("percent") ?? 50) / 100) }
        all[.keyboardLight] = Entry(implementation: .level(keyboardLight), availability: { _ in keyboardLight.availability })
        all[.volume] = Entry(implementation: .level(volume), availability: { _ in volume.levelAvailability })
        command(.volumeSet, { _ in volume.levelAvailability }) { try volume.set(($0.number("percent") ?? 30) / 100) }
        command(.mute, { _ in volume.muteAvailability }) { _ in try volume.toggleMute() }
        command(.lock, { _ in power.lockAvailability }) { _ in try await power.lock(); return nil }
        command(.displaySleep, always) { _ in try await power.displayOff(); return nil }
        command(.sleep, always) { _ in try await power.sleep(); return nil }
        command(.doNotDisturb, { action in
            guard hotKeys.keys(for: .doNotDisturb) != nil else { return .unavailable(Self.howToSetDoNotDisturb) }
            return needsKeys(action)
        }) { _ in
            guard let shortcut = hotKeys.keys(for: .doNotDisturb) else { throw ActionProblem(Self.howToSetDoNotDisturb) }
            try keys.press(shortcut)
            return .message(symbol: "moon.circle", text: "Do Not Disturb")
        }
        command(.settings, always) { _ in try await Opener.settings(); return nil }
        command(.spotlight, { action in hotKeys.keys(for: .spotlight) == nil ? .unavailable(Self.spotlightIsOff) : needsKeys(action) }) { _ in
            guard let shortcut = hotKeys.keys(for: .spotlight) else { throw ActionProblem(Self.spotlightIsOff) }
            try keys.press(shortcut)
            return nil
        }
        command(.emoji, needsKeys) { _ in
            // Every app also has this one in its Edit menu, so it works when the system list has none.
            try keys.press(hotKeys.keys(for: .emoji) ?? SystemHotKeys.Keys(code: Key.space, flags: [.maskCommand, .maskControl]))
            return nil
        }

        // Media
        all[.seek] = Entry(implementation: .scrub(SeekAction(router: media)), availability: { _ in media.positionAvailability })
        command(.playPause, { _ in media.transportAvailability }) { _ in try await media.playPause() }
        command(.nextTrack, { _ in media.transportAvailability }) { _ in try await media.next() }
        command(.previousTrack, { _ in media.transportAvailability }) { _ in try await media.previous() }
        command(.skipForward, { _ in media.positionAvailability }) { try await media.jump(by: abs($0.number("seconds") ?? 10)) }
        command(.skipBack, { _ in media.positionAvailability }) { try await media.jump(by: -abs($0.number("seconds") ?? 10)) }
        step(.tracks, { _ in media.transportAvailability }) { direction, _ in
            Task {
                do {
                    if let feedback = direction > 0 ? try await media.next() : try await media.previous() { media.present(feedback) }
                } catch {
                    media.present(.problem((error as? ActionProblem)?.message ?? "The player did not answer."))
                }
            }
            return nil
        }
        all[.playbackSpeed] = Entry(implementation: .step(SpeedAction(router: media)), availability: { _ in media.speedAvailability })

        // Screenshots
        let screenshots = Screenshots(keys: keys, hotKeys: hotKeys, permissions: permissions, frontmost: frontmost)
        command(.captureDisplay, { _ in screenshots.availability(.saveDisplay) }) { _ in try await screenshots.display() }
        command(.captureRegion, { _ in screenshots.availability(.saveArea) }) { _ in try await screenshots.area() }
        command(.captureWindow, { _ in screenshots.windowAvailability }) { _ in try await screenshots.frontWindow() }
        command(.captureTools, always) { _ in try await screenshots.openTools(); return nil }
        command(.record, { _ in recorder.isRecording ? .available : screenshots.windowAvailability }) { _ in try await recorder.toggle() }

        // Windows
        let overviews = Overviews(keys: keys, hotKeys: hotKeys, permissions: permissions)
        let windows = WindowMover(frontmost: frontmost)
        command(.missionControl, { _ in overviews.availability(.missionControl) }) { _ in try overviews.show(.missionControl, .missionControl); return nil }
        command(.appWindows, { _ in overviews.availability(.appWindows) }) { _ in try overviews.show(.appWindows, .appWindows); return nil }
        command(.showDesktop, { _ in overviews.availability(.showDesktop) }) { _ in try overviews.show(.showDesktop, .showDesktop); return nil }
        step(.spaces, { _ in overviews.spacesAvailability }) { direction, _ in try overviews.moveSpace(direction); return nil }
        all[.appSwitcher] = Entry(implementation: .scrub(switcher), availability: needsKeys)
        command(.minimize, needsKeys) { _ in try await windows.minimize(); return nil }
        command(.fillScreen, needsKeys) { _ in try await windows.move(to: .fill); return nil }
        command(.leftHalf, needsKeys) { _ in try await windows.move(to: .leftHalf); return nil }
        command(.rightHalf, needsKeys) { _ in try await windows.move(to: .rightHalf); return nil }

        // Apps and text
        // While TouchDeck is in front these would land in its own window: Undo would take back
        // the person's setup, and Command-W would close the Studio.
        func onlyInOtherApps() throws {
            guard !NSApp.isActive else { throw ActionProblem("TouchDeck is in front, so this was not sent. Try it in the app itself.") }
        }
        let shortcuts = AppShortcuts(keys: keys, frontmost: frontmost)
        command(.pressKeys, { action in action.keys("keys") == nil ? .unavailable("Record a shortcut for this gesture first.") : needsKeys(action) }) { action in
            guard let first = action.keys("keys") else { throw ActionProblem("Record a shortcut for this gesture first.") }
            try onlyInOtherApps()
            try keys.press(first)
            if let second = action.keys("then") {
                // Editors wait for the second part, but need a moment to notice the first.
                try await Task.sleep(for: .milliseconds(90))
                try keys.press(second)
            }
            return nil
        }
        step(.keyPair, { action in action.keys("forward") == nil && action.keys("backward") == nil ? .unavailable("Record a shortcut for each direction first.") : needsKeys(action) }) { direction, action in
            try onlyInOtherApps()
            if let combo = action.keys(direction > 0 ? "forward" : "backward") { try keys.press(combo) }
            return nil
        }
        step(.undoRedo, needsKeys) { direction, _ in
            try onlyInOtherApps()
            if direction > 0 { try shortcuts.redo() } else { try shortcuts.undo() }
            return .message(symbol: direction > 0 ? "arrow.uturn.forward" : "arrow.uturn.backward", text: direction > 0 ? "Redo" : "Undo")
        }
        step(.zoom, needsKeys) { direction, _ in
            try onlyInOtherApps()
            if direction > 0 { try shortcuts.zoomIn() } else { try shortcuts.zoomOut() }
            return nil
        }
        step(.tabs, needsKeys) { direction, _ in
            try onlyInOtherApps()
            try shortcuts.tab(direction)
            return nil
        }
        all[.scroll] = Entry(implementation: .scrub(ScrollAction(keys: keys)), availability: needsKeys)
        command(.openApp, always) { try await Opener.app($0.text("app")); return nil }
        command(.openURL, always) { try Opener.link($0.text("url")); return nil }
        command(.pasteText, { action in action.text("text") == nil ? .unavailable("Write the text for this gesture first.") : needsKeys(action) }) { action in
            guard let text = action.text("text") else { throw ActionProblem("Write the text for this gesture first.") }
            try onlyInOtherApps()
            try paster.paste(text)
            return nil
        }
        command(.clipboardHistory, { action in
            guard #available(macOS 26, *) else { return .unavailable("Clipboard history came with macOS 26. This Mac has an earlier version.") }
            return hotKeys.keys(for: .spotlight) == nil ? .unavailable(Self.spotlightIsOff) : needsKeys(action)
        }) { _ in
            guard let shortcut = hotKeys.keys(for: .spotlight) else { throw ActionProblem(Self.spotlightIsOff) }
            // It is the fourth page of Spotlight, reached with Command-4 once Spotlight is open.
            try keys.press(shortcut)
            try await Task.sleep(for: .milliseconds(350))
            try keys.press(CGKeyCode(21), .maskCommand)
            return nil
        }
        command(.runShortcut, always) { [weak self] action in try await Shortcuts.run(action.text("name")) { self?.present($0) } }

        // Developer
        command(.openTerminal, always) { try await Opener.terminal($0.text("app"), folder: $0.text("folder")); return nil }
        command(.openProject, always) { try await Opener.project($0.text("app"), folder: $0.text("folder")); return nil }
        command(.shell, always) { [weak self] action in
            let folder = try Opener.folder(action.text("folder") ?? "~/")
            return try await ShellCommand.run(action.text("command"), folder: folder, showsOutput: action.flag("showsOutput") ?? true) { self?.present($0) }
        }
        return all
    }

    private static let howToSetDoNotDisturb = "Give it keys first: System Settings, Keyboard, Keyboard Shortcuts, Mission Control, Turn Do Not Disturb On/Off."
    private static let spotlightIsOff = "Spotlight's shortcut is off. Switch it on in System Settings, Keyboard, Keyboard Shortcuts, Spotlight."
}
