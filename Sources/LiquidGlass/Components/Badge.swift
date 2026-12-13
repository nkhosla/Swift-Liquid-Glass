import SwiftUI
import CoreText

public struct GlassBadgeMotion: Equatable, Sendable {
    /// Repetitions per second. Negative values reverse the direction.
    public var speed = 0.4
    public var hoverSpeed = 3.5, hoverAcceleration = 1.6
    public var dotSize = 4.0, gap = 4.0
    public init() {}
}
/// The marquee is measured in loops so changes in glyph width never jump the phase.
/// The badge freezes when it scrolls offscreen, then resumes from the same point.
struct GlassBadgeFlow: Equatable {
    private(set) var rate = 1.0
    private(set) var offset = 0.0
    var phase: Double { offset.truncatingRemainder(dividingBy: 1) }
    @discardableResult
    mutating func step(_ dt: Double, motion: GlassBadgeMotion, hovered: Bool, visible: Bool, reduced: Bool) -> Bool {
        guard !reduced, visible else { return false }
        rate = mix(rate, hovered ? motion.hoverSpeed : 1, clamp(dt * motion.hoverAcceleration))
        offset += dt * motion.speed * rate
        return true
    }
}
private enum BadgeMotionKey: EnvironmentKey { static let defaultValue = GlassBadgeMotion() }
public extension EnvironmentValues {
    var glassBadgeMotion: GlassBadgeMotion {
        get { self[BadgeMotionKey.self] }
        set { self[BadgeMotionKey.self] = newValue }
    }
}
public extension View {
    func glassBadgeMotion(_ motion: GlassBadgeMotion) -> some View { environment(\.glassBadgeMotion, motion) }
}

private enum GlassBadgeHover: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var glassBadgeHovered: Bool {
        get { self[GlassBadgeHover.self] }
        set { self[GlassBadgeHover.self] = newValue }
    }
}
private struct BadgeHost: ViewModifier {
    @State private var hover = false
    func body(content: Content) -> some View {
        content.environment(\.glassBadgeHovered, hover)
            .onHover { hover = $0 }
            .glassPointerChanges(.hover) { hover = $0.location != nil }
    }
}
public extension View {
    /// Make the whole tile, product card or button accelerate its badges
    /// while a mouse or trackpad pointer is over the host.
    func glassBadgeHost() -> some View { modifier(BadgeHost()) }
}

/// The backdrop is stationary while the text flows. Cache the badge-sized,
/// quarter-resolution image separately from the live text and lens.
@MainActor private final class BadgePatch {
    private struct Key: Equatable {
        let id: UUID
        let rect: CGRect
        let scale: Double
        let dark: Bool
        let last: TimeInterval
    }
    private var key: Key?
    private var picture: CGImage?
    func image(_ source: GlassSource, for frame: GlassFrame) -> CGImage? {
        let next = Key(id: source.id, rect: frame.canvas, scale: frame.scale, dark: frame.dark, last: source.last)
        if next == key, let picture { return picture }
        let scale = frame.scale / 4
        let width = max(1, Int((frame.pixels.width / 4).rounded()))
        let height = max(1, Int((frame.pixels.height / 4).rounded()))
        guard let image = source.image(),
            let ctx = CGContext(
                data: nil, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: 0, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        let bounds = source.bounds
        let surface = frame.surface.rgba(frame.dark)
        ctx.setFillColor(
            red: CGFloat(surface.x), green: CGFloat(surface.y), blue: CGFloat(surface.z), alpha: CGFloat(surface.w))
        ctx.fill(CGRect(x: 0, y: 0, width: Double(width) / scale, height: Double(height) / scale))
        ctx.draw(
            image,
            in: CGRect(
                x: bounds.minX - frame.canvas.minX, y: Double(height) / scale + frame.canvas.minY - bounds.maxY,
                width: bounds.width, height: bounds.height))
        picture = ctx.makeImage()
        key = next
        return picture
    }
}

/// Software path for Reduce Transparency and hosts without a Metal device.
/// The edge fade and centered Reduce Motion state match the CSS fallback.
struct FlatBadgeLabel: View {
    let text: String
    let font: Font
    let fontSize: Double
    let ink, dotColor: Color
    let phase: Double
    let motion: GlassBadgeMotion
    let still: Bool

    var body: some View {
        if still {
            Text(verbatim: text).font(font).tracking(-0.01 * fontSize).foregroundStyle(ink)
                .lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Canvas { context, size in
                let label = context.resolve(
                    Text(verbatim: text).font(font).tracking(-0.01 * fontSize).foregroundColor(ink))
                let width = label.measure(in: CGSize(width: CGFloat.infinity, height: CGFloat.infinity)).width
                let gap = max(0, motion.gap), dot = max(0, motion.dotSize)
                let step = max(1, width + 2 * gap + dot)
                let y = size.height / 2
                for x in stride(from: -phase * step - step, to: size.width, by: step) {
                    context.draw(label, at: CGPoint(x: x + gap, y: y), anchor: .leading)
                    let point = CGRect(x: x + step - dot, y: y - dot / 2, width: dot, height: dot)
                    context.fill(Path(point), with: .color(dotColor))
                }
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                        .init(color: .black, location: 0.82), .init(color: .clear, location: 1),
                    ], startPoint: .leading, endPoint: .trailing)
            )
        }
    }
}

@MainActor public struct GlassBadge: View {
    @State private var patch = BadgePatch()
    let text: String
    let dotColor: Color
    let tint: Double
    private let rateOverride, boostOverride, accelerationOverride: Double?
    @Environment(\.glassBadgeMotion) private var motion
    private var settings: GlassBadgeMotion {
        var result = motion
        if let rateOverride { result.speed = rateOverride }
        if let boostOverride { result.hoverSpeed = boostOverride }
        if let accelerationOverride { result.hoverAcceleration = accelerationOverride }
        return result
    }
    @Environment(\.glassBadgeHovered) private var parentHover
    let color, ink: Color
    let size: CGSize
    let fontSize: Double
    let optics: GlassOptics
    @Environment(\.glassTypography) private var typography
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassCursor) private var cursor
    @Environment(\.glassSource) private var source
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @State private var hoverPoint: CGPoint?
    @Environment(\.scenePhase) private var scenePhase
    @State private var visible = true
    @State private var flow = GlassBadgeFlow()
    @State private var clock = GlassFrameClock()
    public init(
        _ text: String, dotColor: Color? = nil, speed: Double? = nil, tint: Double = 0.82, color: Color = .glassBlue,
        ink: Color = .white, width: Double = 64, height: Double = 22, fontSize: Double = 12,
        optics: GlassOptics = .init(),
        hoverSpeed: Double? = nil, hoverAcceleration: Double? = nil
    ) {
        self.boostOverride = hoverSpeed
        self.accelerationOverride = hoverAcceleration
        self.text = text
        self.dotColor = dotColor ?? ink
        self.rateOverride = speed
        self.tint = tint
        self.color = color
        self.ink = ink
        self.size = CGSize(width: width, height: height)
        self.fontSize = fontSize
        self.optics = optics
    }
    public var body: some View {
        GeometryReader { g in
            let f = parameters(g.frame(in: .global))
            if !opaque, GlassRenderer.shared != nil, let image = draw(f) {
                Image(decorative: image, scale: f.scale).resizable().frame(
                    width: f.canvas.width, height: f.canvas.height
                )
                .offset(x: -f.padding.leading, y: -f.padding.top)
            } else {
                FlatBadgeLabel(
                    text: text, font: typography.font(size: fontSize, weight: .semibold), fontSize: fontSize,
                    ink: ink, dotColor: dotColor, phase: flow.phase, motion: settings, still: still
                )
                .frame(width: size.width, height: size.height).background(color).clipShape(Capsule())
            }
        }.frame(width: size.width, height: size.height)
            .onContinuousHover { phase in
                if case .active(let p) = phase { hoverPoint = p } else { hoverPoint = nil }
            }
            .glassPointerChanges(.hover) { hoverPoint = $0.location }
            .accessibilityElement(children: .ignore).accessibilityLabel(text)
            .onGeometryChange(
                for: Bool.self,
                of: { g in
                    g.glassVisibleShare > 0
                }
            ) { visible = $0 }
            .task(id: ticker) {
                let t = ticker
                guard t.visible, !t.still, t.motion.speed != 0 else {
                    clock.reset()
                    return
                }
                await animateFrames { age, step in
                    let dt = clock.tick(age: age, step: step)
                    return flow.step(dt, motion: t.motion, hovered: t.over, visible: t.visible, reduced: t.still)
                }
            }
    }
    private var ticker: Ticker {
        .init(
            still: still, visible: visible && scenePhase != .background,
            motion: settings, over: parentHover || hoverPoint != nil)
    }
    private struct Ticker: Equatable {
        let still, visible: Bool
        let motion: GlassBadgeMotion
        let over: Bool
    }
    private func parameters(_ box: CGRect) -> GlassFrame {
        let dark = scheme == .dark
        var o = GlassOptics(clearBlur: 0, clearBlurEdge: 2.2, dispersion: 0.12, magnify: 0.1).applying(optics)
        if tint > 0.6 { o.mirror = 0 }
        var f = GlassFrame(
            box: box, scale: min(2, scale), dark: dark, surface: surface ?? (dark ? .black : .white), tint: 0, optics: o
        )
        if f.optics.bendMode == .radial { f.viewport = viewport }
        f.tuning = tuning
        f.pointer = hoverPoint.map { CGPoint(x: $0.x - box.width / 2, y: $0.y - box.height / 2) }
        f.designHeight = 80
        f.pad = EdgeInsets(top: 8, leading: 6, bottom: (box.height * 0.9 + 6).rounded(), trailing: 6)
        f.overrides = .init(
            bevel: 33.6, refraction: 19.8 * (optics.refraction ?? 1), strength: optics.light ?? 1,
            shadow: 0.1 * (optics.shadow ?? 1), shadowSoftness: 27, shadowOffset: 10.8, edgeClear: 0)
        return f.lit(by: cursor, reduced: still)
    }
    private func draw(_ f: GlassFrame) -> CGImage? {
        let w = Int(f.pixels.width), h = Int(f.pixels.height)
        guard w > 0, h > 0, w < 8192, h < 8192,
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        ctx.scaleBy(x: f.scale, y: f.scale)
        ctx.setAllowsFontSmoothing(false)
        ctx.setShouldSmoothFonts(false)
        ctx.setAllowsFontSubpixelPositioning(true)
        ctx.setShouldSubpixelPositionFonts(true)
        ctx.setAllowsFontSubpixelQuantization(false)
        ctx.setShouldSubpixelQuantizeFonts(false)
        func fill(_ color: Color, _ opacity: Double = 1) {
            let c = color.rgba(f.dark)
            ctx.setFillColor(red: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(c.w) * opacity)
        }
        let canvas = CGRect(origin: .zero, size: f.canvas.size)
        fill(f.surface)
        ctx.fill(canvas)
        if let source, let bg = patch.image(source, for: f) {
            ctx.interpolationQuality = .high
            ctx.draw(bg, in: canvas)
        }
        fill(color, clamp(tint))
        ctx.fill(canvas)
        ctx.translateBy(x: f.padding.leading, y: f.padding.bottom)
        let font = typography.coreFont(size: fontSize, weight: .semibold)
        let attr = NSAttributedString(
            string: text,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
            ])
        let line = CTLineCreateWithAttributedString(attr)
        let length = CTLineGetTypographicBounds(line, nil, nil, nil)
        let baseline = f.h / 2 - (CTFontGetAscent(font) - CTFontGetDescent(font)) / 2 - 0.5
        func label(_ x: Double) {
            fill(ink)
            ctx.textPosition = CGPoint(x: x, y: baseline)
            CTLineDraw(line, ctx)
        }
        if still {
            label((f.w - length) / 2)
        } else {
            let dot = max(0, motion.dotSize), gap = max(0, motion.gap)
            let step = max(1, length + dot + 2 * gap)
            for x in stride(from: -flow.phase * step - step, to: f.w + step, by: step) {
                label(x + gap + dot / 2)
                fill(dotColor)
                ctx.fill(CGRect(x: x - dot / 2, y: f.h / 2 - dot / 2 - 0.5, width: dot, height: dot))
            }
        }
        guard let bg = GlassRenderer.shared?.texture(ctx) else { return nil }
        return f.render(source: source, custom: bg, customOrigin: .zero)
    }
}
