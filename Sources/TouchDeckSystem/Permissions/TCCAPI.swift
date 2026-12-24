// Private API: TCC.framework (TCCAccessPreflight). Used only to tell "never asked" from "refused".
import CoreFoundation

struct TCCAPI: @unchecked Sendable {
    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private let preflight: Preflight

    init?() {
        guard let library = SystemLibrary("/System/Library/PrivateFrameworks/TCC.framework/TCC"),
              let preflight = library.function("TCCAccessPreflight", as: Preflight.self) else { return nil }
        self.preflight = preflight
    }

    /// True while the app has no entry in that list of System Settings, switched on or off.
    func wasNeverAsked(_ service: String) -> Bool { preflight(service as CFString, nil) == 2 }
}
