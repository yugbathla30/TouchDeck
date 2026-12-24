import SwiftUI
import TouchDeckCore

/// How a zone is drawn right now.
struct ZoneAppearance: Equatable {
    var isSelected = false
    /// A finger is using it.
    var isActive = false
    /// Off, or hidden in this profile.
    var isDimmed = false
}

/// The trackpad, drawn to its real proportions, with zones laid on the glass.
struct TrackpadView<Overlay: View>: View {
    var surface: SurfaceSize
    var zones: [ResolvedZone]
    var appearance: (ResolvedZone) -> ZoneAppearance
    var contacts: [Contact] = []
    /// Shows the space bar above, so "top edge" is never in doubt.
    var showsKeyboard = true
    var showsLabels = true
    var onSelect: ((ZoneID?) -> Void)?
    @ViewBuilder var overlay: (CGSize) -> Overlay

    var body: some View {
        GeometryReader { proxy in
            let size = Self.fit(surface, in: proxy.size, keyboard: showsKeyboard)
            VStack(spacing: keyboardGap(size)) {
                if showsKeyboard { SpaceBarHint(width: size.width) }
                pad(size)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    static func fit(_ surface: SurfaceSize, in available: CGSize, keyboard: Bool) -> CGSize {
        let ratio = CGFloat(min(2.2, max(1.2, surface.aspectRatio)))
        // The space bar and its gap take a tenth of the pad's width.
        let extra: CGFloat = keyboard ? 0.1 : 0
        let width = max(80, min(available.width, available.height / (1 / ratio + extra)))
        return CGSize(width: width.rounded(.down), height: (width / ratio).rounded(.down))
    }

    private func keyboardGap(_ size: CGSize) -> CGFloat { size.width * 0.045 }

    private func pad(_ size: CGSize) -> some View {
        let radius = size.width * 0.042
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack(alignment: .topLeading) {
            shape.fill(Color.glass)
                .shadow(color: .black.opacity(0.10), radius: 1.5, y: 1)
                .onTapGesture { onSelect?(nil) }
            ForEach(zones) { item in
                ZoneTile(item: item, padSize: size, padRadius: radius, appearance: appearance(item), showsLabel: showsLabels)
                    .onTapGesture { onSelect?(item.id) }
                    .allowsHitTesting(onSelect != nil)
            }
            overlay(size)
            ContactsLayer(contacts: contacts, surface: surface).allowsHitTesting(false)
            shape.strokeBorder(Color.glassLine, lineWidth: 1).allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
    }
}

extension TrackpadView where Overlay == EmptyView {
    init(surface: SurfaceSize, zones: [ResolvedZone], contacts: [Contact] = [], showsKeyboard: Bool = true, showsLabels: Bool = true,
         onSelect: ((ZoneID?) -> Void)? = nil, appearance: @escaping (ResolvedZone) -> ZoneAppearance = { _ in ZoneAppearance() }) {
        self.init(surface: surface, zones: zones, appearance: appearance, contacts: contacts, showsKeyboard: showsKeyboard,
                  showsLabels: showsLabels, onSelect: onSelect, overlay: { _ in EmptyView() })
    }
}

/// The bottom of the keyboard, just enough to show which side is up.
private struct SpaceBarHint: View {
    var width: CGFloat

    var body: some View {
        HStack(spacing: width * 0.012) {
            key(0.085)
            key(0.40)
            key(0.085)
        }
        .frame(height: width * 0.036)
        .accessibilityHidden(true)
    }

    private func key(_ share: CGFloat) -> some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 4, bottomTrailingRadius: 4, style: .continuous)
            .fill(Color.primary.opacity(0.07))
            .frame(width: width * share)
    }
}

struct ZoneTile: View {
    var item: ResolvedZone
    var padSize: CGSize
    var padRadius: CGFloat
    var appearance: ZoneAppearance
    var showsLabel: Bool
    @State private var isHovered = false

    private static let inset: CGFloat = 3

    var body: some View {
        let zone = item.zone
        let w = max(6, zone.frame.width * padSize.width - Self.inset * 2)
        let h = max(6, zone.frame.height * padSize.height - Self.inset * 2)
        let shape = outline
        ZStack {
            shape.fill(fill)
            shape.strokeBorder(stroke, style: StrokeStyle(lineWidth: appearance.isSelected ? 1.5 : 1, dash: appearance.isDimmed ? [3, 3] : []))
            ZoneFace(zone: zone, size: CGSize(width: w, height: h), showsLabel: showsLabel, isActive: appearance.isActive)
                .opacity(appearance.isDimmed ? 0.4 : 1)
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .offset(x: zone.frame.x * padSize.width + Self.inset, y: zone.frame.y * padSize.height + Self.inset)
        .animation(Motion.quick, value: isHovered)
        .animation(Motion.quick, value: appearance)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(zone.name)
        .accessibilityValue(zone.bindings.map { ActionCatalog.descriptor($0.action.id)?.name ?? "" }.joined(separator: ", "))
        .accessibilityAddTraits(appearance.isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// Corners that meet the trackpad's own corners follow its curve.
    private var outline: UnevenRoundedRectangle {
        let f = item.zone.frame, near = 0.004, big = max(4, padRadius - Self.inset), small = min(7, padRadius)
        let l = f.x < near, r = f.maxX > 1 - near, t = f.y < near, b = f.maxY > 1 - near
        return UnevenRoundedRectangle(topLeadingRadius: l && t ? big : small, bottomLeadingRadius: l && b ? big : small,
                                      bottomTrailingRadius: r && b ? big : small, topTrailingRadius: r && t ? big : small, style: .continuous)
    }

    private var fill: Color {
        if appearance.isActive { return Color.accentColor.opacity(0.30) }
        if appearance.isSelected { return Color.accentColor.opacity(0.13) }
        if appearance.isDimmed { return .clear }
        return isHovered ? .fillHover : .fillQuiet
    }

    private var stroke: Color {
        if appearance.isSelected || appearance.isActive { return .accentColor }
        return Color.primary.opacity(isHovered ? 0.22 : 0.13)
    }
}

/// What a zone does, drawn on it: the action's symbol, and arrows for a slide.
private struct ZoneFace: View {
    var zone: Zone
    var size: CGSize
    var showsLabel: Bool
    var isActive: Bool

    var body: some View {
        let main = zone.bindings.first
        let action = main.flatMap { ActionCatalog.descriptor($0.action.id) }
        let isTall = size.height > size.width * 1.4
        let symbol = Image(systemName: action?.symbol ?? "plus").font(.system(size: symbolSize, weight: .medium))
        Group {
            if main?.trigger.axis == .vertical, main?.trigger.isContinuous == true, size.height > 70 {
                VStack(spacing: 0) {
                    arrow("chevron.up")
                    Spacer(minLength: 2)
                    symbol
                    Spacer(minLength: 2)
                    arrow("chevron.down")
                }
                .padding(.vertical, min(16, size.height * 0.07))
            } else if main?.trigger.axis == .horizontal, main?.trigger.isContinuous == true, size.width > 90 {
                HStack(spacing: 0) {
                    arrow("chevron.left")
                    Spacer(minLength: 2)
                    HStack(spacing: 6) {
                        symbol
                        if showsLabel, size.width > 200 { label }
                    }
                    Spacer(minLength: 2)
                    arrow("chevron.right")
                }
                .padding(.horizontal, min(16, size.width * 0.05))
            } else if showsLabel, !isTall, size.width > 74 {
                HStack(spacing: 6) { symbol; label }.padding(.horizontal, 6)
            } else {
                symbol
            }
        }
        .foregroundStyle(isActive ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var symbolSize: CGFloat { max(9, min(15, min(size.width, size.height) * 0.46)) }

    private func arrow(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 8, weight: .bold)).foregroundStyle(.tertiary)
    }

    private var label: some View { Text(zone.name).font(.system(size: 11, weight: .medium)).lineLimit(1) }
}

/// Fingers on the glass, at the size the sensor sees them.
struct ContactsLayer: View {
    var contacts: [Contact]
    var surface: SurfaceSize

    var body: some View {
        Canvas { context, size in
            for contact in contacts {
                let scale = size.width / max(1, surface.width)
                let d = max(14, min(60, (contact.minorAxis > 0 ? contact.minorAxis : 8) * scale))
                let center = CGPoint(x: contact.position.x * size.width, y: contact.position.y * size.height)
                let dot = Path(ellipseIn: CGRect(x: center.x - d / 2, y: center.y - d / 2, width: d, height: d))
                context.fill(dot, with: .color(.accentColor.opacity(contact.isTouching ? 0.35 : 0.12)))
                context.stroke(dot, with: .color(.accentColor.opacity(contact.isTouching ? 0.9 : 0.3)), lineWidth: 1.5)
            }
        }
        .accessibilityHidden(true)
    }
}
