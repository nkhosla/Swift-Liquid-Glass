import Foundation

/// Timing and size of a chain of up to four droplets. Durations are seconds.
public struct GlassBudOptions: Equatable, Sendable {
    public var wait = 0.117, lead = 0.05, stagger = 0.02, from = 0.5
    public var seed = 0.35, grown = 0.55, grownStep = 0.05, overshoot = 0.06, softness = 0.26
    public var body = GlassSpring.budBody, out = GlassSpring.budOut, merge = GlassSpring.budIn
    public init() {}
}
public struct GlassBudMotion: Equatable, Sendable {
    public var options = GlassBudOptions()
    public private(set) var body = GlassSpringState(0)
    public private(set) var buds = [GlassSpringState](repeating: GlassSpringState(0), count: 4)
    public private(set) var closing = 1.0
    private var clock = 0.0
    public init(options: GlassBudOptions = .init()) { self.options = options }
    public mutating func settle(apart: Bool) {
        clock = apart ? .infinity : 0
        body = GlassSpringState(apart ? 1 : 0)
        buds = Array(repeating: body, count: 4)
        closing = apart ? 0 : 1
    }
    @discardableResult public mutating func advance(apart: Bool, count: Int, dt: Double) -> Bool {
        clock = apart ? clock + dt : 0
        var moving = body.step(to: apart ? 1 : 0, spring: apart ? options.body : options.merge, dt: dt)
        for i in buds.indices {
            let active = apart && i < count
            let out = active && clock >= options.wait + (i == 0 ? 0 : options.lead + Double(i - 1) * options.stagger)
            if buds[i].step(to: out ? 1 : 0, spring: out ? options.out : options.merge, dt: dt) || (active && !out) {
                moving = true
            }
        }
        closing = clamp(closing + (apart ? -1 : 1) * dt * 12)
        return moving
    }
    public func shape(index: Int, first: Double, target: GlassDrop, height: Double) -> GlassDrop {
        guard buds.indices.contains(index) else { return .init(x: 0, radius: 0) }
        let t = min(buds[index].x, 1 + options.overshoot)
        let size = mix(options.seed, 1, smooth(0, min(1, options.grown + Double(index) * options.grownStep), t))
        let x = mix(mix(first, target.x, clamp(options.from)), target.x, t)
        let soft = height * options.softness * smooth(0, 0.15, t) * (1 - smooth(0.8, 1, t))
        return GlassDrop(
            x: x, y: target.y, radius: t <= 0.001 ? 0 : target.radius * size, softness: soft * (1 - 0.6 * closing))
    }
}
