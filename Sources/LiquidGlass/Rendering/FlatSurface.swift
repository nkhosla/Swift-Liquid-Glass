import SwiftUI

/// Preserve the boundaries of every attached shape when transparency is
/// disabled or Metal cannot provide a frame. A detached popup can have a
/// body-sized hole where the native button already supplies its own fill.
struct FlatGlassSurface: View {
    let frame: GlassFrame
    let opaque: Bool
    var horizontalDrop: GlassDrop?

    private var base: Color {
        if case .tinted(let fill) = frame.material { return fill }
        let dark = frame.dark
        let day = frame.optics.tintColor
        return (dark ? (frame.optics.dark?.tintColor ?? day) : day) ?? (dark ? Color(glassHex: 0x282828) : .white)
    }

    private func fill(_ color: Color, tint: Double) -> Color {
        let rgba = color.rgba(frame.dark)
        return Color(
            .sRGB, red: Double(rgba.x), green: Double(rgba.y), blue: Double(rgba.z),
            opacity: opaque ? 1 : clamp(max(0.65, tint) * Double(rgba.w)))
    }

    var body: some View {
        let f = frame
        let size = f.pixels
        let u = f.uniforms(backdrop: nil)
        let s = f.unit
        let cx = f.padding.leading + f.w / 2, cy = f.padding.top + f.h / 2
        let bounds = CGRect(x: cx + f.bodyX - f.hx, y: cy - f.hy, width: 2 * f.hx, height: 2 * f.hy)
        let path = UnevenRoundedRectangle(
            topLeadingRadius: max(0, Double(u.uCorners.x) * s), bottomLeadingRadius: max(0, Double(u.uCorners.w) * s),
            bottomTrailingRadius: max(0, Double(u.uCorners.z) * s), topTrailingRadius: max(0, Double(u.uCorners.y) * s),
            style: .circular
        ).path(in: bounds)
        let primary = fill(base, tint: f.tint)
        let line = Color(
            .sRGB, red: Double(u.uBorder.x), green: Double(u.uBorder.y), blue: Double(u.uBorder.z),
            opacity: Double(u.uBorderAlpha.x))
        let stroke = max(0, Double(u.uBorderWidth.x - u.uOutlineWidth.x) * s)
        let drop = horizontalDrop ?? GlassDrop(x: Double(u.uDrop.x) * s, radius: Double(u.uDrop.y) * s)
        let panel = f.blob
        let secondary = fill(panel?.color ?? base, tint: panel?.tint ?? f.tint)
        return Canvas { context, _ in
            if panel?.excludesBody == true { context.clip(to: path, options: .inverse) }
            if let panel, panel.softness > 0 {
                let box = panel.bounds.offsetBy(dx: cx, dy: cy)
                let pane = Path(roundedRect: box, cornerRadius: max(0, panel.radius), style: .circular)
                context.fill(pane, with: .color(secondary))
                if panel.borderWidth > 0 && panel.borderAlpha > 0 {
                    context.stroke(
                        pane, with: .color(Color(white: clamp(panel.borderShade), opacity: clamp(panel.borderAlpha))),
                        lineWidth: panel.borderWidth)
                }
            }
            for d in [drop] + f.drops.prefix(4) where d.radius > 0 {
                let circle = Path(
                    ellipseIn: CGRect(
                        x: cx + d.x - d.radius, y: cy + d.y - d.radius,
                        width: 2 * d.radius, height: 2 * d.radius))
                context.fill(circle, with: .color(primary))
                if stroke > 0 { context.stroke(circle, with: .color(line), lineWidth: stroke) }
            }
            if panel?.excludesBody != true {
                context.fill(path, with: .color(primary))
                if stroke > 0 { context.stroke(path, with: .color(line), lineWidth: stroke) }
            }
        }
        .frame(width: size.width / f.scale, height: size.height / f.scale)
    }
}
