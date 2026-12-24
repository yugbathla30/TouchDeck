import AppKit
import TouchDeckCore

/// The public way to see fingers, for a macOS where the private one is gone. AppKit reports
/// them only to TouchDeck's own window while it is in front, which is enough to look at zones
/// and try them, and not enough to use them in other apps.
///
/// It reads the key window as a whole. `view` is there for a window that should offer a place
/// to put the pointer. AppKit gives no contact size, so palms cannot be told from fingers.
public final class WindowTouchProvider: TrackpadInputProvider, @unchecked Sendable {
    public let source = InputSource.window

    // Only touched on the main thread.
    private var handler: (@Sendable (TouchFrame) -> Void)?
    private var monitor: Any?
    private var keyObserver: (any NSObjectProtocol)?
    private var surface: SurfaceSize?
    private var known: [(identity: any NSObjectProtocol, id: Int)] = []
    private var nextID = 1

    @MainActor public private(set) lazy var view: NSView = TouchView { [weak self] in self?.read($0) }

    public init() {}

    public var devices: [TrackpadDevice] {
        surface.map { [TrackpadDevice(id: 0, isBuiltIn: true, surface: $0, supportsForce: false, supportsHaptics: false)] } ?? []
    }

    /// Call on the main thread.
    public func start(_ handler: @escaping @Sendable (TouchFrame) -> Void) throws {
        self.handler = handler
        guard monitor == nil else { return }
        MainActor.assumeIsolated {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .gesture) { [weak self] event in
                if event.window?.isKeyWindow == true { self?.read(event) }
                return event
            }
            NSApp.keyWindow?.contentView?.acceptTrackpadTouches()
        }
        keyObserver = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { NSApp.keyWindow?.contentView?.acceptTrackpadTouches() }
        }
    }

    public func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let keyObserver { NotificationCenter.default.removeObserver(keyObserver) }
        keyObserver = nil
        handler = nil
        known = []
    }

    /// The same event may come through the monitor and the view. The second time nothing has moved.
    private func read(_ event: NSEvent) {
        guard let handler else { return }
        var contacts: [Contact] = []
        for touch in event.touches(matching: .any, in: nil) where touch.type == .indirect && touch.deviceSize.width > 0 {
            // Points, 72 to an inch.
            surface = SurfaceSize(width: touch.deviceSize.width / 72 * 25.4, height: touch.deviceSize.height / 72 * 25.4)
            let position = touch.normalizedPosition
            contacts.append(Contact(id: number(touch.identity), position: SurfacePoint(x: position.x, y: 1 - position.y),
                                    isTouching: !touch.phase.isDisjoint(with: .touching)))
        }
        if !contacts.contains(where: \.isTouching) { known = [] }
        handler(TouchFrame(time: event.timestamp, contacts: contacts, surface: surface ?? .fallback))
    }

    /// AppKit names a finger with an object that is only good for comparing.
    private func number(_ identity: any NSObjectProtocol) -> Int {
        if let match = known.first(where: { $0.identity.isEqual(identity) }) { return match.id }
        defer { nextID += 1 }
        known.append((identity, nextID))
        return nextID
    }
}

private extension NSView {
    func acceptTrackpadTouches() {
        allowedTouchTypes.insert(.indirect)
        wantsRestingTouches = true
    }
}

private final class TouchView: NSView {
    private let read: (NSEvent) -> Void

    init(_ read: @escaping (NSEvent) -> Void) {
        self.read = read
        super.init(frame: .zero)
        acceptTrackpadTouches()
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func touchesBegan(with event: NSEvent) { read(event) }
    override func touchesMoved(with event: NSEvent) { read(event) }
    override func touchesEnded(with event: NSEvent) { read(event) }
    override func touchesCancelled(with event: NSEvent) { read(event) }
}
