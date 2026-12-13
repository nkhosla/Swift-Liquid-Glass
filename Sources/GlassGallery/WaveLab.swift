import SwiftUI
import LiquidGlass

/// The repository's standalone wave experiment uses a 380 × 386 pt card.
enum WaveLabSettings {
    static let key = "dev.liquidglass.gallery.wave.values"
    static let axis = "dev.liquidglass.gallery.wave.axis"
    static let palette = "dev.liquidglass.gallery.wave.palette"
    static func style(_ from: SweepFrom) -> SweepWave {
        var value = SweepWave.lab(from: from)
        value.cornerRadius = 38
        return value
    }
    static let colors: [(String, GlassWavePalette)] = [
        ("Colorful", .colorful), ("Green", .green), ("Ocean", .ocean), ("Sunset", .sunset), ("Mono", .mono),
    ]
    @MainActor static func source(_ values: StudioValues, from: SweepFrom, palette: String) -> String {
        let name = from == .center ? "labCenter" : "labEdge"
        let prefix = name + "."
        var lines = [
            "import LiquidGlass", "", "let direction = SweepFrom." + from.rawValue,
            "var wave = SweepWave.lab(from: direction)", "wave.palette = ." + palette.lowercased(),
        ]
        for dial in StudioGroup.cardControls
        where dial.id.hasPrefix(prefix) && (dial.changed(values) || dial.id.hasSuffix(".cornerRadius")) {
            lines.append("wave." + dial.code(values).dropFirst(prefix.count))
        }
        return lines.joined(separator: "\n")
    }
}

struct WaveLab: View {
    let size: CGSize
    var fixture: SweepFrom? = nil
    @Environment(\.studio) private var studio
    @Environment(\.displayScale) private var resolution
    @Environment(\.glassReducedMotion) private var reduced
    @AppStorage(WaveLabSettings.axis) private var axis = SweepFrom.center
    private var from: SweepFrom { fixture ?? axis }
    @AppStorage(WaveLabSettings.palette) private var palette = "Green"
    @State private var before: CGImage?
    @State private var after: CGImage?
    @State private var clock = GlassWavePlayer()
    @State private var delay: Task<Void, Never>?
    @State private var running = false
    @State private var copied = false
    @State private var feedback: Task<Void, Never>?
    @State private var rate: Double?
    private var speed: Double { rate ?? studio.sweep.rate }
    private var style: SweepWave {
        var wave = from == .center ? studio.labCenter : studio.labEdge
        if fixture == nil { wave.palette = WaveLabSettings.colors.first { $0.0 == palette }?.1 ?? .green }
        return wave
    }
    private var done: Bool {
        guard running else { return false }
        let time = clock.progress * (reduced ? 0.3 : style.duration)
        return clock.progress >= 1 || time >= style.anticipation + style.travel * 0.03
    }
    private var busy: Bool { running && !done }
    private var source: CGRect {
        from == .center ? CGRect(x: 167, y: 31, width: 46, height: 46) : CGRect(x: 21, y: 317, width: 338, height: 48)
    }
    private func picture(_ complete: Bool) -> CGImage? {
        let renderer = ImageRenderer(content: CreditView(done: complete).environment(\.displayScale, resolution))
        renderer.scale = resolution
        renderer.isOpaque = true
        return renderer.cgImage
    }
    private func stop() {
        delay?.cancel()
        delay = nil
        running = false
        clock.reset()
    }
    private func scrub(_ p: Double) {
        delay?.cancel()
        delay = nil
        running = false
        clock.scrub(p)
    }
    private func buy() {
        if done {
            stop()
            return
        }
        guard !busy else { return }
        stop()
        running = true
        let pace = max(0.01, speed)
        delay = Task {
            try? await Task.sleep(for: .seconds(1.2 / pace))
            guard !Task.isCancelled else { return }
            clock.play(style: style, speed: pace, reducedMotion: reduced) {
                delay = Task {
                    try? await Task.sleep(for: .seconds(2 / pace))
                    if !Task.isCancelled { stop() }
                }
            }
        }
    }
    private func copy() {
        let text = WaveLabSettings.source(studio, from: from, palette: palette)
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
        copied = true
        feedback?.cancel()
        feedback = Task {
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { copied = false }
        }
    }
    var body: some View {
        let horizontal = size.width >= 620 && size.height < 500
        let scale = min(
            1,
            max(
                0.48,
                horizontal
                    ? min((size.width - 340) / 380, (size.height - 24) / 386)
                    : min((size.width - 32) / 380, (size.height - 160) / 386)))
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 18))
        Group {
            if fixture != nil {
                card
            } else {
                ViewThatFits(in: .vertical) {
                    layout {
                        card.scaleEffect(scale).frame(width: 380 * scale, height: 386 * scale)
                        controls.frame(width: min(360, horizontal ? 284 : max(240, size.width - 40)))
                    }.fixedSize()
                    ScrollView {
                        VStack(spacing: 18) {
                            card.scaleEffect(scale).frame(width: 380 * scale, height: 386 * scale)
                            controls.frame(maxWidth: 360)
                        }.padding(16)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(glassHex: 0x171717))
        .environment(\.colorScheme, .dark)
        .onChange(of: resolution, initial: true) { _, _ in
            before = picture(false)
            after = picture(true)
        }
        .onChange(of: studio.sweep.rate) { _, _ in rate = nil }
        .onChange(of: from) { _, axis in
            if running { stop() }
            palette = axis == .center ? "Green" : "Colorful"
        }
        .onDisappear {
            stop()
            feedback?.cancel()
        }
    }

    private var card: some View {
        ZStack(alignment: .topLeading) {
            if let before, let after {
                GlassWave(
                    before: before, after: after, progress: clock.progress, from: from,
                    source: source, style: style, fadeBackground: Color(glassHex: 0x202020))
            } else {
                CreditView(done: done)
            }
            Circle().fill(Color(glassHex: done ? 0x35ba00 : 0x2d2d2d))
                .frame(width: 46, height: 46)
                .overlay {
                    Text("$").foregroundStyle(Color(glassHex: 0x9a9a9a)).opacity(done ? 0 : 1)
                        .animation(reduced ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.15), value: done)
                    Text("✓").opacity(done ? 1 : 0)
                        .animation(
                            reduced ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.2).delay(done ? 0.15 : 0),
                            value: done)
                }.glassFont(size: 20, weight: .semibold)
                .scaleEffect(busy && !reduced ? 0.94 : 1)
                .animation(reduced ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.2), value: busy)
                .animation(reduced ? nil : .timingCurve(0.4, 0, 0.2, 1, duration: 0.2), value: done)
                .offset(x: 167, y: 31).accessibilityHidden(true)
            Button(action: buy) {
                Text(busy ? "Processing..." : done ? "Done" : "Buy $20 tokens")
                    .glassFont(size: 14, weight: .medium)
                    .foregroundStyle(Color(glassHex: 0x161616))
                    .frame(width: 338, height: 48)
                    .background(Color(glassHex: busy ? 0xbcbcbc : done ? 0xe4e4e4 : 0xf8f8f8), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain).offset(x: 21, y: 317)
            .accessibilityHint("Simulate a purchase to preview the wave.")
        }
        .frame(width: 380, height: 386)
        .clipShape(RoundedRectangle(cornerRadius: style.cornerRadius, style: .circular))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(done ? "Credits added, balance $85.73" : "Add credits, balance $65.73")
    }

    private var controls: some View {
        VStack(spacing: 10) {
            Picker("Wave direction", selection: $axis) {
                Text("Center").tag(SweepFrom.center)
                Text("Vertical").tag(SweepFrom.bottom)
                Text("Horizontal").tag(SweepFrom.left)
            }.pickerStyle(.segmented).labelsHidden()
            HStack(spacing: 10) {
                Slider(
                    value: Binding(get: { clock.progress }, set: { scrub($0) }), in: LabScale.scrub.range,
                    step: LabScale.scrub.step
                )
                .accessibilityLabel("Still frame").accessibilityIdentifier("wave.time")
                .tint(Color(glassHex: 0x8ceb5a))
                Text("\(clock.progress*style.duration,specifier:"%.2f") s")
                    .glassFont(size: 12, role: .mono).monospacedDigit().frame(minWidth: 52)
                Button(action: stop) {
                    Image(systemName: "arrow.counterclockwise").frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Reset playback")
            }
            HStack(spacing: 12) {
                Menu {
                    Picker("Color", selection: $palette) {
                        ForEach(WaveLabSettings.colors, id: \.0) { name, _ in Text(name).tag(name) }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Circle().fill(
                            LinearGradient(
                                colors: style.palette?.colors ?? [], startPoint: .leading, endPoint: .trailing)
                        )
                        .frame(width: 15, height: 15)
                        Text(palette)
                    }.frame(minHeight: 36).contentShape(Rectangle())
                }.accessibilityLabel("Wave color")
                Menu {
                    ForEach([1.0, 0.5, 0.25, 0.1], id: \.self) { amount in
                        Button(amount.formatted() + "×") { rate = amount }
                    }
                } label: {
                    Text(speed.formatted() + "×").frame(minWidth: 40, minHeight: 36).contentShape(Rectangle())
                }
                .accessibilityLabel("Wave speed")
                Spacer(minLength: 0)
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy Swift", systemImage: copied ? "checkmark" : "doc.on.doc").frame(
                        minHeight: 36
                    ).contentShape(Rectangle())
                }
            }.menuStyle(.borderlessButton).font(.system(size: 13, weight: .medium)).fixedSize(
                horizontal: false, vertical: true)
        }.tint(.white)
    }
}

private struct CreditView: View {
    let done: Bool
    private static let features = [
        "Balance goes to $85.73 right away", "Use credits for document rewrites", "Credits never expire",
    ]
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 89)
            Text(done ? "Credits added" : "Add credits").glassFont(size: 28, weight: .medium)
                .tracking(-0.7).frame(height: 34)
            Text(done ? "Current balance: $85.73" : "Current balance: $65.73")
                .glassFont(size: 14).foregroundStyle(Color(glassHex: 0x8f8f8f)).frame(height: 17).padding(.top, 2)
            VStack(spacing: 0) {
                ForEach(Self.features.indices, id: \.self) { i in
                    HStack(spacing: 12) {
                        Text("✓").glassFont(size: 11).frame(width: 20, height: 20).background(
                            Color(glassHex: 0x3a3a3a), in: Circle())
                        Text(Self.features[i]).glassFont(size: 14)
                        Spacer(minLength: 0)
                    }.frame(height: 44)
                    Color(glassHex: 0xebebeb, opacity: i < 2 ? 0.05 : 0).frame(height: 1)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 2)
            .background(
                Color(glassHex: 0x303030, opacity: 0.5), in: RoundedRectangle(cornerRadius: 24, style: .circular)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .circular).strokeBorder(
                    Color(glassHex: 0xebebeb, opacity: 0.1))
            }
            .padding(.top, 20)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 21)
        .frame(width: 380, height: 386)
        .background(Color(glassHex: 0x202020))
    }
}
