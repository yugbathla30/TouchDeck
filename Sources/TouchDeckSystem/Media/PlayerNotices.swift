import Foundation

/// Music and Spotify announce every play, pause and new song to the whole Mac. Listening
/// needs no permission, so TouchDeck knows which one is playing without asking them.
@MainActor final class PlayerNotices: NSObject {
    private static let senders = ["com.apple.Music.playerInfo": "com.apple.Music", "com.spotify.client.PlaybackStateChanged": "com.spotify.client"]
    /// The player that last said it is playing.
    private(set) var playing: String?

    override init() {
        super.init()
        for name in Self.senders.keys {
            // Without this, macOS holds the notices back while TouchDeck is in the background.
            DistributedNotificationCenter.default().addObserver(self, selector: #selector(heard), name: Notification.Name(name), object: nil, suspensionBehavior: .deliverImmediately)
        }
    }

    @objc private func heard(_ note: Notification) {
        guard let player = Self.senders[note.name.rawValue], let state = note.userInfo?["Player State"] as? String else { return }
        if state.caseInsensitiveCompare("Playing") == .orderedSame { playing = player } else if playing == player { playing = nil }
    }
}
