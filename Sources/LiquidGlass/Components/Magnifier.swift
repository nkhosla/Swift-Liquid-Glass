// The Glisse "As a lens" example from the Liquid Glass UI tuner.
// See ThirdPartyNotices.md for attribution.
import SwiftUI

/// The six controls from the upstream lens tuner. The diameter and blur
/// are points. Negative bend values push the sampled image outward.
public struct GlassMagnifierOptions: Equatable, Codable, Sendable {
    public var size, depth, bend, dispersion, zoom, blur: Double
    public init(
        size: Double = 150, depth: Double = 0.55, bend: Double = 1.7, dispersion: Double = 1.4,
        zoom: Double = 1.29, blur: Double = 0
    ) {
        self.size = size
        self.depth = depth
        self.bend = bend
        self.dispersion = dispersion
        self.zoom = zoom
        self.blur = blur
    }
    public func diameter(lift: Double = 0) -> Double {
        max(1, size) * (1 + 0.06 * clamp(lift))
    }
    public func optics(lift: Double = 0, held: Bool = false) -> GlassOptics {
        .init(
            tintColor: .white, borderColor: .black, borderAlpha: 0.08, borderWidth: 0.5,
            saturation: 1, refraction: bend, bendMode: .bezel, bendDepth: depth, dispersion: dispersion,
            zoom: zoom + 0.16 * clamp(lift), rimShine: held ? 1 : 0.8, light: 0, mirror: 0,
            cursorLight: false, shadow: 0)
    }
    /// Keep the footprint inside the stage, allowing for the edge bend.
    public func constrained(_ offset: CGPoint, in bounds: CGSize, lift: Double = 0) -> CGPoint {
        let diameter = diameter(lift: lift)
        let spare = 2 + 0.04 * diameter.rounded()
        func limit(_ value: Double, _ length: Double) -> Double {
            let side = abs((length - diameter) / 2 - spare)
            return clamp(value, -side, side)
        }
        return .init(x: limit(offset.x, bounds.width), y: limit(offset.y, bounds.height))
    }
    static func nextLift(_ value: Double, held: Bool) -> Double {
        let target = held ? 1.0 : 0
        return abs(target - value) < 0.01 ? target : mix(value, target, 0.18)
    }
}

/// Overlay on a GlassScene or a view with a glassBackdrop. Position is an
/// offset in points from the stage center. A drag keeps the original grab
/// point. Arrow keys move 10 points, or 40 with Shift held.
@MainActor public struct GlassMagnifier: View {
    private let options: GlassMagnifierOptions
    private let external: Binding<CGPoint>?
    private let label: String
    private let live: Bool
    private let overrides: GlassOptics
    @State private var local = CGPoint.zero
    @State private var start: CGPoint?
    @GestureState private var held = false
    @FocusState private var focused: Bool
    @State private var lift = 0.0
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isEnabled) private var enabled

    public init(
        options: GlassMagnifierOptions = .init(), position: Binding<CGPoint>? = nil,
        label: String = "Magnifier", live: Bool = false, optics: GlassOptics = .init()
    ) {
        self.options = options
        external = position
        self.label = label
        self.live = live
        overrides = optics
    }

    private var offset: Binding<CGPoint> { external ?? $local }
    private func set(_ point: CGPoint, in stage: CGSize) {
        guard enabled else { return }
        offset.wrappedValue = options.constrained(point, in: stage, lift: lift)
    }
    private func move(_ x: Double, _ y: Double, in stage: CGSize) {
        let p = offset.wrappedValue
        set(.init(x: p.x + x, y: p.y + y), in: stage)
    }
    private func drag(_ stage: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($held) { _, state, _ in state = true }
            .onChanged { event in
                let origin = start ?? offset.wrappedValue
                if start == nil { start = origin }
                set(.init(x: origin.x + event.translation.width, y: origin.y + event.translation.height), in: stage)
            }
            .onEnded { _ in start = nil }
    }
    private struct Motion: Equatable { let held, still: Bool }

    public var body: some View {
        GeometryReader { g in
            let stage = g.size
            let active = held && enabled
            let diameter = options.diameter(lift: lift)
            let location = options.constrained(offset.wrappedValue, in: stage, lift: lift)
            let optics = options.optics(lift: lift, held: active).applying(overrides)
            Color.clear.frame(width: diameter, height: diameter)
                .background {
                    GlassLayer(
                        tint: 0.03, blur: options.blur, live: live, corners: .capsule, swell: false, optics: optics)
                }
                .overlay { if focused && !active { Circle().stroke(.white, lineWidth: 2).padding(-5) } }
                .contentShape(Circle())
                .gesture(drag(stage), including: enabled ? .all : .none)
                .focusable(enabled).focusEffectDisabled().focused($focused)
                .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { key in
                    let step = key.modifiers.contains(.shift) ? 40.0 : 10
                    switch key.key {
                    case .leftArrow: move(-step, 0, in: stage)
                    case .rightArrow: move(step, 0, in: stage)
                    case .upArrow: move(0, -step, in: stage)
                    case .downArrow: move(0, step, in: stage)
                    default: return .ignored
                    }
                    return .handled
                }
                .onChange(of: active) { _, down in if !down { start = nil } }
                .task(id: Motion(held: active, still: still)) {
                    if still {
                        lift = 0
                        return
                    }
                    let target = active ? 1.0 : 0
                    guard lift != target else { return }
                    await animateFrames { _, _ in
                        lift = GlassMagnifierOptions.nextLift(lift, held: active)
                        return lift != target
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue("X \(Int(location.x.rounded())), Y \(Int(location.y.rounded()))")
                .accessibilityHint("Drag to magnify, or use the arrow keys.")
                .accessibilityAction(named: "Move left") { move(-10, 0, in: stage) }
                .accessibilityAction(named: "Move right") { move(10, 0, in: stage) }
                .accessibilityAction(named: "Move up") { move(0, -10, in: stage) }
                .accessibilityAction(named: "Move down") { move(0, 10, in: stage) }
                .accessibilityAction(named: "Center") { set(.zero, in: stage) }
                .position(x: stage.width / 2 + location.x, y: stage.height / 2 + location.y)
        }
    }
}
