import SwiftUI
import TouchDeckCore

/// Selecting, moving, resizing and drawing zones with the pointer. One layer handles
/// every drag, so what happens depends only on where the drag begins.
struct ZoneEditingLayer: View {
    var model: AppModel
    /// Front to back.
    var zones: [ResolvedZone]
    var size: CGSize
    @Binding var draft: ZoneDraft?
    @State private var drag: Drag?
    @State private var drawn: SurfaceRect?

    private struct Edges: OptionSet {
        let rawValue: Int
        static let left = Edges(rawValue: 1), right = Edges(rawValue: 2), top = Edges(rawValue: 4), bottom = Edges(rawValue: 8)
    }

    private enum Drag {
        case move(ResolvedZone)
        case resize(ResolvedZone, Edges)
        case draw(SurfacePoint)
    }

    private var selected: ResolvedZone? { zones.first { $0.id == model.selectedZoneID } }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { model.selectedZoneID = hit($0.location)?.id })
                .simultaneousGesture(DragGesture(minimumDistance: 3).onChanged(changed).onEnded(ended))
                .onContinuousHover { phase in
                    if case .active(let p) = phase { cursor(at: p).set() } else { NSCursor.arrow.set() }
                }
            if let item = selected, item.origin != .hidden { handles(item.zone.frame) }
            if let drawn {
                let r = rect(drawn)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                    .allowsHitTesting(false)
            }
            if let frame = drawn ?? draft?.frame { sizeTag(frame) }
        }
        .frame(width: size.width, height: size.height)
    }

    private func handles(_ frame: SurfaceRect) -> some View {
        let r = rect(frame)
        let points = [(r.minX, r.minY), (r.midX, r.minY), (r.maxX, r.minY), (r.minX, r.midY),
                      (r.maxX, r.midY), (r.minX, r.maxY), (r.midX, r.maxY), (r.maxX, r.maxY)]
        return ForEach(points.indices, id: \.self) { i in
            Circle().fill(Color.white).overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 1.5))
                .frame(width: 9, height: 9)
                .offset(x: min(size.width - 9, max(0, points[i].0 - 4.5)), y: min(size.height - 9, max(0, points[i].1 - 4.5)))
        }
        .allowsHitTesting(false)
    }

    private func sizeTag(_ frame: SurfaceRect) -> some View {
        let r = rect(frame)
        return Text(model.surface.describe(frame))
            .font(.figure)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(.regularMaterial, in: Capsule())
            .fixedSize()
            .position(x: min(size.width - 46, max(46, r.midX)), y: r.maxY + 18 > size.height ? max(14, r.minY - 16) : r.maxY + 16)
            .allowsHitTesting(false)
    }

    // MARK: Geometry

    private func rect(_ f: SurfaceRect) -> CGRect {
        CGRect(x: f.x * size.width, y: f.y * size.height, width: f.width * size.width, height: f.height * size.height)
    }
    private func point(_ p: CGPoint) -> SurfacePoint {
        SurfacePoint(x: min(1, max(0, p.x / size.width)), y: min(1, max(0, p.y / size.height)))
    }

    private func hit(_ location: CGPoint) -> ResolvedZone? {
        let p = point(location)
        // The selected zone first, then the smallest: the one hardest to reach otherwise.
        if let selected, selected.zone.frame.contains(p) { return zones.filter { $0.zone.frame.contains(p) }.count > 1 ? next(after: selected, at: p) : selected }
        return zones.filter { $0.zone.frame.contains(p) }.min { $0.zone.frame.area < $1.zone.frame.area }
    }

    /// Clicking again where zones overlap moves on to the one beneath.
    private func next(after current: ResolvedZone, at p: SurfacePoint) -> ResolvedZone {
        let stack = zones.filter { $0.zone.frame.contains(p) }.sorted { $0.zone.frame.area < $1.zone.frame.area }
        guard let i = stack.firstIndex(where: { $0.id == current.id }) else { return current }
        return stack[(i + 1) % stack.count]
    }

    private func edges(at location: CGPoint, of frame: SurfaceRect) -> Edges {
        let r = rect(frame), reach: CGFloat = 7
        guard r.insetBy(dx: -reach, dy: -reach).contains(location) else { return [] }
        var e: Edges = []
        if abs(location.x - r.minX) <= reach { e.insert(.left) } else if abs(location.x - r.maxX) <= reach { e.insert(.right) }
        if abs(location.y - r.minY) <= reach { e.insert(.top) } else if abs(location.y - r.maxY) <= reach { e.insert(.bottom) }
        return e
    }

    private func cursor(at location: CGPoint) -> NSCursor {
        if let selected, selected.origin != .hidden {
            let e = edges(at: location, of: selected.zone.frame)
            if e == .left || e == .right { return .resizeLeftRight }
            if e == .top || e == .bottom { return .resizeUpDown }
            if !e.isEmpty { return .crosshair }
        }
        return zones.contains { $0.zone.frame.contains(point(location)) } ? .openHand : .crosshair
    }

    // MARK: Dragging

    private func changed(_ value: DragGesture.Value) {
        if drag == nil { drag = begin(at: value.startLocation) }
        let dx = Double(value.translation.width / size.width), dy = Double(value.translation.height / size.height)
        switch drag {
        case .move(let item):
            var f = item.zone.frame
            f.x += dx
            f.y += dy
            draft = ZoneDraft(id: item.id, frame: snap(f.clamped(), except: item.id))
        case .resize(let item, let edges):
            draft = ZoneDraft(id: item.id, frame: resize(item.zone.frame, edges, dx, dy, except: item.id))
        case .draw(let start):
            let end = point(value.location)
            drawn = SurfaceRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
        case nil: break
        }
    }

    private func begin(at location: CGPoint) -> Drag {
        if let selected, selected.origin != .hidden {
            let e = edges(at: location, of: selected.zone.frame)
            if !e.isEmpty { return .resize(selected, e) }
            if selected.zone.frame.contains(point(location)) { return .move(selected) }
        }
        if let item = hit(location), item.origin != .hidden {
            model.selectedZoneID = item.id
            return .move(item)
        }
        model.selectedZoneID = nil
        return .draw(point(location))
    }

    private func resize(_ f: SurfaceRect, _ e: Edges, _ dx: Double, _ dy: Double, except id: ZoneID) -> SurfaceRect {
        let side = SurfaceRect.minimumSide
        var l = f.x, r = f.maxX, t = f.y, b = f.maxY
        if e.contains(.left) { l = min(r - side, max(0, l + dx)) }
        if e.contains(.right) { r = max(l + side, min(1, r + dx)) }
        if e.contains(.top) { t = min(b - side, max(0, t + dy)) }
        if e.contains(.bottom) { b = max(t + side, min(1, b + dy)) }
        // Pull only the edges being dragged onto the guides.
        let others = zones.filter { $0.id != id }.map(\.zone.frame), reach = 0.012
        func pull(_ v: Double, _ guides: [Double]) -> Double { guides.min { abs($0 - v) < abs($1 - v) }.flatMap { abs($0 - v) < reach ? $0 : nil } ?? v }
        let xs = [0, 0.5, 1] + others.map(\.x) + others.map(\.maxX), ys = [0, 0.5, 1] + others.map(\.y) + others.map(\.maxY)
        if e.contains(.left) { l = min(r - side, pull(l, xs)) }
        if e.contains(.right) { r = max(l + side, pull(r, xs)) }
        if e.contains(.top) { t = min(b - side, pull(t, ys)) }
        if e.contains(.bottom) { b = max(t + side, pull(b, ys)) }
        return SurfaceRect(x: l, y: t, width: r - l, height: b - t)
    }

    private func snap(_ f: SurfaceRect, except id: ZoneID) -> SurfaceRect {
        f.snapped(to: zones.filter { $0.id != id }.map(\.zone.frame))
    }

    private func ended(_ value: DragGesture.Value) {
        defer { drag = nil; draft = nil; drawn = nil }
        switch drag {
        case .move(let item), .resize(let item, _):
            guard let draft, draft.id == item.id, draft.frame != item.zone.frame else { return }
            var zone = item.zone
            zone.frame = draft.frame
            if case .move = drag { model.update(zone, named: "Move Zone") } else { model.update(zone, named: "Resize Zone") }
        case .draw:
            guard let drawn, drawn.width > 0.03, drawn.height > 0.04 else { return }
            let names = Set(zones.map(\.zone.name))
            let name = (1...).lazy.map { "Zone \($0)" }.first { !names.contains($0) } ?? "Zone"
            let zone = Zone(name: name, frame: snap(drawn.clamped(), except: ""))
            model.update(zone, named: "Draw Zone")
            model.selectedZoneID = zone.id
        case nil: break
        }
    }
}
