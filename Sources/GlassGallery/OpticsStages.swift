// Development tuner scenes adapted from Liquid Glass UI's glass-tuner.tsx.
import SwiftUI
import LiquidGlass

struct LensStage: View {
    let options: GlassMagnifierOptions
    @Binding var position: CGPoint
    var body: some View {
        GlassScene(surface: Color(glassHex: 0x1d6fd8)) {
            LensPicture()
        } content: {
            GlassMagnifier(options: options, position: $position)
                .accessibilityIdentifier("optics.magnifier")
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .circular))
    }
}

private struct LensPicture: View {
    private let clouds: [(Double, Double, Double)] = [(0.08, 0.16, 120), (0.58, 0.10, 168), (0.74, 0.34, 96)]
    private let hills: [(UInt32, Double, Double, Double)] = [
        (0x1f7a4d, -0.12, 0.62, 0.46), (0x2f9e5b, 0.30, 0.70, 0.52), (0x7ccf6a, 0.64, 0.58, 0.58),
    ]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    func paint(_ color: Color, _ rect: CGRect, _ radius: Double = 0) {
                        ctx.fill(Path(roundedRect: rect, cornerRadius: radius), with: .color(color))
                    }
                    paint(Color(glassHex: 0x1d6fd8), .init(origin: .zero, size: size))
                    paint(Color(glassHex: 0x0b3f9c), .init(x: 0, y: 0, width: w, height: h / 2))
                    paint(Color(glassHex: 0x1557bf), .init(x: 0, y: h / 4, width: w, height: h / 4))
                    paint(Color(glassHex: 0xffd60a), .init(x: w * 0.38, y: h * 0.12, width: 96, height: 96), 48)
                    for (x, y, width) in clouds {
                        paint(.white.opacity(0.9), .init(x: x * w, y: y * h, width: width, height: 36), 18)
                    }
                    for (c, x, s, y) in hills {
                        let d = s * w
                        paint(Color(glassHex: c), .init(x: x * w, y: h * (1 + y) - d, width: d, height: d), d / 2)
                    }
                    for i in 1...13 {
                        paint(
                            .white.opacity(0.25),
                            .init(x: (Double(i) * w * 0.0714).rounded(), y: 0, width: 1, height: h))
                    }
                    for i in 1...7 {
                        paint(.white.opacity(0.25), .init(x: 0, y: (Double(i) * h / 8).rounded(), width: w, height: 1))
                    }
                }
                let title = min(64, w / 6, h * 0.175)
                GlassText(
                    "Liquid Glass", size: title, weight: .semibold, lineHeight: title, alignment: .leading,
                    tracking: -title * 0.04
                )
                .fixedSize().offset(x: w * 0.07, y: h * 0.44)
                GlassText(
                    "Light bends at the rim of the glass, most at the very edge, and each colour a little further than the last.",
                    size: 15, weight: .medium, lineHeight: 20.625,
                    maxWidth: max(1, min(w * (w < 452 ? 0.86 : 0.93), 488)), alignment: .leading
                )
                .opacity(0.85).offset(x: w * 0.07, y: h * 0.62)
            }.foregroundStyle(.white).clipped()
        }.accessibilityHidden(true)
    }
}

struct PanelStage: View {
    let style: GlassPanelStyle
    let time: Double
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { g in
            let color = scheme == .dark ? Color(glassHex: 0x121315) : Palette.gray
            let wide = g.size.width >= 452
            let layout = wide ? AnyLayout(HStackLayout(spacing: 20)) : AnyLayout(VStackLayout(spacing: 20))
            layout {
                GlassCard(style: style) { Weather().padding(17).frame(width: 176, height: 176) }
                GlassCard(style: style) { Agenda().padding(21).frame(width: 256, height: 176) }
            }
            .foregroundStyle(scheme == .dark ? Color.white : Palette.carbon)
            .frame(width: g.size.width, height: g.size.height)
            .glassBackdrop(surface: color) { MovingPills(time: time, fade: 0.12).background(color) }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .circular))
        }
    }
}

struct ArticleStage: View {
    let style: GlassPanelStyle
    let dim: Double
    @State private var open = true
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let page = scheme == .dark ? Color(glassHex: 0x0a0a0a) : Color.white
        return GlassScene(surface: page) {
            Article().background(page)
        } content: {
            GlassDialog(isPresented: $open, style: style, inline: true, dim: dim) {
                GeometryReader { g in
                    let compact = g.size.height < 440
                    GlassButton("Open the dialog", size: .lg) { open = true }
                        .padding(.bottom, 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .background(alignment: .bottom) {
                            if compact {
                                LinearGradient(
                                    stops: [
                                        .init(color: page.opacity(0), location: 0), .init(color: page, location: 0.42),
                                    ],
                                    startPoint: .top, endPoint: .bottom
                                ).frame(height: 130)
                            }
                        }
                        .opacity(compact && open ? 0 : 1)
                }
            } content: {
                GlassDialogTitle("Publish this article?")
                GlassDialogDescription(
                    "It goes out to 1,240 subscribers at once. You can still edit it afterwards, but the email cannot be taken back."
                )
                GlassDialogFooter {
                    GlassDialogClose("Not yet")
                    GlassDialogClose("Publish", variant: .solid)
                }
            }.glassPresentationOptions(.init(closeOnOutsidePress: false, initialFocus: false))
        }.clipShape(RoundedRectangle(cornerRadius: 28, style: .circular))
            .overlay { RoundedRectangle(cornerRadius: 28, style: .circular).strokeBorder(.primary.opacity(0.12)) }
    }
}

private struct Article: View {
    private let paragraphs = [
        "A dialog asks the page to wait. The page does not go away: it dims, it stops answering, and it stays where it was, so that when the dialog is gone you are exactly where you left off. What you see through the pane is the measure of how well that works.",
        "Too clear, and the words behind compete with the words on top. Every line of the article shows through the question you are being asked, and neither can be read. Too frosted, and the pane is a grey box that could be anywhere: nothing ties it to the page it interrupted.",
        "Between the two there is a narrow range where the text behind is still text, soft enough to sit back, sharp enough to tell you what it is. The tint decides how much of it survives, the frost how soft it is, and the bend at the rim whether the edge of the pane reads as glass or as a line.",
        "Colour behaves differently from type. A heading in the brand colour, a highlighted phrase, a red warning: each comes through a tinted pane as a stain of its own hue, larger than the thing that made it. More saturation makes that livelier, and harder to ignore.",
        "So the numbers are tuned against a real page, not a flat one. Open the dialog over the densest paragraph you have, in both themes, and read the question on it out loud. If you stumble, the glass is too clear.",
    ]
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { g in
            let x = g.size.width < 560 ? 29.0 : 41.0
            let width = min(638, max(1, g.size.width - 2 * x))
            VStack(alignment: .leading, spacing: 14) {
                GlassText("FIELD NOTES · 12 MIN READ", size: 11, role: .mono, alignment: .leading, tracking: 0.88)
                    .foregroundStyle(.secondary)
                GlassText(
                    "What a pane of glass does to the page behind it", size: 30, role: .display, lineHeight: 32.4,
                    maxWidth: min(width, 427), alignment: .leading, tracking: -0.6)
                ForEach(paragraphs.indices, id: \.self) { i in
                    if i == 2 {
                        Text(marked(paragraphs[i])).glassFont(size: 15).lineSpacing(4.5)
                            .frame(width: width, alignment: .leading)
                    } else {
                        GlassText(
                            paragraphs[i], size: 15, weight: i == 3 ? .medium : .regular, lineHeight: 24,
                            maxWidth: width, alignment: .leading
                        )
                        .foregroundStyle(i == 3 ? .glassBlue : (scheme == .dark ? Color.white : Palette.carbon))
                    }
                }
            }.fixedSize(horizontal: false, vertical: true).padding(.horizontal, x).padding(.vertical, 29)
        }.clipped().accessibilityHidden(true)
    }
    private func marked(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        if let range = result.range(of: "the text behind is still text") {
            result[range][AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute.self] = Color(glassHex: 0xffd60a)
            result[range][AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] = Palette.carbon
        }
        return result
    }
}
