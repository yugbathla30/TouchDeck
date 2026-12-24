import Foundation

public extension ZoneID {
    static let leftEdge = "edge.left"
    static let rightEdge = "edge.right"
    static let bottomEdge = "edge.bottom"
    static func strip(_ n: Int) -> ZoneID { "strip.\(n)" }
}

/// The setup a new user starts with, and ready-made setups for common apps.
public enum Defaults {
    /// Edge widths as a share of the trackpad: about 9 mm on a MacBook Air.
    public static let sideWidth = 0.075
    public static let topHeight = 0.115
    public static let bottomHeight = 0.115
    public static let stripCells = 4

    /// Brightness, volume and scrubbing work without any permission, so they start
    /// on. The shortcut strip presses keys, so it stays off until the person turns
    /// it on and allows Accessibility.
    public static var configuration: Configuration {
        Configuration(everywhere: [leftEdge, rightEdge, bottomEdge] + strip(enabled: false))
    }

    public static var leftEdge: Zone {
        Zone(id: .leftEdge, name: "Left edge", frame: .init(x: 0, y: topHeight, width: sideWidth, height: 1 - topHeight - bottomHeight),
             bindings: [.init(.slideVertical, action: .init(.brightness)),
                        .init(.slideVertical, modifiers: .option, action: .init(.keyboardLight))])
    }

    public static var rightEdge: Zone {
        Zone(id: .rightEdge, name: "Right edge", frame: .init(x: 1 - sideWidth, y: topHeight, width: sideWidth, height: 1 - topHeight - bottomHeight),
             bindings: [.init(.slideVertical, action: .init(.volume)), .init(.doubleTap, action: .init(.mute))])
    }

    public static var bottomEdge: Zone {
        Zone(id: .bottomEdge, name: "Bottom edge", frame: .init(x: 0, y: 1 - bottomHeight, width: 1, height: bottomHeight),
             bindings: [.init(.slideHorizontal, action: reference(.seek)),
                        .init(.doubleTap, action: .init(.playPause)),
                        .init(.slideHorizontal, modifiers: .option, action: reference(.tracks))])
    }

    public static func strip(enabled: Bool = true) -> [Zone] {
        let actions: [(String, ActionReference)] = [
            ("Screenshot", .init(.captureRegion)), ("Mission Control", .init(.missionControl)),
            ("Spotlight", .init(.spotlight)), ("Lock", .init(.lock)),
        ]
        return actions.enumerated().map { i, item in
            stripCell(i + 1, item.0, [.init(item.0 == "Lock" ? .hold : .tap, action: item.1)], enabled: enabled)
        }
    }

    public static func stripCell(_ n: Int, _ name: String, _ bindings: [GestureBinding], enabled: Bool = true) -> Zone {
        let width = 1.0 / Double(stripCells)
        return Zone(id: .strip(n), name: name, frame: .init(x: Double(n - 1) * width, y: 0, width: width, height: topHeight), isEnabled: enabled, bindings: bindings)
    }

    /// The action's defaults, with some settings changed.
    public static func reference(_ id: ActionID, _ changes: [String: ActionValue] = [:]) -> ActionReference {
        var r = ActionCatalog.descriptor(id)?.defaultReference ?? ActionReference(id)
        r.values.merge(changes) { $1 }
        return r
    }

    public static func keys(_ code: UInt16, _ label: String, _ modifiers: Modifiers = .command) -> ActionReference {
        reference(.pressKeys, ["keys": .keys(.init(keyCode: code, modifiers: modifiers, label: label))])
    }
}

/// A profile ready to add for apps that work alike.
public struct ProfileTemplate: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var symbol: String
    /// One sentence saying what changes.
    public var detail: String
    public var bundleIDs: [String]
    public var zones: [Zone]

    /// A profile for the given apps from this template.
    public func profile(for installed: [String]? = nil) -> Profile {
        let ids = installed.map { list in bundleIDs.filter { id in list.contains { $0.caseInsensitiveCompare(id) == .orderedSame } } } ?? bundleIDs
        let shared = Dictionary(uniqueKeysWithValues: Defaults.configuration.everywhere.map { ($0.id, $0) })
        return Profile(id: "template.\(id)", name: name, bundleIDs: ids.isEmpty ? bundleIDs : ids,
                       changes: zones.compactMap { zone in shared[zone.id].map { ZoneChange(from: $0, to: zone) } },
                       zones: zones.filter { shared[$0.id] == nil })
    }

    public static let all: [ProfileTemplate] = [browser, editor, terminal, design, video]

    private static func edge(_ base: Zone, _ bindings: [GestureBinding], _ response: SlideResponse = .init()) -> Zone {
        var z = base
        z.bindings = bindings
        z.response = response
        return z
    }
    private static func corner(_ id: String, _ name: String, _ bindings: [GestureBinding]) -> Zone {
        Zone(id: id, name: name, frame: .init(x: 0.8, y: Defaults.topHeight + 0.04, width: 0.11, height: 0.18), bindings: bindings)
    }

    public static let browser = ProfileTemplate(
        id: "browser", name: "Browsers", symbol: "globe",
        detail: "Tabs along the top, video scrubbing at the bottom.",
        bundleIDs: ["com.google.Chrome", "com.apple.Safari", "company.thebrowser.Browser", "com.brave.Browser", "com.microsoft.edgemac", "org.mozilla.firefox"],
        zones: [
            Defaults.stripCell(1, "Previous tab", [.init(.tap, action: Defaults.keys(48, "⇥", [.control, .shift]))]),
            Defaults.stripCell(2, "Next tab", [.init(.tap, action: Defaults.keys(48, "⇥", .control))]),
            Defaults.stripCell(3, "Screenshot", [.init(.tap, action: .init(.captureRegion))]),
            Defaults.stripCell(4, "Reopen tab", [.init(.tap, action: Defaults.keys(17, "T", [.command, .shift]))]),
            corner("browser.newTab", "New tab", [.init(.doubleTap, action: Defaults.keys(17, "T"))]),
        ])

    public static let editor = ProfileTemplate(
        id: "editor", name: "VS Code", symbol: "chevron.left.forwardslash.chevron.right",
        detail: "Zoom on the left, scroll on the right, editor commands along the top.",
        bundleIDs: ["com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.todesktop.230313mzl4w4u92"],
        zones: [
            edge(Defaults.leftEdge, [.init(.slideVertical, action: Defaults.reference(.zoom))]),
            edge(Defaults.rightEdge, [.init(.slideVertical, action: Defaults.reference(.scroll))]),
            edge(Defaults.bottomEdge, [.init(.slideHorizontal, action: Defaults.reference(.scroll))]),
            Defaults.stripCell(1, "Save", [.init(.tap, action: Defaults.keys(1, "S"))]),
            Defaults.stripCell(2, "Format", [.init(.tap, action: Defaults.keys(3, "F", [.option, .shift]))]),
            Defaults.stripCell(3, "Terminal", [.init(.tap, action: Defaults.keys(50, "`", .control))]),
            Defaults.stripCell(4, "Commands", [.init(.tap, action: Defaults.keys(35, "P", [.command, .shift]))]),
            corner("editor.runTests", "Run tests", [.init(.doubleTap, action: Defaults.reference(.pressKeys, [
                "keys": .keys(.init(keyCode: 41, modifiers: .command, label: ";")), "then": .keys(.init(keyCode: 0, label: "A")),
            ]))]),
        ])

    public static let terminal = ProfileTemplate(
        id: "terminal", name: "Terminal", symbol: "apple.terminal",
        detail: "Scrollback on the right, tabs along the top, and one place for a command you type often.",
        bundleIDs: ["com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable"],
        zones: [
            edge(Defaults.rightEdge, [.init(.slideVertical, action: Defaults.reference(.scroll))]),
            Defaults.stripCell(1, "Previous tab", [.init(.tap, action: Defaults.keys(33, "[", [.command, .shift]))]),
            Defaults.stripCell(2, "Next tab", [.init(.tap, action: Defaults.keys(30, "]", [.command, .shift]))]),
            Defaults.stripCell(3, "New tab", [.init(.tap, action: Defaults.keys(17, "T"))]),
            Defaults.stripCell(4, "Clear", [.init(.hold, action: Defaults.keys(40, "K"))]),
            // Without a line break, so it waits for Return.
            corner("terminal.command", "Git status", [.init(.doubleTap, action: Defaults.reference(.pasteText, ["text": .text("git status")]))]),
        ])

    public static let design = ProfileTemplate(
        id: "design", name: "Figma", symbol: "pencil.and.ruler",
        detail: "Zoom on the left, undo and redo at the bottom, tools along the top.",
        bundleIDs: ["com.figma.Desktop"],
        zones: [
            edge(Defaults.leftEdge, [.init(.slideVertical, action: Defaults.reference(.zoom))]),
            edge(Defaults.rightEdge, [.init(.slideVertical, action: Defaults.reference(.scroll))]),
            edge(Defaults.bottomEdge, [.init(.slideHorizontal, action: Defaults.reference(.undoRedo))]),
            Defaults.stripCell(1, "Move", [.init(.tap, action: Defaults.keys(9, "V", []))]),
            Defaults.stripCell(2, "Frame", [.init(.tap, action: Defaults.keys(3, "F", []))]),
            Defaults.stripCell(3, "Rectangle", [.init(.tap, action: Defaults.keys(15, "R", []))]),
            Defaults.stripCell(4, "Text", [.init(.tap, action: Defaults.keys(17, "T", []))]),
        ])

    public static let video = ProfileTemplate(
        id: "video", name: "Video editors", symbol: "film",
        detail: "Timeline frames at the bottom, zoom on the left, playback on the right, undo and redo along the top.",
        bundleIDs: ["com.apple.FinalCut", "com.apple.iMovieApp", "com.adobe.PremierePro", "com.blackmagic-design.DaVinciResolve"],
        zones: [
            edge(Defaults.leftEdge, [.init(.slideVertical, action: Defaults.reference(.zoom))]),
            edge(Defaults.bottomEdge, [
                .init(.slideHorizontal, action: Defaults.reference(.keyPair, [
                    "forward": .keys(.init(keyCode: 124, label: "→")), "backward": .keys(.init(keyCode: 123, label: "←")), "distance": .number(4),
                ])),
                .init(.doubleTap, action: Defaults.keys(49, "Space", [])),
            ]),
            // J, K and L play backward, stop and play forward in every editor here.
            edge(Defaults.rightEdge, [
                .init(.slideVertical, action: Defaults.reference(.keyPair, [
                    "forward": .keys(.init(keyCode: 37, label: "L")), "backward": .keys(.init(keyCode: 38, label: "J")), "distance": .number(14),
                ])),
                .init(.doubleTap, action: Defaults.keys(40, "K", [])),
            ]),
            Defaults.stripCell(1, "Undo", [.init(.tap, action: Defaults.keys(6, "Z"))]),
            Defaults.stripCell(2, "Redo", [.init(.tap, action: Defaults.keys(6, "Z", [.command, .shift]))]),
            Defaults.stripCell(3, "Play", [.init(.tap, action: Defaults.keys(49, "Space", []))]),
            Defaults.stripCell(4, "Export", [.init(.hold, action: Defaults.keys(14, "E"))]),
        ])
}
