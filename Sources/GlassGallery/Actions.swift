import SwiftUI
import LiquidGlass

private enum DemoError: Error { case offline }
struct ActionExamples: View {
    @Environment(\.studio) private var studio
    let family: String, variant: String, size: CGSize, center: GlassToastCenter
    @State private var playing = false
    @State private var generation = 0
    @State private var zoom = 3
    @State private var followed = false
    @State private var snoozed = false
    @State private var overReset = false
    @Environment(\.glassTypography) private var typography
    @Environment(\.galleryDate) private var referenceTime
    @Environment(\.colorScheme) private var scheme
    var small: Bool { size.width < 550 }
    private var black: Color { scheme == .dark ? .white : Palette.carbon }
    private var inverse: Color { scheme == .dark ? Palette.carbon : .white }
    var body: some View {
        switch family {
        case "button-group": groups
        case "action-button": actions
        case "slide-to-confirm": slides
        default: buttons
        }
    }
    @ViewBuilder private var buttons: some View {
        switch variant {
        case "tinted":
            VStack(spacing: 40) {
                DemoFlow(12) {
                    button("Continue", Palette.cobalt)
                    button("Publish", black, ink: inverse)
                    button("Delete", Color(glassHex: 0xec003f))
                    outlinedButton("Cancel")
                }
                DemoFlow(12) {
                    button("Small", Palette.emerald, .sm)
                    button("Medium", Palette.emerald, .md)
                    button("Large", Palette.emerald)
                    button("Extra large", Palette.emerald, .xl)
                }
            }
        case "pull":
            HStack(spacing: 16) {
                GlassButton("", systemImage: "plus", size: .lg, tint: 0.2) {}.accessibilityLabel("Add")
                GlassButton("Hold and drag", size: .lg, tint: 0.2) {}
                GlassButton("", systemImage: "mic", material: .tinted(black), size: .lg) {}
                    .foregroundStyle(inverse).accessibilityLabel("Record")
            }.frame(width: min(500, size.width), height: 120).glassBackdrop { Ruler() }
        case "corners":
            DemoFlow(16) {
                GlassButton(
                    "New project", systemImage: "plus", iconPosition: .start, size: .xl, tint: 0.3, corners: .init(16)
                ) {}
                GlassButton("Open", material: .tinted(black), size: .xl, corners: .init(16)) {}
                    .foregroundStyle(inverse)
            }.frame(width: min(size.width, 672), height: 288).glassBackdrop { Ruler(horizontal: true) }.clipShape(
                RoundedRectangle(cornerRadius: 24))
        case "props": properties
        case "scrim": scrim
        case "link":
            VStack(spacing: 8) {
                GlassText("Start building", size: 30, weight: .semibold, lineHeight: 36, tracking: -0.75)
                GlassText("Everything you need is in the docs.", size: 16, lineHeight: 24).foregroundStyle(
                    Color(glassHex: scheme == .dark ? 0xa1a1a1 : 0x525252))
                Link(destination: URL(string: "https://liquidglass.onemorethink.dev/docs")!) {
                    HStack(spacing: 8) {
                        GlassText("Read the docs", size: 15, weight: .semibold, lineHeight: 22.5)
                        GlassIcon("arrow.right", size: 18, strokeWidth: 1.5)
                    }
                }.buttonStyle(GlassButtonStyle(material: .tinted(Color(glassHex: 0x7f22fe)), size: .lg))
                    .foregroundStyle(.white).padding(.top, 16)
            }
        default:
            GlassButton(
                playing ? "Pause" : "Play", systemImage: playing ? "pause" : "play", iconPosition: .start,
                size: .xl, tint: 0
            ) {
                if variant == "swap" { playing.toggle() }
            }.accessibilityIdentifier("play")
        }
    }
    private func button(_ title: String, _ color: Color, _ size: GlassSize = .lg, ink: Color = .white) -> some View {
        GlassButton(title, material: .tinted(color), size: size) { playing.toggle() }.foregroundStyle(ink)
    }
    private func outlinedButton(_ title: String) -> some View {
        GlassButton(
            material: .tinted(.white), size: .lg, optics: .init(borderColor: .black, borderAlpha: 0.15, borderWidth: 1)
        ) {
            playing.toggle()
        } label: {
            GlassText(title, size: 15, weight: .semibold, lineHeight: 22.5).padding(.horizontal, 1)
        }.foregroundStyle(Palette.carbon)
    }
    private func row<V: View>(_ name: String, @ViewBuilder content: () -> V) -> some View {
        let layout =
            size.width < 640
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 24))
        return layout {
            GlassText(name, size: 12, role: .mono, lineHeight: 16, alignment: .leading).foregroundStyle(
                Color(glassHex: scheme == .dark ? 0xa1a1a1 : 0x525252)
            ).frame(width: 80, height: 16, alignment: .leading)
            DemoFlow(10, centered: false) { content() }
        }
    }
    @ViewBuilder private var properties: some View {
        let all = VStack(alignment: .leading, spacing: 40) {
            row("material") {
                GlassButton("Clear", size: .lg) {}
                button("Save", Palette.cobalt)
                button("Delete", Color(glassHex: 0xec003f))
                outlinedButton("Share")
            }
            row("tint") {
                ForEach(0..<5) { i in
                    let value = Double(i) / 4
                    Button {
                    } label: {
                        GlassText(value.formatted(), size: 15, weight: .semibold, lineHeight: 22.5).frame(
                            width: 80, height: 48)
                    }
                    .buttonStyle(GlassButtonStyle(size: .lg, tint: value, padding: false))
                    .frame(width: 80, height: 64)
                    .glassBackdrop { Circle().fill(Palette.orange).frame(width: 64, height: 64) }
                    .frame(height: 48)
                }
            }
            row("size") { ForEach(GlassSize.allCases, id: \.self) { s in button(s.rawValue, Palette.emerald, s) } }
            row("icon") {
                GlassButton("Back", systemImage: "arrow.left", iconPosition: .start, size: .lg) {}
                GlassButton("Next", systemImage: "arrow.right", material: .tinted(Color(glassHex: 0x7f22fe)), size: .lg)
                {}.foregroundStyle(.white)
                GlassButton("", systemImage: "plus", material: .tinted(Color(glassHex: 0xfe9a00)), size: .lg) {}
                    .foregroundStyle(Color(glassHex: 0x0a0a0a)).accessibilityLabel("Add")
            }
            row("pull") {
                button("Hold and drag", black, ink: inverse)
                GlassButton("Stays put", size: .lg, pull: false) {}
            }
        }
        ViewThatFits(in: .vertical) {
            all.fixedSize(horizontal: false, vertical: true)
            ScrollView { all }
        }.frame(width: min(size.width, 576), alignment: .leading)
    }
    private var scrim: some View {
        VStack(alignment: .leading, spacing: 8) {
            Spacer()
            Text("TROMSØ · WINTER SEASON").glassFont(size: 12, weight: .semibold).tracking(2.16).opacity(0.7).frame(
                height: 16)
            ViewThatFits(in: .horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Chase the northern").frame(height: 37.8)
                    Text("lights").frame(height: 37.8)
                }.fixedSize()
                Text("Chase the northern lights").fixedSize(horizontal: false, vertical: true)
            }.glassFont(size: 36, weight: .semibold).tracking(-0.9)
                .frame(maxWidth: 384, alignment: .leading)
                .accessibilityElement(children: .ignore).accessibilityLabel("Chase the northern lights")
            DemoFlow(12, centered: false) {
                GlassButton("Plan the trip", systemImage: "arrow.right", size: .lg, tint: 0.35) {}
                GlassButton("Watch the film", systemImage: "play", iconPosition: .start, size: .lg, tint: 0.15) {
                    playing.toggle()
                }
            }.padding(.top, 16)
        }.padding(32).frame(width: min(672, size.width), height: 384, alignment: .bottomLeading)
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
            .glassBackdrop(surface: Color(glassHex: 0x070a1f)) { NorthernLights() }.clipShape(
                RoundedRectangle(cornerRadius: 24))
    }
    @ViewBuilder private var groups: some View {
        switch variant {
        case "split":
            VStack(spacing: 40) {
                DemoFlow(16) {
                    GlassButtonGroup(size: .lg, material: .tinted(Palette.cobalt)) {
                        GlassButtonGroupItem(followed ? "Following" : "Follow") { followed.toggle() }
                        GlassButtonGroupSeparator()
                        GlassButtonGroupItem(action: {}) { GlassIcon("chevron.down", size: 18, strokeWidth: 1.5) }
                            .accessibilityLabel("Follow options")
                    }.foregroundStyle(.white)
                    GlassButtonGroup(size: .lg, material: .tinted(black)) {
                        GlassButtonGroupText {
                            HStack(spacing: 8) {
                                GlassIcon("arrow.triangle.branch", size: 18, strokeWidth: 1.5)
                                GlassText("main", size: 15, weight: .medium, lineHeight: 22.5)
                            }
                        }
                        GlassButtonGroupSeparator()
                        GlassButtonGroupItem(action: { center.success("Copied") }) {
                            HStack(spacing: 8) {
                                GlassIcon("square.on.square", size: 18, strokeWidth: 1.5)
                                GlassText("Copy", size: 15, weight: .semibold, lineHeight: 22.5)
                            }
                        }
                    }.foregroundStyle(inverse)
                }
                DemoFlow(16) {
                    ForEach([GlassSize.sm, .md, .lg], id: \.self) { s in
                        GlassButtonGroup(size: s, material: .tinted(Palette.emerald)) {
                            ForEach(["Cut", "Copy", "Paste"], id: \.self) { title in
                                GlassButtonGroupItem(title) { center(.init(title)) }
                            }
                        }.foregroundStyle(.white)
                    }
                }
            }
        case "vertical":
            HStack {
                Text("Zoom \(zoom)").glassFont(size: 14, weight: .semibold).foregroundStyle(
                    Color(glassHex: scheme == .dark ? 0xa6a09b : 0x79716b)
                ).frame(maxHeight: .infinity, alignment: .top).padding(16)
                Spacer()
                GlassButtonGroup(orientation: .vertical, size: .lg) {
                    GlassButtonGroupItem(action: { zoom = min(5, zoom + 1) }) {
                        GlassIcon("plus", size: 18, strokeWidth: 1.5)
                    }.disabled(zoom >= 5).accessibilityLabel("Zoom in")
                    GlassButtonGroupItem(action: { zoom = max(1, zoom - 1) }) {
                        GlassIcon("minus", size: 18, strokeWidth: 1.5)
                    }.disabled(zoom <= 1).accessibilityLabel("Zoom out")
                    GlassButtonGroupSeparator()
                    GlassButtonGroupItem(action: { zoom = 3 }) { GlassIcon("scope", size: 18, strokeWidth: 1.5) }
                        .accessibilityLabel("My location")
                }.foregroundStyle(Palette.carbon)
            }.padding(32).frame(width: min(576, size.width), height: 320)
                .glassBackdrop { MapPattern() }.clipShape(RoundedRectangle(cornerRadius: 24))
        default: MessageGroup(width: size.width, center: center)
        }
    }
    @ViewBuilder private var actions: some View {
        if variant == "reset" {
            DemoFlow(32, rows: 20) {
                GlassActionButton(
                    "Add to cart", pendingLabel: "Adding", successLabel: "Added", resetAfter: 2.4,
                    icon: AnyView(GlassIcon("plus", size: 18)),
                    material: .tinted(Palette.cobalt), size: .lg
                ) { try await Task.sleep(for: .milliseconds(900)) }
                GlassActionButton(
                    "Send (fails)", pendingLabel: "Sending", errorLabel: "Not sent, retry",
                    material: .tinted(Color(glassHex: 0xec003f)), size: .lg
                ) {
                    try await Task.sleep(for: .milliseconds(900))
                    throw DemoError.offline
                }
            }.foregroundStyle(.white)
        } else {
            VStack(spacing: 24) {
                GlassActionButton(
                    "Deploy to production", pendingLabel: "Deploying", successLabel: "Deployed", resetKey: generation,
                    sweep: .init(
                        options: studio.sweepOptions(
                            from: .center,
                            colors: [UInt32(0x0b3fb8), 0x0a6cff, 0x5aa9ff, 0xd6e9ff].map { Color(glassHex: $0) })),
                    material: .tinted(Color(glassHex: 0x0a6cff)), size: .lg
                ) {
                    try await Task.sleep(for: .milliseconds(1400))
                }.foregroundStyle(.white)
                Button {
                    generation += 1
                } label: {
                    HStack(spacing: 6) {
                        GlassIcon("arrow.counterclockwise", size: 14, strokeWidth: 1.5).accessibilityHidden(true)
                        GlassText("Start over", size: 14, lineHeight: 20)
                    }
                }.buttonStyle(.plain)
                    .onHover { overReset = $0 }
                    .foregroundStyle(overReset ? black : Color(glassHex: scheme == .dark ? 0xa1a1a1 : 0x525252))
            }
        }
    }
    @ViewBuilder private var slides: some View {
        if variant == "sweep" {
            VStack(spacing: 26) {
                Text(snoozed ? "Published" : "Draft").glassFont(size: 32, weight: .semibold)
                GlassSlideToConfirm(
                    "Slide to publish", pendingLabel: "Publishing", successLabel: "Published",
                    size: .lg, sweep: .init(options: studio.sweepOptions(from: .center), change: { snoozed = true })
                ) {
                    try await Task.sleep(for: .milliseconds(500))
                }.id(generation).frame(maxWidth: 320)
                Button("Reset") {
                    snoozed = false
                    generation += 1
                }.buttonStyle(.plain).foregroundStyle(.secondary)
            }.padding(.horizontal, 20)
        } else if variant == "compact" {
            GlassSlideToConfirm("Send", pendingLabel: "Sending", successLabel: "Sent", resetAfter: 2.6, size: .xl) {
                try await Task.sleep(for: .milliseconds(1400))
            }.frame(width: 256)
        } else {
            let narrow = size.width < 512
            let layout = narrow ? AnyLayout(VStackLayout(spacing: 32)) : AnyLayout(HStackLayout(spacing: 32))
            layout {
                VStack(alignment: narrow ? .center : .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        GlassIcon("alarm", size: 20, strokeWidth: 1.6)
                        Text("Time to ").font(typography.font(size: 18, weight: .light))
                            + Text("wake up").font(typography.font(size: 18, role: .display))
                    }.glassFont(size: 18).opacity(0.7).frame(height: 28)
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        let time = referenceTime ?? t.date
                        let hour = Calendar.current.component(.hour, from: time)
                        let minute = Calendar.current.component(.minute, from: time)
                        Text(String(format: "%02d:%02d", hour, minute))
                            .glassFont(size: 72, weight: .semibold).tracking(-1.8).monospacedDigit().frame(height: 72)
                    }
                }.frame(maxWidth: narrow ? nil : .infinity, alignment: .leading)
                VStack(spacing: 12) {
                    Button {
                    } label: {
                        Text("Snooze").glassFont(size: 20, weight: .semibold).foregroundStyle(.white).frame(
                            width: 288, height: 96
                        ).background(Color(glassHex: 0xff6900), in: Capsule()).glassReflector()
                    }.buttonStyle(AlarmButtonStyle())
                    GlassSlideToConfirm(
                        "Slide to stop", successLabel: "Stopped", resetAfter: 2.6,
                        icon: AnyView(RoundedRectangle(cornerRadius: 6).frame(width: 28, height: 28)), size: .xl,
                        fill: false, fillColor: black, fillInk: inverse, mirror: true
                    ) {}
                }.frame(width: 288)
            }.frame(maxWidth: 672)
        }
    }
}

private struct AlarmButtonStyle: ButtonStyle {
    @Environment(\.glassReducedMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .animation(still ? nil : .easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct MessageGroup: View {
    let width: Double, center: GlassToastCenter
    var dropdown = false
    var body: some View {
        HStack(spacing: 8) {
            GlassButtonGroup(material: .tinted(Palette.carbon)) {
                if dropdown {
                    GlassButtonGroupItem(action: { center.info("Back") }) {
                        GlassIcon("arrow.left", size: 16, strokeWidth: 1.5)
                    }.accessibilityLabel("Back")
                } else {
                    GlassButtonGroupItem(reveal: "Back", action: { center.info("Back") }) {
                        GlassIcon("arrow.left", size: 16, strokeWidth: 1.5)
                    }
                }
            }.foregroundStyle(.white)
            GlassButtonGroup(expanded: width >= 440) {
                GlassButtonGroupItem(reveal: "Archive", action: { center.success("Archived") }) {
                    GlassIcon("archivebox", size: 16, strokeWidth: 1.5)
                }
                GlassButtonGroupItem(reveal: "Report", action: { center.info("Report") }) {
                    GlassIcon("flag", size: 16, strokeWidth: 1.5)
                }
            }.foregroundStyle(Palette.carbon)
            GlassButtonGroup(material: .clear, expanded: dropdown && width >= 440) {
                GlassButtonGroupItem(reveal: "Snooze", action: { center.info("Snoozed") }) {
                    GlassIcon("clock", size: 16, strokeWidth: 1.5)
                }
            }
            if dropdown {
                GlassDropdownMenu(items: items, over: .center) { open in
                    GlassButtonGroup {
                        GlassButtonGroupItem(action: { open.wrappedValue.toggle() }) {
                            GlassIcon("ellipsis", size: 16, strokeWidth: 1.5)
                        }
                        .glassMenuTrigger().accessibilityLabel("More")
                    }.foregroundStyle(Palette.carbon)
                }
            } else {
                GlassMenu(items: items, align: .end) { button($0) }
            }
        }
    }
    private var items: [GlassMenuItem] {
        [
            .action("Mark as read", systemImage: "envelope.open") { center.info("Marked as read") },
            .action("Add label", systemImage: "tag") { center.info("Added label") },
            .action("Mute thread", systemImage: "bell.slash") { center.info("Muted") }, .separator,
            .action("Delete", systemImage: "trash", destructive: true) { center.info("Deleted") },
        ]
    }
    private func button(_ binding: Binding<Bool>) -> some View {
        GlassButtonGroup {
            GlassButtonGroupItem(action: { binding.wrappedValue.toggle() }) {
                GlassIcon("ellipsis", size: 16, strokeWidth: 1.5)
            }.glassMenuTrigger().accessibilityLabel("More")
        }.foregroundStyle(Palette.carbon)
    }
}

private struct Ruler: View {
    var horizontal = false
    var body: some View {
        Canvas { g, s in
            let n = horizontal ? 33 : 61
            for i in 0..<n {
                let d = Double(i - n / 2)
                var rect = CGRect(x: (s.width - 1) / 2 + 8 * d, y: s.height / 2 - 20, width: 1, height: 40)
                if horizontal {
                    rect = CGRect(x: 0, y: ((s.height - 1) * Double(i) / 32).rounded(), width: s.width, height: 1)
                } else if i % 10 == 0 {
                    rect = rect.insetBy(dx: 0, dy: -36)
                } else if i % 5 == 0 {
                    rect = rect.insetBy(dx: 0, dy: -20)
                }
                g.fill(
                    Path(rect), with: .color(.primary.opacity(horizontal ? 0.10 : 0.15 * min(1, (30 - abs(d)) / 12))))
            }
        }
    }
}
struct NorthernLights: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Color(glassHex: 0x070a1f)
                Circle().fill(Color(glassHex: 0x168999)).frame(width: 320).position(x: 96, y: 64)
                Circle().fill(Color(glassHex: 0x6b369e)).frame(width: 288).position(x: w - 160, y: 16)
                Circle().fill(Color(glassHex: 0x982e60)).frame(width: 384).position(x: w - 112, y: h - 80)
                Circle().fill(Color(glassHex: 0x143488)).frame(width: 320).position(x: 256, y: h)
            }
        }.clipped()
    }
}
private struct MapPattern: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { g, s in
            let dark = scheme == .dark
            let w = s.width, h = s.height
            func block(_ x: Double, _ y: Double, _ width: Double, _ height: Double, _ hex: UInt32, _ radius: Double = 0)
            {
                g.fill(
                    Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: radius),
                    with: .color(Color(glassHex: hex)))
            }
            let stone: UInt32 = dark ? 0x44403c : 0xd6d3d1
            let road: UInt32 = dark ? 0x57534e : 0xffffff
            block(0, 0, w, h, dark ? 0x292524 : 0xe7e5e4)
            block(w - 224, 0, 224, 112, dark ? 0x0069a8 : 0x00bcff)
            block(w - 256, h - 144, 160, 144, dark ? 0x007a55 : 0x00d492)
            block(32, 32, 160, 96, stone, 12)
            block(32, h - 144, 112, 112, stone, 12)
            block(176, h - 144, 96, 112, dark ? 0xe17100 : 0xffd230, 12)
            block(0, 144, w, 20, road)
            block(w - 84, 0, 20, h, road)
        }
    }
}
