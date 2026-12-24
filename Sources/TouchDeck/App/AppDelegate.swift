import AppKit
import SwiftUI
import TouchDeckCore
import TouchDeckSystem
import UniformTypeIdentifiers

/// Owns the windows, the menus and the panels. Windows are made when opened and thrown
/// away when closed, so a closed window costs no memory.
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let preferences = Preferences()
    private var model: AppModel!
    private var statusMenu: StatusMenu!
    private var mainWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private let undo = UndoManager()
    /// A setup file that was opened to start the app. macOS hands it over before launching has finished.
    private var waitingFile: URL?
    private var isAsking = false
    private var report: LiveReport?

    static var supportFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TouchDeck", isDirectory: true)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if handOverToRunningCopy() { return }
        preferences.appearance.apply()
        model = AppModel(store: ConfigurationStore(folder: Self.supportFolder), preferences: preferences, services: SystemServices())
        model.undoManager = undo
        model.askToRun = { [weak self] descriptor, action in await self?.askOnce(descriptor, action) ?? false }
        statusMenu = StatusMenu(model: model) { [weak self] in self?.open($0) }
        NSApp.mainMenu = MainMenu.make(target: self)
        observePreferences()
        model.startEngineIfNeeded()
        if !preferences.hasFinishedOnboarding { showOnboarding() } else if preferences.opensWindowAtLaunch || waitingFile != nil { open(.overview) }
        if let i = CommandLine.arguments.firstIndex(of: "--live-report"), CommandLine.arguments.indices.contains(i + 1) {
            report = LiveReport(model: model, file: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
        }
        if let file = waitingFile {
            waitingFile = nil
            importSetup(from: file)
        }
    }

    /// Two copies would both act on every gesture, and the last to save would win.
    private func handOverToRunningCopy() -> Bool {
        guard let id = Bundle.main.bundleIdentifier,
              let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: { $0 != .current && !$0.isTerminated }) else { return false }
        other.activate()
        NSApp.terminate(nil)
        return true
    }

    private func observePreferences() {
        withObservationTracking {
            statusMenu.setVisible(preferences.showsMenuBarIcon)
            _ = preferences.isOn
            statusMenu.refreshIcon()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observePreferences() }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { if preferences.hasFinishedOnboarding { open(mainWindow == nil ? .overview : model.destination) } else { showOnboarding() } }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) {
        guard let model else { return }
        model.savePendingText()
        model.saveNow()
        model.runtime.stop()
        model.services.stop()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let file = urls.first(where: \.isFileURL) else { return }
        guard model != nil else {
            waitingFile = file
            return
        }
        open(model.destination)
        importSetup(from: file)
    }

    // MARK: Windows

    private var fileActions: SetupFileActions {
        SetupFileActions(importSetup: { [weak self] in self?.importSetup(nil) }, exportSetup: { [weak self] in self?.exportSetup(nil) },
                         resetSetup: { [weak self] in self?.resetSetup() }, showOnboarding: { [weak self] in self?.showOnboarding() })
    }

    func open(_ destination: Destination) {
        model.destination = destination
        if mainWindow == nil {
            let host = NSHostingController(rootView: MainView(model: model, actions: fileActions))
            host.sceneBridgingOptions = [.toolbars]
            let window = NSWindow(contentViewController: host)
            window.title = "TouchDeck"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.setContentSize(NSSize(width: 1120, height: 700))
            window.contentMinSize = NSSize(width: 1000, height: 620)
            window.isReleasedWhenClosed = false
            window.tabbingMode = .disallowed
            window.delegate = self
            window.center()
            window.setFrameAutosaveName("Main")
            mainWindow = window
        }
        present(mainWindow)
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let host = NSHostingController(rootView: OnboardingView(model: model) { [weak self] in self?.finishOnboarding() })
            let window = NSWindow(contentViewController: host)
            window.title = "Welcome to TouchDeck"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isMovableByWindowBackground = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            onboardingWindow = window
        }
        present(onboardingWindow)
    }

    private func finishOnboarding() {
        preferences.hasFinishedOnboarding = true
        onboardingWindow?.close()
        open(.overview)
    }

    private func present(_ window: NSWindow?) {
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        // Closing the introduction counts as having seen it.
        if window === onboardingWindow { onboardingWindow = nil; preferences.hasFinishedOnboarding = true }
        if window === mainWindow { mainWindow = nil }
        // SwiftUI does not promise onDisappear when a window closes.
        model.savePendingText()
        if mainWindow == nil { model.stopLooking(.studio) }
        if onboardingWindow == nil { model.stopLooking(.introduction) }
        model.saveNow()
        DispatchQueue.main.async { [self] in
            window.contentViewController = nil
            guard mainWindow == nil, onboardingWindow == nil else { return }
            NSApp.setActivationPolicy(.accessory)
            // Gives the keyboard back to the app the person came from.
            NSApp.hide(nil)
        }
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? { undo }

    // MARK: Menu commands

    @objc func showPage(_ sender: NSMenuItem) { open(Destination.allCases[min(Destination.allCases.count - 1, max(0, sender.tag))]) }
    @objc func showSettings(_ sender: Any?) { open(.settings) }

    @objc func exportSetup(_ sender: Any?) {
        model.savePendingText()
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "TouchDeck Setup.touchdeck"
        panel.message = "Saves your zones, profiles and gestures."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try ConfigurationStore.encode(model.configuration).write(to: url, options: .atomic) } catch { problem("The setup could not be exported.", error.localizedDescription) }
    }

    @objc func importSetup(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "touchdeck") ?? .json, .json]
        panel.message = "Choose a TouchDeck setup file."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importSetup(from: url)
    }

    private func importSetup(from url: URL) {
        do {
            let preview = try ImportPreview(data: Data(contentsOf: url))
            let alert = NSAlert()
            alert.messageText = "Replace your setup with “\(url.deletingPathExtension().lastPathComponent)”?"
            var lines = ["It has \(count(preview.zoneCount, "zone")) and \(count(preview.profileCount, "app profile")). You can undo this."]
            if !preview.needsApproval.isEmpty {
                lines.append("It can run \(preview.needsApproval.count == 1 ? "one command, shortcut or link" : "\(preview.needsApproval.count) commands, shortcuts or links"). Each one asks before it runs, until you allow it:\n" + preview.needsApproval.prefix(5).compactMap(\.approvalText).joined(separator: "\n"))
            }
            if !preview.unknownActions.isEmpty { lines.append("\(count(preview.unknownActions.count, "action")) in it do not exist in this version and will do nothing.") }
            alert.informativeText = lines.joined(separator: "\n\n")
            alert.addButton(withTitle: "Replace")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
            model.replace(with: preview.configuration, named: "Import Setup")
        } catch ConfigurationStore.StoreError.newerVersion {
            problem("This setup comes from a newer version of TouchDeck.", "Update TouchDeck, then import it again.")
        } catch {
            problem("This is not a TouchDeck setup file.", "Nothing was changed.")
        }
    }

    private func resetSetup() {
        let alert = NSAlert()
        alert.messageText = "Go back to the default setup?"
        alert.informativeText = "Your zones and app profiles are replaced. You can undo this until you quit."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { model.replace(with: Defaults.configuration, named: "Reset Setup") }
    }

    private func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

    private func problem(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }

    /// One question at a time. The alert runs from the run loop, not from inside this task: a
    /// task would hold up the main queue, and every gesture made meanwhile would act at once
    /// after the answer.
    private func askOnce(_ descriptor: ActionDescriptor, _ action: ActionReference) async -> Bool {
        guard !isAsking else { return false }
        isAsking = true
        defer { isAsking = false }
        return await withCheckedContinuation { continuation in
            RunLoop.main.perform { MainActor.assumeIsolated { continuation.resume(returning: self.ask(descriptor, action)) } }
        }
    }

    /// Asked before an action that is hard to take back, or a command nobody approved yet.
    private func ask(_ descriptor: ActionDescriptor, _ action: ActionReference) -> Bool {
        let alert = NSAlert()
        if let text = action.approvalText {
            alert.messageText = "\(descriptor.name)?"
            alert.informativeText = [text, "This came with an imported setup.", descriptor.caution].compactMap { $0 }.joined(separator: "\n\n")
            alert.addButton(withTitle: "Run Once")
            alert.addButton(withTitle: "Always Allow")
            alert.addButton(withTitle: "Cancel")
        } else {
            alert.messageText = "\(descriptor.name)?"
            alert.informativeText = descriptor.caution ?? descriptor.detail
            alert.addButton(withTitle: descriptor.name)
            alert.addButton(withTitle: "Cancel")
        }
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()
        if let key = action.approvalKey {
            if answer == .alertSecondButtonReturn { model.services.scriptApprovals.approve(key) }
            return answer != .alertThirdButtonReturn
        }
        return answer == .alertFirstButtonReturn
    }
}

/// The menu bar at the top of the screen while a window is open. Without the Edit menu,
/// copy, paste and undo would not work in text fields.
@MainActor enum MainMenu {
    static func make(target: AppDelegate) -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
        }
        func item(_ title: String, _ action: Selector?, _ key: String = "", _ flags: NSEvent.ModifierFlags = .command, target: AnyObject? = nil, tag: Int = 0) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = flags
            item.target = target
            item.tag = tag
            return item
        }
        submenu("TouchDeck", [
            item("About TouchDeck", #selector(NSApplication.orderFrontStandardAboutPanel(_:))), .separator(),
            item("Settings…", #selector(AppDelegate.showSettings(_:)), ",", target: target), .separator(),
            item("Hide TouchDeck", #selector(NSApplication.hide(_:)), "h"),
            item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]), .separator(),
            item("Quit TouchDeck", #selector(NSApplication.terminate(_:)), "q"),
        ])
        submenu("File", [
            item("Import Setup…", #selector(AppDelegate.importSetup(_:)), "o", target: target),
            item("Export Setup…", #selector(AppDelegate.exportSetup(_:)), "s", [.command, .shift], target: target), .separator(),
            item("Close Window", #selector(NSWindow.performClose(_:)), "w"),
        ])
        submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"), item("Redo", Selector(("redo:")), "z", [.command, .shift]), .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"), item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"), item("Delete", #selector(NSText.delete(_:))),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        submenu("View", Destination.allCases.enumerated().map { i, page in
            item(page.title, #selector(AppDelegate.showPage(_:)), "\(i + 1)", target: target, tag: i)
        })
        submenu("Window", [item("Minimise", #selector(NSWindow.performMiniaturize(_:)), "m"), item("Zoom", #selector(NSWindow.performZoom(_:)))])
        return main
    }
}
