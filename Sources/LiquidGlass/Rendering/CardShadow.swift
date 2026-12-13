import SwiftUI

/// The original card uses two fixed outer box shadows. They follow the
/// card's outline, not the changing picture refracted inside it. Keep one
/// transparent bitmap per geometry and avoid re-blurring a live layer.
@MainActor struct CardShadow: View {
    enum Style: String {
        case card, popup, darkPopup, dialog
        var layers: [(offset: Double, blur: Double, alpha: Double)] {
            switch self {
            case .card: [(16.5, 36, 0.08), (26.4, 55.9, 0.08)]
            case .popup: [(20, 48, 0.105), (3, 10, 0.045)]
            case .darkPopup: [(22, 55, 0.34)]
            case .dialog: Self.card.layers + [(28, 70, 0.16)]
            }
        }
    }
    let corners: GlassCorners
    var style: Style = .card
    @Environment(\.displayScale) private var scale
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 32 * 1024 * 1024
        return cache
    }()
    private static let pad = 112.0
    var body: some View {
        GeometryReader { g in
            let density = style == .card ? clamp(scale, 1, 2) : 1
            if let image = Self.image(g.size, corners: corners, scale: density, style: style) {
                Image(decorative: image, scale: density).fixedSize()
                    .offset(x: -Self.pad, y: -Self.pad)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
    static func image(_ size: CGSize, corners: GlassCorners, scale: Double, style: Style = .card) -> CGImage? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite,
            size.width <= 8192, size.height <= 8192
        else { return nil }
        let w = Int(((size.width + 2 * pad) * scale).rounded()), h = Int(((size.height + 2 * pad) * scale).rounded())
        guard w * h <= 16_000_000 else { return nil }
        let radii = corners.radii.map { clamp($0, 0, min(size.width, size.height) / 2) }
        let key = "\(style.rawValue) \(w)×\(h) @\(scale) \(radii)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard
            let context = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        let box = CGRect(x: pad * scale, y: pad * scale, width: size.width * scale, height: size.height * scale)
        // Core Graphics draws into a bottom-up context. Name the radii from
        // that coordinate system's origin to preserve asymmetric corners.
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: radii[3] * scale, bottomLeadingRadius: radii[0] * scale,
            bottomTrailingRadius: radii[1] * scale, topTrailingRadius: radii[2] * scale, style: .circular)
        let path = shape.path(in: box).cgPath
        // Draw the caster outside the output, with just its shadow in the
        // viewport. Clearing an antialiased opaque fill at the same location
        // would leave a fringe of black at partially covered corner pixels.
        context.setFillColor(gray: 0, alpha: 1)
        for (dy, blur, alpha) in style.layers {
            context.saveGState()
            context.translateBy(x: -CGFloat(w), y: 0)
            context.setShadow(
                offset: .init(width: CGFloat(w), height: -dy * scale), blur: blur * scale,
                color: CGColor(gray: 0, alpha: alpha))
            context.addPath(path)
            context.fillPath()
            context.restoreGState()
        }
        context.setBlendMode(.clear)
        context.addPath(path)
        context.fillPath()
        guard let image = context.makeImage() else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
