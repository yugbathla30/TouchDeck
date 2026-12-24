// Private API: ApplicationServices (CoreDockSendNotification).
import CoreFoundation

/// Asks the Dock for Mission Control and its relatives, without pressing keys.
struct DockAPI: @unchecked Sendable {
    enum Request: String, Sendable {
        case missionControl = "com.apple.expose.awake"
        case appWindows = "com.apple.expose.front.awake"
        case showDesktop = "com.apple.showdesktop.awake"
    }

    /// Whether it returns anything is not documented, and a wrong guess would open Mission
    /// Control and then press the shortcut that closes it. So the answer is not looked at.
    private typealias Send = @convention(c) (CFString, Int32) -> Void
    private let sendNotification: Send

    init?() {
        guard let library = SystemLibrary("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"),
              let send = library.function("CoreDockSendNotification", as: Send.self) else { return nil }
        sendNotification = send
    }

    func send(_ request: Request) { sendNotification(request.rawValue as CFString, 0) }
}
