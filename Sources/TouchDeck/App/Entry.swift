import AppKit

/// TouchDeck starts as an ordinary app. The two extra modes are for checking a build:
/// `--self-test <folder>` exercises the system integrations and writes a report,
/// `--render <folder>` draws every screen to PNG files. Neither touches the saved setup.
@main enum Entry {
    @MainActor static func main() {
        let arguments = CommandLine.arguments
        let app = NSApplication.shared
        func folder(after flag: String) -> URL? {
            guard let i = arguments.firstIndex(of: flag), arguments.indices.contains(i + 1) else { return nil }
            return URL(fileURLWithPath: arguments[i + 1], isDirectory: true)
        }
        let delegate: any NSApplicationDelegate
        if let output = folder(after: "--self-test") {
            delegate = DiagnosticsDelegate(mode: .selfTest, output: output)
            app.setActivationPolicy(.prohibited)
        } else if let output = folder(after: "--render") {
            delegate = DiagnosticsDelegate(mode: .render, output: output)
            app.setActivationPolicy(.accessory)
        } else {
            delegate = AppDelegate()
            app.setActivationPolicy(.accessory)
        }
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
