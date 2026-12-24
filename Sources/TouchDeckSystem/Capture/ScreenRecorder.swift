import AppKit
import CoreGraphics
import Observation
import TouchDeckCore

/// Records the display under the pointer with macOS's own capture tool, and stops it so
/// that the movie is finished properly.
@MainActor @Observable public final class ScreenRecorder {
    public private(set) var isRecording = false
    @ObservationIgnored private var tool: Tool?
    @ObservationIgnored private var file: URL?
    @ObservationIgnored private var isStopping = false
    @ObservationIgnored var present: @MainActor (Feedback) -> Void = { _ in }

    func toggle() async throws -> Feedback? {
        guard !isStopping else { return .message(symbol: "record.circle", text: "Saving the recording") }
        return tool == nil ? try await start() : try await stop()
    }

    private func start() async throws -> Feedback? {
        let file = ScreenshotFolder.newFile("Screen Recording", "mov")
        guard let tool = try? Tool("/usr/sbin/screencapture", ["-v", "-D\(Self.displayUnderPointer)", file.path], keepsInputOpen: true) else {
            throw ActionProblem("The macOS recording tool did not start.")
        }
        self.tool = tool
        self.file = file
        // Without permission the tool ends at once.
        let ended = await tool.finished(within: 1.2) != nil
        // Stopped again in the meantime: that gesture has already said so.
        guard self.tool === tool else { return nil }
        if ended {
            clear()
            throw ActionProblem("Recording did not start. Check Screen Recording in Privacy & Security.")
        }
        isRecording = true
        Task { [weak self] in
            // It can also end by itself, for example when the disk is full.
            _ = await tool.finished()
            self?.ended(tool)
        }
        return .message(symbol: "record.circle.fill", text: "Recording. Do the same again to stop.")
    }

    private func stop() async throws -> Feedback {
        guard let tool, let file else { throw ActionProblem("Nothing is being recorded.") }
        isStopping = true
        defer { isStopping = false }
        // It stops on a key press or on Control-C and then finishes the movie. It is never
        // killed: that would leave a file that does not open.
        tool.type("\n")
        if await tool.finished(within: 1.5) == nil {
            tool.interrupt()
            guard await tool.finished(within: 30) != nil else { throw ActionProblem("The recording is still being saved. Look in \(file.deletingLastPathComponent().lastPathComponent) in a moment.") }
        }
        clear()
        guard ScreenshotFolder.hasContent(file) else { throw ActionProblem("The recording could not be saved.") }
        return .message(symbol: "checkmark.circle", text: "Recording saved to \(file.deletingLastPathComponent().lastPathComponent)")
    }

    private func ended(_ finished: Tool) {
        guard tool === finished, !isStopping else { return }
        let saved = file.map(ScreenshotFolder.hasContent) ?? false
        clear()
        present(saved ? .message(symbol: "checkmark.circle", text: "Recording ended and was saved") : .problem("The recording ended and could not be saved."))
    }

    private func clear() {
        tool = nil
        file = nil
        isRecording = false
    }

    /// Lets a recording finish by itself after TouchDeck has quit.
    func finishBeforeQuitting() { tool?.interrupt() }

    /// The tool counts displays from 1, the main one first, in the system's own order.
    private static var displayUnderPointer: Int {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0, under: CGDirectDisplayID = 0, found: UInt32 = 0
        guard let pointer = CGEvent(source: nil)?.location, CGGetActiveDisplayList(16, &ids, &count) == .success,
              CGGetDisplaysWithPoint(pointer, 1, &under, &found) == .success, found > 0 else { return 1 }
        return (ids.prefix(Int(count)).firstIndex(of: under) ?? 0) + 1
    }
}
