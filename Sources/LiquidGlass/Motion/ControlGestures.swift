import SwiftUI

/// Use the caller's binding when supplied. Unbound controls own a local
/// value so the default initializer is still interactive in a preview.
@MainActor @propertyWrapper struct ControlValue<Value>: DynamicProperty {
    @State private var local: Value
    private let bound: Binding<Value>?
    private let changed: (Value) -> Void
    init(_ bound: Binding<Value>?, initial: Value, onChange: @escaping (Value) -> Void) {
        self.bound = bound
        _local = State(initialValue: initial)
        changed = onChange
    }
    var wrappedValue: Value {
        get { bound?.wrappedValue ?? local }
        nonmutating set {
            if let bound { bound.wrappedValue = newValue } else { local = newValue }
            changed(newValue)
        }
    }
    var projectedValue: Binding<Value> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0 })
    }
}

/// Track a switch's last 80 ms of movement. Two samples are retained even
/// at low frame rates. Lifting after a pause uses the resting position.
struct SwitchDrag {
    private let start: Double
    private let origin: Double
    private var trail: [CGPoint]
    private(set) var moved = false
    private(set) var position: Double
    var contact: CGPoint

    init(checked: Bool, location: CGPoint, time: TimeInterval) {
        contact = location
        start = location.x
        origin = checked ? 1 : 0
        position = origin
        trail = [CGPoint(x: start, y: time)]
    }
    mutating func move(x: Double, time: TimeInterval, travel: Double) {
        trail.append(CGPoint(x: x, y: time))
        while trail.count > 2 && time - trail[0].y > 0.08 { trail.removeFirst() }
        let dx = x - start
        guard moved || abs(dx) >= 3 else { return }
        moved = true
        position = clamp(origin + dx / max(1, travel))
    }
    func final(x: Double, time: TimeInterval, current: Bool) -> Bool {
        guard moved else { return !current }
        let first = trail[0]
        let elapsed = time - first.y
        let velocity = elapsed > 0 && elapsed <= 0.16 ? (x - first.x) / elapsed : 0
        if abs(velocity) >= 110 { return velocity > 0 }
        return position > 0.5
    }
}

/// Where the grid for a slider's pointer gesture begins. The web control
/// rounds to a multiple of its step, even for nonzero minimum values.
public enum GlassStepOrigin: Sendable {
    case zero, minimum
}

struct SliderDrag {
    let before: Double
    let start: Double
    let onThumb: Bool
    var moved = false
    var vertical = false
    init(before: Double, fraction: Double, x: Double, width: Double, unit: Double) {
        self.before = before
        let inset = min(66 * unit, width / 2)
        let center = clamp(fraction * width, inset, width - inset)
        onThumb = abs(x - center) <= 74 * unit
        start = onThumb ? fraction : x / width
    }
    mutating func change(translation: CGSize, width: Double) -> Double? {
        guard !vertical else { return nil }
        if !moved && abs(translation.height) > max(4, abs(translation.width)) {
            vertical = true
            return nil
        }
        if abs(translation.width) > 3 { moved = true }
        if onThumb && !moved && translation.width == 0 { return nil }
        return clamp(start + translation.width / width)
    }
}

struct ControlAppearance: ViewModifier {
    let theme: ColorScheme?
    let tokens: GlassTokens?
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        Group {
            if let color = tokens?.text {
                content.foregroundStyle(color)
            } else if let theme {
                content.foregroundStyle(theme == .dark ? Color.white : Color(glassHex: 0x171717))
            } else {
                content
            }
        }.environment(\.colorScheme, theme ?? scheme)
    }
}
