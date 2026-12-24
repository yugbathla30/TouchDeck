// Private API: login.framework (SACLockScreenImmediate).
struct LockAPI: @unchecked Sendable {
    private typealias Lock = @convention(c) () -> Int32
    private let lockNow: Lock

    init?() {
        guard let library = SystemLibrary("/System/Library/PrivateFrameworks/login.framework/login"),
              let lock = library.function("SACLockScreenImmediate", as: Lock.self) else { return nil }
        lockNow = lock
    }

    func lock() { _ = lockNow() }
}
