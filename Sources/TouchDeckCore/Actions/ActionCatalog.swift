import Foundation

public extension ActionID {
    static let brightness: ActionID = "display.brightness"
    static let brightnessSet: ActionID = "display.brightness.set"
    static let keyboardLight: ActionID = "keyboard.brightness"
    static let volume: ActionID = "audio.volume"
    static let volumeSet: ActionID = "audio.volume.set"
    static let mute: ActionID = "audio.mute"
    static let lock: ActionID = "system.lock"
    static let displaySleep: ActionID = "system.displaySleep"
    static let sleep: ActionID = "system.sleep"
    static let doNotDisturb: ActionID = "system.doNotDisturb"
    static let settings: ActionID = "system.settings"
    static let spotlight: ActionID = "system.spotlight"
    static let emoji: ActionID = "system.emoji"

    static let playPause: ActionID = "media.playPause"
    static let seek: ActionID = "media.seek"
    static let skipForward: ActionID = "media.skipForward"
    static let skipBack: ActionID = "media.skipBack"
    static let nextTrack: ActionID = "media.next"
    static let previousTrack: ActionID = "media.previous"
    static let tracks: ActionID = "media.tracks"
    static let playbackSpeed: ActionID = "media.speed"

    static let captureDisplay: ActionID = "capture.display"
    static let captureRegion: ActionID = "capture.region"
    static let captureWindow: ActionID = "capture.window"
    static let captureTools: ActionID = "capture.tools"
    static let record: ActionID = "capture.record"

    static let missionControl: ActionID = "windows.missionControl"
    static let appWindows: ActionID = "windows.appWindows"
    static let showDesktop: ActionID = "windows.showDesktop"
    static let spaces: ActionID = "windows.spaces"
    static let appSwitcher: ActionID = "windows.appSwitcher"
    static let minimize: ActionID = "windows.minimize"
    static let fillScreen: ActionID = "windows.fill"
    static let leftHalf: ActionID = "windows.leftHalf"
    static let rightHalf: ActionID = "windows.rightHalf"

    static let pressKeys: ActionID = "keys.press"
    static let keyPair: ActionID = "keys.pair"
    static let undoRedo: ActionID = "edit.undoRedo"
    static let zoom: ActionID = "view.zoom"
    static let tabs: ActionID = "view.tabs"
    static let scroll: ActionID = "view.scroll"
    static let openApp: ActionID = "app.open"
    static let openURL: ActionID = "url.open"
    static let pasteText: ActionID = "text.paste"
    static let clipboardHistory: ActionID = "clipboard.history"
    static let runShortcut: ActionID = "shortcut.run"

    static let openTerminal: ActionID = "dev.terminal"
    static let openProject: ActionID = "dev.project"
    static let shell: ActionID = "dev.shell"
}

/// Names, descriptions, settings and permissions of the built-in actions. Data only:
/// the code that runs them is registered by TouchDeckSystem.
public enum ActionCatalog {
    private static let stepField = ActionField("distance", "Distance per step", .number(range: 4...25, step: 1, unit: "mm"), default: .number(9))

    public static let all: [ActionDescriptor] = system + media + capture + windows + productivity + developer

    public static func descriptor(_ id: ActionID) -> ActionDescriptor? { index[id] }
    private static let index = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    static let system: [ActionDescriptor] = [
        .init(.brightness, "Display brightness", "Raises and lowers the built-in display.", symbol: "sun.max", .system, .level),
        .init(.brightnessSet, "Set display brightness", "Jumps to a fixed brightness.", symbol: "sun.max.circle", .system, .command,
              fields: [.init("percent", "Brightness", .number(range: 0...100, step: 5, unit: "%"), default: .number(50))]),
        .init(.keyboardLight, "Keyboard brightness", "Raises and lowers the keyboard light.", symbol: "light.max", .system, .level),
        .init(.volume, "Volume", "Raises and lowers the current sound output.", symbol: "speaker.wave.2", .system, .level),
        .init(.volumeSet, "Set volume", "Jumps to a fixed volume.", symbol: "speaker.circle", .system, .command,
              fields: [.init("percent", "Volume", .number(range: 0...100, step: 5, unit: "%"), default: .number(30))]),
        .init(.mute, "Mute", "Mutes the current sound output, or brings it back.", symbol: "speaker.slash", .system, .command),
        .init(.lock, "Lock screen", "Locks the Mac right away.", symbol: "lock", .system, .command),
        .init(.displaySleep, "Turn display off", "Switches the display off. Any key brings it back.", symbol: "display", .system, .command),
        .init(.sleep, "Sleep", "Puts the Mac to sleep.", symbol: "moon", .system, .command,
              caution: "This puts the whole Mac to sleep.", asksFirst: true),
        .init(.doNotDisturb, "Do Not Disturb", "Presses the Do Not Disturb shortcut set in System Settings.", symbol: "moon.circle", .system, .command,
              permissions: [.accessibility]),
        .init(.settings, "Open System Settings", "Opens System Settings.", symbol: "gearshape", .system, .command),
        .init(.spotlight, "Spotlight", "Opens the Spotlight search field.", symbol: "magnifyingglass", .system, .command, permissions: [.accessibility]),
        .init(.emoji, "Emoji picker", "Opens emoji and symbols in the current app.", symbol: "face.smiling", .system, .command, permissions: [.accessibility]),
    ]

    static let media: [ActionDescriptor] = [
        .init(.seek, "Scrub media", "Moves through the song or video that is playing.", symbol: "timeline.selection", .media, .scrub,
              fields: [.init("secondsPerCentimetre", "Seconds per centimetre", .number(range: 1...60, step: 1, unit: "s"), default: .number(8),
                             help: "Rest your finger first to move at a quarter of this speed.")]),
        .init(.playPause, "Play or pause", "Plays or pauses the current media.", symbol: "playpause", .media, .command),
        .init(.skipForward, "Skip forward", "Jumps ahead by a set time.", symbol: "goforward", .media, .command,
              fields: [.init("seconds", "Skip", .number(range: 1...120, step: 1, unit: "s"), default: .number(10))]),
        .init(.skipBack, "Skip back", "Jumps back by a set time.", symbol: "gobackward", .media, .command,
              fields: [.init("seconds", "Skip", .number(range: 1...120, step: 1, unit: "s"), default: .number(10))]),
        .init(.nextTrack, "Next track", "Plays the next track.", symbol: "forward.end", .media, .command),
        .init(.previousTrack, "Previous track", "Plays the previous track.", symbol: "backward.end", .media, .command),
        .init(.tracks, "Change track", "Slide right for the next track, left for the previous one.", symbol: "music.note.list", .media, .step,
              fields: [.init("distance", "Distance per step", .number(range: 10...40, step: 1, unit: "mm"), default: .number(20))]),
        .init(.playbackSpeed, "Playback speed", "Changes the speed of video in Safari, Chrome and QuickTime Player by a quarter.", symbol: "gauge.with.dots.needle.67percent", .media, .step, fields: [stepField]),
    ]

    static let capture: [ActionDescriptor] = [
        .init(.captureRegion, "Screenshot of an area", "Lets you drag out the area to save.", symbol: "rectangle.dashed", .capture, .command, permissions: [.accessibility]),
        .init(.captureDisplay, "Screenshot of the display", "Saves a picture of the whole display.", symbol: "menubar.dock.rectangle", .capture, .command, permissions: [.accessibility]),
        .init(.captureWindow, "Screenshot of the front window", "Saves a picture of the window in front.", symbol: "macwindow", .capture, .command, permissions: [.screenRecording]),
        .init(.captureTools, "Screenshot tools", "Opens the macOS screenshot and recording bar.", symbol: "camera.viewfinder", .capture, .command),
        .init(.record, "Record the display", "Starts recording the display, or stops and saves.", symbol: "record.circle", .capture, .command, permissions: [.screenRecording]),
    ]

    static let windows: [ActionDescriptor] = [
        .init(.missionControl, "Mission Control", "Shows all open windows and spaces.", symbol: "rectangle.3.group", .windows, .command),
        .init(.appWindows, "Windows of this app", "Shows every window of the current app.", symbol: "rectangle.on.rectangle", .windows, .command),
        .init(.showDesktop, "Show desktop", "Moves the windows aside, or brings them back.", symbol: "menubar.rectangle", .windows, .command),
        .init(.spaces, "Move between spaces", "Slide to the space on the left or right.", symbol: "square.split.2x1", .windows, .step,
              fields: [.init("distance", "Distance per step", .number(range: 10...40, step: 1, unit: "mm"), default: .number(18))], permissions: [.accessibility]),
        .init(.appSwitcher, "App switcher", "Slide to choose an app, lift to switch to it.", symbol: "square.on.square", .windows, .scrub,
              fields: [stepField], permissions: [.accessibility]),
        .init(.minimize, "Minimise window", "Puts the current window in the Dock.", symbol: "minus.rectangle", .windows, .command, permissions: [.accessibility]),
        .init(.fillScreen, "Fill the display", "Makes the current window as large as the display allows.", symbol: "rectangle.inset.filled", .windows, .command, permissions: [.accessibility]),
        .init(.leftHalf, "Left half", "Moves the current window to the left half.", symbol: "rectangle.lefthalf.filled", .windows, .command, permissions: [.accessibility]),
        .init(.rightHalf, "Right half", "Moves the current window to the right half.", symbol: "rectangle.righthalf.filled", .windows, .command, permissions: [.accessibility]),
    ]

    static let productivity: [ActionDescriptor] = [
        .init(.pressKeys, "Keyboard shortcut", "Presses a shortcut in the current app.", symbol: "keyboard", .productivity, .command,
              fields: [.init("keys", "Shortcut", .keys, default: .text("")),
                       .init("then", "Then press", .keys, default: .text(""), help: "For two-part shortcuts, such as those in VS Code.")],
              permissions: [.accessibility]),
        .init(.keyPair, "Two keyboard shortcuts", "Presses one shortcut each way as you slide.", symbol: "arrow.left.arrow.right", .productivity, .step,
              fields: [.init("forward", "Up or right", .keys, default: .text("")),
                       .init("backward", "Down or left", .keys, default: .text("")), stepField],
              permissions: [.accessibility]),
        .init(.undoRedo, "Undo and redo", "Slide left or down to undo, right or up to redo.", symbol: "arrow.uturn.backward", .productivity, .step, fields: [stepField], permissions: [.accessibility]),
        .init(.zoom, "Zoom", "Zooms the current app in and out.", symbol: "plus.magnifyingglass", .productivity, .step, fields: [stepField], permissions: [.accessibility]),
        .init(.tabs, "Switch tabs", "Moves to the tab on the left or right.", symbol: "rectangle.topthird.inset.filled", .productivity, .step, fields: [stepField], permissions: [.accessibility]),
        .init(.scroll, "Scroll", "Scrolls whatever is under the pointer.", symbol: "arrow.up.and.down", .productivity, .scrub,
              fields: [.init("speed", "Speed", .number(range: 1...10, step: 1, unit: "×"), default: .number(4))], permissions: [.accessibility]),
        .init(.openApp, "Open an app", "Opens an app, or brings it to the front.", symbol: "app.dashed", .productivity, .command,
              fields: [.init("app", "App", .application, default: .text(""))]),
        .init(.openURL, "Open a link", "Opens a web address or any other link.", symbol: "link", .productivity, .command,
              fields: [.init("url", "Link", .url, default: .text(""))]),
        .init(.pasteText, "Paste text", "Pastes text you wrote in advance.", symbol: "text.insert", .productivity, .command,
              fields: [.init("text", "Text", .multilineText(placeholder: "Text to paste"), default: .text(""))], permissions: [.accessibility]),
        .init(.clipboardHistory, "Clipboard history", "Opens the clipboard history built into macOS 26 and later.", symbol: "clipboard", .productivity, .command, permissions: [.accessibility]),
        .init(.runShortcut, "Run a shortcut", "Runs one of your shortcuts from the Shortcuts app.", symbol: "square.stack.3d.up", .productivity, .command,
              fields: [.init("name", "Shortcut", .shortcut, default: .text(""))]),
    ]

    static let developer: [ActionDescriptor] = [
        .init(.openTerminal, "New terminal window", "Opens a terminal in the folder you choose.", symbol: "apple.terminal", .developer, .command,
              fields: [.init("app", "Terminal app", .application, default: .text("com.apple.Terminal")),
                       .init("folder", "Folder", .text(placeholder: "~/"), default: .text("~/"))]),
        .init(.openProject, "Open a project", "Opens a folder or workspace in your editor, or switches to it.", symbol: "folder", .developer, .command,
              fields: [.init("app", "Editor", .application, default: .text("com.microsoft.VSCode")),
                       .init("folder", "Folder", .text(placeholder: "~/code/my-project"), default: .text(""))]),
        .init(.shell, "Run a command", "Runs a shell command as you, without a window.", symbol: "terminal", .developer, .command,
              fields: [.init("command", "Command", .multilineText(placeholder: "cd ~/code/app && npm test"), default: .text("")),
                       .init("folder", "Folder", .text(placeholder: "~/"), default: .text("~/")),
                       .init("showsOutput", "Show the last line of output", .flag, default: .flag(true))],
              caution: "The command runs with your account's full access to files and the network."),
    ]
}
