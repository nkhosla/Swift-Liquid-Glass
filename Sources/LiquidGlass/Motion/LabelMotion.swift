import SwiftUI

/// A configurable CSS timing curve. The x coordinates are clamped to [0, 1].
public struct GlassEase: Equatable, Sendable {
    public var x1, y1, x2, y2: Double
    public init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }
    public func value(at fraction: Double) -> Double { cubicTiming(fraction, x1, y1, x2, y2) }
    public func animation(duration: TimeInterval) -> Animation {
        .timingCurve(clamp(x1), y1, clamp(x2), y2, duration: max(0, duration))
    }
}

/// Animation shared by the icon, word and surrounding padding of a disclosure.
/// Apply the same animation to any additional layout changes around GlassReveal.
public struct GlassRevealStyle: Equatable, Sendable {
    public var duration: TimeInterval
    public var ease: GlassEase
    public var touchHold = 1.2
    public var animation: Animation { ease.animation(duration: duration) }
    public init(duration: TimeInterval = 0.32, ease: GlassEase = .init(0.4, 0, 0.6, 1)) {
        self.duration = duration
        self.ease = ease
    }
}

public struct GlassSwapStyle: Equatable, Sendable {
    public var distance = 4.0
    public var blur = 3.0
    public var duration = 0.38
    public var ease = GlassEase(0.2, 0.8, 0.2, 1)
    public var letterBlur = 10.0
    public var letterDarkness = 1.0
    public var letterDuration = 0.4
    public var letterEase = GlassEase(0, 0, 0.58, 1)
    public var stagger = 0.01
    public var quickDuration = 0.25
    public var quickEase = GlassEase(0.23, 1, 0.32, 1)
    public var reducedDuration = 0.15
    public init() {}
    func animation(quick: Bool, letters: Bool = false, still: Bool = false) -> Animation {
        if still { return .easeOut(duration: max(0, reducedDuration)) }
        if quick { return quickEase.animation(duration: quickDuration) }
        return letters ? letterEase.animation(duration: letterDuration) : ease.animation(duration: duration)
    }
    func timeForLetters(_ count: Int, quick: Bool) -> Double {
        max(0, quick ? quickDuration : letterDuration) + Double(max(0, count - 1)) * max(0, stagger)
    }
}

/// GlassInput and GlassInputError share this tuning. All times are seconds.
public struct GlassInputMotion: Equatable, Sendable {
    public var shakeSteps = [0.0, -2, 2, -2, 2, 0]
    public var shakeAmount = 1.0
    public var shakeDuration = 0.2
    public var shakeEase = GlassEase(0.42, 0, 1, 1)
    public var fromY = 20.0
    public var fromScale = 0.9
    public var fromBlur = 4.0
    public var bounce = 0.2
    public var visualDuration = 0.2
    public var hideAfter = 2.0
    public var leaveY = -20.0
    public var leaveScale = 1.4
    public var leaveBlur = 12.0
    public var leaveDuration = 0.3
    public var leaveEase = GlassEase(0, 0, 0.58, 1)
    public var clearDuration = 0.3
    public var clearDelay = 0.15
    public var clearExit = 0.15
    public var clearScale = 0.4
    public var clearBlur = 6.0
    public init() {}
    public var errorSpring: GlassSpring { GlassSpring(period: max(0.05, visualDuration * 1.2), bounce: bounce) }
    public func shakeOffset(at time: TimeInterval) -> Double {
        let intervals = shakeSteps.count - 1
        guard intervals > 0, time >= 0, time < shakeDuration, shakeDuration.isFinite else { return 0 }
        let position = Double(intervals) * time / shakeDuration
        let index = min(intervals - 1, Int(position))
        return shakeAmount
            * mix(shakeSteps[index], shakeSteps[index + 1], shakeEase.value(at: position - Double(index)))
    }
}
