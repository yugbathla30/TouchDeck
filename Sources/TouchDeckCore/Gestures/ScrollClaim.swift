import Foundation

/// Decides which scroll events belong to a gesture TouchDeck took over. The app in front
/// never sees half a scroll: one it saw begin it also sees end, and one it never saw begin
/// stays hidden to the last bit of momentum.
public struct ScrollClaim: Sendable {
    public enum Phase: Sendable { case none, mayBegin, began, changed, ended, cancelled }

    private var isClaiming = false
    private var isHidden = false
    private var appSawBegin = false

    public init() {}

    /// A gesture with several fingers started: the scrolling it causes is ours.
    public mutating func begin() { isClaiming = true }
    public mutating func end() { isClaiming = false }

    /// Whether to keep this scroll event from the app.
    public mutating func hides(_ phase: Phase, momentum: Phase) -> Bool {
        switch (phase, momentum) {
        case (.none, .none):
            // A mouse wheel, which has no phases.
            return false
        case (.none, _):
            defer { if momentum == .ended || momentum == .cancelled { isHidden = false } }
            return isHidden
        case (.mayBegin, _):
            isHidden = false
            return false
        case (.began, _):
            isHidden = isClaiming
            appSawBegin = !isHidden
            return isHidden
        case (.changed, _):
            if isClaiming { isHidden = true }
            return isHidden
        case (.ended, _), (.cancelled, _):
            defer { appSawBegin = false }
            return isHidden && !appSawBegin
        }
    }
}
