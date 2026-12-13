import SwiftUI

@inline(__always) func clamp(_ x: Double, _ low: Double = 0, _ high: Double = 1) -> Double { max(low, min(high, x)) }
@inline(__always) func mix(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
    if a == b { return x < a ? 0 : 1 }
    let t = clamp((x - a) / (b - a))
    return t * t * (3 - 2 * t)
}
/// Scroll view bounds are expressed in the local coordinate space.
/// Standard stacks can mount children long before the user sees them.
func glassVisibleShare(size: CGSize, viewport: CGRect?) -> Double {
    guard size.width > 0, size.height > 0 else { return 0 }
    guard let viewport else { return 1 }
    let visible = CGRect(origin: .zero, size: size).intersection(viewport)
    guard !visible.isNull else { return 0 }
    return clamp((visible.width / size.width) * (visible.height / size.height))
}
extension GeometryProxy {
    var glassVisibleShare: Double {
        LiquidGlass.glassVisibleShare(size: size, viewport: bounds(of: .scrollView))
    }
}

public func glassRubberBand(_ offset: Double, limit: Double, resistance: Double = 0.55) -> Double {
    guard limit > 0 else { return 0 }
    return (offset < 0 ? -1 : 1) * limit * (1 - 1 / (abs(offset) * resistance / limit + 1))
}

/// Mass, tension and damping in the same units as the search and toast labs.
public struct GlassSpringParameters: Equatable, Sendable {
    public var mass, stiffness, damping: Double
    public init(mass: Double, stiffness: Double, damping: Double) {
        self.mass = mass
        self.stiffness = stiffness
        self.damping = damping
    }
    public var spring: GlassSpring {
        let m = max(0.05, mass), k = max(1, stiffness)
        return GlassSpring(sqrt(k / m), max(0.05, damping) / (2 * sqrt(k * m)))
    }
    public var animation: Animation {
        .interpolatingSpring(mass: max(0.05, mass), stiffness: max(1, stiffness), damping: max(0.05, damping))
    }
}

public struct GlassSpring: Equatable, Sendable {
    public var omega: Double
    public var zeta: Double
    public init(_ omega: Double, _ zeta: Double) {
        self.omega = max(0.01, omega)
        self.zeta = max(0, zeta)
    }
    public init(period: Double, bounce: Double) {
        self.init(2 * .pi / max(period, 0.05), 1 - clamp(bounce, 0, 0.95))
    }
    public static let press = Self(16, 0.6), hoverX = Self(17, 0.42), hoverY = Self(12, 0.34)
    public static let dropletOut = Self(5, 0.72), dropletIn = Self(13, 0.7)
    public static let budBody = Self(9, 0.6), budOut = Self(10.8, 0.75), budIn = Self(31.46, 1)
    public static let slide = Self(14, 0.75), drag = Self(40, 0.999)
    public var animation: Animation {
        .interpolatingSpring(mass: 1, stiffness: omega * omega, damping: 2 * omega * zeta, initialVelocity: 0)
    }
    public func response(at seconds: Double, velocity: Double = 0) -> Double {
        var state = GlassSpringState(0, velocity: velocity)
        state.step(to: 1, spring: self, dt: max(0, seconds))
        return state.x
    }
}

/// Closed-form solution of the original damped oscillator, independent of refresh rate.
public struct GlassSpringState: Equatable, Sendable {
    public var x, velocity: Double
    public init(_ value: Double, velocity: Double = 0) {
        x = value
        self.velocity = velocity
    }
    @discardableResult public mutating func step(to target: Double, spring: GlassSpring, dt: Double) -> Bool {
        let w = max(0.01, spring.omega), z = max(0, spring.zeta), d = x - target
        if z > 0.9995 {
            let b = velocity + w * d, e = exp(-w * dt)
            x = target + (d + b * dt) * e
            velocity = (velocity - w * b * dt) * e
        } else {
            let wd = w * sqrt(1 - z * z), b = (velocity + z * w * d) / wd, e = exp(-z * w * dt)
            let co = cos(wd * dt), si = sin(wd * dt), dx = (d * co + b * si) * e
            x = target + dx
            velocity = e * wd * (b * co - d * si) - z * w * dx
        }
        let scale = max(1, abs(target))
        if abs(x - target) < 0.0005 * scale && abs(velocity) < 0.005 * scale {
            x = target
            velocity = 0
            return false
        }
        return true
    }
}

public enum GlassTempo: String, Sendable, CaseIterable {
    case `default`, quick
}
@MainActor @Observable final class GlassDefaults {
    static let shared = GlassDefaults()
    var tempo: GlassTempo = .default
}
@MainActor public func setGlassTempo(_ tempo: GlassTempo) { GlassDefaults.shared.tempo = tempo }
@MainActor public func glassTempo() -> GlassTempo { GlassDefaults.shared.tempo }
private enum TempoKey: EnvironmentKey { static let defaultValue: GlassTempo? = nil }
public extension EnvironmentValues {
    /// Optional subtree override. Fall back to glassTempo() for the app-wide setting.
    var glassTempo: GlassTempo? {
        get { self[TempoKey.self] }
        set { self[TempoKey.self] = newValue }
    }
}
public extension View {
    func glassTempo(_ tempo: GlassTempo) -> some View { environment(\.glassTempo, tempo) }
}

struct AnimatedValue<Content: View>: View, Animatable {
    nonisolated var value: Double
    let content: (Double) -> Content
    init(_ value: Double, @ViewBuilder content: @escaping (Double) -> Content) {
        self.value = value
        self.content = content
    }
    nonisolated var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    var body: some View { content(value) }
}

/// Preserve elapsed time across changes to a gesture's target.
struct GlassFrameClock {
    static let initial: TimeInterval = 1 / 60
    static let limit: TimeInterval = 1 / 30
    private var last: TimeInterval?
    mutating func tick(_ now: TimeInterval = CACurrentMediaTime()) -> Double {
        defer { last = now }
        guard let last, now - last < 0.2 else { return Self.initial }
        return clamp(now - last, 0, Self.limit)
    }
    // A retargeted gesture starts a new task. Carry its clock across that
    // restart, then use the display driver's increments until the next one.
    mutating func tick(age: TimeInterval, step: TimeInterval) -> Double {
        if age == 0 { return tick() }
        last = CACurrentMediaTime()
        return step
    }

    static func advance(
        age: TimeInterval, interval: TimeInterval,
        update: (TimeInterval, TimeInterval) -> Bool
    ) -> Bool {
        guard interval > 0 else { return true }
        // A busy display can skip frames. Simulate at most three missed
        // steps, each no larger than the engine's 1/30-second limit. Don't
        // advance the entire spring by the time an app spent suspended.
        let duration = interval >= 0.2 ? initial : min(3 * limit, interval)
        let steps = max(1, Int(ceil(duration / limit)))
        let dt = duration / Double(steps)
        for remaining in (0..<steps).reversed() {
            if !update(age - Double(remaining) * dt, dt) { return false }
        }
        return true
    }
    mutating func reset() { last = nil }
}

@MainActor func animateFrames(_ update: @MainActor (TimeInterval, TimeInterval) -> Bool) async {
    let start = CACurrentMediaTime()
    var last = start
    // On wake the original engine immediately advances a 60 Hz step.
    guard !Task.isCancelled, update(0, GlassFrameClock.initial) else { return }
    while let now = await GlassDisplayClock.shared.next(), !Task.isCancelled {
        guard GlassFrameClock.advance(age: now - start, interval: now - last, update: update) else { return }
        last = now
    }
}

private enum ReducedMotionKey: EnvironmentKey { static let defaultValue = false }
public extension EnvironmentValues {
    var glassReducedMotion: Bool {
        get { accessibilityReduceMotion || self[ReducedMotionKey.self] }
        set { self[ReducedMotionKey.self] = newValue }
    }
}
public extension View {
    /// Opt a subtree into reduced motion. The system preference always takes priority.
    func glassReduceMotion(_ reduced: Bool = true) -> some View {
        environment(\.glassReducedMotion, reduced)
    }
}
