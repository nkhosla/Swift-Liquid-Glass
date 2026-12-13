import SwiftUI

/// The engine quantizes to a half degree. Store the quantized aim rather
/// than the window point in a frame so distant motion can reuse its image.
struct GlassCursorAim: Equatable {
    let radians: Double
    let amount: Double

    init(direction: CGPoint, amount: Double = 1, previous: Double? = nil) {
        self.amount = clamp(amount)
        if amount > 0, hypot(direction.x, direction.y) > 0.5 {
            let halfDegrees = floor(atan2(direction.y, direction.x) * (360 / Double.pi) + 0.5)
            radians = halfDegrees * Double.pi / 360
        } else {
            radians = previous ?? -Double.pi / 2
        }
    }
    var vector: V4 { vec(cos(radians), sin(radians)) }
}

/// Rims share one window-relative light. Hover, press and drag ownership are
/// independent. Retain the final direction while fading on pointer exit.
@MainActor @Observable final class GlassCursor {
    private(set) var active = false
    private(set) var point = CGPoint.zero
    private(set) var amount = 0.0

    func move(_ position: CGPoint?) {
        if let position, position != point { point = position }
        if active != (position != nil) { active = position != nil }
    }

    static func advance(_ value: Double, to target: Double, dt: Double) -> Double {
        let next = mix(value, target, min(1, dt * 6))
        return abs(next - target) < 0.002 ? target : next
    }

    @discardableResult
    func step(_ dt: Double) -> Bool {
        let target = active ? 1.0 : 0
        let next = Self.advance(amount, to: target, dt: dt)
        if next != amount { amount = next }
        return next != target
    }

    func aim(at center: CGPoint, control: Bool = false, reduced: Bool = false) -> GlassCursorAim? {
        // The original control runtime snaps to the current pointer when
        // motion is reduced. The surface runtime switches cursor light off.
        let strength = reduced ? (control && active ? 1.0 : 0) : amount
        guard strength > 0 else { return nil }
        return .init(direction: CGPoint(x: point.x - center.x, y: point.y - center.y), amount: strength)
    }
}

private enum GlassCursorKey: EnvironmentKey { static let defaultValue: GlassCursor? = nil }
extension EnvironmentValues {
    var glassCursor: GlassCursor? {
        get { self[GlassCursorKey.self] }
        set { self[GlassCursorKey.self] = newValue }
    }
}

extension GlassFrame {
    @MainActor func lit(by cursor: GlassCursor?, origin: CGPoint = .zero, reduced: Bool) -> Self {
        var f = self
        guard !reduced, optics.cursorLight != false else {
            f.pointer = nil
            f.cursorAim = nil
            return f
        }
        let center = CGPoint(x: origin.x + box.midX, y: origin.y + box.midY)
        f.cursorAim = cursor?.aim(at: center)
        return f
    }
}
