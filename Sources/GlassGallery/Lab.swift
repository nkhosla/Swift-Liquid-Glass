import SwiftUI
import LiquidGlass

struct CustomLayerLab: View {
    @State private var optics = GlassOptics()
    @State private var dark = GlassDarkOptics()
    @State private var tint = 0.18
    @State private var blur = 1.0
    @State private var radius = 40.0
    @State private var height = 80.0
    @State private var width = 216.0
    @State private var backdrop = 0
    @State private var tinted = false
    @State private var fill = Palette.cobalt
    @State private var code = false
    @State private var clicks = 0
    @State private var down = false
    @State private var hover: CGPoint?
    @GestureState private var finger: DragGesture.Value?
    @Environment(\.colorScheme) private var scheme
    private struct Setting: Identifiable {
        let name: String, path: WritableKeyPath<GlassOptics, Double?>, initial: Double, range: ClosedRange<Double>
        var id: String { name }
        init(
            _ name: String, _ path: WritableKeyPath<GlassOptics, Double?>, _ initial: Double = 1,
            _ range: ClosedRange<Double> = 0...3
        ) {
            self.name = name
            self.path = path
            self.initial = initial
            self.range = range
        }
    }
    private static let knobs: [(String, [Setting])] = [
        (
            "Refraction",
            [
                .init("refraction", \.refraction, 1, -2...4), .init("bendDepth", \.bendDepth, 1, 0.05...3),
                .init("bendCurve", \.bendCurve, 1.6, 0.05...16), .init("dispersion", \.dispersion, 0.12, 0...3),
                .init("magnify", \.magnify, 0, 0...3), .init("zoom", \.zoom, 1, 0.25...4),
                .init("rimShine", \.rimShine, 0, 0...1),
            ]
        ),
        (
            "Frost",
            [
                .init("frostMix", \.frostMix, 1, 0...1), .init("frostEdge", \.frostEdge, 1, 0.05...4),
                .init("saturation", \.saturation),
                .init("clearBlur", \.clearBlur, 0.35, 0...8), .init("clearBlurEdge", \.clearBlurEdge, 2.2, 0...10),
            ]
        ),
        (
            "Light",
            [
                .init("light", \.light), .init("rim", \.rim), .init("rimWidth", \.rimWidth, 1, 0.05...4),
                .init("bevel", \.bevel, 1, 0.05...3),
                .init("fresnel", \.fresnel, 1, 0...5), .init("inner", \.inner), .init("reflection", \.reflection),
                .init("caustic", \.caustic), .init("mirror", \.mirror),
            ]
        ),
        (
            "Edges",
            [
                .init("borderAlpha", \.borderAlpha, 0, 0...1), .init("borderWidth", \.borderWidth, 1, 0...6),
                .init("outlineAlpha", \.outlineAlpha, 0, 0...1), .init("outlineWidth", \.outlineWidth, 1, 0...6),
            ]
        ),
        (
            "Shadow",
            [
                .init("shadow", \.shadow), .init("shadowSoftness", \.shadowSoftness, 1, 0.05...6),
                .init("shadowOffset", \.shadowOffset, 1, 0...4),
            ]
        ),
    ]
    private var applied: GlassOptics {
        var o = optics
        o.dark = dark
        return o
    }
    var body: some View {
        GeometryReader { g in
            if g.size.width > 700 {
                HStack(spacing: 0) {
                    preview
                    Divider()
                    editor.frame(width: 320)
                }
            } else {
                VStack(spacing: 0) {
                    preview.frame(height: min(268, g.size.height * 0.4))
                    Divider()
                    editor
                }
            }
        }.sheet(isPresented: $code) { source }
    }
    private var preview: some View {
        let base = scheme == .dark ? Color(glassHex: 0x17181c) : Palette.gray
        return GlassScene(surface: base) {
            switch backdrop {
            case 1: SampleGrid(rows: 25, columns: 25)
            case 2: NorthernLights()
            default: Spectrum()
            }
        } content: {
            ZStack(alignment: .bottom) {
                Color.clear
                Text("Liquid Glass").font(.system(size: 20, weight: .semibold)).foregroundStyle(
                    tinted || backdrop == 2 ? Color.white : Color.primary
                )
                .frame(width: width, height: height)
                .background {
                    GlassLayer(
                        material: tinted ? .tinted(fill) : .clear, tint: tint, blur: blur, corners: .init(radius),
                        pulse: clicks,
                        optics: applied, pressed: finger != nil, hovered: hover != nil,
                        pointer: finger?.location ?? hover, translation: finger?.translation ?? .zero)
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in if case .active(let p) = phase { hover = p } else { hover = nil } }
                .gesture(DragGesture(minimumDistance: 0).updating($finger) { v, s, _ in s = v })
                .onChange(of: finger != nil) { _, value in if value { clicks += 1 } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Picker("Background", selection: $backdrop) {
                    Text("Colors").tag(0)
                    Text("Grid").tag(1)
                    Text("Night").tag(2)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 260).padding(16)
            }
        }.clipped()
    }
    private func bind<T>(_ binding: Binding<T?>, _ fallback: T) -> Binding<T> {
        Binding(get: { binding.wrappedValue ?? fallback }, set: { binding.wrappedValue = $0 })
    }
    private func slider(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(name).font(.system(size: 13, weight: .medium))
                Spacer()
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(0...2)))).font(
                    .system(size: 12, design: .monospaced)
                ).foregroundStyle(.secondary)
            }
            Slider(value: value, in: range, step: range.upperBound > 32 ? 1 : 0.01).labelsHidden().accessibilityLabel(
                name)
        }.padding(.vertical, 2)
    }
    private var editor: some View {
        Form {
            Section("Geometry") {
                Picker("Bending", selection: bind($optics.bendMode, .edge)) {
                    ForEach(GlassBendMode.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                }.pickerStyle(.segmented)
                slider("Width", $width, 140...320)
                slider("Height", $height, 44...160)
                slider("Corner radius", $radius, 0...80)
                slider("Tint", $tint, 0...1)
                slider("Blur", $blur, 0...24)
                Toggle("Tinted material", isOn: $tinted)
                if tinted {
                    ColorPicker("Fill", selection: $fill)
                } else {
                    ColorPicker("Tint color", selection: bind($optics.tintColor, .white))
                }
            }
            ForEach(Self.knobs.indices, id: \.self) { i in
                let group = Self.knobs[i]
                Section(group.0) {
                    ForEach(group.1) { setting in
                        slider(
                            setting.name,
                            Binding(
                                get: { optics[keyPath: setting.path] ?? setting.initial },
                                set: { optics[keyPath: setting.path] = $0 }), setting.range)
                    }
                    if i == 2 { Toggle("Cursor light", isOn: bind($optics.cursorLight, true)) }
                    if i == 3 {
                        ColorPicker("Border", selection: bind($optics.borderColor, .black))
                        ColorPicker("Outline", selection: bind($optics.outlineColor, .black))
                    }
                    if i == 4 { Toggle("Flush shadow", isOn: bind($optics.shadowFlush, false)) }
                }
            }
            Section("Dark glass") {
                ColorPicker("Tint", selection: bind($dark.tintColor, .black))
                slider("Opacity", bind($dark.tint, tint), 0...1)
                ColorPicker("Border", selection: bind($dark.borderColor, .white))
                slider("Border opacity", bind($dark.borderAlpha, 0), 0...1)
                ColorPicker("Outline", selection: bind($dark.outlineColor, .black))
                slider("Outline opacity", bind($dark.outlineAlpha, 0), 0...1)
            }
        }.formStyle(.grouped)
            .safeAreaInset(edge: .bottom) {
                Button {
                    code = true
                } label: {
                    Label("View Swift code", systemImage: "chevron.left.forwardslash.chevron.right").frame(
                        maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).padding(12).background(.regularMaterial)
            }
    }
    private var source: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("SwiftUI").font(.headline)
                Spacer()
                Button("Done") { code = false }.keyboardShortcut(.defaultAction)
            }
            ScrollView([.horizontal, .vertical]) {
                Text(sourceCode).font(.system(size: 13, design: .monospaced)).lineSpacing(4).textSelection(.enabled)
            }
            ShareLink(item: sourceCode, label: { Label("Share code", systemImage: "square.and.arrow.up") })
        }.padding(22)
            #if os(macOS)
        .frame(width: 555, height: 420)
            #endif
    }
    private func colorCode(_ color: Color) -> String {
        var env = EnvironmentValues()
        env.colorScheme = scheme
        let c = color.resolve(in: env)
        return "Color(red: \(c.red), green: \(c.green), blue: \(c.blue), opacity: \(c.opacity))"
    }
    private var sourceCode: String {
        var lines = ["import SwiftUI", "import LiquidGlass", "", "var optics = GlassOptics()"]
        for knob in Self.knobs.flatMap(\.1) {
            if let v = optics[keyPath: knob.path] { lines.append("optics.\(knob.name) = \(String(format:"%.3f",v))") }
        }
        lines.append("optics.bendMode = .\((optics.bendMode ?? .edge).rawValue)")
        if let value = optics.shadowFlush { lines.append("optics.shadowFlush = \(value)") }
        if let value = optics.cursorLight { lines.append("optics.cursorLight = \(value)") }
        for (name, color) in [
            ("tintColor", optics.tintColor), ("borderColor", optics.borderColor), ("outlineColor", optics.outlineColor),
        ] {
            if let color { lines.append("optics.\(name) = " + colorCode(color)) }
        }
        if dark != GlassDarkOptics() {
            lines.append("var dark = GlassDarkOptics()")
            for (name, value) in [
                ("tint", dark.tint), ("borderAlpha", dark.borderAlpha), ("outlineAlpha", dark.outlineAlpha),
            ] {
                if let value { lines.append("dark.\(name) = \(value)") }
            }
            for (name, color) in [
                ("tintColor", dark.tintColor), ("borderColor", dark.borderColor), ("outlineColor", dark.outlineColor),
            ] {
                if let color { lines.append("dark.\(name) = " + colorCode(color)) }
            }
            lines.append("optics.dark = dark")
        }
        let material = tinted ? ".tinted(\(colorCode(fill)))" : ".clear"
        lines += [
            "", "GlassLayer(material: \(material),", "           tint: \(tint), blur: \(blur),",
            "           corners: .init(\(radius)), optics: optics)", "    .frame(width: \(width), height: \(height))",
        ]
        return lines.joined(separator: "\n")
    }
}

/// A fixed foreground lens samples a separately scrolling native hierarchy.
struct LiveBackdropDemo: View {
    @State private var offset = CGSize.zero
    @State private var enlarged = true
    @GestureState private var dragging: DragGesture.Value?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Swatch {
        let title: String
        let start, end: UInt32
    }
    private let strips = [
        Swatch(title: "Lagoon", start: 0x00246a, end: 0x008dba),
        Swatch(title: "Saffron", start: 0xff8434, end: 0xffca44),
        Swatch(title: "Iris", start: 0x3825a7, end: 0xa476ff),
        Swatch(title: "Papaya", start: 0xfe426b, end: 0xff8f61),
        Swatch(title: "Kelp", start: 0x004734, end: 0x009c79),
        Swatch(title: "Yuzu", start: 0xd5fb6e, end: 0x93e280),
        Swatch(title: "Midnight", start: 0x091024, end: 0x214388),
    ]
    var body: some View {
        GeometryReader { viewport in
            let size = viewport.size
            let height = max(164, min(300, size.height * 0.4))
            let d = min(212, max(84, min(size.width * 0.44, size.height * 0.46)))
            let position = clamped(dragging?.translation ?? .zero, diameter: d, size: size)
            GlassScene(surface: Color(glassHex: 0x091024), sampling: .mounted(framesPerSecond: 30, scale: 1.5)) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(strips.indices, id: \.self) { i in
                            strip(strips[i], i: i, size: CGSize(width: size.width, height: height))
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("swatches")
            } content: {
                Color.clear.frame(width: d, height: d)
                    .background {
                        GlassLayer(
                            tint: 0.025, swell: false, pull: false,
                            optics: .init(
                                clearBlur: 0.1, clearBlurEdge: 1.4, refraction: 1.18,
                                dispersion: 0.18, magnify: enlarged ? 0.8 : 0.1, rimShine: 0.85,
                                rim: 1.3, shadow: 1.3), pressed: dragging != nil, pointer: dragging?.location)
                    }
                    .contentShape(Circle())
                    .gesture(
                        DragGesture(minimumDistance: 3, coordinateSpace: .global)
                            .updating($dragging) { movement, value, _ in value = movement }
                            .onEnded { offset = clamped($0.translation, diameter: d, size: size) }
                    )
                    .onTapGesture { enlarged.toggle() }
                    .accessibilityElement()
                    .accessibilityLabel("Magnifying lens")
                    .accessibilityValue(enlarged ? "High zoom" : "Low zoom")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { enlarged.toggle() }
                    .accessibilityAction(named: Text("Center lens")) { offset = .zero }
                    .offset(position)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 14) {
                    Text("Scroll the colors or drag the lens")
                        .font(.system(size: 13, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) {
                            offset = .zero
                            enlarged = true
                        }
                    } label: {
                        Image(systemName: "scope").frame(width: 32, height: 32).contentShape(Circle())
                    }.buttonStyle(.plain).accessibilityLabel("Center lens")
                }
                .foregroundStyle(.white)
                .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 7)
                .background(.black.opacity(0.82), in: Capsule())
                .padding(.horizontal, 12).padding(.bottom, 20)
            }
            .clipped()
        }
    }
    private func clamped(_ extra: CGSize, diameter: Double, size: CGSize) -> CGSize {
        let x = max(0, (size.width - diameter) / 2), y = max(0, (size.height - diameter) / 2)
        return CGSize(
            width: min(x, max(-x, offset.width + extra.width)), height: min(y, max(-y, offset.height + extra.height)))
    }
    private func strip(_ item: Swatch, i: Int, size: CGSize) -> some View {
        let ink: Color = i.isMultiple(of: 2) ? .white : .black
        let colors = [Color(glassHex: item.start), Color(glassHex: item.end)]
        let fontSize = min(100, size.width * 0.16, size.height * 0.38)
        return ZStack(alignment: .leading) {
            LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            Canvas { context, s in
                let end = CGPoint(x: s.width * 0.98, y: i.isMultiple(of: 2) ? s.height * 0.87 : s.height * 0.13)
                for k in 0...22 {
                    let r = (Double(k) * 0.053 + 0.11) * s.height
                    context.stroke(
                        Path(ellipseIn: .init(x: end.x - r, y: end.y - r, width: r * 2, height: r * 2)),
                        with: .color(ink.opacity(0.42)), lineWidth: k.isMultiple(of: 5) ? 3 : 1)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(item.title).glassFont(size: fontSize, weight: .semibold, role: .display)
                Text(String(format: "%02d    #%06X", i + 1, item.start))
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
            }.foregroundStyle(ink).padding(.horizontal, min(60, size.width * 0.08))
        }.frame(width: size.width, height: size.height).clipped()
    }
}

struct Spectrum: View {
    var body: some View {
        Canvas { g, s in
            let colors = [
                Color(glassHex: 0x0a84ff), Palette.indigo, Palette.violet, Palette.pink, Color(glassHex: 0xff9f0a),
            ]
            for (i, c) in colors.enumerated() {
                // CSS 155-degree gradient with hard stops.
                let run = tan(25.0 * .pi / 180) * s.width
                let y = [0.0, 0.24, 0.46, 0.66, 0.84][i] * (s.height + run)
                var path = Path()
                path.move(to: .init(x: 0, y: y))
                path.addLine(to: .init(x: s.width, y: y - run))
                path.addLine(to: .init(x: s.width, y: s.height))
                path.addLine(to: .init(x: 0, y: s.height))
                path.closeSubpath()
                if i == 0 {
                    g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(c))
                } else {
                    g.fill(path, with: .color(c))
                }
            }
            let discs: [(Double, Double, Double, Color)] = [
                (s.width * 0.08, -40, 160, Palette.yellow),
                (s.width * 0.94 - 224, s.height * 0.38, 224, Palette.green),
                (s.width * 0.22, s.height - 128, 192, .white),
            ]
            for (x, y, d, c) in discs {
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(c))
            }
        }
    }
}
