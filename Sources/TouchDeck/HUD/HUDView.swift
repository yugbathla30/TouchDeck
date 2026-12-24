import AppKit
import SwiftUI
import TouchDeckCore

struct HUDView: View {
    var state: HUDState
    static let radius: CGFloat = 14

    var body: some View {
        ZStack {
            HUDMaterial(radius: Self.radius)
            if let feedback = state.feedback { content(feedback).padding(.horizontal, 14) }
        }
        .overlay(RoundedRectangle(cornerRadius: Self.radius).strokeBorder(Color.primary.opacity(0.10), lineWidth: 1))
    }

    @ViewBuilder private func content(_ feedback: Feedback) -> some View {
        switch feedback {
        case .level(let symbol, _, let value, let detail):
            HStack(spacing: 12) {
                icon(symbol)
                LevelBar(value: value, isQuiet: detail != nil)
                Text(detail ?? "\(Int((value * 100).rounded()))%")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .lineLimit(1)
                    .frame(width: 48, alignment: .trailing)
            }
        case .message(let symbol, let text):
            HStack(spacing: 10) {
                icon(symbol)
                Text(text).font(.system(size: 13, weight: .medium)).lineLimit(2).minimumScaleFactor(0.9)
                Spacer(minLength: 0)
            }
        case .problem(let text):
            HStack(spacing: 10) {
                icon("exclamationmark.triangle")
                Text(text).font(.system(size: 12)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        case .media(let media):
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: media.isPlaying == false ? "pause.fill" : "play.fill").font(.system(size: 10)).frame(width: 12)
                    Text(media.title.isEmpty ? media.source : media.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 8)
                    if let position = media.position {
                        Text(Self.time(position) + (media.duration.map { " / " + Self.time($0) } ?? ""))
                            .font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary).fixedSize()
                    }
                }
                if let position = media.position, let duration = media.duration, duration > 0 {
                    LevelBar(value: position / duration, isQuiet: false)
                }
            }
        }
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 22)
    }

    /// Side padding, the symbol, and the gaps on both sides of the text.
    private static let chrome: CGFloat = 14 * 2 + 22 + 10 * 2

    static func size(for feedback: Feedback) -> CGSize {
        switch feedback {
        case .level: return CGSize(width: 232, height: 44)
        case .media(let m): return CGSize(width: 300, height: m.duration != nil && m.position != nil ? 58 : 40)
        case .message(_, let text): return size(of: text, NSFont.systemFont(ofSize: 13, weight: .medium), widest: 320)
        case .problem(let text): return size(of: text, NSFont.systemFont(ofSize: 12), widest: 340)
        }
    }

    private static func size(of text: String, _ font: NSFont, widest: CGFloat) -> CGSize {
        let box = NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(with: CGSize(width: widest - chrome, height: 120), options: [.usesLineFragmentOrigin])
        return CGSize(width: min(widest, ceil(box.width) + chrome + 4), height: max(44, ceil(box.height) + 24))
    }

    static func duration(for feedback: Feedback) -> Double {
        switch feedback {
        case .level, .media: 1.1
        case .message: 1.4
        case .problem: 4
        }
    }

    static func time(_ seconds: Double) -> String {
        guard seconds >= 0, seconds < 360_000 else { return "0:00" }
        let s = Int(seconds.rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct LevelBar: View {
    var value: Double
    var isQuiet: Bool

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.14))
                Capsule().fill(Color.primary.opacity(isQuiet ? 0.35 : 0.85))
                    .frame(width: max(0, proxy.size.width * min(1, max(0, value.isFinite ? value : 0))))
            }
        }
        .frame(height: 5)
        .accessibilityElement()
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

/// Blur from behind the window ignores SwiftUI's clipping, so the corners come from a mask image.
private struct HUDMaterial: NSViewRepresentable {
    var radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        let radius = radius, side = radius * 2 + 1
        // The image may be drawn on any thread.
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { @Sendable rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        view.maskImage = mask
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
