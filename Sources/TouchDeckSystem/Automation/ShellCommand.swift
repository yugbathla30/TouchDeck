import Darwin
import Foundation
import TouchDeckCore

/// Runs a command as the person, in their login shell, without a window. Whether it may run
/// was decided before this point (see `ScriptApprovals`).
enum ShellCommand {
    static let timeout: TimeInterval = 60

    static func run(_ command: String?, folder: URL, showsOutput: Bool, present: @escaping @MainActor @Sendable (Feedback) -> Void) async throws -> Feedback {
        guard let command, !command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ActionProblem("Write a command for this gesture first.") }
        guard geteuid() != 0 else { throw ActionProblem("TouchDeck does not run commands as root.") }
        let tool: Tool
        do { tool = try Tool("/bin/zsh", ["-lc", command], folder: folder) } catch { throw ActionProblem("The shell did not start.") }
        tool.end(after: timeout)
        var result = await tool.finished(within: 0.8)
        if result == nil {
            await present(.message(symbol: "terminal", text: "Running"))
            result = await tool.finished()
        }
        guard let result else { throw ActionProblem("The command did not finish.") }
        let line = result.lastLine.map { $0.count > 90 ? "\($0.prefix(89))…" : $0 }
        if result.timedOut { throw ActionProblem("Stopped after \(Int(timeout)) seconds.") }
        // The usual reason: the tool is set up in ~/.zshrc, which only terminal windows read.
        if result.status == 127 { throw ActionProblem("\(line ?? "Command not found.") TouchDeck reads ~/.zprofile, not ~/.zshrc.") }
        guard result.status == 0 else { throw ActionProblem("Error \(result.status)\(line.map { ": \($0)" } ?? "")") }
        return .message(symbol: "terminal", text: showsOutput ? line ?? "Done" : "Done")
    }
}
