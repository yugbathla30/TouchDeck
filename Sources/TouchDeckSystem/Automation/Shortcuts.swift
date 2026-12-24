import Foundation
import TouchDeckCore

/// The person's shortcuts from the Shortcuts app, through Apple's own command-line tool. Names
/// are passed as arguments and never go through a shell.
public enum Shortcuts {
    private static let tool = "/usr/bin/shortcuts"

    /// Names in alphabetical order. Empty when there are none or the tool is missing.
    public static func list() async -> [String] {
        guard let result = try? await Tool.run(tool, ["list"], timeout: 15), result.status == 0 else { return [] }
        let names = Set(result.output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
        return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Starts a shortcut. Waits only long enough to notice that it does not exist, because
    /// some shortcuts take minutes or ask questions. A failure after that is still reported.
    static func run(_ name: String?, present: @escaping @MainActor @Sendable (Feedback) -> Void) async throws -> Feedback {
        guard let name else { throw ActionProblem("Choose a shortcut for this gesture first.") }
        guard let started = try? Tool(tool, ["run", name]) else { throw ActionProblem("The Shortcuts tool did not start.") }
        started.end(after: 15 * 60)
        let failed = "“\(name)” stopped with an error."
        guard let result = await started.finished(within: 1.5) else {
            Task { if await started.finished().status != 0 { await present(.problem(failed)) } }
            return .message(symbol: "square.stack.3d.up", text: name)
        }
        guard result.status == 0 else { throw ActionProblem(await list().contains(name) ? failed : "There is no shortcut named “\(name)”.") }
        return .message(symbol: "square.stack.3d.up", text: name)
    }
}
