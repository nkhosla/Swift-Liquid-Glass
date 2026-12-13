import SwiftUI
import Metal

public struct GlassCarouselBend: Equatable, Sendable {
    public var push, reach, swell, swellReach, bow, depth, split: Double
    public init(
        push: Double = 2, reach: Double = 2, swell: Double = 0.095, swellReach: Double = 0.89, bow: Double = 0.31,
        depth: Double = 3.15, split: Double = 1.255
    ) {
        self.push = push
        self.reach = reach
        self.swell = swell
        self.swellReach = swellReach
        self.bow = bow
        self.depth = depth
        self.split = split
    }
}
struct CarouselSlideFrame {
    var index: Int, center: CGPoint, scale: Double, opacity: Double
}
struct BendUniforms {
    var window = V4.zero, atlas = V4.zero, optics = V4.zero, lens = V4.zero, count = V4.zero
    var box = Array16(), look = Array16()
    var composite = V4.zero
    struct Array16 {
        var a = (V4.zero, V4.zero, V4.zero, V4.zero)
        var b = (V4.zero, V4.zero, V4.zero, V4.zero)
        var c = (V4.zero, V4.zero, V4.zero, V4.zero)
        var d = (V4.zero, V4.zero, V4.zero, V4.zero)
        mutating func set(_ i: Int, _ v: V4) {
            switch i / 4 {
            case 0: place(&a, i % 4, v)
            case 1: place(&b, i % 4, v)
            case 2: place(&c, i % 4, v)
            default: place(&d, i % 4, v)
            }
        }
    }
}

@MainActor final class CarouselAtlas {
    let cell: CGSize
    let texture: MTLTexture
    let columns: Int
    let slots: [Int: Int]
    /// The shader accepts sixteen visible slides. Restrict the backing atlas
    /// to a moving window rather than disabling optics on a larger collection.
    static func window(count: Int, position: Double, loop: Bool) -> [Int] {
        guard count > 0 else { return [] }
        if count <= 16 { return Array(0..<count) }
        let center = Int(clamp(position.rounded(), -1e9, 1e9)) - 1
        let base = center / 4 * 4 - 6
        if loop { return (0..<16).map { ((base + $0) % count + count) % count } }
        let first = max(0, min(base, count - 16))
        return Array(first..<first + 16)
    }
    init?(size: CGSize, indices: [Int], scale: Double, view: (Int) -> AnyView) {
        let count = indices.count
        guard let renderer = GlassRenderer.shared, count > 0, count <= 16, size.width > 0, size.height > 0 else {
            return nil
        }
        let ratio = min(scale, 2, sqrt(12_000_000 / (size.width * size.height * Double(count))))
        let w = Int((size.width * ratio).rounded()), h = Int((size.height * ratio).rounded())
        let cols = Int(ceil(sqrt(Double(count)))), rows = (count + cols - 1) / cols
        let width = cols * (w + 16), height = rows * (h + 16)
        guard w > 0, h > 0, width <= 16384, height <= 16384,
            let ctx = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        for i in 0..<count {
            let capture = ImageRenderer(
                content: view(indices[i]).frame(width: size.width, height: size.height).clipped())
            capture.scale = ratio
            guard let image = capture.cgImage else { return nil }
            let x = i % cols * (w + 16) + 8, y = height - i / cols * (h + 16) - h - 8
            ctx.draw(image, in: CGRect(x: x, y: y, width: w, height: h))
        }
        guard let picture = renderer.texture(ctx) else { return nil }
        texture = picture
        self.slots = Dictionary(uniqueKeysWithValues: indices.enumerated().map { ($0.element, $0.offset) })
        columns = cols
        cell = CGSize(width: w, height: h)
    }
    func flat(size: CGSize, slide: CGSize, vertical: Bool, ratio: Double, slides: [CarouselSlideFrame]) -> CGImage? {
        bend(.init(), size: size, slide: slide, vertical: vertical, ratio: ratio, slides: slides, flat: true)?.0
    }
    func bend(
        _ style: GlassCarouselBend, size: CGSize, slide: CGSize, vertical: Bool, ratio: Double,
        slides: [CarouselSlideFrame], flat: Bool = false, edges: GlassEdgeBlur? = nil
    ) -> (CGImage, Double, Double)? {
        let along = vertical ? size.height : size.width, across = vertical ? size.width : size.height
        let length = vertical ? slide.height : slide.width
        let full = max(1, style.reach * style.depth * length)
        let meet = min(full.rounded(), max(0, floor((along - length) / 2)))
        guard (flat || meet >= 8), slides.count <= 16, slides.allSatisfy({ slots[$0.index] != nil }) else { return nil }
        let bent = (meet * 0.6).rounded(), by = bent / full
        var u = BendUniforms()
        if edges != nil { u.composite.x = 1 }
        u.window = vec(along, across, ratio, vertical ? 1 : 0)
        u.atlas = vec(Double(texture.width), Double(texture.height), cell.width, cell.height)
        u.optics = vec(bent, flat ? -1 : meet, style.push * length * by, max(0.01, style.reach * length * by))
        u.lens = vec(style.swell, max(0.01, style.swellReach * length * by), style.bow, style.split)
        u.count = vec(Double(columns), Double(slides.count))
        for (i, s) in slides.enumerated() {
            u.box.set(i, vec(s.center.x, s.center.y, slide.width * s.scale / 2, slide.height * s.scale / 2))
            u.look.set(i, vec(s.opacity, Double(slots[s.index] ?? 0)))
        }
        guard
            let image = GlassRenderer.shared?.render(
                .bend, size: .init(width: size.width * ratio, height: size.height * ratio), uniforms: u,
                textures: [texture], edges: edges)
        else { return nil }
        return (image, bent, meet)
    }
}
