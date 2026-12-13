import SwiftUI
import LiquidGlass

struct MovingPills: View {
    let time: Double
    var fade = 0.1
    var body: some View {
        Canvas { g, s in
            let colors: [UInt32] = [0x0a84ff, 0xff6b3d, 0x30d158, 0xff375f, 0xffd60a, 0xbf5af2]
            for row in 0..<2 {
                let t = time / (row == 0 ? 40 : 48)
                let x = 1296 * t.truncatingRemainder(dividingBy: 0.5) * (row == 0 ? -1 : 1)
                for i in -7...Int(ceil(s.width / 108)) + 7 {
                    let r = CGRect(
                        x: x + Double(i) * 108, y: s.height / 2 - 54 + 60 * Double(row), width: 96, height: 48)
                    g.fill(
                        Path(roundedRect: r, cornerRadius: 24),
                        with: .color(Color(glassHex: colors[(i + 12 + 3 * row) % 6])))
                }
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: fade),
                    .init(color: .black, location: 1 - fade), .init(color: .clear, location: 1),
                ], startPoint: .leading, endPoint: .trailing)
        }
    }
}
struct Weather: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                GlassText("Istanbul", size: 13, weight: .semibold, alignment: .leading)
                GlassIcon("location.fill", size: 10, strokeWidth: 1.5, filled: true).accessibilityHidden(true)
            }
            GlassText("16°", size: 44, weight: .light, lineHeight: 44, alignment: .leading, tracking: -1.76)
                .padding(.top, 2)
            Spacer(minLength: 0)
            GlassIcon("cloud.fill", size: 16, strokeWidth: 1.5, filled: true).padding(.bottom, 4).accessibilityHidden(
                true)
            GlassText("Cloudy", size: 12, weight: .semibold, lineHeight: 16.5, alignment: .leading)
            GlassText("H:19° L:15°", size: 12, weight: .semibold, lineHeight: 16.5, alignment: .leading).opacity(0.6)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct Agenda: View {
    @Environment(\.galleryDate) private var date
    @Environment(\.locale) private var locale
    var body: some View {
        let today = date ?? Date()
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                GlassText(
                    today.formatted(.dateTime.weekday(.wide).locale(locale)), size: 14, weight: .semibold,
                    alignment: .leading)
                Spacer()
                GlassText(
                    today.formatted(.dateTime.day().locale(locale)), size: 34, weight: .semibold,
                    lineHeight: 34, alignment: .trailing, tracking: -1.7, tabular: true)
            }
            Spacer(minLength: 0)
            ForEach(0..<2) { i in
                HStack(spacing: 10) {
                    Capsule().fill(Color(glassHex: i == 0 ? 0x0a84ff : 0xff6b3d)).frame(width: 4, height: 32.75)
                    VStack(alignment: .leading, spacing: 0) {
                        GlassText(
                            i == 0 ? "Design review" : "Team standup", size: 13, weight: .semibold,
                            lineHeight: 16.25, alignment: .leading)
                        GlassText(
                            i == 0 ? "10:00 · Studio" : "14:30 · Room 4", size: 11, weight: .medium,
                            alignment: .leading
                        ).opacity(0.6)
                    }
                }
            }
        }
    }
}

struct WidgetCards: View {
    @Environment(\.studio) private var studio
    var body: some View {
        GeometryReader { g in
            let compact = g.size.width < 640
            let w = min(compact ? 316.0 : 372.0, max(1, g.size.width - (compact ? 24 : 40)))
            let gap: Double = compact ? 12 : 20
            let side = max(1, (w - gap) / 2)
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    GlassCard(appearance: studio.card) {
                        Activity(compact: compact).padding(compact ? 13 : 17).frame(width: side, height: side)
                    }
                    GlassCard(appearance: studio.card) {
                        Batteries(compact: compact).padding(compact ? 13 : 17).frame(width: side, height: side)
                    }
                }
                GlassCard(appearance: studio.card) {
                    Track(compact: compact).padding(compact ? 15 : 21).frame(width: w)
                }
            }.frame(width: g.size.width, height: g.size.height)
        }
    }

    private struct Activity: View {
        let compact: Bool
        var body: some View {
            let diameter: Double = compact ? 48 : 72
            let number: Double = compact ? 20 : 26
            let legend: Double = compact ? 10 : 11
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Circle().fill(
                        AngularGradient(
                            stops: [
                                .init(color: Palette.pink, location: 0), .init(color: Palette.pink, location: 0.7),
                                .init(color: Palette.pink.opacity(0.22), location: 0.7),
                                .init(color: Palette.pink.opacity(0.22), location: 1),
                            ], center: .center, angle: .degrees(-90))
                    )
                    .mask(
                        RadialGradient(
                            colors: [.clear, .black], center: .center,
                            startRadius: diameter / 2 - 9, endRadius: diameter / 2 - 8))
                    GlassIcon("flame.fill", size: compact ? 16 : 20, strokeWidth: 1.5, filled: true)
                        .foregroundStyle(Palette.pink)
                }
                .frame(width: diameter, height: diameter)
                .accessibilityElement(children: .ignore).accessibilityLabel("70%")
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    GlassText(
                        "420", size: number, weight: .semibold, lineHeight: number, tracking: -0.03 * number,
                        tabular: true)
                    GlassText(
                        "/600", size: number, weight: .semibold, lineHeight: number, tracking: -0.03 * number,
                        tabular: true
                    )
                    .opacity(0.5)
                }.accessibilityElement(children: .combine)
                GlassText("MOVE · KCAL", size: legend, weight: .semibold, alignment: .leading, tracking: 0.025 * legend)
                    .padding(.top, 4).foregroundStyle(Palette.pink)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct Batteries: View {
        let compact: Bool
        var body: some View {
            let size: Double = compact ? 11 : 12
            VStack(spacing: 0) {
                ForEach(0..<3) { i in
                    let level = [82, 64, 18][i]
                    if i > 0 { Spacer(minLength: 0) }
                    HStack(spacing: compact ? 4 : 6) {
                        GlassIcon(["iphone", "airpods", "applewatch"][i], size: 14, strokeWidth: 1.5)
                            .accessibilityHidden(true)
                        GlassText(
                            ["Phone", "Earbuds", "Watch"][i], size: size, weight: .semibold, lineHeight: size,
                            alignment: .leading)
                        Spacer(minLength: 0)
                        GlassText(
                            "\(level)%", size: size, weight: .semibold, lineHeight: size, alignment: .trailing,
                            tabular: true
                        )
                        .opacity(0.6)
                    }.accessibilityElement(children: .combine)
                    Progress(fraction: Double(level) / 100, ink: level > 20 ? Palette.green : Palette.pink).padding(
                        .top, 6)
                }
            }
        }
    }

    private struct Track: View {
        let compact: Bool
        var body: some View {
            let side: Double = compact ? 72 : 104
            let radius = side * 0.7 * sqrt(2)
            HStack(spacing: compact ? 14 : 20) {
                LinearGradient(
                    colors: [Palette.pink, Palette.indigo], startPoint: .topLeading, endPoint: .bottomTrailing
                )
                .overlay {
                    RadialGradient(
                        colors: [Palette.yellow, Palette.yellow.opacity(0)], center: .init(x: 0.3, y: 0.3),
                        startRadius: radius * 0.22, endRadius: radius * 0.23)
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    GlassText("NOW PLAYING", size: 11, weight: .semibold, alignment: .leading, tracking: 0.275).opacity(
                        0.6)
                    GlassText(
                        "Slow Liquid", size: 17, weight: .semibold, lineHeight: 21.25, alignment: .leading,
                        tracking: -0.17
                    )
                    .lineLimit(1).padding(.top, 4)
                    GlassText("Glasswork", size: 13, weight: .medium, alignment: .leading).lineLimit(1).opacity(0.6)
                    Progress(fraction: 0.38).padding(.top, 12)
                    HStack {
                        GlassText("1:12", size: 11, weight: .medium, alignment: .leading, tabular: true)
                        Spacer()
                        GlassText("-2:04", size: 11, weight: .medium, alignment: .trailing, tabular: true)
                    }.opacity(0.6).padding(.top, 6)
                }
            }
        }
    }

    private struct Progress: View {
        let fraction: Double
        var ink: Color?
        var body: some View {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.foreground.opacity(0.15))
                    if let ink {
                        Capsule().fill(ink).frame(width: g.size.width * fraction)
                    } else {
                        Capsule().frame(width: g.size.width * fraction)
                    }
                }
            }.frame(height: 4).accessibilityHidden(true)
        }
    }
}
