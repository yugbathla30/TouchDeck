import Foundation

/// Turns touch frames into gestures. Repeatable by design: no timers, no clock of its own
/// and no Apple frameworks. The owner feeds it frames and calls `advance` at `nextDeadline`.
///
/// A touch runs from the first finger's landing until every finger has lifted. It is judged
/// once, by where that first finger landed. A touch given up on stays given up on until the
/// glass is clear, so TouchDeck never takes over a movement halfway through.
public struct GestureEngine: Sendable {
    /// Not settings, because nobody should have to think about them. Seconds and millimetres.
    private enum Limit {
        /// The other fingers of a two or three-finger gesture land this soon after the first.
        static let assembly = 0.1
        /// An extra contact gets this long to show whether it is a finger or a palm landing on its edge.
        static let doubt = 0.05
        /// How long past the hold time a finger may creep before it counts as pointing.
        static let hesitation = 0.6
        /// A finger that rests longer than this without sliding is a thumb parked on the edge.
        static let longestRest = 3.0
        /// How many activation distances a finger may wander without choosing an axis.
        static let wandering = 2.5
        /// Millimetres per second. No finger is faster, so a bigger step means a lost lift.
        static let fastest = 2500.0
        static let believableStep = 15.0
        /// The sensor reports a resting finger all the time, so a longer silence means lost frames.
        static let silence = 0.25
        /// Slide movement is saved up until it reaches this, which is less than anyone can feel.
        static let grain = 0.08
        /// Taps further apart than this are two taps, even in one long zone.
        static let doubleTapReach = 15.0
        /// macOS turns a tap into a click around the moment the finger lifts.
        static let clickLead = 0.025
        static let clickLag = 0.35
        /// macOS makes no click from a longer touch. After one, a click comes from a mouse.
        static let longestClickable = 0.5
        /// Nobody lands on the glass and presses it in less.
        static let quickestPress = 0.05
        /// Time that runs back further than this comes from another clock.
        static let clockChange = 1.0
    }

    private enum Phase: Sendable {
        case idle, ignored
        /// In a zone, not sure yet.
        case considering
        /// `began` was sent.
        case active
        /// The gesture has fired and only waits for the lift.
        case spent
    }

    private var plan: Plan
    private var phase = Phase.idle
    /// Meaningful while `phase` is considering, active or spent.
    private var touch = Touch()
    private var palms = PalmFilter()
    private var waiting: WaitingTap?
    private var lastFired: [ZoneID: TimeInterval] = [:]
    private var claim: ClosedRange<TimeInterval>?
    private var lastTime = -TimeInterval.infinity
    private var landed = -TimeInterval.infinity
    private var sessionCount = 0
    private var unusedTap: ClosedRange<TimeInterval>?

    /// What the engine thinks of the current touch. The outcome of a tap is only known once
    /// the finger has lifted, so that verdict stays until the next touch.
    public private(set) var verdict: TouchVerdict = .idle

    public init(settings: GestureSettings, zones: [Zone]) { plan = Plan(settings: settings, zones: zones) }

    /// Applies from the next touch. A touch in progress keeps the zones it started with.
    public mutating func configure(settings: GestureSettings, zones: [Zone]) { plan = Plan(settings: settings, zones: zones) }

    // MARK: Input

    /// Takes in one frame. `context` is asked at most once per touch, and never for a touch
    /// outside every zone.
    public mutating func process(_ frame: TouchFrame, context: () -> TouchContext) -> [GestureEvent] {
        var events: [GestureEvent] = []
        guard let time = accept(frame, &events) else { return events }
        expire(time, context, &events)
        let elapsed = time - lastTime
        lastTime = time

        let rules = phase == .idle || phase == .ignored ? plan.settings : touch.settings
        if rules.ignoresPalms {
            palms.update(frame.contacts, surface: frame.surface, elapsed: elapsed, width: rules.palmWidth, length: rules.palmLength)
        } else {
            palms.reset()
        }
        var contacts = 0, fingers = 0
        for contact in frame.contacts where contact.isTouching {
            contacts += 1
            if !palms.isPalm(contact.id) { fingers += 1 }
        }

        switch phase {
        case .considering, .active, .spent: follow(frame, time, elapsed, context, &events)
        case .idle where fingers > 0: land(frame, time, context, &events)
        case .idle, .ignored: if fingers == 0 { clear(palmsRemain: contacts > 0) }
        }
        return events
    }

    /// Runs whatever is due: a hold under a resting finger, or a single tap that no second tap followed.
    public mutating func advance(to time: TimeInterval, context: () -> TouchContext) -> [GestureEvent] {
        var events: [GestureEvent] = []
        if time.isFinite { expire(max(time, lastTime), context, &events) }
        return events
    }

    /// When `advance` has something to do, if no frame arrives first.
    public var nextDeadline: TimeInterval? {
        let tap = waiting.flatMap { awaitsSecondTap ? nil : $0.deadline }
        guard phase == .considering else { return tap }
        return min(tap ?? .infinity, touch.deadline)
    }

    /// Drops the touch in progress and anything still waiting.
    public mutating func cancel(_ reason: TouchRejection) -> [GestureEvent] {
        if waiting != nil { returnTap() }
        guard phase != .idle else {
            verdict = .idle
            return []
        }
        let session = takeSession()
        phase = .ignored
        verdict = .ignored(reason)
        return session.map { [.cancelled($0, reason)] } ?? []
    }

    // MARK: Clicks

    /// Whether a click arriving now was made by macOS from a tap that TouchDeck used.
    public func ownsClick(at time: TimeInterval) -> Bool {
        guard let claim, claim.contains(time) else { return false }
        // With a finger on the glass it is a press, unless that finger has only just landed.
        return phase == .idle || time - landed < Limit.quickestPress
    }

    /// Whether the finger on the glass may still turn out to be a tap for TouchDeck. The
    /// click macOS makes can arrive before the frame that reports the lift.
    public func mayBeTap(at time: TimeInterval) -> Bool {
        phase == .considering && !touch.isArmed && touch.farthest <= touch.settings.tapMaxTravel
            && time - touch.landed <= touch.settings.tapMaxDuration && touch.uses(Self.taps)
    }

    /// After a first tap that nothing came of, the span in which macOS made its click. That
    /// click belongs to macOS after all. Answers once per tap.
    public mutating func takeUnusedTap() -> ClosedRange<TimeInterval>? {
        defer { unusedTap = nil }
        return unusedTap
    }

    // MARK: Time

    /// The time to use for a frame, or nil to drop it. A lift is never dropped.
    private mutating func accept(_ frame: TouchFrame, _ events: inout [GestureEvent]) -> TimeInterval? {
        if frame.time >= lastTime, frame.time.isFinite { return frame.time }
        if frame.time.isFinite, lastTime - frame.time > Limit.clockChange {
            events += cancel(.interrupted)
            phase = .idle
            palms.reset()
            lastFired.removeAll()
            claim = nil
            return frame.time
        }
        let isLift = !frame.contacts.contains(where: \.isTouching)
        return isLift && lastTime.isFinite ? lastTime : nil
    }

    private mutating func expire(_ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        if let waiting, time >= waiting.deadline, !awaitsSecondTap { settleWaiting(time, &events) }
        guard phase == .considering, time >= touch.deadline else { return }
        if touch.stranger != nil {
            giveUp(.tooManyFingers, time, &events)
        } else if touch.isLifting || touch.isArmed || touch.farthest > touch.settings.tapMaxTravel {
            giveUp(.tooSlow, time, &events)
        } else {
            rest(time, context, &events)
        }
    }

    // MARK: Landing and lifting

    private mutating func land(_ frame: TouchFrame, _ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        guard let first = frame.contacts.first(where: { $0.isTouching && !palms.isPalm($0.id) }) else { return }
        landed = time
        let point = first.position.onSurface
        var zones: [Zone] = []
        if let point {
            for zone in plan.zones where zone.frame.contains(point) { zones.append(zone) }
            // Last, so a corner belongs to its own zone and only lends itself to slides that zone cannot use.
            for corner in plan.corners where corner.reach(on: frame.surface.usable).contains(point) && !zones.contains(where: { $0.id == corner.zone.id }) {
                zones.append(corner.zone)
            }
        }
        guard let point, let top = zones.first else {
            settleWaiting(time, &events)
            phase = .ignored
            verdict = .ignored(point == nil ? .interrupted : .outsideZones)
            return
        }
        touch = Touch(settings: plan.settings, zones: zones, surface: frame.surface.usable, finger: Finger(id: first.id, at: point), landed: time)
        if let waiting, zones.contains(where: { $0.id == waiting.zone }), touch.surface.distance(from: waiting.position, to: point) <= Limit.doubleTapReach {
            touch.isSecond = true
        } else {
            settleWaiting(time, &events)
        }
        phase = .considering
        verdict = .considering(top.id)
        // Fingers that landed in the same frame are counted at once.
        follow(frame, time, 0, context, &events)
    }

    private mutating func clear(palmsRemain: Bool) {
        if palmsRemain {
            verdict = .ignored(.palm)
        } else if phase == .ignored || verdict == .ignored(.palm) {
            verdict = .idle
        }
        // The next click comes from this touch, which macOS handled, not from the gesture before it.
        if phase == .ignored { claim = nil }
        phase = .idle
    }

    private mutating func follow(_ frame: TouchFrame, _ time: TimeInterval, _ elapsed: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        // After a silence the finger is only taken for the same one if it is where it was.
        let reach = elapsed > Limit.silence ? touch.settings.tapMaxTravel : max(Limit.believableStep, Limit.fastest * elapsed)
        var seen: UInt64 = 0
        var present = 0, extras = 0
        var extra: Contact?
        var dx = 0.0, dy = 0.0
        for contact in frame.contacts where contact.isTouching {
            let known = touch.fingers.firstIndex { $0.id == contact.id }
            guard let i = known, seen & (1 << UInt64(i)) == 0 else {
                if known != nil || !palms.isPalm(contact.id) {
                    extras += 1
                    extra = extra ?? contact
                }
                continue
            }
            if palms.isPalm(contact.id) { return giveUp(.palm, time, &events) }
            guard let point = contact.position.onSurface else { return giveUp(.interrupted, time, &events) }
            let step = touch.surface.offset(from: touch.fingers[i].last, to: point)
            guard step.dx * step.dx + step.dy * step.dy <= reach * reach else { return giveUp(.interrupted, time, &events) }
            dx += step.dx
            dy += step.dy
            touch.fingers[i].last = point
            seen |= 1 << UInt64(i)
            present += 1
        }
        guard present == touch.fingers.count else { return lift(seen, present, extras > 0, time, context, &events) }
        if let extra {
            guard admit(extra, extras, frame, time, &events) else { return }
        } else if let stranger = touch.stranger {
            touch.stranger = nil
            if phase == .considering, !palms.isPalm(stranger.id) { return giveUp(.tooManyFingers, time, &events) }
        }
        switch phase {
        case .considering: consider(time, context, &events)
        case .active: slide(dx / Double(present), dy / Double(present), elapsed, time, &events)
        case .idle, .ignored, .spent: break
        }
    }

    /// Deals with contacts beyond the fingers already counted. True when the touch may go on being judged.
    private mutating func admit(_ extra: Contact, _ extras: Int, _ frame: TouchFrame, _ time: TimeInterval, _ events: inout [GestureEvent]) -> Bool {
        if phase == .considering, !touch.isArmed, !touch.isLifting, touch.fingers.count + extras <= touch.mostFingers, time - touch.landed <= Limit.assembly {
            for contact in frame.contacts where contact.isTouching && !palms.isPalm(contact.id) && !touch.fingers.contains(where: { $0.id == contact.id }) {
                guard let point = contact.position.onSurface else {
                    giveUp(.interrupted, time, &events)
                    return false
                }
                touch.fingers.append(Finger(id: contact.id, at: point))
            }
            touch.count = touch.fingers.count
            touch.stranger = nil
            return true
        }
        if touch.stranger?.id != extra.id { touch.stranger = Stranger(id: extra.id, since: time) }
        let mayBePalm = touch.settings.ignoresPalms && min(extra.majorAxis, extra.minorAxis) > 0
        guard phase != .spent, mayBePalm, let stranger = touch.stranger, time - stranger.since < Limit.doubt else {
            giveUp(.tooManyFingers, time, &events)
            return false
        }
        // A slide goes on while the newcomer is judged. A candidate waits for the answer.
        return phase == .active
    }

    private mutating func lift(_ seen: UInt64, _ present: Int, _ othersRemain: Bool, _ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        if phase != .considering {
            if let session = takeSession() { events.append(.ended(session)) }
            if time - touch.landed <= Limit.longestClickable { claim = claim(around: time) }
            phase = present > 0 || othersRemain ? .ignored : .idle
            verdict = .idle
        } else if present > 0 {
            // Fingers of one tap rarely lift in the same frame.
            var i = 0
            touch.fingers.removeAll { _ in
                defer { i += 1 }
                return seen & (1 << UInt64(i)) == 0
            }
            touch.isLifting = true
            if othersRemain { giveUp(.tooManyFingers, time, &events) }
        } else {
            let hadCompany = othersRemain || touch.stranger.map { !palms.isPalm($0.id) } ?? false
            phase = othersRemain ? .ignored : .idle
            tap(hadCompany, time, context, &events)
        }
    }

    // MARK: Deciding

    private mutating func consider(_ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        let settings = touch.settings, surface = touch.surface
        for finger in touch.fingers { touch.farthest = max(touch.farthest, surface.distance(from: finger.start, to: finger.last)) }
        if touch.isLifting {
            if touch.farthest > settings.tapMaxTravel { giveUp(.interrupted, time, &events) }
            return
        }
        var dx = 0.0, dy = 0.0, widest = 0.0
        for finger in touch.fingers {
            let d = surface.offset(from: finger.anchor, to: finger.last)
            dx += d.dx
            dy += d.dy
            widest = max(widest, (d.dx * d.dx + d.dy * d.dy).squareRoot())
        }
        guard widest >= settings.activationDistance else { return }
        // A zone that also has gestures for more fingers waits until those would have landed.
        if touch.mostFingers > touch.count, !touch.isArmed, time - touch.landed < Limit.assembly { return }

        let count = Double(touch.fingers.count)
        let up = -dy / count, right = dx / count
        let isUpright = abs(up) >= settings.activationDistance && abs(up) >= settings.straightness * abs(right)
        let isLevel = abs(right) >= settings.activationDistance && abs(right) >= settings.straightness * abs(up)
        let along = isUpright ? up : right
        guard isUpright || isLevel, touch.fingersAgree(isUpright ? .vertical : .horizontal, along) else {
            if widest >= settings.activationDistance * Limit.wandering { giveUp(.wrongDirection, time, &events) }
            return
        }
        start(isUpright ? .vertical : .horizontal, along, time, context, &events)
    }

    /// The finger has chosen an axis. `along` is how far it went, positive up or right.
    private mutating func start(_ axis: GestureTrigger.Axis, _ along: Double, _ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        let slide: GestureTrigger = axis == .vertical ? .slideVertical : .slideHorizontal
        let rested: GestureTrigger = axis == .vertical ? .holdSlideVertical : .holdSlideHorizontal
        let swipe: GestureTrigger = axis == .vertical ? (along > 0 ? .swipeUp : .swipeDown) : (along > 0 ? .swipeRight : .swipeLeft)
        let triggers = touch.isArmed ? [rested, slide] : [slide, swipe]
        guard touch.uses(triggers) else { return giveUp(.wrongDirection, time, &events) }
        let answer = ask(time, context)
        if let rejection = answer.rejection { return giveUp(rejection, time, &events) }
        guard let match = touch.match(triggers, answer.modifiers) else { return giveUp(.noGestureForModifiers, time, &events) }
        begin(match, isFine: touch.isArmed, time, &events)
        if !match.binding.trigger.isContinuous { self.swipe(by: abs(along), time, &events) }
    }

    /// The finger has stayed put for the hold time.
    private mutating func rest(_ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        guard touch.uses(Self.afterRest) else { return giveUp(.tooSlow, time, &events) }
        let answer = ask(time, context)
        if let rejection = answer.rejection { return giveUp(rejection, time, &events) }
        if let hold = touch.match([.hold], answer.modifiers) {
            guard !isCooling(hold.zone.id, time) else { return giveUp(.coolingDown, time, &events) }
            begin(hold, isFine: false, time, &events)
            complete(time, &events)
        } else if touch.match(Self.afterRest, answer.modifiers) != nil {
            settleWaiting(time, &events)
            touch.isArmed = true
            touch.restedAt = time
            for i in touch.fingers.indices { touch.fingers[i].anchor = touch.fingers[i].last }
        } else {
            giveUp(.noGestureForModifiers, time, &events)
        }
    }

    /// Every finger has lifted before anything else was recognised.
    private mutating func tap(_ hadCompany: Bool, _ time: TimeInterval, _ context: () -> TouchContext, _ events: inout [GestureEvent]) {
        let settings = touch.settings
        var rejection: TouchRejection?
        var single: Match?, double: Match?
        if hadCompany {
            rejection = .tooManyFingers
        } else if touch.farthest <= settings.tapMaxTravel, touch.uses(Self.taps) {
            if touch.isArmed || time - touch.landed > settings.tapMaxDuration {
                rejection = .tooSlow
            } else {
                let answer = ask(time, context, hasLifted: true)
                rejection = answer.rejection
                if rejection == nil {
                    single = touch.match([.tap], answer.modifiers)
                    double = touch.match([.doubleTap], answer.modifiers)
                    if single == nil, double == nil { rejection = .noGestureForModifiers }
                }
            }
        }
        guard single != nil || double != nil else {
            settleWaiting(time, &events)
            verdict = rejection.map { .ignored($0) } ?? .idle
            return
        }
        claim = claim(around: time)
        if touch.isSecond, let double, let first = waiting, first.zone == double.zone.id, first.binding == double.binding.id {
            waiting = nil
            fire(double, touch.start, time, &events)
            return
        }
        settleWaiting(time, &events)
        if let double {
            unusedTap = nil
            waiting = WaitingTap(zone: double.zone.id, binding: double.binding.id, single: single, position: touch.start, deadline: time + settings.doubleTapGap)
            verdict = .considering(double.zone.id)
        } else if let single {
            fire(single, touch.start, time, &events)
        }
    }

    /// Asks about keys and clicks, once per touch.
    private mutating func ask(_ time: TimeInterval, _ context: () -> TouchContext, hasLifted: Bool = false) -> (modifiers: Modifiers, rejection: TouchRejection?) {
        if let known = touch.context { return (known.modifiers, nil) }
        let answer = context()
        touch.context = answer
        let age = max(0, time - touch.landed)
        if answer.sinceLastKey < age + touch.settings.typingGuard { return (answer.modifiers, .typing) }
        // At the lift, a click from this very moment is the one macOS makes from the tap.
        let newest = hasLifted ? Limit.clickLead : 0
        if answer.sinceLastClick >= newest, answer.sinceLastClick < age { return (answer.modifiers, .clicked) }
        return (answer.modifiers, nil)
    }

    // MARK: Gestures

    private mutating func begin(_ match: Match, isFine: Bool, _ time: TimeInterval, _ events: inout [GestureEvent]) {
        settleWaiting(time, &events)
        sessionCount += 1
        let session = GestureSession(id: sessionCount, zone: match.zone.id, binding: match.binding, response: match.zone.response, start: touch.start, isFine: isFine)
        touch.session = session
        touch.shaper = SlideShaper(response: session.response, isFine: isFine, fineRatio: touch.settings.fineRatio)
        phase = .active
        verdict = .active(session.zone, session.binding.trigger)
        events.append(.began(session))
    }

    private mutating func slide(_ dx: Double, _ dy: Double, _ elapsed: TimeInterval, _ time: TimeInterval, _ events: inout [GestureEvent]) {
        guard let session = touch.session else { return }
        let trigger = session.binding.trigger
        let raw = trigger.axis == .vertical ? -dy : dx
        guard trigger.isContinuous else { return swipe(by: trigger == .swipeUp || trigger == .swipeRight ? raw : -raw, time, &events) }
        touch.heldTravel += touch.shaper.move(raw, over: elapsed)
        touch.heldRaw += raw
        guard abs(touch.heldRaw) >= Limit.grain else { return }
        events.append(.moved(session, SlideMotion(travel: touch.heldTravel, rawTravel: touch.heldRaw, speed: touch.shaper.speed, position: touch.center)))
        touch.heldTravel = 0
        touch.heldRaw = 0
    }

    private mutating func swipe(by distance: Double, _ time: TimeInterval, _ events: inout [GestureEvent]) {
        guard let session = touch.session else { return }
        touch.swiped += distance
        if touch.swiped >= touch.settings.swipeDistance {
            if isCooling(session.zone, time) { giveUp(.coolingDown, time, &events) } else { complete(time, &events) }
        } else if touch.swiped <= 0 {
            giveUp(.wrongDirection, time, &events)
        }
    }

    /// Fires the gesture in progress. The finger is still down, so it ends at the lift.
    private mutating func complete(_ time: TimeInterval, _ events: inout [GestureEvent]) {
        guard let session = touch.session else { return }
        events.append(.fired(session))
        lastFired[session.zone] = time
        phase = .spent
    }

    /// Fires a gesture whose finger has already lifted.
    private mutating func fire(_ match: Match, _ start: SurfacePoint, _ time: TimeInterval, _ events: inout [GestureEvent]) {
        var outcome = TouchVerdict.ignored(.coolingDown)
        if !isCooling(match.zone.id, time) {
            sessionCount += 1
            events.append(.fired(GestureSession(id: sessionCount, zone: match.zone.id, binding: match.binding, response: match.zone.response, start: start)))
            lastFired[match.zone.id] = time
            outcome = .active(match.zone.id, match.binding.trigger)
        }
        if phase == .idle { verdict = outcome }
    }

    /// No second tap is coming, so the first one stands on its own.
    private mutating func settleWaiting(_ time: TimeInterval, _ events: inout [GestureEvent]) {
        guard let first = waiting else { return }
        waiting = nil
        if let single = first.single {
            fire(single, first.position, time, &events)
        } else {
            returnTap()
            if phase == .idle { verdict = .idle }
        }
    }

    /// Nothing came of the first tap, so macOS may have its click, even one still on its way.
    private mutating func returnTap() {
        waiting = nil
        unusedTap = claim
        claim = nil
    }

    private mutating func giveUp(_ reason: TouchRejection, _ time: TimeInterval, _ events: inout [GestureEvent]) {
        settleWaiting(time, &events)
        let isComplete = phase == .spent
        if let session = takeSession() { events.append(isComplete ? .ended(session) : .cancelled(session, reason)) }
        phase = .ignored
        verdict = .ignored(reason)
    }

    private mutating func takeSession() -> GestureSession? {
        defer { touch.session = nil }
        return touch.session
    }

    private func isCooling(_ zone: ZoneID, _ time: TimeInterval) -> Bool {
        lastFired[zone].map { time - $0 < touch.settings.cooldown } ?? false
    }

    private func claim(around lift: TimeInterval) -> ClosedRange<TimeInterval> { (lift - Limit.clickLead)...(lift + Limit.clickLag) }

    private var awaitsSecondTap: Bool { phase == .considering && touch.isSecond }

    private static let taps: [GestureTrigger] = [.tap, .doubleTap]
    private static let afterRest: [GestureTrigger] = [.hold, .holdSlideVertical, .holdSlideHorizontal, .slideVertical, .slideHorizontal]
}

// MARK: - Parts

private extension GestureEngine {
    /// Settings and zones, checked and put in order once.
    struct Plan: Sendable {
        let settings: GestureSettings
        /// Only zones that can do something, the winner first where they overlap.
        let zones: [Zone]
        /// Edge zones, as slides that start in the corner beyond their ends see them.
        let corners: [Corner]

        init(settings: GestureSettings, zones: [Zone]) {
            self.settings = settings.repaired()
            var usable: [Zone] = []
            for var zone in zones where zone.isEnabled && !zone.bindings.isEmpty {
                zone.response = zone.response.normalized()
                usable.append(zone)
            }
            if settings.overlap == .smallest {
                let order = usable.indices.sorted { a, b in
                    let x = usable[a].frame.area, y = usable[b].frame.area
                    return x == y ? a < b : x < y
                }
                usable = order.map { usable[$0] }
            }
            self.zones = usable
            corners = usable.compactMap(Corner.init)
        }
    }

    /// People start a slide along an edge from the very corner, even where the corner belongs
    /// to another zone or to none. The direction then says which edge was meant.
    struct Corner: Sendable {
        /// The zone with only the slides that run along its edge.
        let zone: Zone
        private let isUpright: Bool

        /// How far beyond its ends a zone reaches, in millimetres.
        private static let length = 14.0
        /// How close to the rim of the trackpad a zone must be to count as an edge.
        private static let rim = 0.02

        init?(_ zone: Zone) {
            let frame = zone.frame
            isUpright = frame.height > frame.width
            let touchesRim = isUpright ? frame.x <= Self.rim || frame.maxX >= 1 - Self.rim : frame.y <= Self.rim || frame.maxY >= 1 - Self.rim
            guard touchesRim else { return nil }
            let slides: [GestureTrigger] = isUpright ? [.slideVertical, .holdSlideVertical] : [.slideHorizontal, .holdSlideHorizontal]
            var zone = zone
            zone.bindings.removeAll { !slides.contains($0.trigger) }
            guard !zone.bindings.isEmpty else { return nil }
            self.zone = zone
        }

        /// The zone's frame, made longer where only a corner lies between it and the end of the trackpad.
        func reach(on surface: SurfaceSize) -> SurfaceRect {
            var frame = zone.frame
            if isUpright {
                let reach = Self.length / surface.height
                let top = frame.y <= reach ? 0 : frame.y, bottom = frame.maxY >= 1 - reach ? 1 : frame.maxY
                (frame.y, frame.height) = (top, bottom - top)
            } else {
                let reach = Self.length / surface.width
                let left = frame.x <= reach ? 0 : frame.x, right = frame.maxX >= 1 - reach ? 1 : frame.maxX
                (frame.x, frame.width) = (left, right - left)
            }
            return frame
        }
    }

    struct Match: Sendable {
        var zone: Zone
        var binding: GestureBinding
    }

    /// A first tap in a zone that also has a double tap.
    struct WaitingTap: Sendable {
        var zone: ZoneID
        var binding: GestureBinding.ID
        var single: Match?
        var position: SurfacePoint
        var deadline: TimeInterval
    }

    struct Finger: Sendable {
        var id: Int
        var start: SurfacePoint
        /// Where its slide is measured from: the landing, or the spot where it rested.
        var anchor: SurfacePoint
        var last: SurfacePoint

        init(id: Int, at point: SurfacePoint) {
            self.id = id
            start = point
            anchor = point
            last = point
        }
    }

    /// A contact nobody expected, until it is clear whether it is a finger or a palm.
    struct Stranger: Sendable {
        var id: Int
        var since: TimeInterval
    }

    struct Touch: Sendable {
        var settings = GestureSettings.default
        /// Every zone under the landing point, the winner first.
        var zones: [Zone] = []
        var surface = SurfaceSize.fallback
        var fingers: [Finger] = []
        /// How many fingers the gesture has, including any that have started to lift.
        var count = 1
        /// The most fingers any gesture in these zones uses.
        var mostFingers = 1
        var start = SurfacePoint(x: 0, y: 0)
        var landed = 0.0
        /// The furthest any finger has been from where it landed, in millimetres.
        var farthest = 0.0
        var context: TouchContext?
        var stranger: Stranger?
        var isSecond = false
        var isLifting = false
        /// Rested for the hold time, and a slide from here is a fine one.
        var isArmed = false
        var restedAt = 0.0
        var session: GestureSession?
        var shaper = SlideShaper(response: SlideResponse())
        var heldRaw = 0.0
        var heldTravel = 0.0
        var swiped = 0.0

        init() {}

        init(settings: GestureSettings, zones: [Zone], surface: SurfaceSize, finger: Finger, landed: TimeInterval) {
            self.settings = settings
            self.zones = zones
            self.surface = surface
            fingers = [finger]
            start = finger.start
            self.landed = landed
            for zone in zones { for binding in zone.bindings { mostFingers = max(mostFingers, binding.fingers) } }
        }

        /// When this touch must be decided if no frame decides it first.
        var deadline: TimeInterval {
            if let stranger { return stranger.since + Limit.doubt }
            if isLifting { return landed + settings.tapMaxDuration }
            if isArmed { return restedAt + Limit.longestRest }
            return landed + settings.holdDuration + (farthest > settings.tapMaxTravel ? Limit.hesitation : 0)
        }

        var center: SurfacePoint {
            guard fingers.count > 1 else { return fingers.first?.last ?? start }
            let n = Double(fingers.count)
            return SurfacePoint(x: fingers.reduce(0) { $0 + $1.last.x } / n, y: fingers.reduce(0) { $0 + $1.last.y } / n)
        }

        /// Whether any of these zones has one of these gestures, whatever keys it needs.
        func uses(_ triggers: [GestureTrigger]) -> Bool {
            zones.contains { $0.bindings.contains { $0.fingers == count && triggers.contains($0.trigger) } }
        }

        /// The first zone with one of these gestures for the held keys. Within a zone, the earlier trigger wins.
        func match(_ triggers: [GestureTrigger], _ modifiers: Modifiers) -> Match? {
            for zone in zones {
                for trigger in triggers {
                    if let binding = zone.binding(for: trigger, modifiers: modifiers, fingers: count) { return Match(zone: zone, binding: binding) }
                }
            }
            return nil
        }

        /// Whether several fingers move together rather than pinching, or one moving past another at rest.
        func fingersAgree(_ axis: GestureTrigger.Axis, _ along: Double) -> Bool {
            fingers.count == 1 || fingers.allSatisfy { finger in
                let d = surface.offset(from: finger.anchor, to: finger.last)
                return (axis == .vertical ? -d.dy : d.dx) / along >= 0.4
            }
        }
    }
}

extension GestureSettings {
    /// Values from a file or a slider, forced into a range the engine can work with.
    func repaired() -> GestureSettings {
        func fix(_ value: Double, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            value.isFinite ? min(range.upperBound, max(range.lowerBound, value)) : fallback
        }
        let d = GestureSettings.default
        var s = self
        s.activationDistance = fix(activationDistance, 0.5...20, d.activationDistance)
        s.straightness = fix(straightness, 1...10, d.straightness)
        s.holdDuration = fix(holdDuration, 0.1...3, d.holdDuration)
        // A touch long enough to be a hold is no longer a tap.
        s.tapMaxDuration = min(s.holdDuration, fix(tapMaxDuration, 0.05...1, d.tapMaxDuration))
        s.tapMaxTravel = fix(tapMaxTravel, 0.3...10, d.tapMaxTravel)
        s.doubleTapGap = fix(doubleTapGap, 0.05...1, d.doubleTapGap)
        s.swipeDistance = max(s.activationDistance, fix(swipeDistance, 2...60, d.swipeDistance))
        s.typingGuard = fix(typingGuard, 0...5, d.typingGuard)
        s.cooldown = fix(cooldown, 0...5, d.cooldown)
        // Never so small that a firm fingertip counts as a palm.
        s.palmWidth = fix(palmWidth, 10.5...60, d.palmWidth)
        s.palmLength = fix(palmLength, 15...120, d.palmLength)
        s.fineRatio = fix(fineRatio, 0.02...1, d.fineRatio)
        return s
    }
}

private extension SurfacePoint {
    /// Pulled onto the pad, or nil for a position that is not a number.
    var onSurface: SurfacePoint? {
        guard x.isFinite, y.isFinite else { return nil }
        return SurfacePoint(x: min(1, max(0, x)), y: min(1, max(0, y)))
    }
}

private extension SurfaceSize {
    /// A device that reports no size still gets sensible distances.
    var usable: SurfaceSize { width.isFinite && height.isFinite && width > 0 && height > 0 ? self : .fallback }
}
