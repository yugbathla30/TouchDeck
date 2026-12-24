import Darwin
import Foundation
import TouchDeckCore
import TouchDeckSystem

/// Adds one line of numbers to a file each time the app receives SIGUSR1. Between two lines
/// it does nothing, so it does not disturb what it measures. Only on with `--live-report <file>`.
@MainActor final class LiveReport {
    private let model: AppModel
    private let file: URL
    private let source: any DispatchSourceSignal

    init(model: AppModel, file: URL) {
        self.model = model
        self.file = file
        signal(SIGUSR1, SIG_IGN)
        source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.write() } }
        source.activate()
        write()
    }

    private func write() {
        let s = model.runtime.statistics
        let line: [String: Any] = [
            "time": ProcessInfo.processInfo.systemUptime, "cpuSeconds": Self.cpuSeconds, "memoryMB": Self.memory,
            "status": "\(model.inputStatus)", "frames": s.framesSeen, "gestures": s.gestures,
            "ignored": Dictionary(uniqueKeysWithValues: s.ignored.map { ($0.key.rawValue, $0.value) }),
            "deliveries": s.deliveries, "totalDelay": s.totalDelay, "longestDelay": s.longestDelay,
            "problems": model.problems, "accessibility": "\(model.services.permissions.status(for: .accessibility))",
        ]
        guard var data = try? JSONSerialization.data(withJSONObject: line, options: .sortedKeys) else { return }
        data.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: file)
        }
    }

    private static var cpuSeconds: Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }

    /// What Activity Monitor calls Memory.
    private static var memory: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(task_self_trap(), task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
    }
}
