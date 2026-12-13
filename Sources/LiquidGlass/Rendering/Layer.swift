import SwiftUI

/// Raw glass, sized by its parent. For a custom interactive host use
/// `glassEffectLayer` or `GlassButtonStyle` to forward native press events.
@MainActor public struct GlassLayer: View {
    var material: GlassMaterial
    var droplet: GlassDroplet
    var tint, blur: Double
    var live, swell, pull: Bool
    var pointerLight, disabled, fixedWidth: Bool
    var pulseHold: Double?
    var restHeight: Double?
    var optics: GlassOptics
    var corners: GlassCorners
    var drops: [GlassDrop]
    var blob: GlassBlob?
    var shrink: Double
    var input: GlassInteraction
    var slack: EdgeInsets?
    var highlight: GlassHighlight?
    var brief = false
    var selection = false
    public init(
        material: GlassMaterial = .clear, droplet: GlassDroplet = .none, tint: Double = 0.6, blur: Double = 0,
        live: Bool = false,
        corners: GlassCorners = .capsule, swell: Bool = true, pulse: Int = 0, pulseHold: Double? = nil,
        pull: Bool = true,
        restHeight: Double? = nil, optics: GlassOptics = .init(), drops: [GlassDrop] = [], blob: GlassBlob? = nil,
        shrink: Double = 0, slack: EdgeInsets? = nil, pressed: Bool = false, hovered: Bool = false,
        pointer: CGPoint? = nil, translation: CGSize = .zero, pointerLight: Bool = true, disabled: Bool = false,
        fixedWidth: Bool = false
    ) {
        self.pointerLight = pointerLight
        self.disabled = disabled
        self.fixedWidth = fixedWidth
        self.material = material
        self.droplet = droplet
        self.tint = tint
        self.blur = blur
        self.live = live
        self.swell = swell
        self.pulseHold = pulseHold
        self.pull = pull
        self.restHeight = restHeight
        self.optics = optics
        self.corners = corners
        self.drops = drops
        self.blob = blob
        self.shrink = shrink
        self.slack = slack
        self.input = GlassInteraction(
            down: pressed, hovering: hovered, location: pointer, drag: translation, pulse: pulse)
    }
    public var body: some View {
        RawGlass(layer: self)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    /// A glow at a fixed offset from the lens centre. Useful for a custom
    /// interaction that spans more than one native control.
    public func glassHighlight(_ value: GlassHighlight?) -> Self {
        var result = self
        result.highlight = value
        return result
    }
    /// A shorter press flash for repeated controls and for menu choices.
    public func glassFlash(brief: Bool = false, selection: Bool = false) -> Self {
        var result = self
        result.brief = brief
        result.selection = selection
        return result
    }
}

@MainActor private struct RawGlass: View {
    let layer: GlassLayer
    @State private var pointer = GlassPointer()
    private var current: GlassLayer {
        var copy = layer
        if layer.swell && pointer.location != nil { copy.input.hovering = true }
        if pointer.press != nil { copy.input.down = true }
        copy.input.location = copy.input.location ?? pointer.press ?? pointer.location
        return copy
    }
    var body: some View {
        AnimatedGlass(layer: current, content: Color.clear)
            .glassPointerChanges(layer.swell ? .control : .surface) { pointer = $0 }
    }
}

@MainActor struct AnimatedGlass<Content: View>: View {
    let layer: GlassLayer
    let content: Content
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassLabelOnly) private var labelOnly
    @State private var motion = GlassMotionState()
    @State private var clock = GlassFrameClock()
    private struct Trigger: Equatable {
        var interaction: GlassInteraction
        var drop: GlassDroplet
        var still: Bool
        var enabled: Bool
        var size: CGSize
        var tuning: GlassTuning
    }
    var body: some View {
        if layer.disabled || labelOnly { content } else { animated }
    }
    private var animated: some View {
        let input = layer.input
        let m = enabled && !still ? motion : GlassMotionState(drop: GlassSpringState(layer.droplet == .apart ? 1 : 0))
        return
            content
            .scaleEffect(m.transform)
            .offset(x: m.dx.x, y: m.dy.x)
            .background {
                GeometryReader { proxy in
                    let box = proxy.frame(in: .global)
                    let frame = parameters(box, m)
                    GlassRaster(frame: frame, join: layer.swell)
                        .offset(x: m.dx.x, y: m.dy.x)
                        .task(
                            id: Trigger(
                                interaction: input, drop: layer.droplet, still: still, enabled: enabled, size: box.size,
                                tuning: tuning)
                        ) {
                            guard !still, enabled else {
                                motion = m
                                clock.reset()
                                return
                            }
                            await animateFrames { age, step in
                                let dt = max(0.00001, clock.tick(age: age, step: step))
                                var next = motion
                                let running = next.step(
                                    dt, input: input, box: box, droplet: layer.droplet, swell: layer.swell,
                                    pull: layer.pull,
                                    pulseHold: layer.pulseHold, settings: tuning, brief: layer.brief,
                                    selection: layer.selection)
                                if next != motion { motion = next }
                                if !running { clock.reset() }
                                return running
                            }
                        }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
    }
    private func parameters(_ box: CGRect, _ m: GlassMotionState) -> GlassFrame {
        let dark = scheme == .dark
        let input = layer.input
        var f = GlassFrame(
            box: box.offsetBy(dx: m.dx.x, dy: m.dy.x), scale: min(scale, 2), dark: dark,
            surface: surface ?? (dark ? Color(glassHex: 0x17181c) : .white),
            material: layer.material, corners: layer.corners, tint: layer.tint, blur: layer.blur, optics: layer.optics,
            restHeight: layer.restHeight, press: m.press.x)
        let grow = box.height * tuning.swell.hoverGrow
        if f.optics.bendMode == .radial { f.viewport = viewport }
        f.tuning = tuning
        f.expansion = CGSize(width: grow * m.x.x, height: grow * m.y.x)
        f.stretch = m.stretch
        f.droplet = m.drop.x
        f.closing = m.closing
        f.drops = layer.drops
        f.blob = layer.blob
        f.shrink = layer.shrink
        f.pointer =
            input.hovering ? input.location.map { CGPoint(x: $0.x - box.width / 2, y: $0.y - box.height / 2) } : nil
        f.lightPoint = m.spot
        f.glowPoint = m.spot
        let g = tuning.glow.resolved(for: box.size, brief: layer.brief, choice: layer.selection)
        f.light = layer.pointerLight ? clamp(m.light.x) : 0
        f.flash = m.glow.x > 0.004 ? m.glow.x * g.amount : 0
        f.glowRadius = g.radius(height: 1, progress: m.spread.x, choice: layer.selection)
        f.haloAmount = g.halo
        f.showHalo = f.flash > 0
        f.live = layer.live
        f.pad = layer.slack
        if layer.fixedWidth {
            var padding = f.padding
            padding.leading = 8
            padding.trailing = 8
            f.pad = padding
        }
        if let light = layer.highlight, !still {
            f.glowPoint = light.point
            f.glowRadius = light.radius / max(box.height, 1)
            f.flash = light.amount
            f.glowBlob = light.spill
            f.showHalo = light.halo
            f.glowOnPanel = light.panel && layer.blob != nil
            if let alpha = light.haloAmount { f.haloAmount = alpha }
        }
        return f
    }
}

private struct InteractiveLayer: ViewModifier {
    let layer: GlassLayer
    @State private var hover: CGPoint?
    @GestureState private var drag: DragGesture.Value?
    @GestureState private var pressed = false
    @State private var pointerDown: CGPoint?
    private var active: GlassLayer {
        var copy = layer
        copy.input.down = copy.input.down || pointerDown != nil || pressed || drag != nil
        copy.input.hovering = copy.input.hovering || hover != nil
        copy.input.location = drag?.startLocation ?? pointerDown ?? hover ?? copy.input.location
        copy.input.drag = drag?.translation ?? copy.input.drag
        return copy
    }
    func body(content: Content) -> some View {
        AnimatedGlass(layer: active, content: content)
            .contentShape(Rectangle())
            .onContinuousHover { value in if case .active(let p) = value { hover = p } else { hover = nil } }
            .glassPointerChanges {
                hover = $0.location
                pointerDown = $0.press
            }
            #if os(iOS)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 60, maximumDistance: .infinity).updating($pressed) { v, s, _ in s = v })
            #endif
            .simultaneousGesture(DragGesture(minimumDistance: 5).updating($drag) { v, s, _ in s = v })
    }
}

public extension View {
    /// Adds press, hover and pull while leaving the host's tap actions intact.
    @MainActor func glassEffectLayer(_ layer: GlassLayer? = nil) -> some View {
        modifier(InteractiveLayer(layer: layer ?? GlassLayer()))
    }
}
