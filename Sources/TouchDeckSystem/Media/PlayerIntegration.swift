import Foundation

/// Players with an AppleScript dictionary. The scripts are fixed text: nothing a person or
/// a web page wrote is ever placed in them.
struct PlayerIntegration: MediaIntegration {
    /// Which words the player understands.
    enum Dialect: Sendable { case music, spotify, quickTime, vlc }

    let id: String
    let name: String
    let dialect: Dialect
    let runner: ScriptRunner

    var bundleIDs: [String] { [id] }
    var capabilities: MediaCapabilities {
        switch dialect {
        case .music, .spotify, .vlc: [.playPause, .skip, .readPosition, .seek]
        case .quickTime: [.playPause, .readPosition, .seek, .speed]
        }
    }

    func state() async throws -> MediaState? {
        let reply = try await call("tdstate").list
        guard reply.count == 6 else { return nil }
        // Spotify gives the position in seconds and the length in milliseconds.
        let duration = reply[3].number.map { dialect == .spotify ? $0 / 1000 : $0 }
        let artist = reply[1].text ?? "", title = reply[0].text ?? ""
        return MediaState(bundleID: id, source: name, title: artist.isEmpty || title.isEmpty ? title : "\(title), \(artist)",
                          position: reply[2].number, duration: duration, isPlaying: reply[4].flag ?? false, speed: reply[5].number ?? 1)
    }

    func seek(to seconds: Double) async throws { try await call("tdseek", [.number(max(0, seconds))]) }
    func playPause() async throws { try await call("tdtoggle") }
    func next() async throws { try await call("tdnext") }
    func previous() async throws { try await call("tdprevious") }
    func setSpeed(_ speed: Double) async throws { try await call("tdspeed", [.number(speed)]) }

    @discardableResult private func call(_ handler: String, _ arguments: [ScriptArgument] = []) async throws -> ScriptReply {
        try await runner.call(handler, arguments, in: source, app: id)
    }

    /// Every handler checks that the player is still open, so a script can never start it,
    /// and gives up after two seconds. `tdstate` answers title, artist, position, length,
    /// playing, speed. Values are read one by one because a streamed song may lack some.
    private var source: String {
        let (read, seek, toggle, next, previous, speed) = words
        func handler(_ signature: String, _ body: String) -> String {
            body.isEmpty ? "" : """
            on \(signature)
                if application id "\(id)" is not running then error number -600
                tell application id "\(id)"
                    with timeout of 2 seconds
                        \(body)
                    end timeout
                end tell
            end \(signature.prefix { $0 != "(" })

            """
        }
        return handler("tdstate()", """
        set {theTitle, theArtist, thePosition, theLength, isPlaying, theSpeed} to {"", "", missing value, missing value, false, 1}
        \(read)
        return {theTitle, theArtist, thePosition, theLength, isPlaying, theSpeed}
        """) + handler("tdseek(x)", seek) + handler("tdtoggle()", toggle) + handler("tdnext()", next)
            + handler("tdprevious()", previous) + handler("tdspeed(x)", speed)
    }

    private typealias Words = (read: String, seek: String, toggle: String, next: String, previous: String, speed: String)

    private var words: Words {
        switch dialect {
        case .music, .spotify: ("""
            if player state is stopped then return {}
            set isPlaying to (player state is playing)
            try
                set thePosition to player position
            end try
            try
                set theTitle to name of current track
            end try
            try
                set theArtist to artist of current track
            end try
            try
                set theLength to duration of current track
            end try
            """, "set player position to x", "playpause", "next track", "previous track", "")
        case .quickTime: ("""
            if (count of documents) is 0 then return {}
            set theTitle to name of document 1
            try
                set thePosition to current time of document 1
                set theLength to duration of document 1
            end try
            set isPlaying to playing of document 1
            try
                if rate of document 1 > 0 then set theSpeed to rate of document 1
            end try
            """, "set current time of document 1 to x", """
            if playing of document 1 then
                pause document 1
            else
                play document 1
            end if
            """, "", "", "set rate of document 1 to x")
        case .vlc: ("""
            set isPlaying to playing
            try
                set theTitle to name of current item
            end try
            try
                set thePosition to current time
                set theLength to duration of current item
            end try
            if theTitle is missing value then return {}
            """, "set current time to (x as integer)", "play", "next", "previous", "")
        }
    }
}
