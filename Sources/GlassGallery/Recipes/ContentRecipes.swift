import SwiftUI
import LiquidGlass

// MARK: - glass-badge-basic

/// Hover anywhere on the host to accelerate its badge.
struct NewBadgeExample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("December").font(.title2.bold())
            Text("Sliders, switches and checkboxes, now in glass.")
        }
        .padding(24)
        .frame(maxWidth: 300, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: 28).stroke(.secondary.opacity(0.3)) }
        .overlay(alignment: .topTrailing) {
            GlassBadge("New", color: .orange).offset(x: 9, y: -9)
        }
        .glassBadgeHost()
    }
}

// MARK: - glass-badge-colors

struct BadgeColorsExample: View {
    var body: some View {
        HStack(spacing: 16) {
            GlassBadge("Beta", dotColor: .yellow, color: .black)
            GlassBadge("Live", dotColor: .pink, color: .white, ink: .black)
            GlassBadge("Pro", dotColor: .white, color: .orange, ink: .black)
        }
    }
}

// MARK: - glass-badge-dock

struct DockBadgeExample: View {
    @State private var tab = 0

    var body: some View {
        GlassTabs(
            options: [
                .init(0, "Home", systemImage: "house"),
                .init(1, "Search", systemImage: "magnifyingglass"),
                .init(2, "Shop", systemImage: "bag"),
            ],
            value: $tab, label: "Sections"
        )
        .overlay(alignment: .topTrailing) {
            if tab != 2 {
                GlassBadge("New", color: .orange).offset(x: 12, y: -12)
                    .allowsHitTesting(false)
            }
        }
        .glassBadgeHost()
    }
}

// MARK: - glass-badge-inline

struct PopularPlanExample: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("Team").font(.headline)
            GlassBadge("Popular", dotColor: .pink, color: .purple, width: 72)
            Spacer()
            Text("$24").monospacedDigit()
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .frame(maxWidth: 400)
        .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
        .glassBadgeHost()
    }
}

// MARK: - glass-badge-palette

struct BadgePaletteExample: View {
    @State private var color = Color.indigo

    var body: some View {
        VStack(spacing: 24) {
            GlassBadge("Studio", dotColor: .white, tint: 0.8, color: color, width: 80)
            ColorPicker("Badge color", selection: $color)
        }
        .frame(width: 240)
    }
}

// MARK: - glass-badge-product

struct SaleBadgeExample: View {
    var body: some View {
        VStack(alignment: .leading) {
            Circle().fill(.black).frame(width: 128, height: 128)
                .overlay { Circle().fill(.pink).frame(width: 40, height: 40) }
                .frame(width: 240, height: 200)
                .background(.yellow, in: RoundedRectangle(cornerRadius: 24))
                .overlay(alignment: .topTrailing) {
                    GlassBadge("Sale", dotColor: .yellow, color: .pink)
                        .offset(x: 10, y: -10)
                }
            Text("Night Drive LP").font(.headline)
        }
        .glassBadgeHost()
    }
}

// MARK: - glass-badge-tint

struct TintedBadgeExample: View {
    @State private var tint = 0.35

    var body: some View {
        VStack(spacing: 20) {
            GlassBadge("Sold out", dotColor: .yellow, speed: 0.25, tint: tint, color: .black, width: 96)
                .frame(width: 268, height: 146)
                .glassBackdrop {
                    LinearGradient(colors: [.pink, .indigo], startPoint: .leading, endPoint: .trailing)
                }
                .clipShape(RoundedRectangle(cornerRadius: 18))
            Slider(value: $tint, in: 0...1) { Text("Tint") }
        }
        .frame(width: 268)
    }
}

// MARK: - glass-card-basic

struct FrostedCardExample: View {
    var body: some View {
        GlassCard(tint: 0.42, blur: 8, live: true, corners: .init(26)) {
            VStack(alignment: .leading, spacing: 10) {
                Text("10:00").font(.title.bold())
                Label("Design review", systemImage: "calendar")
            }
            .padding(28)
        }
        .frame(width: 320, height: 280)
        .glassBackdrop {
            LinearGradient(colors: [.teal, .cyan, .indigo], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 32))
    }
}

// MARK: - glass-card-widgets

struct GlassWidgetsExample: View {
    @State private var playing = false

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                GlassCard {
                    Label("Move", systemImage: "figure.walk").frame(width: 130, height: 130)
                }
                GlassCard {
                    Label("82%", systemImage: "battery.75percent").frame(width: 130, height: 130)
                }
            }
            GlassCard {
                HStack {
                    Text("Night Drive").font(.headline)
                    Spacer()
                    GlassButton("", systemImage: playing ? "pause" : "play") { playing.toggle() }
                        .accessibilityLabel(playing ? "Pause" : "Play")
                }
                .padding(18).frame(width: 272)
            }
        }
        .padding(20)
        .glassBackdrop {
            LinearGradient(colors: [.mint, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

// MARK: - glass-accordion-basic

struct ArticleSectionsExample: View {
    var body: some View {
        GlassAccordion {
            VStack(spacing: 16) {
                HStack {
                    GlassAccordionPrevious()
                    GlassAccordionNext()
                    GlassAccordionClose()
                }
                GlassAccordionList {
                    GlassAccordionItem("audio", title: "Audio") { Text("Adjust volume and balance.") }
                    GlassAccordionItem("display", title: "Display") { Text("Choose a color profile.") }
                    GlassAccordionItem("input", title: "Input") { Text("Select a microphone.") }
                }
            }
        }
        .frame(maxWidth: 420)
    }
}

// MARK: - glass-accordion-tiles

struct TileSectionsExample: View {
    @State private var expanded: Set<String> = ["mix"]

    var body: some View {
        GlassAccordion(variant: .tiles, value: $expanded, multiple: true) {
            GlassAccordionItem("mix", title: "Mixing colors") {
                Text("Combine adjacent swatches.")
            }
            GlassAccordionItem("save", title: "Saving colors") {
                Text("Keep your favorites together.")
            }
        }
        .frame(maxWidth: 420)
    }
}

// MARK: - glass-carousel-basic

struct ColorCarouselExample: View {
    private let colors: [Color] = [.mint, .orange, .pink, .cyan, .purple]

    var body: some View {
        GlassCarousel(
            count: colors.count, slideSize: 210, height: 254,
            defaultPage: 2, interval: 3, showsSteps: false, label: "Colors",
            controls: { _ in
                AnyView(
                    GlassCarouselControls {
                        GlassCarouselPlay()
                        GlassCarouselIndicators()
                    })
            }
        ) { item in
            RoundedRectangle(cornerRadius: 24).fill(colors[item.index])
                .overlay { Text("Color \(item.page)").font(.title.bold()) }
        }
    }
}

// MARK: - glass-carousel-vertical

struct VerticalCarouselExample: View {
    private let colors: [Color] = [.indigo, .pink, .green, .orange, .mint]

    var body: some View {
        GlassCarousel(
            count: colors.count, orientation: .vertical,
            height: 440, defaultPage: 2, interval: 3, label: "Colors"
        ) { item in
            RoundedRectangle(cornerRadius: 28).fill(colors[item.index])
                .overlay { Text("Color \(item.page)").font(.title.bold()) }
                .glassReflector(version: item.index)
        }
        .frame(maxWidth: 360)
    }
}
