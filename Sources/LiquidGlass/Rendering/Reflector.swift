import SwiftUI

/// A separate picture for the rim lets a lens reflect a neighbouring control
/// without distorting that control underneath its own face.
private struct Reflection: Equatable {
    var frame: CGRect
    var image: CGImage?
    var tint: V4?
    var radius: Double = 0
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.frame == rhs.frame && lhs.image === rhs.image && lhs.tint == rhs.tint && lhs.radius == rhs.radius
    }
}
private enum Reflections: PreferenceKey {
    static var defaultValue: [Reflection] { [] }
    static func reduce(value: inout [Reflection], nextValue: () -> [Reflection]) { value += nextValue() }
}
private enum ReflectionKey: EnvironmentKey { static let defaultValue: GlassSource? = nil }
extension EnvironmentValues {
    var glassReflectionSource: GlassSource? {
        get { self[ReflectionKey.self] }
        set { self[ReflectionKey.self] = newValue }
    }
}

@MainActor struct ReflectionHost: ViewModifier {
    let source: GlassSource
    @State private var items: [Reflection] = []
    private var reflected: GlassSource? {
        let pieces = items.filter { source.bounds.intersects($0.frame) }
        guard !pieces.isEmpty else { return nil }
        let bounds = source.bounds
        return GlassSource(bounds: bounds, color: source.color, pushed: source.pushed) { [source] in
            guard let background = source.image(), !bounds.isEmpty,
                let ctx = CGContext(
                    data: nil, width: background.width, height: background.height, bitsPerComponent: 8,
                    bytesPerRow: background.width * 4, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
            else { return nil }
            ctx.scaleBy(x: Double(background.width) / bounds.width, y: Double(background.height) / bounds.height)
            ctx.draw(background, in: CGRect(origin: .zero, size: bounds.size))
            for item in pieces {
                var box = item.frame
                box.origin = CGPoint(x: box.minX - bounds.minX, y: bounds.maxY - box.maxY)
                if let image = item.image {
                    ctx.draw(image, in: box)
                } else if let color = item.tint {
                    ctx.setFillColor(
                        red: CGFloat(color.x), green: CGFloat(color.y), blue: CGFloat(color.z), alpha: CGFloat(color.w))
                    ctx.addPath(
                        CGPath(roundedRect: box, cornerWidth: item.radius, cornerHeight: item.radius, transform: nil))
                    ctx.fillPath()
                }
            }
            return ctx.makeImage()
        }
    }
    func body(content: Content) -> some View {
        content.environment(\.glassReflectionSource, reflected)
            .onPreferenceChange(Reflections.self) { values in
                if items != values { items = values }
            }
            .transformPreference(Reflections.self) { $0 = [] }
    }
}

/// Emit the solid colour only. Recursively reflecting the already rendered
/// lens would put one feedback loop in the scene for every pair of buttons.
@MainActor struct TintedReflection: ViewModifier {
    var frame: GlassFrame
    func body(content: Content) -> some View {
        content.preference(key: Reflections.self, value: reflection)
    }
    private var reflection: [Reflection] {
        guard case .tinted(let color) = frame.material, !frame.box.isEmpty else { return [] }
        let r = clamp(frame.corners.topLeft, 0, min(frame.w, frame.h) / 2)
        return [.init(frame: frame.box, tint: color.rgba(frame.dark), radius: r)]
    }
}

@MainActor private struct Reflector<Content: View, Revision: Equatable>: View {
    let content: Content
    let version: Revision
    @State private var picture: CGImage?
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var scheme
    private struct Key: Equatable {
        var size: CGSize, scale: Double, scheme: ColorScheme, version: Revision
    }
    var body: some View {
        content.background {
            GeometryReader { g in
                let box = g.frame(in: .global)
                let key = Key(size: g.size, scale: scale, scheme: scheme, version: version)
                Color.clear
                    .preference(key: Reflections.self, value: picture.map { [Reflection(frame: box, image: $0)] } ?? [])
                    .task(id: key) {
                        guard !box.isEmpty else {
                            picture = nil
                            return
                        }
                        let renderer = ImageRenderer(
                            content: content.frame(width: box.width, height: box.height)
                                .environment(\.colorScheme, scheme).environment(\.displayScale, scale))
                        renderer.scale = min(2, scale)
                        picture = renderer.cgImage
                    }
            }
        }
    }
}
public extension View {
    /// Include this SwiftUI content in neighbouring rim reflections inside a
    /// GlassScene or glassBackdrop. Pass changing text, colour or another
    /// revision value when the appearance changes without a size change.
    @MainActor func glassReflector<Revision: Equatable>(version: Revision) -> some View {
        Reflector(content: self, version: version)
    }
    @MainActor func glassReflector() -> some View { glassReflector(version: 0) }
}
