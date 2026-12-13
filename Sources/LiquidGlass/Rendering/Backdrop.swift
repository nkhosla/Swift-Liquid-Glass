import SwiftUI
import Metal

/// One shared, lazily rasterized background. It is never captured from a screen
/// or window, so unrelated apps and overlaid controls cannot enter the texture.
@MainActor final class GlassSource {
    let id = UUID()
    let bounds: CGRect
    let color: Color
    let pushed: Bool
    private let capture: () -> CGImage?
    private(set) var last: TimeInterval = -.infinity
    private var picture: CGImage?
    private var preview: [UInt8]?
    func glance() -> [UInt8]? {
        if let preview { return preview }
        let w = max(1, Int((bounds.width / 8).rounded())), h = max(1, Int((bounds.height / 8).rounded()))
        guard let picture = image(),
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8,
                bytesPerRow: w * 4, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
        if let ptr = ctx.data { preview = Array(UnsafeRawBufferPointer(start: ptr, count: w * h * 4)) }
        return preview
    }
    func image(live: Bool = false) -> CGImage? {
        let time = CACurrentMediaTime()
        if picture == nil || (live && !pushed && time - last > 1.0 / 120) {
            last = time
            picture = capture()
            preview = nil
            snapshot = nil
        }
        return picture
    }
    private var snapshot: MTLTexture?
    init(bounds: CGRect, color: Color, pushed: Bool = false, capture: @escaping () -> CGImage?) {
        self.bounds = bounds
        self.color = color
        self.pushed = pushed
        self.capture = capture
    }
    func texture(live: Bool) -> MTLTexture? {
        guard let frame = image(live: live) else { return nil }
        if snapshot == nil { snapshot = GlassRenderer.shared?.texture(frame) }
        return snapshot
    }
}

private enum GlassSampleKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var isGlassSample: Bool {
        get { self[GlassSampleKey.self] }
        set { self[GlassSampleKey.self] = newValue }
    }
}
private struct GlassSampleExclusion: ViewModifier {
    let excluded: Bool
    @Environment(\.isGlassSample) private var sampling
    func body(content: Content) -> some View { content.opacity(sampling && excluded ? 0 : 1) }
}

private struct SourceKey: EnvironmentKey { static let defaultValue: GlassSource? = nil }
private struct ViewportKey: EnvironmentKey { static let defaultValue: CGSize? = nil }
public extension EnvironmentValues {
    /// Point dimensions of the scene, independent of nested texture crops.
    var glassViewport: CGSize? {
        get { self[ViewportKey.self] }
        set {
            guard let size = newValue, size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else {
                self[ViewportKey.self] = nil
                return
            }
            self[ViewportKey.self] = size
        }
    }
}
private struct SurfaceColorKey: EnvironmentKey { static let defaultValue: Color? = nil }
extension EnvironmentValues {
    var glassSource: GlassSource? {
        get { self[SourceKey.self] }
        set { self[SourceKey.self] = newValue }
    }
    var glassSurfaceColor: Color? {
        get { self[SurfaceColorKey.self] }
        set { self[SurfaceColorKey.self] = newValue }
    }
}
public extension View {
    /// In a rendered SwiftUI backdrop, keep this view visible but out of the
    /// refracted picture. For mounted views, place excluded content in front.
    func glassRefractionExcluded(_ excluded: Bool = true) -> some View {
        modifier(GlassSampleExclusion(excluded: excluded))
    }
    /// Override the viewport used for radial bends in a subtree. By default
    /// the outermost GlassScene supplies this size, even over a local backdrop.
    func glassViewport(_ size: CGSize?) -> some View { environment(\.glassViewport, size) }
    /// Background colour for untiled areas, controls and flat scenes.
    func glassSurface(_ color: Color) -> some View { environment(\.glassSurfaceColor, color) }
    /// Draw this view behind every descendant and use the same point coordinates for refraction.
    func glassBackdrop<Background: View>(
        surface: Color? = nil, sampling: GlassBackdropSampling = .rendered,
        @ViewBuilder _ backdrop: @escaping () -> Background
    ) -> some View {
        modifier(BackdropModifier(surface: surface, sampling: sampling, background: backdrop))
    }
}

@MainActor private struct BackdropModifier<Background: View>: ViewModifier {
    let surface: Color?
    let sampling: GlassBackdropSampling
    let background: () -> Background
    @Environment(\.displayScale) var scale
    @Environment(\.colorScheme) var scheme
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassSurfaceColor) var inherited
    @State private var frame = CGRect.zero
    func body(content: Content) -> some View {
        let color = surface ?? inherited ?? (scheme == .dark ? Color(glassHex: 0x17181c) : .white)
        let picture = background()
        Group {
            if case let .mounted(rate, maximumScale) = sampling {
                MountedBackdrop(
                    picture: picture.background(color), foreground: content,
                    bounds: frame, color: color, interactive: false, rate: rate, scale: maximumScale)
            } else {
                let source = sampling.source(bounds: frame, color: color) {
                    guard frame.width > 0, frame.height > 0 else { return nil }
                    let image = ImageRenderer(
                        content: picture.frame(width: frame.width, height: frame.height)
                            .background(color).environment(\.colorScheme, scheme).environment(\.displayScale, scale)
                            .environment(\.isGlassSample, true))
                    image.scale = min(2, scale)
                    return image.cgImage
                }
                content.environment(\.glassSource, source).glassSurface(color).modifier(ReflectionHost(source: source))
                    .background { picture.background(color).allowsHitTesting(false) }
            }
        }
        .glassViewport(viewport ?? frame.size)
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.frame(in: .global), initial: true) { _, v in frame = v }
            }
        }
    }
}

private extension GlassBackdropSampling {
    @MainActor func source(bounds: CGRect, color: Color, capture: @escaping () -> CGImage?) -> GlassSource {
        if case .image(let image) = self {
            return GlassSource(bounds: bounds, color: color, pushed: true) { image }
        }
        return GlassSource(bounds: bounds, color: color, capture: capture)
    }
}

private struct ScenePresentation: ViewModifier {
    @Environment(\.presentsGlass) private var hasHost
    func body(content: Content) -> some View {
        if hasHost { content } else { content.glassPresentationHost() }
    }
}

/// Put the image, map of shapes, gradient or text that should bend in
/// `backdrop`. Foreground controls remain interactive, accessible SwiftUI views.
/// Select mounted sampling for a platform-backed view or a scrolling background.
@MainActor public struct GlassScene<Background: View, Content: View>: View {
    let surface: Color?
    let sampling: GlassBackdropSampling
    let backdrop: () -> Background
    let content: () -> Content
    @Environment(\.displayScale) var scale
    @Environment(\.colorScheme) var scheme
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassSurfaceColor) var inherited
    public init(
        surface: Color? = nil, sampling: GlassBackdropSampling = .rendered,
        @ViewBuilder backdrop: @escaping () -> Background, @ViewBuilder content: @escaping () -> Content
    ) {
        self.surface = surface
        self.sampling = sampling
        self.backdrop = backdrop
        self.content = content
    }
    public var body: some View {
        GeometryReader { g in
            let color = surface ?? inherited ?? (scheme == .dark ? Color(glassHex: 0x17181c) : .white)
            let picture = backdrop().frame(width: g.size.width, height: g.size.height).background(color)
            let bounds = g.frame(in: .global)
            Group {
                if case let .mounted(rate, maximumScale) = sampling {
                    MountedBackdrop(
                        picture: picture, foreground: content().frame(width: g.size.width, height: g.size.height),
                        bounds: bounds, color: color, interactive: true, rate: rate, scale: maximumScale)
                } else {
                    let source = sampling.source(bounds: bounds, color: color) {
                        let renderer = ImageRenderer(
                            content: picture.environment(\.colorScheme, scheme).environment(\.displayScale, scale)
                                .environment(\.isGlassSample, true))
                        renderer.scale = min(2, scale)
                        return renderer.cgImage
                    }
                    ZStack {
                        picture
                        content().environment(\.glassSource, source).glassSurface(color).modifier(
                            ReflectionHost(source: source))
                    }
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .modifier(ScenePresentation())
            .glassCohesion()
            .glassViewport(viewport ?? g.size)
        }
    }
}
