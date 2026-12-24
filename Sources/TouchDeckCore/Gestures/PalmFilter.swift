import Foundation

/// Tells palms, flat thumbs and the side of a hand from fingertips by the footprint the
/// sensor measured. A palm lands on its edge, spreads, and shrinks again on its way up,
/// so a contact once judged a palm stays one until it lifts.
struct PalmFilter: Sendable {
    /// Below this speed, in millimetres per second, a long contact really is long. A fast
    /// fingertip leaves a smear just as long, but never as wide.
    static let stillSpeed = 120.0
    /// A contact both long and wide is a palm before it is as wide as one: its two sides,
    /// multiplied, reach this many millimetres times the palm width. Fingers on a MacBook
    /// Air measured up to 142 mm², even in a force click, and landing palms from 163 mm².
    static let bulk = 14.0

    private struct Track: Sendable {
        var id: Int
        var position: SurfacePoint
        /// Smoothed, so one frame without movement in the middle of a flick is not a rest.
        var speed = 0.0
        var isPalm: Bool
        var isPresent = true
    }

    private var tracks: [Track] = []

    func isPalm(_ id: Int) -> Bool {
        for track in tracks where track.id == id { return track.isPalm }
        return false
    }

    mutating func reset() { tracks.removeAll(keepingCapacity: true) }

    /// Takes in one frame. `elapsed` is the time since the one before.
    mutating func update(_ contacts: [Contact], surface: SurfaceSize, elapsed: TimeInterval, width: Double, length: Double) {
        for i in tracks.indices { tracks[i].isPresent = false }
        for contact in contacts where contact.isTouching {
            if let i = tracks.firstIndex(where: { $0.id == contact.id }) {
                if !tracks[i].isPalm {
                    let seconds = max(elapsed, 0.001)
                    let speed = surface.distance(from: tracks[i].position, to: contact.position) / seconds
                    tracks[i].speed += (speed - tracks[i].speed) * seconds / (seconds + 0.03)
                    tracks[i].isPalm = Self.isPalm(contact, isStill: max(speed, tracks[i].speed) < Self.stillSpeed, width: width, length: length)
                }
                tracks[i].position = contact.position
                tracks[i].isPresent = true
            } else {
                tracks.append(Track(id: contact.id, position: contact.position,
                                    isPalm: Self.isPalm(contact, isStill: true, width: width, length: length)))
            }
        }
        // The framework reuses ids, so a contact that has gone must be forgotten at once.
        tracks.removeAll { !$0.isPresent }
    }

    static func isPalm(_ contact: Contact, isStill: Bool, width: Double, length: Double) -> Bool {
        let short = min(contact.majorAxis, contact.minorAxis), long = max(contact.majorAxis, contact.minorAxis)
        guard short > 0, long.isFinite else { return false }
        return short >= width || (isStill && (long >= length || short * long >= width * bulk))
    }
}

extension SurfaceSize {
    /// Millimetres between two points.
    func distance(from a: SurfacePoint, to b: SurfacePoint) -> Double {
        let d = offset(from: a, to: b)
        return (d.dx * d.dx + d.dy * d.dy).squareRoot()
    }
}
