import Foundation

/// One composition sample. The lean and ripple share a clock with the band,
/// but the two crests move at independent speeds.
struct SweepSample: Equatable {
    var gather = 0.0, haze = 0.0
    var front = 0.0, ring = 0.0
    var progress = 0.0, strength = 0.0
    func scaled(_ value: Double) -> Self {
        var copy = self
        copy.gather *= value
        copy.haze *= value
        copy.ring *= value
        copy.strength *= value
        return copy
    }
}
private func proportion(_ time: Double, _ duration: Double) -> Double {
    duration > 0 ? clamp(time / duration) : time >= 0 ? 1 : 0
}
private func easing(_ time: Double, _ duration: Double) -> Double {
    smooth(0, 1, proportion(time, duration))
}
private func sweepCrest(_ t: Double, _ peek: Double) -> Double {
    peek + (1 - peek) * (1 - pow(1 - t, 2.4))
}

extension GlassGatherOptions {
    func sample(ms: Double, from: Double = 0) -> SweepSample {
        if ms < attack {
            let t = proportion(ms, attack)
            let value = mix(from, 1, smooth(0, 1, t) * t)
            return .init(gather: value, haze: value)
        }
        let time = ms - attack
        let t = proportion(time, run)
        guard t < 1 else { return .init() }
        let lean = pow(1 - proportion(time, release), 2)
        let ripple = pow(1 - t, 1.2) * easing(time, ramp) * easing(time, ringIn)
        return .init(gather: lean, haze: lean, front: sweepCrest(t, peek), ring: ripple)
    }
}

struct SweepTimeline {
    var settings: SweepOptions
    var initial = SweepSample()
    var fromDrag: Double? {
        didSet {
            guard let fromDrag else { return }
            let k = pow(clamp(fromDrag), max(0.05, settings.dragCurve))
            initial = .init(gather: settings.drag * k, haze: settings.dragHaze * k)
        }
    }
    var whole: Bool { settings.hold >= settings.strike }
    var endOfPull: Double { max(initial.gather, settings.hold) }
    var peak: Double { max(settings.strike, endOfPull) }
    var snapLength: Double { peak > 0 ? max(0, settings.snap * (1 - endOfPull / peak)) : 0 }
    /// Both the asynchronous operation and the minimum gather finish before the beat begins.
    func waitAfterWork(ms: Double) -> Double { max(0, settings.gather - ms) + max(0, settings.beat) }
    func waiting(ms: Double) -> SweepSample {
        let s = settings
        let t = proportion(ms, max(0, s.gather) + max(0, s.beat))
        let k = smooth(0, 1, t)
        let lean = mix(initial.gather, endOfPull, k * t)
        let haze = whole && s.look == .band ? max(initial.haze, clamp(lean)) : initial.haze
        return .init(gather: lean, haze: haze, progress: s.peek * k, strength: (whole ? 1 : 0.55) * k)
    }
    func snapping(ms: Double) -> SweepSample {
        let t = proportion(ms, snapLength)
        let k = smooth(0, 1, t)
        return .init(
            gather: mix(endOfPull, peak, 1 - pow(1 - t, 3)), haze: mix(initial.haze, 1, k),
            progress: settings.peek, strength: max(whole ? 1 : 0.55, k))
    }
    func running(ms: Double) -> SweepSample {
        let s = settings
        let release = pow(1 - proportion(ms, s.look == .wave ? s.letGo : s.release), 2)
        var sample = SweepSample(gather: peak * release, haze: clamp(peak) * release)
        guard s.look == .band else { return sample }
        let t = proportion(ms, s.run)
        let r = proportion(ms, s.rippleRun)
        sample.front = sweepCrest(r, s.rippleSettings.peek)
        sample.ring = s.ripple * pow(1 - r, 1.2) * easing(ms, s.ramp)
        sample.progress = sweepCrest(t, s.peek)
        let wake = s.wake > 0 && s.colors?.isEmpty == false
        sample.strength = wake ? 1 - smooth(0.7, 1, t) : pow(1 - t, 1.2)
        return sample
    }
    var duration: Double { settings.look == .wave ? settings.wave.duration : max(1, settings.run) / 1000 }
    func scale(lean: Double) -> Double {
        1 / (1 + max(0, settings.sink) * max(0, settings.rippleSettings.pull) * max(0, lean - initial.gather))
    }
}
