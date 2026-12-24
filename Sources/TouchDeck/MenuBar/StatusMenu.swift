import AppKit
import TouchDeckCore
import TouchDeckSystem

/// The menu bar icon. The menu is built each time it opens, so it is always current
/// and costs nothing while closed.
@MainActor final class StatusMenu: NSObject, NSMenuDelegate {
    private let model: AppModel
    private let open: (Destination) -> Void
    private var item: NSStatusItem?

    init(model: AppModel, open: @escaping (Destination) -> Void) {
        self.model = model
        self.open = open
        super.init()
    }

    func setVisible(_ visible: Bool) {
        if visible, item == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let menu = NSMenu()
            menu.delegate = self
            menu.autoenablesItems = false
            item.menu = menu
            self.item = item
            refreshIcon()
        } else if !visible, let item {
            NSStatusBar.system.removeStatusItem(item)
            self.item = nil
        }
    }

    func refreshIcon() {
        guard let button = item?.button else { return }
        button.image = Self.icon(isOn: model.preferences.isOn)
        button.toolTip = model.preferences.isOn ? "TouchDeck" : "TouchDeck is off"
        button.setAccessibilityLabel(model.preferences.isOn ? "TouchDeck, on" : "TouchDeck, off")
    }

    /// A trackpad with its left edge filled; an outline while off.
    static func icon(isOn: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { @Sendable _ in
            NSColor.black.set()
            let pad = NSRect(x: 1.5, y: 3.5, width: 15, height: 11)
            let outline = NSBezierPath(roundedRect: pad, xRadius: 2.6, yRadius: 2.6)
            outline.lineWidth = 1.3
            outline.stroke()
            if isOn {
                NSBezierPath(roundedRect: NSRect(x: 3.6, y: 5.6, width: 2.2, height: 6.8), xRadius: 1.1, yRadius: 1.1).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let isOn = model.preferences.isOn
        if model.services.recorder.isRecording {
            menu.addItem(action("Stop Recording") { [weak self] in self?.model.runner.run(.init(.record)) })
            menu.addItem(.separator())
        }
        menu.addItem(action(isOn ? "Turn TouchDeck Off" : "Turn TouchDeck On") { [weak self] in
            guard let self else { return }
            model.setOn(!isOn)
            refreshIcon()
        })
        let name = model.services.frontmost.name ?? "No app"
        let profile = model.activeProfile
        menu.addItem(info("\(name): \(profile.map { "\($0.name) profile" } ?? "Everywhere")"))
        menu.addItem(.separator())

        let zones = model.configuration.zones(in: profile)
        for item in zones {
            guard let binding = item.zone.bindings.first, let descriptor = model.registry.descriptor(binding.action.id) else { continue }
            let entry = action("\(item.zone.name): \(descriptor.name)") { [weak self] in
                guard let self else { return }
                var zone = item.zone
                zone.isEnabled.toggle()
                model.update(zone, in: profile?.id, named: zone.isEnabled ? "Turn On \(zone.name)" : "Turn Off \(zone.name)")
            }
            entry.state = item.zone.isEnabled ? .on : .off
            entry.image = NSImage(systemSymbolName: descriptor.symbol, accessibilityDescription: nil)
            entry.isEnabled = isOn
            menu.addItem(entry)
        }
        if !model.missingPermissions.isEmpty {
            menu.addItem(.separator())
            menu.addItem(action("Some Zones Need Access…") { [weak self] in self?.open(.overview) })
        }
        menu.addItem(.separator())
        menu.addItem(action("Open TouchDeck") { [weak self] in self?.open(.overview) })
        menu.addItem(action("Trackpad Studio") { [weak self] in self?.open(.studio) })
        let settings = action("Settings…") { [weak self] in self?.open(.settings) }
        settings.keyEquivalent = ","
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = action("Quit TouchDeck") { NSApp.terminate(nil) }
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func info(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, _ run: @escaping @MainActor () -> Void) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(runHandler(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = Handler(run)
        return item
    }

    private final class Handler {
        let run: @MainActor () -> Void
        init(_ run: @escaping @MainActor () -> Void) { self.run = run }
    }

    @objc private func runHandler(_ sender: NSMenuItem) { (sender.representedObject as? Handler)?.run() }
}
