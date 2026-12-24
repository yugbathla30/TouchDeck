import Foundation

/// A rectangle on the trackpad in the same 0 to 1 space as `SurfacePoint`.
public struct SurfaceRect: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public static let full = SurfaceRect(x: 0, y: 0, width: 1, height: 1)
    /// The smallest side a zone may have: about 8 mm across, one fingertip.
    public static let minimumSide = 0.06

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var area: Double { width * height }
    public var center: SurfacePoint { SurfacePoint(x: x + width / 2, y: y + height / 2) }

    public func contains(_ p: SurfacePoint) -> Bool {
        p.x >= x && p.x <= maxX && p.y >= y && p.y <= maxY
    }

    public func intersects(_ other: SurfaceRect) -> Bool {
        x < other.maxX && other.x < maxX && y < other.maxY && other.y < maxY
    }

    public func intersection(_ other: SurfaceRect) -> SurfaceRect? {
        guard intersects(other) else { return nil }
        let left = max(x, other.x), top = max(y, other.y)
        return SurfaceRect(x: left, y: top, width: min(maxX, other.maxX) - left, height: min(maxY, other.maxY) - top)
    }

    /// Forced inside the trackpad and no smaller than a fingertip.
    public func clamped(minimumSide side: Double = SurfaceRect.minimumSide) -> SurfaceRect {
        func finite(_ v: Double, _ fallback: Double) -> Double { v.isFinite ? v : fallback }
        let w = min(1, max(side, finite(width, side)))
        let h = min(1, max(side, finite(height, side)))
        return SurfaceRect(x: min(1 - w, max(0, finite(x, 0))), y: min(1 - h, max(0, finite(y, 0))), width: w, height: h)
    }

    /// Edges pulled onto nearby guides (0, 1, the middle, and other zones' edges).
    public func snapped(to others: [SurfaceRect], within distance: Double = 0.012) -> SurfaceRect {
        let xs: [Double] = [0, 0.5, 1] + others.flatMap { (r: SurfaceRect) -> [Double] in [r.x, r.maxX] }
        let ys: [Double] = [0, 0.5, 1] + others.flatMap { (r: SurfaceRect) -> [Double] in [r.y, r.maxY] }
        func shift(_ edges: [Double], _ guides: [Double]) -> Double {
            var best = 0.0, gap = distance
            for edge in edges {
                for guide in guides where abs(guide - edge) < gap {
                    gap = abs(guide - edge)
                    best = guide - edge
                }
            }
            return best
        }
        var r = self
        r.x += shift([x, maxX], xs)
        r.y += shift([y, maxY], ys)
        return r.clamped()
    }
}
