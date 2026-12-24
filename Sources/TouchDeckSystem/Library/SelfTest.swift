import AppKit
import CoreGraphics
import TouchDeckCore

public struct SelfTestResult: Hashable, Identifiable, Sendable {
    public enum Outcome: String, Hashable, Sendable { case pass, fail, skipped }
    public var id: String
    public var title: String
    public var outcome: Outcome
    public var detail: String
}

/// Tries out what TouchDeck relies on, on this very Mac. It puts back every level it changes,
/// asks for no permission, and never plays, pauses, locks, sleeps, types or captures.
@MainActor public struct SelfTest {
    public init() {}

    public func run(services: SystemServices) async -> [SelfTestResult] {
        services.permissions.refresh()
        services.loginItem.refresh()
        var results = [await brightness(services), await keyboardLight(services)]
        results += await sound(services)
        results.append(frontApp(services))
        results.append(hotKeys(services))
        results.append(privateFunctions())
        results += await players(services)
        results.append(await shortcuts())
        results.append(screenshotFolder())
        results += permissions(services)
        results.append(SelfTestResult(id: "login", title: "Open at login", outcome: .pass, detail: services.loginItem.explanation))
        return results
    }

    // MARK: Levels

    /// Moves a level a little, checks that the hardware followed, and puts it back.
    private func roundTrip(_ id: String, _ title: String, step: Double, read: () async -> Double?, write: (Double) -> Void) async -> SelfTestResult {
        guard let before = await read() else { return SelfTestResult(id: id, title: title, outcome: .fail, detail: "The current level could not be read.") }
        let target = before > 0.5 ? before - step : before + step
        write(target)
        try? await Task.sleep(for: .milliseconds(450))
        let changed = await read()
        write(before)
        try? await Task.sleep(for: .milliseconds(450))
        let after = await read()
        func percent(_ value: Double?) -> String { value.map { "\(Int(($0 * 100).rounded()))%" } ?? "unknown" }
        let moved = changed.map { abs($0 - target) < step * 0.7 } ?? false
        let restored = after.map { abs($0 - before) < 0.03 } ?? false
        let detail = "Read \(percent(before)), asked for \(percent(target)), got \(percent(changed)), back to \(percent(after))."
        return SelfTestResult(id: id, title: title, outcome: moved && restored ? .pass : .fail, detail: detail)
    }

    private func brightness(_ services: SystemServices) async -> SelfTestResult {
        let title = "Display brightness"
        if case .unavailable(let why) = services.brightness.availability { return SelfTestResult(id: "brightness", title: title, outcome: .skipped, detail: why) }
        return await roundTrip("brightness", title, step: 0.08, read: { services.brightness.current }, write: { _ = try? services.brightness.set($0) })
    }

    private func keyboardLight(_ services: SystemServices) async -> SelfTestResult {
        let title = "Keyboard brightness"
        if case .unavailable(let why) = services.keyboardLight.availability { return SelfTestResult(id: "keyboardLight", title: title, outcome: .skipped, detail: why) }
        return await roundTrip("keyboardLight", title, step: 0.15, read: { services.keyboardLight.current }, write: { _ = try? services.keyboardLight.set($0) })
    }

    private func sound(_ services: SystemServices) async -> [SelfTestResult] {
        let output = services.sound
        guard let before = await output.refreshed() else {
            return [SelfTestResult(id: "volume", title: "Volume", outcome: .skipped, detail: "macOS reports no sound output.")]
        }
        // Trying either on a silent Mac would let sound out for a moment.
        if before.isMuted || before.level == 0 {
            return [SelfTestResult(id: "volume", title: "Volume and mute", outcome: .skipped, detail: "The sound is off, so it was left alone. Turn it up and test again.")]
        }
        var results: [SelfTestResult] = []
        if before.canSetLevel {
            var result = await roundTrip("volume", "Volume", step: 0.06, read: { await output.refreshed()?.level.map(Double.init) }, write: { output.setLevel(Float($0), on: before.device) })
            result.detail = "\(before.name). \(result.detail)"
            results.append(result)
        } else {
            results.append(SelfTestResult(id: "volume", title: "Volume", outcome: .skipped, detail: "“\(before.name)” has no volume that apps can change."))
        }
        guard before.canMute else {
            results.append(SelfTestResult(id: "mute", title: "Mute", outcome: .skipped, detail: "“\(before.name)” has no mute switch. TouchDeck lowers the volume to zero instead."))
            return results
        }
        output.setMuted(true, on: before.device)
        try? await Task.sleep(for: .milliseconds(250))
        let muted = await output.refreshed()?.isMuted
        output.setMuted(false, on: before.device)
        try? await Task.sleep(for: .milliseconds(250))
        let after = await output.refreshed()?.isMuted
        let worked = muted == true && after == false
        results.append(SelfTestResult(id: "mute", title: "Mute", outcome: worked ? .pass : .fail, detail: worked ? "Switched and put back." : "The device did not follow."))
        return results
    }

    // MARK: Reading only

    private func frontApp(_ services: SystemServices) -> SelfTestResult {
        let name = services.frontmost.name
        let real = NSWorkspace.shared.frontmostApplication
        let isOwn = real?.processIdentifier == getpid()
        let matches = isOwn || real?.bundleIdentifier == services.frontmost.bundleID
        let detail = isOwn ? "TouchDeck is in front. Before it: \(name ?? "nothing yet")." : "In front: \(name ?? "unknown")."
        return SelfTestResult(id: "frontApp", title: "App in front", outcome: matches ? .pass : .fail, detail: detail)
    }

    private func hotKeys(_ services: SystemServices) -> SelfTestResult {
        let names: [(SystemHotKey, String)] = [
            (.saveDisplay, "display screenshot"), (.saveArea, "area screenshot"), (.missionControl, "Mission Control"), (.spotlight, "Spotlight"),
            (.spaceLeft, "space on the left"), (.spaceRight, "space on the right"), (.doNotDisturb, "Do Not Disturb"),
        ]
        let missing = names.filter { services.hotKeys.keys(for: $0.0) == nil }.map(\.1)
        let detail = missing.isEmpty ? "All set." : "Off or without keys: \(missing.joined(separator: ", "))."
        return SelfTestResult(id: "hotKeys", title: "System shortcuts", outcome: missing.count < names.count ? .pass : .fail, detail: detail)
    }

    private func privateFunctions() -> SelfTestResult {
        let parts: [(String, Bool)] = [
            ("display brightness", DisplayServicesAPI() != nil), ("keyboard light", KeyboardLightAPI() != nil), ("media commands", MediaRemoteAPI() != nil),
            ("screen lock", LockAPI() != nil), ("Mission Control", DockAPI() != nil), ("shortcut list", HotKeyAPI() != nil), ("permission history", TCCAPI() != nil),
        ]
        let missing = parts.filter { !$0.1 }.map(\.0)
        return SelfTestResult(id: "private", title: "macOS functions", outcome: missing.isEmpty ? .pass : .fail,
                              detail: missing.isEmpty ? "All \(parts.count) are present in this version of macOS." : "Missing: \(missing.joined(separator: ", ")).")
    }

    private func players(_ services: SystemServices) async -> [SelfTestResult] {
        func result(_ id: String, _ title: String, _ probe: MediaRouter.Probe) -> SelfTestResult {
            switch probe {
            case .state(let state):
                let time = [state.position, state.duration].map { $0.map { "\(Int($0)) s" } ?? "unknown" }
                return SelfTestResult(id: id, title: title, outcome: .pass, detail: "\(state.isPlaying ? "Playing" : "Paused") in \(state.source). Position \(time[0]) of \(time[1]).")
            case .empty: return SelfTestResult(id: id, title: title, outcome: .pass, detail: "Answered. Nothing is open to play.")
            case .notAllowed: return SelfTestResult(id: id, title: title, outcome: .skipped, detail: "Open, but Automation is not allowed.")
            case .notRunning: return SelfTestResult(id: id, title: title, outcome: .skipped, detail: "Not open.")
            case .failed(let why): return SelfTestResult(id: id, title: title, outcome: .fail, detail: why)
            }
        }
        var results = [result("media.system", "Now playing", await services.media.probeSystem())]
        for id in services.media.knownApps {
            guard let player = services.media.integration(for: id) else { continue }
            results.append(result("media.\(id)", player.name, await services.media.probe(player)))
        }
        return results
    }

    private func shortcuts() async -> SelfTestResult {
        let count = await Shortcuts.list().count
        return SelfTestResult(id: "shortcuts", title: "Shortcuts", outcome: count > 0 ? .pass : .skipped, detail: count > 0 ? "\(count) found." : "None found in the Shortcuts app.")
    }

    private func screenshotFolder() -> SelfTestResult {
        let folder = ScreenshotFolder.url
        let works = FileManager.default.isWritableFile(atPath: folder.path)
        return SelfTestResult(id: "screenshots", title: "Screenshot folder", outcome: works ? .pass : .fail, detail: (folder.path as NSString).abbreviatingWithTildeInPath)
    }

    private func permissions(_ services: SystemServices) -> [SelfTestResult] {
        func word(_ status: PermissionStatus) -> String {
            switch status {
            case .granted: "Allowed."
            case .denied: "Not allowed."
            case .notAsked: "Not asked yet."
            }
        }
        return [("accessibility", "Accessibility", Permission.accessibility), ("screenRecording", "Screen Recording", .screenRecording)].map { id, title, permission in
            let status = services.permissions.status(for: permission)
            let limited = permission == .accessibility && services.permissions.accessibilityIsLimited
            return SelfTestResult(id: "permission.\(id)", title: title, outcome: status == .granted ? .pass : .skipped, detail: limited ? "Allowed for some apps only." : word(status))
        }
    }
}
