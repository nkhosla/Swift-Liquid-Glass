import Foundation

struct GlassInteraction: Equatable {
    var down = false
    var hovering = false
    var location: CGPoint?
    var drag = CGSize.zero
    var pulse = 0
}

/// All springs advance in the same point space. The foreground rides the
/// moving host, and the optical field expands independently at the rim.
struct GlassMotionState: Equatable {
    var x = GlassSpringState(0), y = GlassSpringState(0), press = GlassSpringState(0)
    var scale = GlassSpringState(1), drop = GlassSpringState(0), light = GlassSpringState(0)
    var dx = GlassSpringState(0), dy = GlassSpringState(0)
    var glow = GlassSpringState(0), spread = GlassSpringState(0)
    var stretch = CGSize(width: 1, height: 1)
    var closing = 1.0, settle = 0.0, nod = 0.0, level = 0.0, hold = 0.0
    var bend = 0.0, bendFrom = 0.0
    var spot = CGPoint.zero
    var drift = CGSize.zero
    var previous: CGPoint?
    var wasDown = false
    var lastPulse = 0
    var lastDrop = GlassDroplet.none
    var transform = CGSize(width: 1, height: 1)

    mutating func step(
        _ dt: Double, input: GlassInteraction, box: CGRect, droplet: GlassDroplet, swell: Bool, pull: Bool,
        pulseHold: Double?, settings: GlassTuning, brief: Bool = false, selection: Bool = false
    ) -> Bool {
        let size = box.size
        let w = max(1, size.width), h = max(1, size.height), dim = max(w, h)
        let g = settings.glow.resolved(for: size, brief: brief, choice: selection)
        let b = settings.swell, s = settings.springs, l = settings.light
        let tapped = input.down && !wasDown
        let pulsed = input.pulse != lastPulse
        let kicked = lastDrop != droplet && lastDrop != .none
        if tapped || pulsed {
            if glow.x < 0.08 { spread = GlassSpringState(0) }
            let point = input.location ?? .init(x: w / 2, y: h / 2)
            spot = CGPoint(x: clamp(point.x, 0, w) - w / 2, y: clamp(point.y, 0, h) - h / 2)
            if swell || selection || pulsed {
                level = min(max(0, glow.x) + (selection ? g.select : 1), g.stack)
                hold = g.hold
            } else {
                level = 0
                hold = 0
            }
        }
        if swell && (pulsed || kicked) {
            if input.hovering {
                x.velocity += b.kickX
                y.velocity += b.kickY
            }
            if pulsed { settle = max(0, pulseHold ?? b.pulse) } else if !input.hovering { nod = b.pulse }
        }
        lastPulse = input.pulse
        wasDown = input.down
        lastDrop = droplet
        let greeting = settle > 0
        let hover = swell && (input.hovering || greeting || nod > 0)
        let down = swell && (input.down || greeting)
        let apart = droplet == .apart && !input.down
        settle = max(0, settle - dt)
        nod = max(0, nod - dt)
        var moving = false
        func advance(_ state: inout GlassSpringState, _ target: Double, _ spring: GlassSpring) {
            if state.step(to: target, spring: spring, dt: dt) { moving = true }
        }
        let maximum = 1 + 2 * b.maxGrow / w
        advance(&x, hover ? 1 : 0, s.hoverX)
        advance(&y, hover ? 1 : 0, s.hoverY)
        advance(&press, down ? 1 : 0, s.press)
        advance(&scale, min(maximum, down ? b.pressScale : hover ? b.hoverScale : 1), s.press)
        advance(&drop, apart ? 1 : 0, apart ? s.dropletOut : s.dropletIn)
        closing = clamp(closing + (apart ? -1 : 1) * dt * 12)
        bend = clamp(mix(bend, greeting ? 1 : 0, min(1, dt * (greeting ? 30 : 5))))
        if !greeting && bend < 0.004 { bend = 0 }
        bendFrom = clamp(mix(bendFrom, hover ? 1 : 0, min(1, dt * (hover ? 4 : 12))))
        advance(
            &light, l.on && input.down ? l.press : 0,
            GlassSpring(
                2 * .pi / max(0.01, input.down ? l.rise : l.fade), input.down ? clamp(1 - l.riseBounce, 0.05, 1) : 1))
        let lit = hold > 0 || (input.down && (swell || selection))
        hold = max(0, hold - dt)
        advance(&glow, lit ? level : 0, .init(lit ? g.riseSpeed : g.fadeSpeed, 1))
        if lit || glow.x > 0.004 { advance(&spread, 1, .init(g.spreadSpeed, 1)) }
        stepPull(
            dt, input: input, box: box, active: pull && swell && input.down, tune: settings.pull, dim: dim,
            moving: &moving)
        let by = bend * b.hoverGrow
        transform = CGSize(
            width: scale.x * stretch.width * (1 + by * (x.x - bendFrom) * h / w),
            height: scale.x * stretch.height * (1 + by * (y.x - bendFrom)))
        return moving || greeting || nod > 0 || hold > 0 || bend > 0
    }

    private mutating func stepPull(
        _ dt: Double, input: GlassInteraction, box: CGRect, active: Bool, tune p: GlassTuning.Pull, dim: Double,
        moving: inout Bool
    ) {
        let small = dim <= p.smallUntil
        let w = max(box.width, 1), h = max(box.height, 1)
        let held = active && p.on
        var tx = 0.0, ty = 0.0
        if held {
            let limit = small ? p.smallReach + p.smallReachPerPx * dim : min(p.reachMax, p.reach + p.reachPerPx * dim)
            let origin = input.location ?? CGPoint(x: w / 2, y: h / 2)
            let now = CGPoint(x: origin.x + input.drag.width, y: origin.y + input.drag.height)
            tx = glassRubberBand(
                small ? input.drag.width : now.x - clamp(now.x, 0, w), limit: limit, resistance: p.resistance)
            ty = glassRubberBand(
                small ? input.drag.height : now.y - clamp(now.y, 0, h), limit: limit, resistance: p.resistance)
            if dt > 0, let previous {
                drift.width = mix(drift.width, (box.midX - previous.x) / dt, min(1, dt * p.driftIn))
                drift.height = mix(drift.height, (box.midY - previous.y) / dt, min(1, dt * p.driftIn))
            }
            previous = CGPoint(x: box.midX, y: box.midY)
        } else {
            previous = nil
            let decay = exp(-dt * max(0, p.driftOut))
            drift.width = abs(drift.width) < 1 ? 0 : drift.width * decay
            drift.height = abs(drift.height) < 1 ? 0 : drift.height * decay
        }
        let period = held ? p.follow + dim * p.followPerPx : p.release
        let spring = GlassSpring(2 * .pi / max(0.01, period), held ? 1 : 1 - p.releaseBounce)
        let mx = dx.step(to: tx, spring: spring, dt: dt), my = dy.step(to: ty, spring: spring, dt: dt)
        func along(_ d: GlassSpringState, _ length: Double, _ velocity: Double) -> Double {
            let k =
                p.stretch * abs(d.x) / length + p.stretchPerSpeed * abs(d.velocity) + p.stretchPerDrift * abs(velocity)
            return max(0, min(small ? p.smallStretchMax : p.stretchMax, k))
        }
        let kx = along(dx, w, drift.width), ky = along(dy, h, drift.height)
        stretch = CGSize(width: (1 + kx) / sqrt(1 + ky), height: (1 + ky) / sqrt(1 + kx))
        moving = moving || mx || my || held || (drift != .zero && p.driftOut > 0)
    }
}
