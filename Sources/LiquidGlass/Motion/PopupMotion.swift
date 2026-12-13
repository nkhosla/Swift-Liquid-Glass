import Foundation

/// Driven in seconds, with the stretch and hard-close paths replaying the
/// opening samples in reverse. This preserves interrupted reversals and the
/// timing of the bridge breaking apart and rejoining.
struct PopupMotion {
    var open = GlassSpringState(0), cross = GlassSpringState(0), calm = GlassSpringState(0), drop = GlassSpringState(0)
    var edgeA = GlassSpringState(0), edgeX = GlassSpringState(0), sizeA = GlassSpringState(0),
        sizeX = GlassSpringState(0)
    var bridge = GlassSpringState(0), recoil = GlassSpringState(0)
    var out = 0.0, reveal = 0.0, time = 0.0
    var isOpening = false
    private(set) var rebounding = false
    private var previousShine = 0.0
    var shine = GlassSpringState(0), spread = GlassSpringState(0)
    var chosen: CGPoint?
    var chosenAt = 0.0
    mutating func select(at point: CGPoint) {
        chosen = point
        chosenAt = time
        previousShine = max(0, shine.x)
        if shine.x < 0.08 { spread = .init(0) }
    }
    private var snapped = false, joined = false, pushed = false
    private var rewind: Double?
    private struct Sample {
        var t, open, cross, calm, drop, bridge, recoil, reveal: Double
        var snapped: Bool
    }
    private var samples = [Sample]()

    mutating func begin(_ showing: Bool, kind: GlassPopupOpening, tuning: GlassTuning = .init(), count: Int = 8) {
        time = 0
        isOpening = showing
        rebounding = false
        if showing {
            chosen = nil
            previousShine = max(0, shine.x)
        } else {
            chosenAt = 0
        }
        if showing {
            if let rewind {
                samples.removeAll { $0.t > rewind }
                time = rewind
                self.rewind = nil
            } else {
                samples.removeAll(keepingCapacity: true)
                if kind == .morph {
                    if open.x > 0.02 {
                        time = max(tuning.morph.openDelay, tuning.morph.dropDelay)
                    } else {
                        recoil.velocity += tuning.morph.kick / max(0.1, tuning.morph.weight)
                    }
                }
            }
        } else if samples.count > 1 && (kind == .stretch || (kind == .morph && tuning.morph.closeSoft <= 0.5)) {
            let shown = Double(count) * tuning.stretch.itemsGap + tuning.stretch.itemsFade
            func rested(_ s: Sample) -> Bool {
                if kind == .stretch { return s.open >= 0.995 && s.bridge <= 0.02 && s.reveal >= shown }
                return abs(s.open - 1) < 0.012 && abs(s.cross - 1) < 0.012 && s.calm > 0.95 && abs(s.recoil) < 0.01
                    && s.drop > 0.995
            }
            var i = samples.count - 1
            while i > 0 && rested(samples[i]) { i -= 1 }
            rewind = samples[min(i + 1, samples.count - 1)].t
        }
    }

    /// A hard morph throws its trigger as soon as the panel has returned.
    /// No overlay stays mounted while this last spring is in flight.
    private mutating func land(_ kind: GlassPopupOpening, _ m: GlassTuning.Morph, from: Double) -> Bool {
        self = Self()
        guard kind == .morph, m.closeSoft <= 0.5 else { return false }
        recoil.velocity = (from < -4 ? 1 : -1) * m.kick * m.closeKick / max(0.1, m.weight)
        rebounding = recoil.velocity != 0
        return rebounding
    }
    private mutating func reverse(_ tick: Double, kind: GlassPopupOpening, tuning: GlassTuning, from: Double) -> Bool {
        let speed =
            kind == .stretch ? tuning.stretch.closeSpeed / max(tuning.stretch.openSpeed, 0.1) : tuning.morph.closePace
        let neck = kind == .stretch && open.x > 0.97 ? max(0.01, tuning.stretch.closeNeckPace) : 1
        let at = (rewind ?? 0) - tick * max(speed, 0.01) * neck
        guard at > 0, samples.count > 1 else { return land(kind, tuning.morph, from: from) }
        rewind = at
        var i = samples.count - 2
        while i > 0 && samples[i].t > at { i -= 1 }
        let a = samples[i], b = samples[i + 1]
        let t = clamp((at - a.t) / max(0.0001, b.t - a.t))
        open = .init(mix(a.open, b.open, t))
        cross = .init(mix(a.cross, b.cross, t))
        calm = .init(mix(a.calm, b.calm, t))
        drop = .init(mix(a.drop, b.drop, t))
        bridge = .init(mix(a.bridge, b.bridge, t))
        recoil = .init(mix(a.recoil, b.recoil, t))
        snapped = a.snapped
        reveal = mix(a.reveal, b.reveal, t)
        out =
            kind == .morph
            ? smooth(0, max(0.01, tuning.morph.contentFade), clamp(calm.x))
            : max(0, out - tick / max(0.01, tuning.stretch.closeFade))
        return true
    }

    mutating func step(
        _ showing: Bool, kind: GlassPopupOpening, quick: Bool, still: Bool, dt: Double,
        tuning: GlassTuning = .init(), anchor: CGRect = .zero, panel: CGRect = .zero, count: Int = 8
    ) -> Bool {
        let q = tuning.quick, m = tuning.morph, g = tuning.stretch, n = tuning.menu
        let pace: Double
        switch kind {
        case .stretch: pace = showing ? q.stretchOpen : q.stretchClose
        case .morph: pace = showing ? q.morphOpen : q.morphClose
        case .grow: pace = 1
        }
        let tick = dt * max(0.01, tuning.popupRate) * (quick ? max(0.01, pace) : 1)
        let from = panel.midY - anchor.midY
        if rebounding && !showing {
            let swing = GlassSpring(m.swingSpeed / sqrt(max(m.weight, 0.1)), min(m.swingDamping, 0.999))
            if still || !recoil.step(to: 0, spring: swing, dt: tick)
                || (abs(recoil.x) < 0.006 && abs(recoil.velocity) < 0.02)
            {
                self = Self()
                return false
            }
            return true
        }
        let start = time
        time += tick
        if !still && !showing && kind == .morph && start < m.closeDelay { return true }
        let gLight = tuning.glow.resolved(for: anchor.size, morphing: kind == .morph)
        let pressed = chosen == nil ? (showing && open.x < gLight.coverUntil) : time - chosenAt < gLight.hold
        let level = previousShine + (chosen == nil ? 1.0 : gLight.select)
        let flash = shine.step(
            to: pressed ? min(level, gLight.stack) : 0,
            spring: .init(pressed ? gLight.riseSpeed : (showing ? gLight.coverFadeSpeed : gLight.fadeSpeed), 1),
            dt: tick)
        spread.step(to: pressed || shine.x > 0.004 ? 1 : 0, spring: .init(gLight.spreadSpeed, 1), dt: tick)
        if !still && !showing && rewind != nil { return reverse(tick, kind: kind, tuning: tuning, from: from) }
        let goal = showing ? 1.0 : 0
        var active = flash || pressed
        func advance(_ v: inout GlassSpringState, _ to: Double, _ spring: GlassSpring) {
            if still { v = GlassSpringState(to) } else if v.step(to: to, spring: spring, dt: tick) { active = true }
        }
        let before = out
        switch kind {
        case .grow:
            let period = showing ? (quick ? q.menuOpen : n.open) : (quick ? q.menuClose : n.close)
            let main = GlassSpring(period: period, bounce: showing ? n.openBounce : n.closeBounce)
            let speed = quick ? q.menuOpen / max(n.open, 0.05) : 1
            func spring(_ t: Double, _ bounce: Double) -> GlassSpring {
                showing ? .init(period: t * speed, bounce: bounce) : main
            }
            advance(&open, goal, main)
            advance(&edgeA, goal, spring(n.reach, n.reachBounce))
            advance(&sizeA, goal, spring(n.size, n.sizeBounce))
            advance(&edgeX, goal, spring(n.reachAcross, n.reachAcrossBounce))
            advance(&sizeX, goal, spring(n.sizeAcross, n.sizeAcrossBounce))
            out = smooth(n.contentFrom, max(n.contentTo, n.contentFrom + 0.01), clamp(open.x))
            if !showing { out = min(out, max(0, before - tick / max(n.closeFade, 0.01))) }
        case .morph:
            let back = GlassSpring(m.closeSoft > 0.5 ? m.closeSpeed : 1.5 * m.openSpeed, 1)
            advance(
                &recoil, 0, showing ? .init(m.swingSpeed / sqrt(max(m.weight, 0.1)), min(m.swingDamping, 0.999)) : back)
            if still || !showing || start >= m.openDelay {
                advance(&open, goal, showing ? .init(m.openSpeed, m.openDamping) : back)
                advance(&cross, goal, showing ? .init(m.crossSpeed, m.crossDamping) : back)
                advance(&calm, goal, showing ? .init(m.calmSpeed, 1) : back)
            } else {
                active = true
            }
            if still || !showing || time >= m.dropDelay {
                advance(&drop, goal, showing ? .init(m.dropSpeed, m.dropDamping) : back)
            } else {
                active = true
            }
            out = smooth(0, max(m.contentFade, 0.01), clamp(calm.x))
            if !showing && m.closeSoft > 0.5 {
                let fade = m.closeLabel > 0 ? closeLabelFade(m) : max(0, before - tick / max(m.closeFade, 0.01))
                out = min(out, fade)
            }
        case .stretch:
            advance(&open, goal, showing ? .init(g.openSpeed, g.openDamping) : .init(g.closeSpeed, 0.7))
            let attached = showing && open.x < g.detachAt
            advance(
                &bridge, attached ? 1 : 0, attached || !showing ? .init(28, 1) : .init(snapped ? 16 : g.snapSpeed, 1))
            let kick = g.kick / max(0.1, g.weight)
            let together = panel.isEmpty ? attached : geometry(anchor, panel, .init(), tuning: tuning).joined
            if showing && !pushed && open.x > 0.02 {
                pushed = true
                recoil.velocity += kick * 0.5
            }
            if joined && !together && showing && !snapped {
                snapped = true
                recoil.velocity += kick
            }
            joined = together
            advance(&recoil, 0, .init(g.recoilSpeed / sqrt(max(g.weight, 0.1)), min(0.999, g.recoilDamping)))
            if showing {
                out = 1
                if open.x > min(g.itemsAt, 0.999) { reveal = min(99, reveal + tick) }
                if reveal < Double(count) * g.itemsGap + g.itemsFade { active = true }
            } else {
                out = max(0, before - tick / max(0.01, g.closeFade))
            }
        }
        if abs(recoil.x) < 0.006 && abs(recoil.velocity) < 0.02 { recoil = .init(0) }
        if still {
            out = goal
            reveal = 99 * goal
            bridge = .init(0)
            recoil = .init(0)
            return false
        }
        if !showing
            && (kind == .grow ? (open.x <= 0.012 && abs(open.velocity) <= 0.15) : max(open.x, cross.x, calm.x) < 0.004)
        {
            return land(kind, m, from: from)
        }
        if showing && active && kind != .grow && samples.count < 1500 {
            samples.append(
                Sample(
                    t: time, open: open.x, cross: cross.x, calm: calm.x, drop: drop.x, bridge: bridge.x,
                    recoil: recoil.x, reveal: reveal, snapped: snapped))
        }
        return active
    }
}
