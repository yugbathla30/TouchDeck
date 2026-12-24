import CryptoKit
import Foundation
import Observation

/// Which commands, shortcuts and links the person has allowed, down to the last character.
/// Kept apart from the setup file, so an imported setup can bring them but never their
/// approval. Only a fingerprint is stored, because commands can contain secrets.
@MainActor @Observable public final class ScriptApprovals {
    private static let key = "approvedCommands"
    private static let limit = 500
    @ObservationIgnored private let defaults: UserDefaults
    /// Oldest first.
    private var approved: [String]

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        approved = defaults.stringArray(forKey: Self.key) ?? []
    }

    public func isApproved(_ command: String) -> Bool { approved.contains(Self.fingerprint(command)) }

    public func approve(_ command: String) {
        let print = Self.fingerprint(command)
        guard !command.isEmpty, !approved.contains(print) else { return }
        approved = Array((approved + [print]).suffix(Self.limit))
        defaults.set(approved, forKey: Self.key)
    }

    public func revoke(_ command: String) {
        approved.removeAll { $0 == Self.fingerprint(command) }
        defaults.set(approved, forKey: Self.key)
    }

    public func revokeAll() {
        approved = []
        defaults.removeObject(forKey: Self.key)
    }

    private static func fingerprint(_ command: String) -> String {
        SHA256.hash(data: Data(command.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
