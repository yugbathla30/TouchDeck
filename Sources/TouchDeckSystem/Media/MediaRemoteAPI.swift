// Private API: MediaRemote.framework (MRMediaRemoteSendCommand, MRMediaRemoteSetElapsedTime).
import Foundation

/// Commands to whatever macOS calls "now playing": the same channel as the media keys and
/// Control Center. Sending needs no permission. macOS 15.4 closed reading to ordinary apps.
struct MediaRemoteAPI: @unchecked Sendable {
    enum Command: Int32, Sendable { case play = 0, pause = 1, toggle = 2, next = 4, previous = 5 }

    private typealias Send = @convention(c) (Int32, AnyObject?) -> Bool
    private typealias SetTime = @convention(c) (Double) -> Void
    private let sendCommand: Send
    private let setTime: SetTime

    init?() {
        guard let library = SystemLibrary("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"),
              let send = library.function("MRMediaRemoteSendCommand", as: Send.self),
              let time = library.function("MRMediaRemoteSetElapsedTime", as: SetTime.self) else { return nil }
        sendCommand = send
        setTime = time
    }

    /// True only says that macOS took the command, not that the player obeyed.
    @discardableResult func send(_ command: Command) -> Bool { sendCommand(command.rawValue, nil) }
    func setElapsedTime(_ seconds: Double) { setTime(seconds) }
}
