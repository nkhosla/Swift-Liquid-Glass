import SwiftUI
import Metal

public struct GlassTokens: Sendable, Equatable {
    public var surface, track, accent, accentDeep, frostCenter, frostEdge, text, textMuted, well: Color
    public init(
        surface: Color, track: Color, accent: Color = .glassBlue, accentDeep: Color = Color(glassHex: 0x02458f),
        frostCenter: Color, frostEdge: Color, text: Color, textMuted: Color, well: Color
    ) {
        self.surface = surface
        self.track = track
        self.accent = accent
        self.accentDeep = accentDeep
        self.frostCenter = frostCenter
        self.frostEdge = frostEdge
        self.text = text
        self.textMuted = textMuted
        self.well = well
    }
    public static let light = Self(
        surface: Color(glassHex: 0xdedfe2), track: Color(glassHex: 0xc6c5c9),
        frostCenter: Color(glassHex: 0xf9fafc), frostEdge: Color(glassHex: 0xe2e4e9), text: Color(glassHex: 0x1d1d1f),
        textMuted: Color(glassHex: 0x6e6e75), well: .black.opacity(0.055))
    public static let dark = Self(
        surface: Color(glassHex: 0x17181c), track: Color(glassHex: 0x34353b),
        frostCenter: Color(glassHex: 0x2a2c31), frostEdge: Color(glassHex: 0x1c1d21), text: Color(glassHex: 0xf5f5f7),
        textMuted: Color(glassHex: 0x8d8d95), well: .white.opacity(0.06))
}

/// Lens and lighting constants in the control renderer's 120-unit design
/// space. The handle scales these with the track. Per-control arguments
/// override shared settings for the same property.
public struct GlassControlOptics: Equatable, Sendable {
    public var refraction: Double = 37
    public var restRefraction: Double = 6
    public var bevelWidth: Double = 62
    public var cornerRadius: Double = 126
    public var magnification: Double = 0
    public var dispersion: Double = 0.12
    public var blurCenter: Double = 0.35
    public var blurEdge: Double = 2.2
    public var frostBlur: Double = 4
    public var rimIntensity: Double = 0.55
    public var topReflection: Double = 0.3
    public var innerShading: Double = 0.1
    public var causticStrength: Double = 0.08
    public var shadowOpacity: Double = 0.12
    public var shadowSoftness: Double = 34
    public var shadowOffset: Double = 22
    public var switchRefraction: Double = 26
    public init() {}
}

struct ControlFrame {
    enum Kind: Equatable {
        case slider(
            width: Double, restFrost: Double, lensScale: Double, refraction: Double, dispersion: Double, rim: Double,
            magnification: Double)
        case toggle(lensScale: Double, refraction: Double)
        case check(circle: Bool, swell: Double)
    }
    var kind: Kind
    var unit: Double
    var scale: Double
    var dark: Bool
    var tokens: GlassTokens
    var position: Double
    var press: Double
    var stretch: Double = 0
    var pointer: CGPoint?
    var cursorAim: GlassCursorAim?
    var light: Double = 0
    var lightSettings = GlassTuning.Light()
    var optics = GlassControlOptics()
    /// Offset from the lens center in points, fixed at the first contact.
    var lightAnchor: CGPoint?
    var designSize: CGSize {
        switch kind {
        case .slider(let w, _, _, _, _, _, _): CGSize(width: w / unit + 160, height: 300)
        case .toggle: CGSize(width: 257, height: 240)
        case .check: CGSize(width: 180, height: 260)
        }
    }
    var extent: CGSize { CGSize(width: designSize.width * unit, height: designSize.height * unit) }
    var offset: Double {
        switch kind {
        case .slider: 70 * unit
        case .toggle, .check: 40 * unit
        }
    }
    var pixelSize: CGSize { CGSize(width: (extent.width * scale).rounded(), height: (extent.height * scale).rounded()) }
    var lens: GlassLensState {
        var rest = CGSize(width: 132, height: 68), held = CGSize(width: 245, height: 120)
        var frost = 1.0
        let center: CGPoint
        var o = optics
        switch kind {
        case let .slider(width, f, scale, ref, disp, r, m):
            let k = clamp(scale, 68 / 120, 1)
            held = CGSize(width: 245 * k, height: 120 * k)
            frost = clamp(f)
            o.refraction = ref
            o.magnification = m
            o.dispersion = disp
            o.rimIntensity = r
            o = o.scaled(by: k)
            let inset = mix(66, 122.5 * k, clamp(press, -0.12, 1.15)) * (1 - 0.44 * clamp(press))
            let length = width / unit
            let cx =
                length < 2 * inset
                ? length / 2 : clamp(position * length - 22 * k * clamp(press), inset, length - inset)
            center = CGPoint(x: 80 + cx, y: 80)
        case let .toggle(scale, ref):
            let factor = max(0.1, scale)
            rest = CGSize(width: 81, height: 51)
            held = CGSize(width: 81 * factor, height: 51 * factor)
            o = o.scaled(by: 51 * factor / 120)
            o.refraction = ref
            o.cornerRadius = 999
            center = CGPoint(x: 105 + position * 47, y: 80)
        case let .check(_, swell):
            let k = max(0.1, swell)
            rest = CGSize(width: 120, height: 120)
            held = CGSize(width: 120 * k, height: 120 * k)
            o = o.scaled(by: k)
            o.restRefraction = o.refraction * 0.55
            frost = 0
            center = CGPoint(x: 90, y: 90)
        }
        var value = GlassLensState.pressed(press, center: center, rest: rest, lens: held, frostAtRest: frost, optics: o)
        value.stretchX = 1 + abs(stretch)
        value.stretchY = 1 - abs(stretch) * 0.45
        value.shiftX = stretch * -60
        if case .check(let circle, _) = kind {
            value.radius = (circle ? 50 : 30) * value.hy / 50
        } else {
            value.frostCenter = .white
            value.frostEdge = Color(glassHex: 0xe9ebef)
        }
        return value
    }
    var uniforms: ControlUniforms {
        lens.uniforms(
            pixels: pixelSize, unit: unit, scale: scale, dark: dark, tokens: tokens,
            pointer: pointer, cursorAim: cursorAim, light: light, anchor: lightAnchor, settings: lightSettings)
    }

    @MainActor func backgroundTexture() -> MTLTexture? {
        let size = pixelSize
        guard size.width > 0, size.height > 0, size.width < 16384, size.height < 16384,
            let ctx = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: scale * unit, y: -scale * unit)
        func pill(
            _ x: Double, _ y: Double, _ width: Double, _ height: Double, _ radius: Double, _ color: Color,
            _ opacity: Double = 1
        ) {
            let c = color.rgba(dark)
            ctx.setFillColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(c.w) * opacity)
            ctx.addPath(
                CGPath(
                    roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius,
                    cornerHeight: radius, transform: nil))
            ctx.fillPath()
        }
        let pos = clamp(position)
        switch kind {
        case .slider(let width, _, _, _, _, _, _):
            let len = width / unit
            pill(80, 64, len, 32, 16, tokens.track)
            if pos > 0 { pill(80, 64, max(32, len * pos), 32, 16, tokens.accent) }
        case .toggle:
            pill(60, 50, 137, 60, 30, tokens.track)
            if pos > 0 { pill(60, 50, 137, 60, 30, tokens.accent, pos) }
        case .check(let circle, _):
            let radius = circle ? 50.0 : 30.0
            pill(40, 40, 100, 100, radius, tokens.well)
            if pos > 0 { pill(40, 40, 100, 100, radius, tokens.accent, pos) }
            if pos > 0.02 {
                ctx.setStrokeColor(red: 1, green: 1, blue: 1, alpha: pos)
                ctx.setLineWidth(13)
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                let len = hypot(19.0, 18.0) + hypot(37.0, 40.0)
                ctx.setLineDash(phase: len * (1 - pos), lengths: [len, len])
                ctx.move(to: CGPoint(x: 63, y: 92))
                ctx.addLine(to: CGPoint(x: 82, y: 110))
                ctx.addLine(to: CGPoint(x: 119, y: 70))
                ctx.strokePath()
            }
        }
        return GlassRenderer.shared?.texture(ctx)
    }
    @MainActor func image() -> CGImage? {
        guard let texture = backgroundTexture() else { return nil }
        return GlassRenderer.shared?.render(.control, size: pixelSize, uniforms: uniforms, textures: [texture, nil])
    }
}

@MainActor struct GlassControl: View {
    var kind: ControlFrame.Kind
    var unit: Double
    var position: Double
    var down: Bool
    var dragging = false
    var tokens: GlassTokens?
    var color: Color?
    var theme: ColorScheme?
    var smoothing = 30.0, motionStretch = 3.0, knobBounce = 0.3
    var pressSpring = GlassSpring.press
    var contact: CGPoint?
    @Environment(\.glassTuning) private var tuning
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var state = StateVector()
    @State private var clock = GlassFrameClock()
    @Environment(\.glassCursor) private var cursor
    @State private var origin = CGPoint.zero
    @State private var hover: CGPoint?
    struct StateVector {
        var value: GlassSpringState?
        var press = GlassSpringState(0), light = GlassSpringState(0)
        var stretch = 0.0
        var anchor = CGPoint.zero
        var pressed = false
    }
    private struct Target: Equatable {
        var position: Double
        var down, dragging, still: Bool
        var settings: GlassTuning.Light
    }
    // The reference places a canvas by rounding both layout edges in
    // points. Its backing image keeps its own rounded pixel dimensions.
    // A 39.6 point checkbox canvas can display a 79 pixel image over 80 pixels.
    private func placement(_ f: ControlFrame) -> CGRect {
        let extent = f.extent
        let x = (width - extent.width) * 0.5
        let y = (height - extent.height) * 0.5 + f.offset
        func snap(_ value: Double, at base: Double) -> Double { floor(value + base + 0.5) - base }
        let left = snap(x, at: origin.x)
        let top = snap(y, at: origin.y)
        return CGRect(
            x: left, y: top, width: snap(x + extent.width, at: origin.x) - left,
            height: snap(y + extent.height, at: origin.y) - top)
    }
    var body: some View {
        let f = frame
        let box = placement(f)
        Group {
            if !opaque, let image = f.image() {
                Image(decorative: image, scale: f.scale).resizable().frame(
                    width: box.width, height: box.height
                )
                .offset(x: box.midX - width / 2, y: box.midY - height / 2)
            } else {
                fallback(f)
            }
        }
        .frame(width: width, height: height)
        .onGeometryChange(for: CGPoint.self, of: { $0.frame(in: .global).origin }) { origin = $0 }
        .glassPointerChanges { p in
            hover = p.location.map { canvasPoint($0, f) }
        }
        .onContinuousHover { phase in
            if case .active(let pt) = phase {
                hover = canvasPoint(pt, f)
            } else {
                hover = nil
            }
        }
        .accessibilityHidden(true)
        .task(id: Target(position: position, down: down, dragging: dragging, still: still, settings: tuning.light)) {
            let l = tuning.light
            if state.value == nil || still { state.value = GlassSpringState(position) }
            if down && !state.pressed {
                let u = f.uniforms
                let point = contact.map { canvasPoint($0, f) } ?? hover
                state.anchor =
                    point.map { pt in
                        CGPoint(
                            x: clamp(
                                pt.x - Double(u.uCenter.x) * unit, -Double(u.uHalf.x) * unit, Double(u.uHalf.x) * unit),
                            y: clamp(
                                pt.y - Double(u.uCenter.y) * unit, -Double(u.uHalf.y) * unit, Double(u.uHalf.y) * unit))
                    } ?? .zero
            }
            state.pressed = down
            let power = down && l.on ? l.press : 0
            if still {
                state.press = GlassSpringState(down ? 1 : 0)
                state.stretch = 0
                state.light = GlassSpringState(power)
                return
            }
            let handle = pressSpring == .press ? tuning.springs.press : pressSpring
            let light = GlassSpring(
                2 * .pi / max(0.01, down ? l.rise : l.fade), down ? clamp(1 - l.riseBounce, 0.05, 1) : 1)
            await animateFrames { age, step in
                let dt = clock.tick(age: age, step: step)
                var next = state
                var value = next.value ?? GlassSpringState(position)
                let spring: GlassSpring
                var pressing = down
                switch kind {
                case .slider: spring = GlassSpring(smoothing, 1)
                case .toggle:
                    spring = dragging ? tuning.springs.drag : .init(15, 1 - knobBounce)
                    pressing = down || (!dragging && abs(value.x - position) > 0.08)
                case .check: spring = .init(18, 1)
                }
                let a = value.step(to: position, spring: spring, dt: dt)
                next.value = value
                if case .slider(let width, _, _, _, _, _, _) = kind {
                    let stretch = clamp(value.velocity * width / unit * 0.00003 * motionStretch, -0.04, 0.04)
                    next.stretch = mix(next.stretch, stretch, min(1, dt * 18))
                }
                let b = next.press.step(to: pressing ? 1 : 0, spring: handle, dt: dt)
                let c = next.light.step(to: power, spring: light, dt: dt)
                state = next
                let running = a || b || c || abs(next.stretch) > 0.0001
                if !running { clock.reset() }
                return running
            }
        }
    }
    private func canvasPoint(_ p: CGPoint, _ f: ControlFrame) -> CGPoint {
        let box = placement(f)
        return CGPoint(
            x: (p.x - box.minX) * f.extent.width / max(1, box.width),
            y: (p.y - box.minY) * f.extent.height / max(1, box.height))
    }
    var frame: ControlFrame {
        let dark = (theme ?? scheme) == .dark
        var t = tokens ?? (dark ? .dark : .light)
        if let color { t.accent = color }
        if let surface { t.surface = surface }
        var f = ControlFrame(
            kind: kind, unit: unit, scale: min(2, scale), dark: dark, tokens: t, position: state.value?.x ?? position,
            press: state.press.x, stretch: state.stretch, pointer: hover, light: state.light.x,
            lightSettings: tuning.light, optics: tuning.control, lightAnchor: state.anchor)
        if let cursor {
            let lens = f.lens
            let box = placement(f)
            let center = CGPoint(
                x: origin.x + box.minX + lens.x * box.width / f.designSize.width,
                y: origin.y + box.minY + lens.y * box.height / f.designSize.height)
            f.cursorAim = cursor.aim(at: center, control: true, reduced: still)
        }
        return f
    }
    var height: Double {
        switch kind {
        case .slider: 68 * unit + 8
        case .toggle: 60 * unit
        case .check: 100 * unit
        }
    }
    var width: Double {
        switch kind {
        case .slider(let w, _, _, _, _, _, _): w
        case .toggle: 137 * unit
        case .check: 100 * unit
        }
    }
    @ViewBuilder func fallback(_ f: ControlFrame) -> some View {
        switch kind {
        case .slider:
            Capsule().fill(f.tokens.track).frame(width: width, height: 32 * unit).overlay(alignment: .leading) {
                Capsule().fill(f.tokens.accent).frame(width: max(0, width * position))
            }.overlay {
                Capsule().fill(.white).frame(width: 132 * unit, height: 68 * unit).offset(
                    x: (position - 0.5) * (width - 132 * unit))
            }
        case .toggle:
            Capsule().fill(position > 0.5 ? f.tokens.accent : f.tokens.track)
                .overlay {
                    Capsule().fill(.white).frame(width: 81 * unit, height: 51 * unit).offset(
                        x: (position - 0.5) * 47 * unit)
                }
        case .check(let circle, _):
            RoundedRectangle(cornerRadius: width * (circle ? 0.5 : 0.3)).fill(
                position > 0.5 ? f.tokens.accent : f.tokens.track
            )
            .overlay { if position > 0.5 { Image(systemName: "checkmark").foregroundStyle(.white).bold() } }
        }
    }
}
