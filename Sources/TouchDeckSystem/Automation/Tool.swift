import Darwin
import Foundation

struct ToolResult: Sendable {
    /// The exit code, or 128 plus the signal that ended it, as shells report it.
    var status: Int32
    var output: String
    var timedOut: Bool

    /// The last line with something on it, without colour codes.
    var lastLine: String? {
        output.replacingOccurrences(of: "\u{1B}\\[[0-9;?]*[ -/]*[@-~]", with: "", options: .regularExpression)
            .split(whereSeparator: \.isNewline).last { !$0.allSatisfy(\.isWhitespace) }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

struct ToolProblem: Error, Sendable { var message: String }

/// A command-line program in a process group of its own, so that everything it started can
/// be ended with it.
final class Tool: @unchecked Sendable {
    /// Output beyond this is dropped from the front.
    private static let limit = 64 * 1024

    let pid: pid_t
    private let queue = DispatchQueue(label: "TouchDeck.tool", qos: .userInitiated)
    // Used only on `queue`.
    private var data = Data()
    private var timedOut = false
    private var result: ToolResult?
    private var waiting: [CheckedContinuation<ToolResult, Never>] = []
    private let output: Int32
    private var input: Int32
    private let reader: any DispatchSourceRead
    private let watcher: any DispatchSourceProcess

    /// Runs a program to its end, or until the time is up.
    static func run(_ path: String, _ arguments: [String], folder: URL? = nil, environment: [String: String]? = nil, timeout: TimeInterval) async throws -> ToolResult {
        let tool = try Tool(path, arguments, folder: folder, environment: environment)
        tool.end(after: timeout)
        return await tool.finished()
    }

    /// `keepsInputOpen` leaves standard input waiting, for programs that stop when a key arrives.
    init(_ path: String, _ arguments: [String], folder: URL? = nil, environment: [String: String]? = nil, keepsInputOpen: Bool = false) throws {
        var out: [Int32] = [-1, -1], into: [Int32] = [-1, -1]
        guard pipe(&out) == 0 else { throw ToolProblem(message: "macOS is out of file handles.") }
        guard pipe(&into) == 0 else {
            out.forEach { close($0) }
            throw ToolProblem(message: "macOS is out of file handles.")
        }
        for fd in out + into { _ = fcntl(fd, F_SETFD, FD_CLOEXEC) }
        let started = Self.spawn(path, arguments, folder, environment ?? Self.environment, input: into[0], output: out[1])
        close(out[1])
        close(into[0])
        guard case .success(let pid) = started else {
            close(out[0])
            close(into[1])
            if case .failure(let problem) = started { throw problem }
            throw ToolProblem(message: "The program did not start.")
        }
        self.pid = pid
        output = out[0]
        input = into[1]
        _ = fcntl(output, F_SETFL, O_NONBLOCK)
        // Writing to a program that already ended must not end us too.
        _ = fcntl(input, F_SETNOSIGPIPE, 1)
        reader = DispatchSource.makeReadSource(fileDescriptor: output, queue: queue)
        watcher = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: queue)
        if !keepsInputOpen { closeInput() }
        reader.setEventHandler { self.read() }
        watcher.setEventHandler { self.didExit() }
        reader.setCancelHandler { [output] in close(output) }
        reader.activate()
        watcher.activate()
    }

    func finished() async -> ToolResult {
        await withCheckedContinuation { continuation in
            queue.async {
                if let result = self.result { continuation.resume(returning: result) } else { self.waiting.append(continuation) }
            }
        }
    }

    /// The result if the program ends within the time given, else nil. It keeps running.
    func finished(within seconds: TimeInterval) async -> ToolResult? {
        try? await withCheckedThrowingContinuation { (continuation: CheckedContinuation<ToolResult, any Error>) in
            let first = FirstResult(continuation)
            Task { first.finish(.success(await self.finished())) }
            queue.asyncAfter(deadline: .now() + seconds) { first.finish(.failure(ScriptProblem.timedOut)) }
        }
    }

    /// Types into the program's standard input.
    func type(_ text: String) {
        queue.async { if self.input >= 0 { _ = text.withCString { write(self.input, $0, strlen($0)) } } }
    }

    /// The same as pressing Control-C. Has happened when this returns.
    func interrupt() { queue.sync { if self.result == nil { kill(-self.pid, SIGINT) } } }

    /// Asks the whole group to stop, then insists.
    func end(after seconds: TimeInterval = 0) {
        queue.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, result == nil else { return }
            timedOut = true
            kill(-pid, SIGTERM)
            queue.asyncAfter(deadline: .now() + 2) { [weak self] in if let self, self.result == nil { kill(-self.pid, SIGKILL) } }
        }
    }

    // MARK: On the queue

    private func closeInput() {
        if input >= 0 { close(input) }
        input = -1
    }

    private func read() {
        var buffer = [UInt8](repeating: 0, count: 16 * 1024)
        // Bounded, so a program that never stops writing cannot hold off the timeout. What is
        // left makes the source fire again.
        for _ in 0..<8 {
            let count = Darwin.read(output, &buffer, buffer.count)
            guard count > 0 else {
                // Nothing more now, or ever. At the end of the file the source would fire forever.
                if count == 0 { reader.cancel() }
                return
            }
            data.append(contentsOf: buffer.prefix(count))
            if data.count > Self.limit { data.removeFirst(data.count - Self.limit) }
        }
    }

    private func didExit() {
        guard result == nil else { return }
        if !reader.isCancelled { read() }
        var status: Int32 = 0
        waitpid(pid, &status, 0)
        let signal = status & 0x7F
        let result = ToolResult(status: signal == 0 ? (status >> 8) & 0xFF : 128 + signal, output: String(decoding: data, as: UTF8.self), timedOut: timedOut)
        self.result = result
        closeInput()
        reader.cancel()
        watcher.cancel()
        // The handlers hold this object, which is what kept it alive until now.
        reader.setEventHandler(handler: nil)
        watcher.setEventHandler(handler: nil)
        waiting.forEach { $0.resume(returning: result) }
        waiting = []
    }

    // MARK: Starting

    /// A small, known environment. Nothing meant for TouchDeck itself is passed on.
    static let environment: [String: String] = {
        let own = ProcessInfo.processInfo.environment
        var result = own.filter { ["HOME", "USER", "LOGNAME", "TMPDIR", "SSH_AUTH_SOCK", "LANG", "LC_ALL"].contains($0.key) }
        result["HOME"] = result["HOME"] ?? NSHomeDirectory()
        result["USER"] = result["USER"] ?? NSUserName()
        result["LANG"] = result["LANG"] ?? "en_US.UTF-8"
        result["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        result["SHELL"] = "/bin/zsh"
        result["TERM"] = "dumb"
        return result
    }()

    private static func spawn(_ path: String, _ arguments: [String], _ folder: URL?, _ environment: [String: String], input: Int32, output: Int32) -> Result<pid_t, ToolProblem> {
        var files: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&files)
        defer { posix_spawn_file_actions_destroy(&files) }
        posix_spawn_file_actions_adddup2(&files, input, 0)
        posix_spawn_file_actions_adddup2(&files, output, 1)
        posix_spawn_file_actions_adddup2(&files, output, 2)
        if let folder { posix_spawn_file_actions_addchdir_np(&files, folder.path) }

        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        var none = sigset_t(), all = sigset_t()
        sigemptyset(&none)
        sigfillset(&all)
        posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setsigdefault(&attributes, &all)
        posix_spawnattr_setpgroup(&attributes, 0)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_CLOEXEC_DEFAULT))

        var argv = ([path] + arguments).map { strdup($0) } + [nil]
        var envp = environment.map { strdup("\($0.key)=\($0.value)") } + [nil]
        defer { (argv + envp).forEach { free($0) } }
        var pid: pid_t = 0
        let code = posix_spawn(&pid, path, &files, &attributes, &argv, &envp)
        return code == 0 ? .success(pid) : .failure(ToolProblem(message: String(cString: strerror(code))))
    }
}
