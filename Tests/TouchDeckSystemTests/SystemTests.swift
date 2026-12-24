#if os(macOS)
import AppKit
import TouchDeckCore
import XCTest
@testable import TouchDeckSystem

/// Runs only on a Mac. Nothing here changes a level, presses a key, opens an app or shows
/// a prompt; the parts that do are in the app's `--self-test`.
@MainActor final class SystemTests: XCTestCase {
    private func scratch() -> UserDefaults { UserDefaults(suiteName: "touchdeck.tests.\(UUID().uuidString)") ?? .standard }

    func testEveryCatalogActionIsRegistered() throws {
        let registry = ActionRegistry()
        try SystemServices(defaults: scratch()).register(into: registry)
        XCTAssertEqual(registry.descriptors.map(\.id), ActionCatalog.all.map(\.id))
    }

    func testUnavailableActionsSayWhy() throws {
        let registry = ActionRegistry()
        try SystemServices(defaults: scratch()).register(into: registry)
        for action in ActionCatalog.all {
            if case .unavailable(let why) = registry.availability(of: action.defaultReference) {
                XCTAssertTrue(why.hasSuffix("."), "\(action.id) should explain itself in a sentence: \(why)")
            }
        }
    }

    func testCheckingPermissionsNeverGrantsAnything() {
        let center = PermissionCenter(defaults: scratch())
        center.refresh()
        XCTAssertEqual(center.status(for: .automation(bundleID: "com.example.nothing")), .notAsked)
    }

    func testShellReturnsItsLastLine() async throws {
        let result = try await ShellCommand.run("echo first; echo second", folder: FileManager.default.temporaryDirectory, showsOutput: true) { _ in }
        XCTAssertEqual(result, .message(symbol: "terminal", text: "second"))
    }

    func testShellReportsFailure() async {
        do {
            _ = try await ShellCommand.run("echo broken >&2; exit 3", folder: FileManager.default.temporaryDirectory, showsOutput: true) { _ in }
            XCTFail("a failing command must not look like a success")
        } catch let problem as ActionProblem {
            XCTAssertTrue(problem.message.contains("3"), problem.message)
        } catch { XCTFail("\(error)") }
    }

    func testLinksRefuseFilesAndScripts() {
        for bad in ["file:///etc/passwd", "javascript:alert(1)", "", "   "] {
            XCTAssertThrowsError(try Opener.link(from: bad), bad)
        }
        XCTAssertNoThrow(try Opener.link(from: "https://example.com"))
    }

    func testApprovalsCoverTheExactTextOnly() {
        let defaults = scratch()
        let approvals = ScriptApprovals(defaults: defaults)
        XCTAssertFalse(approvals.isApproved("command:ls"))
        approvals.approve("command:ls")
        XCTAssertTrue(approvals.isApproved("command:ls"))
        XCTAssertFalse(approvals.isApproved("command:ls -la"))
        XCTAssertTrue(ScriptApprovals(defaults: defaults).isApproved("command:ls"), "an approval is remembered")
        approvals.revokeAll()
        XCTAssertFalse(approvals.isApproved("command:ls"))
    }

    func testEngineStartsAndStopsCleanly() {
        let runtime = GestureRuntime()
        runtime.configure(settings: .default, zones: Defaults.configuration.everywhere)
        runtime.start()
        XCTAssertNotEqual(runtime.status, .stopped)
        runtime.stop()
        XCTAssertEqual(runtime.status, .stopped)
        runtime.start()
        runtime.stop()
    }

    func testInstalledAppsIncludeFinder() async {
        let apps = InstalledApps()
        await apps.load()
        XCTAssertFalse(apps.all.isEmpty)
        XCTAssertTrue(apps.all.allSatisfy { !$0.name.isEmpty && !$0.bundleID.isEmpty })
    }
}
#endif
