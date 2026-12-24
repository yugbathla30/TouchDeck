import Foundation
import TouchDeckCore

public struct MediaCapabilities: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let playPause = MediaCapabilities(rawValue: 1 << 0)
    /// Next and previous.
    public static let skip = MediaCapabilities(rawValue: 1 << 1)
    public static let readPosition = MediaCapabilities(rawValue: 1 << 2)
    public static let seek = MediaCapabilities(rawValue: 1 << 3)
    public static let speed = MediaCapabilities(rawValue: 1 << 4)
}

/// What a player is doing. Times are in seconds.
public struct MediaState: Hashable, Sendable {
    /// The app playing it, when known.
    public var bundleID: String?
    public var source: String
    public var title: String
    public var position: Double?
    public var duration: Double?
    public var isPlaying: Bool
    public var speed: Double
    /// False when this item refuses to be moved, such as Netflix in a browser.
    public var canSeek: Bool

    public init(bundleID: String?, source: String, title: String, position: Double? = nil, duration: Double? = nil,
                isPlaying: Bool, speed: Double = 1, canSeek: Bool = true) {
        self.bundleID = bundleID
        self.source = source
        self.title = title
        self.position = position.flatMap { $0.isFinite ? max(0, $0) : nil }
        self.duration = duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        self.isPlaying = isPlaying
        self.speed = speed.isFinite && speed > 0 ? speed : 1
        self.canSeek = canSeek
    }

    var feedback: Feedback { .media(MediaFeedback(title: title, source: source, position: position, duration: duration, isPlaying: isPlaying)) }
}

/// One way of talking to a player.
public protocol MediaIntegration: Sendable {
    /// The app's bundle identifier, or "system" for whatever macOS calls now playing.
    var id: String { get }
    var name: String { get }
    var bundleIDs: [String] { get }
    var capabilities: MediaCapabilities { get }

    /// Nil when nothing is open to play.
    func state() async throws -> MediaState?
    func seek(to seconds: Double) async throws
    func playPause() async throws
    func next() async throws
    func previous() async throws
    func setSpeed(_ speed: Double) async throws
}

public extension MediaIntegration {
    func seek(to seconds: Double) async throws { throw ActionProblem("\(name) does not let TouchDeck move the position.") }
    func playPause() async throws { throw ActionProblem("\(name) does not let TouchDeck play or pause.") }
    func next() async throws { throw ActionProblem("\(name) does not let TouchDeck change tracks.") }
    func previous() async throws { throw ActionProblem("\(name) does not let TouchDeck change tracks.") }
    func setSpeed(_ speed: Double) async throws { throw ActionProblem("\(name) does not let TouchDeck change the speed.") }
}
