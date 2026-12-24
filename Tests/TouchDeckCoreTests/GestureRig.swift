import Foundation
@testable import TouchDeckCore

/// Drives an engine the way the app does: frames at 120 Hz while fingers are down, and
/// `advance` at each deadline while they are not. Positions are in millimetres on a
/// 130 x 80 mm trackpad, x from the left and y from the top.
struct Rig {
    static let surface = SurfaceSize(width: 130, height: 80)
    static let step = 1.0 / 120
    static let fingertip = (8.65, 7.67)
    static let palm = (26.4, 15.5)

    struct Spot {
        var x: Double
        var y: Double
        init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
        var point: SurfacePoint { SurfacePoint(x: x / Rig.surface.width, y: y / Rig.surface.height) }
        func moved(_ dx: Double, _ dy: Double) -> Spot { Spot(x + dx, y + dy) }
    }

    var engine: GestureEngine
    var time = 100.0
    var modifiers: Modifiers = []
    var lastKey = -Double.infinity
    var lastClick = -Double.infinity
    /// How often the engine asked about keys and clicks.
    var questions = 0
    var events: [GestureEvent] = []
    /// Contacts that stay on the glass whatever else happens.
    var resting: [Contact] = []

    init(_ zones: [Zone], _ settings: GestureSettings = .default) { engine = GestureEngine(settings: settings, zones: zones) }

    static func contact(_ id: Int, _ spot: Spot, _ shape: (Double, Double) = Rig.fingertip) -> Contact {
        Contact(id: id, position: spot.point, majorAxis: shape.0, minorAxis: shape.1)
    }

    // MARK: Low level

    private var context: TouchContext { TouchContext(modifiers: modifiers, sinceLastKey: time - lastKey, sinceLastClick: time - lastClick) }

    @discardableResult mutating func send(_ contacts: [Contact], at stamp: Double? = nil) -> [GestureEvent] {
        let answer = context
        var asked = 0
        let new = engine.process(TouchFrame(time: stamp ?? time, contacts: contacts + resting, surface: Self.surface)) {
            asked += 1
            return answer
        }
        questions += asked
        events += new
        return new
    }

    @discardableResult mutating func frame(_ contacts: [Contact]) -> [GestureEvent] {
        time += Self.step
        return send(contacts)
    }

    // MARK: Fingers

    /// Moves one finger in a straight line. The first frame is the start of the line.
    mutating func move(_ id: Int = 1, from a: Spot, to b: Spot, seconds: Double, shape: (Double, Double) = Rig.fingertip) {
        let count = max(1, Int((seconds / Self.step).rounded()))
        for i in 0...count {
            let t = Double(i) / Double(count)
            frame([Self.contact(id, Spot(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t), shape)])
        }
    }

    mutating func rest(_ id: Int = 1, at spot: Spot, seconds: Double, shape: (Double, Double) = Rig.fingertip) {
        for _ in 0..<max(1, Int((seconds / Self.step).rounded())) { frame([Self.contact(id, spot, shape)]) }
    }

    mutating func lift() { frame([]) }

    mutating func tap(_ spot: Spot, id: Int = 1, seconds: Double = 0.07) {
        rest(id, at: spot, seconds: seconds)
        lift()
    }

    /// A whole slide: land, move, lift.
    mutating func slide(from a: Spot, to b: Spot, seconds: Double = 0.4) {
        move(from: a, to: b, seconds: seconds)
        lift()
    }

    /// Lets time pass with nothing on the glass, running deadlines when they are due.
    mutating func wait(_ seconds: Double) {
        let end = time + seconds
        while let next = engine.nextDeadline, next <= end {
            time = max(time, next)
            let answer = context
            var asked = 0
            events += engine.advance(to: next) {
                asked += 1
                return answer
            }
            questions += asked
        }
        time = end
    }

    mutating func typeKey() { lastKey = time }
    mutating func click() { lastClick = time }
    mutating func clear() { events = [] }

    // MARK: Results

    var began: [GestureSession] { events.compactMap { if case .began(let s) = $0 { s } else { nil } } }
    var fired: [GestureSession] { events.compactMap { if case .fired(let s) = $0 { s } else { nil } } }
    var ended: [GestureSession] { events.compactMap { if case .ended(let s) = $0 { s } else { nil } } }
    var cancelled: [TouchRejection] { events.compactMap { if case .cancelled(_, let why) = $0 { why } else { nil } } }
    var motions: [SlideMotion] { events.compactMap { if case .moved(_, let m) = $0 { m } else { nil } } }
    var travel: Double { motions.reduce(0) { $0 + $1.travel } }
    var rawTravel: Double { motions.reduce(0) { $0 + $1.rawTravel } }

    /// One word per event, with runs of movement folded together.
    var story: [String] {
        var words: [String] = []
        for event in events {
            let word: String
            switch event {
            case .began(let s): word = "began \(s.zone)"
            case .moved: word = "moved"
            case .fired(let s): word = "\(s.binding.trigger.rawValue) \(s.zone)"
            case .ended: word = "ended"
            case .cancelled(_, let why): word = "cancelled \(why.rawValue)"
            }
            if word != "moved" || words.last != "moved" { words.append(word) }
        }
        return words
    }
}

extension Zone {
    /// A zone in millimetres on the rig's trackpad, bound to made-up actions named after their triggers.
    static func test(_ id: ZoneID, _ x: Double, _ y: Double, _ width: Double, _ height: Double, _ triggers: GestureTrigger...,
                     response: SlideResponse = SlideResponse(curve: .even)) -> Zone {
        Zone(id: id, name: id, frame: SurfaceRect(x: x / 130, y: y / 80, width: width / 130, height: height / 80),
             bindings: triggers.map { GestureBinding($0, action: ActionReference(ActionID(rawValue: "test.\($0.rawValue)"))) }, response: response)
    }

    static let left = Zone.test("left", 0, 0, 10, 80, .slideVertical)
    static let right = Zone.test("right", 120, 0, 10, 80, .slideVertical)
    static let top = Zone.test("top", 0, 0, 130, 10, .slideHorizontal)
    static let bottom = Zone.test("bottom", 0, 70, 130, 10, .slideHorizontal)
}
