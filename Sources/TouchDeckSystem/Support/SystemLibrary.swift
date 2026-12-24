import CoreFoundation
import Darwin

/// Looks functions up by name in a system library. Everything private goes through
/// here, so a macOS update that drops one turns an action off instead of crashing.
struct SystemLibrary {
    private let handle: UnsafeMutableRawPointer

    init?(_ path: String) {
        guard let handle = dlopen(path, RTLD_LAZY | RTLD_LOCAL) else { return nil }
        self.handle = handle
    }

    func function<T>(_ name: String, as type: T.Type = T.self) -> T? {
        dlsym(handle, name).map { unsafeBitCast($0, to: type) }
    }

    /// A string constant the library exports.
    func string(_ name: String) -> String? {
        dlsym(handle, name).flatMap { $0.load(as: CFString?.self) } as String?
    }
}
