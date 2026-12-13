import Foundation

/// Spatial settings are points or multiples of one row. Times are in seconds.
public struct GlassDateReelOptions: Equatable, Sendable {
    public var row = 36.0, angle = Double.pi / 9, radius = 3.36, depth = 4.0, fade = 1.5
    public var drag = 42.0, friction = 3.0, wheel = 60.0
    public var spring = GlassSpring(17.5, 1.04), set = GlassSpring(12.75, 1.04), wheelSpring = GlassSpring(52.5, 1.18)
    public var stretchLimit = 3.0, resistance = 0.5, stagger = 0.07, intro = 6.0, revealDuration = 0.36, turn = 0.12
    public var fontSize = 18.0, spacing = 8.0
    public init() {}
    public var height: Double { 2 * radius * row }
}
public let DATE_REEL = GlassDateReelOptions()

/// A gesture that returns to its starting point is still a drag. Use a
/// short trailing window for a flick so a pause cancels momentum.
struct ReelDrag {
    var origin: Double
    private let startY: Double
    private var moved = 0.0
    private var samples: [CGPoint]

    init(origin: Double, y: Double, time: TimeInterval) {
        self.origin = origin
        startY = y
        samples = [CGPoint(x: time, y: y)]
    }
    var isTap: Bool { moved < 4 }

    mutating func sample(y: Double, time: TimeInterval) {
        moved = max(moved, abs(y - startY))
        samples.append(CGPoint(x: time, y: y))
        if samples.count > 8 { samples.removeFirst() }
    }
    func velocity(at now: TimeInterval, row: Double) -> Double {
        guard let first = samples.first(where: { now - $0.x < 0.06 }),
            let last = samples.last, last.x - first.x > 0.004
        else { return 0 }
        return -(last.y - first.y) / max(1, row) / (last.x - first.x)
    }
}

struct ReelSpec: Identifiable, Equatable {
    enum Segment: String, Hashable { case year, month, day, hour, minute, dayPeriod }
    let id: Segment
    let minimum: Int, count: Int
    var step = 1, cyclic = true
    var names: [String] = []
    var maximum: Int { minimum + (count - 1) * step }
    func index(_ value: Int) -> Int { Int(floor(Double(value - minimum) / Double(step) + 0.5)) }
    func bound(_ index: Int) -> Int {
        cyclic ? (index % count + count) % count : min(count - 1, max(0, index))
    }
    func value(at index: Int) -> Int { minimum + bound(index) * step }
    func label(_ value: Int) -> String {
        if names.indices.contains(value - minimum) { return names[value - minimum] }
        if id == .minute || (id == .hour && minimum == 0) { return String(format: "%02d", value) }
        return String(value)
    }
    var samples: [String] { names.isEmpty ? [label(minimum), label(maximum)] : names }
    func nearest(_ value: Int, to current: Double) -> Double {
        let want = bound(index(value))
        guard cyclic else { return Double(want) }
        let from = Int(current.rounded())
        var delta = bound(want - bound(from))
        if delta > count / 2 { delta -= count }
        return Double(from + delta)
    }
}

struct ReelMotion {
    enum Kind: Equatable { case rest, drag, glide, spring, wheel }
    var state = GlassSpringState(0)
    var target = 0.0
    var kind = Kind.rest
    var commit = false
    var wait = 0.0, rate = 3.0, wheelIdle = 0.0
    var pace = DATE_REEL.spring
    var position: Double { state.x }
    mutating func start(at value: Int, spec: ReelSpec, order: Int, options o: GlassDateReelOptions, intro: Bool) {
        target = Double(spec.bound(spec.index(value)))
        var from = target
        if intro {
            from -= o.intro + Double(order)
            if !spec.cyclic && from < 0 {
                let other = target + o.intro + Double(order)
                from = other < Double(spec.count) ? other : target == 0 ? min(1, Double(spec.count - 1)) : 0
            }
        }
        kind = intro ? .glide : .rest
        commit = false
        state = GlassSpringState(from)
        rate = o.friction
        wait = intro ? Double(order) * o.stagger + o.turn : 0
    }
    mutating func settle(_ to: Double, commit: Bool, wait: Double = 0, pace: GlassSpring) {
        target = to
        self.pace = pace
        self.commit = commit
        self.wait = wait
        kind = .spring
    }
    func land(_ point: Double, spec: ReelSpec) -> Double {
        spec.cyclic ? floor(point + 0.5) : clamp(floor(point + 0.5), 0, Double(spec.count - 1))
    }
    mutating func drag(_ raw: Double, spec: ReelSpec, options o: GlassDateReelOptions) {
        kind = .drag
        commit = false
        wait = 0
        let end = Double(spec.count - 1)
        if spec.cyclic || (0...end).contains(raw) {
            state.x = raw
        } else {
            let edge = raw < 0 ? 0 : end
            state.x = edge + glassRubberBand(raw - edge, limit: o.stretchLimit, resistance: o.resistance)
        }
    }
    mutating func release(velocity: Double, spec: ReelSpec, options o: GlassDateReelOptions) {
        state.velocity = velocity
        let outside = !spec.cyclic && (position < 0 || position > Double(spec.count - 1))
        if !outside && abs(velocity) > 0.5 {
            let to = land(position + velocity / max(0.01, o.friction), spec: spec)
            let speed = velocity / (to - position)
            if speed > 1 && speed < 8 {
                target = to
                rate = speed
                kind = .glide
                commit = true
                wait = 0
            } else {
                settle(to, commit: true, pace: o.spring)
            }
        } else {
            settle(land(position, spec: spec), commit: true, pace: o.spring)
        }
    }
    mutating func wheel(_ delta: Double, spec: ReelSpec, options o: GlassDateReelOptions) {
        if kind != .wheel { target = position }
        kind = .wheel
        wait = 0
        commit = true
        wheelIdle = 0
        pace = o.wheelSpring
        target += delta / max(1, o.wheel)
        if !spec.cyclic { target = clamp(target, 0, Double(spec.count - 1)) }
    }
    mutating func step(dt: Double, spec: ReelSpec, still: Bool) -> Bool {
        guard kind != .rest, kind != .drag else { return false }
        // The introductory fade still staggers the columns with reduced
        // motion. Each column then snaps directly to its final row.
        if wait > 0 && (!still || (kind == .glide && !commit)) {
            wait -= dt
            return true
        }
        if kind == .wheel {
            wheelIdle += dt
            if still || wheelIdle > 0.15 { target = land(target, spec: spec) }
        }
        if !still {
            if kind == .glide {
                let left = (target - position) * exp(-max(0.01, rate) * dt)
                state.x = target - left
                state.velocity = rate * left
                if abs(left) >= 0.002 { return true }
            } else {
                let moving = state.step(to: target, spring: pace, dt: dt)
                if moving || (kind == .wheel && wheelIdle <= 0.15) { return true }
            }
        }
        kind = .rest
        target = Double(spec.bound(Int(target.rounded())))
        state = GlassSpringState(target)
        return false
    }
}
