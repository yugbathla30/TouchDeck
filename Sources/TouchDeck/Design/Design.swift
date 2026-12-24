import AppKit
import SwiftUI

/// One system for the whole app. Views take every gap, radius and text style from here.
enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    /// The left and right edge every page keeps.
    static let page: CGFloat = 28
}

enum Radius {
    static let control: CGFloat = 6
    static let panel: CGFloat = 10
}

enum Motion {
    static let quick = Animation.easeOut(duration: 0.14)
    static let settle = Animation.spring(response: 0.28, dampingFraction: 0.86)
}

extension Font {
    static let pageTitle = Font.system(size: 20, weight: .semibold)
    static let sectionTitle = Font.system(size: 13, weight: .semibold)
    static let label = Font.system(size: 13)
    static let detail = Font.system(size: 12)
    static let small = Font.system(size: 11)
    static let figure = Font.system(size: 12).monospacedDigit()
}

extension Color {
    /// Neutral layers built from the label colour, so light, dark and increased
    /// contrast all follow the system.
    static let line = Color.primary.opacity(0.11)
    static let fillQuiet = Color.primary.opacity(0.045)
    static let fillHover = Color.primary.opacity(0.08)
    static let deck = Color(nsColor: .dynamic(light: NSColor(white: 0.925, alpha: 1), dark: NSColor(white: 0.135, alpha: 1)))
    static let glass = Color(nsColor: .dynamic(light: NSColor(white: 0.985, alpha: 1), dark: NSColor(white: 0.19, alpha: 1)))
    static let glassLine = Color(nsColor: .dynamic(light: NSColor(white: 0, alpha: 0.13), dark: NSColor(white: 1, alpha: 0.13)))
}

extension NSColor {
    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light }
    }
}

/// A page: title and optional controls on one line, content below, equal side edges.
struct Page<Controls: View, Content: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content

    init(_ title: String, subtitle: String? = nil, @ViewBuilder controls: () -> Controls = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.controls = controls()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.pageTitle)
                    if let subtitle { Text(subtitle).font(.detail).foregroundStyle(.secondary) }
                }
                Spacer(minLength: Space.l)
                controls
            }
            .padding(.horizontal, Space.page)
            .padding(.top, Space.l)
            .padding(.bottom, Space.l)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct SectionTitle: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.sectionTitle).accessibilityAddTraits(.isHeader)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(Color.line).frame(height: 1) }
}

/// Label on the left, control on the right. Every settings row in the app.
struct Row<Control: View>: View {
    var title: String
    var detail: String?
    @ViewBuilder var control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: detail == nil ? .center : .firstTextBaseline, spacing: Space.l) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.label)
                if let detail {
                    Text(detail).font(.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Space.s)
            control
        }
        .padding(.vertical, 9)
        .frame(minHeight: 40)
    }
}

/// An action or app symbol on a quiet tile.
struct SymbolTile: View {
    var symbol: String
    var size: CGFloat = 28
    var isActive = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.46, weight: .medium))
            .foregroundStyle(isActive ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .frame(width: size, height: size)
            .background(isActive ? Color.accentColor : Color.fillQuiet, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A row that answers the pointer: quiet fill on hover, accent when chosen.
struct SelectableRow: ButtonStyle {
    var isSelected = false
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, Space.s)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .background(fill(pressed: configuration.isPressed), in: RoundedRectangle(cornerRadius: Radius.control, style: .continuous))
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: isHovered)
    }

    private func fill(pressed: Bool) -> Color {
        if isSelected { return Color.accentColor.opacity(0.16) }
        return pressed ? Color.primary.opacity(0.12) : isHovered ? .fillHover : .clear
    }
}

/// A short status with a dot. Colour repeats what the words already say.
struct StatusLabel: View {
    enum Tone { case good, attention, off }
    var text: String
    var tone: Tone

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.detail).foregroundStyle(tone == .off ? .secondary : .primary)
        }
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch tone {
        case .good: .green
        case .attention: .orange
        case .off: Color.primary.opacity(0.25)
        }
    }
}

/// Nothing here yet, and what to do about it.
struct EmptyState<Action: View>: View {
    var symbol: String
    var title: String
    var detail: String
    @ViewBuilder var action: Action

    init(symbol: String, title: String, detail: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.action = action()
    }

    var body: some View {
        VStack(spacing: Space.s) {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(.tertiary).padding(.bottom, Space.xs)
            Text(title).font(.sectionTitle)
            Text(detail).font(.detail).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 280)
            action.padding(.top, Space.s)
        }
        .padding(Space.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A slider with its value beside it.
struct ValueSlider: View {
    var title: String
    @Binding var value: Double
    var range: ClosedRange<Double>
    var step: Double
    var format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.label)
                Spacer()
                Text(format(value)).font(.figure).foregroundStyle(.secondary)
            }
            // Rounded here, because a stepped slider draws a mark for every step.
            Slider(value: Binding(get: { value }, set: { value = min(range.upperBound, max(range.lowerBound, ($0 / step).rounded() * step)) }), in: range) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
        }
        .padding(.vertical, 5)
    }
}
