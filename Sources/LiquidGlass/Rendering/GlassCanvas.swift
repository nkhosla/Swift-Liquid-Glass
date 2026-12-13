import SwiftUI
import Metal

/// Two transparent Core Graphics layers and a lens, using the same Metal
/// pass as the three built-in glass controls. Drawing coordinates are local
/// points with the origin at the top left. The lens uses design units.
public struct GlassCanvasSpec {
    public typealias Draw =
        @MainActor (
            _ background: CGContext, _ foreground: CGContext,
            _ tokens: GlassTokens, _ theme: ColorScheme
        ) -> GlassLensState
    public typealias Step = @MainActor (_ delta: TimeInterval, _ reducedMotion: Bool) -> Bool
    public var width, height, unit: Double
    public var fgUnderLens: Double
    public var cursorLight, alwaysRender: Bool
    public var tokens: GlassTokens?
    public var step: Step?
    public var draw: Draw
    public init(
        width: Double, height: Double, unit: Double = 1, fgUnderLens: Double = 0,
        cursorLight: Bool = false, alwaysRender: Bool = false, tokens: GlassTokens? = nil,
        step: Step? = nil, draw: @escaping Draw
    ) {
        self.width = width
        self.height = height
        self.unit = unit
        self.fgUnderLens = fgUnderLens
        self.cursorLight = cursorLight
        self.alwaysRender = alwaysRender
        self.tokens = tokens
        self.step = step
        self.draw = draw
    }

    var valid: Bool {
        width.isFinite && height.isFinite && width > 0 && height > 0 && unit.isFinite && unit > 0 && width <= 16384
            && height <= 16384 && width * height <= 16_000_000
    }
}

public struct GlassCanvasStats: Equatable, Sendable {
    public internal(set) var renders = 0
    /// Total time in milliseconds spent drawing, uploading and submitting to Metal.
    /// With deferred display this excludes later waits by the compositor.
    public internal(set) var ms = 0.0
    public init() {}
}

/// Optional shared handle for a GlassCanvas. Invalidate to redraw a drawing
/// backed by non-observable data. Disposing the handle permanently stops
/// its animation and releases its mounted drawing on the next view update.
@MainActor @Observable public final class GlassCanvasController {
    public private(set) var isDisposed = false
    private(set) var revision: UInt64 = 0
    @ObservationIgnored var surfaceStorage: SurfaceStorage?
    var surfaceLight = SurfaceLightState()
    var surfaceCenter: CGPoint?
    var repaintRevision: UInt64 = 0
    var reflectionRevision: UInt64 = 0
    var reflectionsPaused = false
    /// A native surface press is latched until release or cancellation.
    public internal(set) var held = false
    public internal(set) var pulled = GlassSurfacePull()
    /// Bounds of the other lenses currently joined to this one, in window coordinates.
    public internal(set) var near: [CGRect] = []
    @ObservationIgnored private var totals = GlassCanvasStats()
    public init() {}
    public func invalidate() { if !isDisposed { revision &+= 1 } }
    public func dispose() {
        isDisposed = true
        surfaceStorage = nil
        surfaceLight = SurfaceLightState()
        surfaceCenter = nil
        held = false
        pulled = GlassSurfacePull()
        near = []
    }
    public func stats() -> GlassCanvasStats { totals }
    public func resetStats() { totals = GlassCanvasStats() }
    func record(seconds: TimeInterval) {
        totals.renders += 1
        totals.ms += max(0, seconds) * 1000
    }

    /// Render a single static frame without mounting a SwiftUI view.
    /// The caller controls its own step function in this mode.
    public func render(
        _ spec: GlassCanvasSpec, scale: Double = 2, theme: ColorScheme = .light,
        surface: Color? = nil, pointer: CGPoint? = nil
    ) -> CGImage? {
        guard !isDisposed, let frame = CanvasDrawing(spec, scale: scale, scheme: theme, surface: surface, opaque: false)
        else { return nil }
        return frame.present(controller: self, pointer: pointer, pointerMix: 1, deferReadback: false)
    }
}

@MainActor private final class CanvasDrawing {
    let lens: GlassLensState
    let tokens: GlassTokens
    let scale: Double, unit: Double
    let size: CGSize
    let dark: Bool
    let fgUnderLens: Double
    let cursorLight: Bool
    let textures: [MTLTexture?]
    let fallback: CGImage?
    private var drawingTime: TimeInterval

    init?(_ spec: GlassCanvasSpec, scale: Double, scheme: ColorScheme, surface: Color?, opaque: Bool) {
        guard spec.valid, scale.isFinite, scale > 0 else { return nil }
        let start = CACurrentMediaTime()
        let w = (spec.width * scale).rounded(), h = (spec.height * scale).rounded()
        guard w >= 1, h >= 1, w <= 16384, h <= 16384, w * h <= 16_000_000 else { return nil }
        func layer() -> CGContext? {
            let canvas = CGContext(
                data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
            canvas?.translateBy(x: 0, y: h)
            canvas?.scaleBy(x: scale, y: -scale)
            return canvas
        }
        guard let back = layer(), let front = layer() else { return nil }
        self.scale = scale
        unit = spec.unit
        dark = scheme == .dark
        size = CGSize(width: w, height: h)
        var palette = spec.tokens ?? (dark ? .dark : .light)
        if let surface { palette.surface = surface }
        tokens = palette
        fgUnderLens = spec.fgUnderLens
        cursorLight = spec.cursorLight
        back.saveGState()
        front.saveGState()
        lens = spec.draw(back, front, palette, scheme)
        back.restoreGState()
        front.restoreGState()
        if !opaque, let renderer = GlassRenderer.shared,
            let a = renderer.texture(back), let b = renderer.texture(front, mipmapped: false)
        {
            textures = [a, b]
            fallback = nil
        } else {
            // Preserve the illustration and foreground if Metal is unavailable
            // or Reduce Transparency is enabled.
            if let upper = front.makeImage() {
                back.concatenate(back.ctm.inverted())
                back.draw(upper, in: CGRect(origin: .zero, size: size))
            }
            textures = []
            fallback = back.makeImage()
        }
        drawingTime = CACurrentMediaTime() - start
    }

    func present(
        controller: GlassCanvasController, pointer: CGPoint?, pointerMix: Double, cursorAim: GlassCursorAim? = nil,
        light: Double = 0,
        anchor: CGPoint? = nil, settings: GlassTuning.Light = .init(), deferReadback: Bool? = nil
    ) -> CGImage? {
        guard !controller.isDisposed else { return nil }
        if let fallback { return fallback }
        let start = CACurrentMediaTime()
        let u = lens.uniforms(
            pixels: size, unit: unit, scale: scale, dark: dark, tokens: tokens, fgUnderLens: fgUnderLens,
            pointer: cursorLight ? pointer : nil, pointerMix: pointerMix, cursorAim: cursorLight ? cursorAim : nil,
            light: light, anchor: anchor, settings: settings)
        guard
            let result = GlassRenderer.shared?.render(
                .control, size: size, uniforms: u, textures: textures, deferReadback: deferReadback)
        else {
            return nil
        }
        controller.record(seconds: drawingTime + CACurrentMediaTime() - start)
        drawingTime = 0
        return result
    }
}

/// Native counterpart of a custom control canvas. Supply an accessibility
/// label and actions on the surrounding control. A step function returns true
/// while it needs another frame. A stationary canvas has no running display link.
@MainActor public struct GlassCanvas: View {
    public var spec: GlassCanvasSpec
    public var controller: GlassCanvasController?
    @Environment(\.glassReducedMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassSurfaceColor) private var surface
    @State private var local = GlassCanvasController()
    @State private var tick: UInt64 = 0

    public init(_ spec: GlassCanvasSpec, controller: GlassCanvasController? = nil) {
        self.spec = spec
        self.controller = controller
    }
    private struct Schedule: Equatable {
        var owner: ObjectIdentifier
        var revision: UInt64
        var continuous, reduced, active, animated: Bool
    }
    public var body: some View {
        let handle = controller ?? local
        let schedule = Schedule(
            owner: ObjectIdentifier(handle), revision: handle.revision, continuous: spec.alwaysRender,
            reduced: reduced, active: phase == .active, animated: spec.step != nil)
        let _ = tick
        let _ = handle.repaintRevision
        if !handle.isDisposed, spec.valid {
            Group {
                if let drawing = CanvasDrawing(
                    spec, scale: min(2, max(1, displayScale)), scheme: scheme, surface: surface, opaque: opaque)
                {
                    CanvasPresentation(drawing: drawing, controller: handle)
                } else {
                    Color.clear
                }
            }
            .frame(width: spec.width, height: spec.height)
            .task(id: schedule) {
                guard schedule.active, schedule.continuous || schedule.animated else { return }
                await animateFrames { _, dt in
                    guard !handle.isDisposed else { return false }
                    let moving = spec.step?(dt, reduced) ?? false
                    tick &+= 1
                    return moving || spec.alwaysRender
                }
            }
        }
    }
}

/// Pointer lighting only re-shades the cached layers. It does not call the
/// drawing closure or re-upload the artwork.
@MainActor private struct CanvasPresentation: View {
    let drawing: CanvasDrawing
    let controller: GlassCanvasController
    @Environment(\.glassTuning.light) private var settings
    @Environment(\.glassReducedMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassCursor) private var cursor
    @State private var origin = CGPoint.zero
    @State private var aim: CGPoint?
    @State private var inside = false
    @State private var amount = 0.0
    @State private var anchor: CGPoint?
    @State private var held = false
    @State private var glow = GlassSpringState(0)
    private struct LightTarget: Equatable {
        var pressed: Bool
        var hover: Bool
        var reduced: Bool
        var settings: GlassTuning.Light
    }
    private func point(_ p: CGPoint?) {
        guard drawing.cursorLight else { return }
        if let p { aim = p }
        inside = p != nil
    }
    private func contact(_ p: CGPoint?) {
        guard let p, enabled, drawing.lens.visible else {
            held = false
            return
        }
        let l = drawing.lens, u = drawing.unit
        let local = CGPoint(x: p.x - l.x * u, y: p.y - l.y * u)
        guard abs(local.x) <= l.hx * l.stretchX * u, abs(local.y) <= l.hy * l.stretchY * u else { return }
        if !held { anchor = local }
        held = true
    }
    var body: some View {
        let target = LightTarget(
            pressed: held && enabled, hover: inside && drawing.cursorLight, reduced: reduced, settings: settings)
        let l = drawing.lens, u = drawing.unit
        let center = CGPoint(x: origin.x + l.x * u, y: origin.y + l.y * u)
        let shared = drawing.cursorLight ? cursor?.aim(at: center, control: true, reduced: reduced) : nil
        let image = drawing.present(
            controller: controller, pointer: aim, pointerMix: amount, cursorAim: shared, light: glow.x, anchor: anchor,
            settings: settings)
        Group {
            if let image { Image(decorative: image, scale: drawing.scale).resizable() } else { Color.clear }
        }
        .contentShape(Rectangle())
        .onGeometryChange(for: CGPoint.self, of: { $0.frame(in: .global).origin }) { origin = $0 }
        .glassPointerChanges { event in
            point(event.location)
            contact(event.press)
        }
        .onContinuousHover { phase in
            if case .active(let point) = phase { self.point(point) } else { point(nil) }
        }
        .task(id: target) {
            let reach = target.hover ? 1.0 : 0.0
            let power = target.pressed && settings.on ? settings.press : 0
            let period = target.pressed ? settings.rise : settings.fade
            let spring = GlassSpring(
                2 * .pi / max(0.01, period), target.pressed ? clamp(1 - settings.riseBounce, 0.05, 1) : 1)
            if reduced {
                amount = reach
                glow = GlassSpringState(power)
                return
            }
            guard amount != reach || glow.x != power || glow.velocity != 0 else { return }
            await animateFrames { _, dt in
                amount = GlassCursor.advance(amount, to: reach, dt: dt)
                let moving = glow.step(to: power, spring: spring, dt: dt)
                return amount != reach || moving
            }
        }
    }
}
