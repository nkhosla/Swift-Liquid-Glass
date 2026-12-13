import SwiftUI
import LiquidGlass

struct ContentExamples: View {
    @Environment(\.studio) private var studio
    let family: String, variant: String, size: CGSize
    private let dock = 0
    @State private var appeared = Date()
    @Environment(\.galleryDate) private var referenceTime
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var scheme
    private var width: Double { max(1, size.width) }
    var body: some View {
        switch family {
        case "carousel": carousel
        case "accordion": accordion
        case "card": cards
        default: badges
        }
    }
    private var carouselSettings: GlassCarouselOptions {
        var options = studio.carousel
        if width < 640 && options.blur == CAROUSEL.blur && options.edge == nil { options.blur = 0 }
        return options
    }
    @ViewBuilder private var carousel: some View {
        if variant == "vertical" {
            GlassCarousel(
                count: 7, orientation: .vertical, height: min(size.height, 512), defaultPage: 2, interval: 3,
                fade: studio.fade, bend: studio.bend, label: "Not just a fruit", options: carouselSettings
            ) { state in
                Melon(index: state.index).glassReflector(version: state.index)
            }.frame(maxWidth: 392)
        } else {
            let length = max(1, min(size.width * 0.72, studio.slideSize))
            GlassCarousel(
                count: 7, slideSize: length, height: length + 44, defaultPage: 2, interval: 3, fade: studio.fade,
                bend: studio.bend,
                showsSteps: false, label: "Not just a fruit", options: carouselSettings,
                controls: { _ in
                    AnyView(
                        GlassCarouselControls {
                            GlassCarouselPlay()
                            GlassCarouselIndicators()
                        })
                }
            ) { state in
                Melon(index: state.index).frame(height: length + 44).frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
    private static let pillars = [
        ("Shahada", "The testimony that there is no god but Allah, and that Muhammad is His messenger."),
        ("Salah", "Five prayers a day, at dawn, noon, afternoon, sunset and night, facing the Kaaba."),
        ("Zakat", "One fortieth of the savings held for a year, given to those in need."),
        ("Sawm", "The fast of Ramadan: no food or drink from dawn until sunset, for a month."),
        ("Hajj", "The pilgrimage to Mecca, once in a lifetime for those who are able to make it."),
    ]
    private static let questions = [
        (
            "When does the fast begin and end?",
            "It begins at dawn, with the call to the fajr prayer, and ends at sunset, with the call to maghrib."
        ),
        (
            "Who may leave the fast?",
            "The sick and the traveller may leave it and make up the days later. Those who cannot fast at all feed a person in need for each day."
        ),
        (
            "What is zakat al-fitr?",
            "A small charity given for every member of the household before the Eid prayer, so that no one goes without on the day of Eid."
        ),
        (
            "How is zakat worked out?",
            "One fortieth of the savings above the nisab that have been held for a lunar year."
        ),
    ]
    @ViewBuilder private var accordion: some View {
        if variant == "tiles" {
            GlassAccordion(variant: .tiles, defaultValue: ["0"]) {
                ForEach(Self.questions.indices, id: \.self) { i in
                    let item = Self.questions[i]
                    GlassAccordionItem(String(i), title: item.0) {
                        GlassText(item.1, size: 16, lineHeight: 26, maxWidth: min(448, width) - 50, alignment: .leading)
                    }
                }
            }.frame(width: min(448, width))
        } else {
            GlassAccordion {
                HStack(spacing: width < 460 ? 16 : 24) {
                    VStack(spacing: 20) {
                        GlassAccordionPrevious()
                        GlassAccordionNext()
                    }
                    GlassAccordionList {
                        ForEach(Self.pillars.indices, id: \.self) { i in
                            let entry = Self.pillars[i]
                            GlassAccordionItem(String(i), title: entry.0) {
                                Text("\(Text(entry.0 + ".").fontWeight(.medium)) \(entry.1)")
                            }
                        }
                    }
                }.frame(height: min(544, size.height))
                    .overlay(alignment: .topTrailing) { GlassAccordionClose().padding(.top, 16) }
            }.frame(width: min(544, max(1, width - 32)))
        }
    }
    @ViewBuilder private var badges: some View {
        switch variant {
        case "colors":
            DemoFlow(40) {
                ForEach(0..<3) { i in
                    let side = 112.0
                    VStack(spacing: 12) {
                        Color.clear.frame(width: side, height: side)
                            .overlay(alignment: .topTrailing) {
                                GlassBadge(
                                    ["Beta", "Live", "Pro"][i], dotColor: [Palette.yellow, Palette.pink, .white][i],
                                    color: [Palette.carbon, .white, Color(glassHex: 0xffb900)][i],
                                    ink: i == 0 ? .white : Palette.carbon
                                )
                                .offset(x: 12, y: -8)
                            }.glassBackdrop {
                                RoundedRectangle(cornerRadius: 30, style: .circular)
                                    .fill([Palette.yellow, Palette.pink, Color(glassHex: 0x0a84ff)][i])
                            }.glassBadgeHost()
                        GlassText(["Notes", "Radio", "Studio"][i], size: 14, weight: .medium, lineHeight: 20)
                    }
                }
            }
        case "dock":
            HStack(spacing: 6) {
                ForEach(0..<4) { i in
                    Button {
                    } label: {
                        GlassIcon(["house", "magnifyingglass", "books.vertical", "bag"][i], size: 24, strokeWidth: 1.5)
                            .glassFont(size: 20, weight: .light).frame(width: 56, height: 56)
                            .foregroundStyle(
                                dock == i
                                    ? (scheme == .dark ? Palette.carbon : Color.white)
                                    : Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x737373)
                            )
                            .background(
                                dock == i ? (scheme == .dark ? Color.white : Palette.carbon) : Color.clear, in: Circle()
                            )
                    }.buttonStyle(.plain).accessibilityLabel(["Home", "Search", "Library", "Store"][i])
                        .overlay(alignment: .topLeading) {
                            if i == 3 {
                                GlassBadge("New", dotColor: Color(glassHex: 0xfff7ed), color: Color(glassHex: 0xff6900))
                                    .offset(x: 32, y: -12)
                            }
                        }.glassBadgeHost()
                }
            }.padding(8).glassBackdrop { Capsule().fill(scheme == .dark ? Color(glassHex: 0x262626) : Color.white) }
        case "inline":
            VStack(spacing: 8) {
                ForEach(0..<3) { i in
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 10) {
                                Text(["Starter", "Team", "Scale"][i]).glassFont(size: 17, weight: .semibold).tracking(
                                    -0.425
                                ).frame(height: 25.5)
                                if i == 1 {
                                    GlassBadge(
                                        "Popular", dotColor: Color(glassHex: 0xc4b5fd),
                                        color: Color(glassHex: 0x7f22fe), width: 72)
                                }
                            }
                            Text(
                                [
                                    "One project, community support", "Unlimited projects, shared library",
                                    "Audit log, SSO and priority support",
                                ][i]
                            ).glassFont(size: 14).foregroundStyle(
                                Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x737373)
                            ).frame(minHeight: 20)
                        }
                        Spacer()
                        Text(["$0", "$24", "$96"][i]).glassFont(size: 20, weight: .semibold).monospacedDigit().tracking(
                            -0.5)
                    }.padding(.horizontal, 20).padding(.vertical, 16).glassBackdrop {
                        RoundedRectangle(cornerRadius: 16, style: .circular).fill(
                            scheme == .dark ? Color(glassHex: 0x262626) : Color.white)
                    }.glassBadgeHost()
                }
            }.frame(width: min(448, width))
        case "palette": BadgePalette(width: min(width, 448)).frame(width: min(448, width))
        case "product":
            VStack(spacing: 16) {
                ZStack {
                    Circle().fill(Palette.carbon).frame(width: 160)
                    Circle().fill(Palette.pink).frame(width: 56)
                    Circle().fill(Palette.yellow).frame(width: 8)
                }.frame(width: min(320, width), height: min(320, width) * 0.75).overlay(alignment: .topTrailing) {
                    GlassBadge("Sale", dotColor: Palette.yellow, color: Color(glassHex: 0xec003f)).offset(x: 10, y: -10)
                }
                .glassBackdrop { RoundedRectangle(cornerRadius: 28, style: .circular).fill(Palette.yellow) }
                .glassBadgeHost()
                HStack {
                    Text("Night Drive LP").glassFont(size: 17, weight: .semibold).tracking(-0.425)
                    Spacer()
                    HStack(spacing: 4) {
                        Text("$26").strikethrough().glassFont(size: 15).foregroundStyle(
                            Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x525252))
                        Text("$18").glassFont(size: 15, weight: .semibold)
                    }.monospacedDigit()
                }.frame(height: 26).padding(.horizontal, 4).offset(y: -1)
            }.frame(width: min(width, 320))
        case "tint":
            VStack(alignment: .leading, spacing: 4) {
                Text("Colour Fields").glassFont(size: 24, weight: .semibold).tracking(-0.6).frame(height: 32)
                Text("Tonight, 21:00 · Hall B").glassFont(size: 15).opacity(0.8).frame(height: 22.5)
            }.foregroundStyle(.white).padding(.top, 144).padding(.horizontal, 28).padding(.bottom, 28)
                .frame(width: min(width, 384), alignment: .leading)
                .overlay(alignment: .topLeading) {
                    GlassBadge("Sold out", dotColor: Palette.yellow, speed: 0.25, tint: 0.35, color: .black, width: 96)
                        .padding(20)
                }.glassBackdrop {
                    HStack(spacing: 0) {
                        Color(glassHex: 0x0a84ff)
                        Palette.pink
                        Palette.yellow
                        Palette.green
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 32, style: .circular)).glassBadgeHost()
        default:
            VStack(alignment: .leading, spacing: 8) {
                GlassText(
                    (referenceTime ?? Date()).formatted(.dateTime.month(.wide).locale(Locale(identifier: "tr_TR"))),
                    size: 24, role: .display, lineHeight: 32, alignment: .leading
                )
                .foregroundStyle(scheme == .dark ? Color.white : Color(glassHex: 0x0a0a0a))
                GlassText(
                    "Sliders, switches and checkboxes, now in liquid glass.", size: 14, lineHeight: 22.75,
                    maxWidth: min(width, 320) - 50, alignment: .leading
                )
                .foregroundStyle(scheme == .dark ? Color(glassHex: 0xa1a1a1) : Color(glassHex: 0x525252))
            }.offset(y: -1 / max(1, displayScale)).padding(25).frame(width: min(width, 320), alignment: .leading).frame(
                minHeight: 136
            )
            .overlay {
                RoundedRectangle(cornerRadius: 28, style: .circular).strokeBorder(
                    scheme == .dark ? Color.white.opacity(0.20) : Color(glassHex: 0x0a0a0a).opacity(0.15))
            }
            .overlay(alignment: .topTrailing) {
                GlassBadge("New", color: Color(glassHex: 0xf54900)).offset(x: 9, y: -9)
            }.glassBadgeHost()
        }
    }
    @ViewBuilder private var cards: some View {
        if variant == "widgets" {
            WidgetCards().frame(width: min(672, size.width), height: size.width < 640 ? 373.75 : 470).glassBackdrop {
                Spectrum()
            }.clipShape(RoundedRectangle(cornerRadius: 24))
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: still)) { time in
                let t = still ? 0 : max(0, time.date.timeIntervalSince(appeared))
                HStack(spacing: 20) {
                    GlassCard(appearance: studio.card, live: true) {
                        Weather().padding(17).frame(width: 176, height: 176)
                    }
                    if size.width >= 452 {
                        GlassCard(appearance: studio.card, live: true) {
                            Agenda().padding(21).frame(width: 256, height: 176)
                        }
                    }
                }.frame(width: size.width, height: 288)
                    .glassBackdrop { MovingPills(time: t) }
            }
        }
    }
}
private struct BadgePalette: View {
    @Environment(\.colorScheme) private var scheme
    let colors: [UInt32] = [0x009966, 0xec003f, 0xffb900, 0x00a6f4, 0x7f22fe, 0x171717]
    let dots: [UInt32] = [0xa7f3d0, 0xfecdd3, 0x78350f, 0xe0f2fe, 0xddd6fe, 0xf97316]
    let labels = ["Open", "Sale", "Soon", "Beta", "Pro", "New"]
    let width: Double
    let names = ["emerald-600", "rose-600", "amber-400", "sky-500", "violet-600", "neutral-900"]
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
            ForEach(0..<6) { i in
                VStack(spacing: 16) {
                    GlassBadge(
                        labels[i], dotColor: Color(glassHex: dots[i]),
                        color: i == 5 && scheme == .dark ? .white : Color(glassHex: colors[i]),
                        ink: i == 2 || (i == 5 && scheme == .dark) ? Palette.carbon : .white)
                    Text("bg-" + names[i]).glassFont(size: 12, role: .mono).fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(.primary.opacity(0.7)).frame(minHeight: 16)
                }.padding(.horizontal, 16).padding(.vertical, 28).frame(maxWidth: .infinity).frame(
                    minHeight: width < 430 ? 126 : 110, alignment: .top
                ).glassBackdrop {
                    RoundedRectangle(cornerRadius: 24, style: .circular).fill(
                        scheme == .dark ? Color(glassHex: 0x262626) : Color.white)
                }.glassBadgeHost()
            }
        }
    }
}
private struct Melon: View {
    let index: Int
    let colors: [[UInt32]] = [
        [0xf6eddc, 0xeadcc2, 0xfbf7ec], [0xb5302f, 0x9e2828, 0xcc4a45], [0xcfe5ee, 0xb9d5e1, 0xe8f3f7],
        [0x26262a, 0x1b1b1d, 0x3a3a3f], [0xf4d58d, 0xe8c26e, 0xfae6b4], [0x0f3d26, 0x0b301e, 0x1b5236],
        [0xf7cfcb, 0xefbab5, 0xfbe3e0],
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Canvas { g, s in
                let w = s.width, h = s.height
                func fill(_ p: Path, _ hex: UInt32) { g.fill(p, with: .color(Color(glassHex: hex))) }
                let palette = colors[index]
                fill(Path(CGRect(origin: .zero, size: s)), palette[0])
                fill(Path(CGRect(x: 0, y: h * 0.7, width: w, height: h * 0.3)), palette[1])
                fill(Path(ellipseIn: .init(x: w * 0.14, y: h * 0.71, width: w * 0.72, height: h * 0.1)), palette[2])
                let r = w * 0.39, top = h * 0.76 - r
                for (f, c) in [(1.0, UInt32(0x1f6b3f)), (0.94, 0x7db85a), (0.89, 0xf7f3e3), (0.84, 0xe0383e)] {
                    var p = Path()
                    p.addArc(
                        center: .init(x: w / 2, y: top), radius: r * f, startAngle: .zero, endAngle: .degrees(180),
                        clockwise: false)
                    p.closeSubpath()
                    fill(p, c)
                }
                for (x, y) in [
                    (0.237, 0.24), (0.342, 0.45), (0.485, 0.525), (0.628, 0.45), (0.733, 0.24), (0.378, 0.17),
                    (0.485, 0.255), (0.592, 0.17),
                ] {
                    fill(
                        Path(
                            roundedRect: .init(
                                x: w * 0.11 + 2 * r * x, y: top + r * y, width: r * 0.06, height: r * 0.09),
                            cornerRadius: r * 0.03), 0x1b1b1d)
                }
            }.clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            VStack(alignment: .leading, spacing: 1) {
                Text("Watermelon").glassFont(size: 13, weight: .medium).frame(height: 14)
                Text("Not just a fruit").glassFont(size: 12).foregroundStyle(.secondary).frame(height: 17)
            }.padding(.horizontal, 4)
        }
    }
}
