import SwiftUI
import LiquidGlass

/// Keep separate working values for the lens, card and dialog, just like
/// the repository's development tuner. Fixture hosts never write defaults.
struct OpticsLab: View {
    private static let key = "dev.liquidglass.gallery.optics.v1"
    let persist: Bool
    @State private var values: OpticsValues
    @State private var position = CGPoint.zero
    @State private var original = false
    @State private var started = Date()
    @State private var showCode = false
    @State private var showJSON = false
    @State private var copied = false
    @State private var appearance: ColorScheme?
    @Environment(\.colorScheme) private var inherited
    @Environment(\.glassReducedMotion) private var reduced
    private var scheme: ColorScheme { appearance ?? inherited }
    private var fallback: GlassPanelStyle { values.baseline }
    private var tone: Binding<GlassPanelStyle.Tone> { scheme == .dark ? $values.panel.dark : $values.panel.light }

    init(persist: Bool = false, initial: OpticsValues.Mode = .layer) {
        self.persist = persist
        let restored =
            persist
            ? UserDefaults.standard.data(forKey: Self.key).flatMap {
                try? JSONDecoder().decode(OpticsValues.self, from: $0)
            } : nil
        _values = State(initialValue: restored ?? .init(mode: initial))
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Optics preview", selection: $values.mode) {
                ForEach(OpticsValues.Mode.allCases, id: \.self) { mode in
                    Text(mode.rawValue.capitalized).tag(mode)
                }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 400)
            .padding(.vertical, 10).padding(.horizontal, 16)
            Divider()
            if values.mode == .layer {
                CustomLayerLab()
            } else {
                GeometryReader { g in
                    if g.size.width >= 762 {
                        HStack(spacing: 0) {
                            preview(g.size.width - 326, g.size.height)
                            Divider()
                            editor.frame(width: 325)
                        }
                    } else {
                        let height = compactHeight(g.size)
                        VStack(spacing: 0) {
                            preview(g.size.width, height).frame(height: height)
                            Divider()
                            editor
                        }
                    }
                }
                .environment(\.colorScheme, scheme)
                .glassIconSet(DemoGlyphs.paths)
            }
        }
        .onChange(of: values) { _, new in
            if persist, let data = try? JSONEncoder().encode(new) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
        .onChange(of: values.card) { _, _ in original = false }
        .sheet(isPresented: $showCode) { code }
    }

    private func compactHeight(_ size: CGSize) -> Double {
        if values.mode == .card {
            let ideal = size.width < 484 ? 450.0 : 280
            return min(ideal, max(180, size.height * 0.59))
        }
        return min(values.mode == .lens ? 440.0 : 560.0, max(170, size.height * 0.48))
    }

    @ViewBuilder private func preview(_ width: Double, _ height: Double) -> some View {
        let w = max(1, width - 32)
        switch values.mode {
        case .lens:
            LensStage(options: values.lens, position: $position)
                .frame(width: w, height: min(420, height - 24))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .card:
            let stacked = w < 452
            let paired = height >= (stacked ? 1030 : 650)
            VStack(spacing: 6) {
                if !paired {
                    Picker("Compare cards", selection: $original) {
                        Text("Today").tag(true)
                        Text("Your settings").tag(false)
                    }
                    .pickerStyle(.segmented).labelsHidden().padding(.top, 8).frame(maxWidth: 310)
                }
                ScrollView {
                    TimelineView(.animation(minimumInterval: 1 / 60, paused: reduced)) { clock in
                        let t = reduced ? 0 : max(0, clock.date.timeIntervalSince(started))
                        if paired {
                            let h = stacked ? 468.0 : 272
                            VStack(alignment: .leading, spacing: 10) {
                                Text("Before · Today").font(.subheadline.weight(.medium))
                                PanelStage(style: .card, time: t).frame(width: w, height: h)
                                Text("After · Your settings").font(.subheadline.weight(.medium))
                                PanelStage(style: values.card, time: t).frame(width: w, height: h)
                            }.padding(.vertical, 16)
                        } else {
                            PanelStage(style: original ? .card : values.card, time: t)
                                .frame(width: w, height: max(stacked ? 388 : 200, height - 54))
                        }
                    }
                }.scrollBounceBehavior(.basedOnSize)
            }.frame(maxWidth: .infinity)
        case .dialog:
            ArticleStage(style: values.dialog, dim: values.dim)
                .frame(width: w, height: min(560, max(240, height - 24)))
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        case .layer: EmptyView()
        }
    }

    private var editor: some View {
        Form {
            if values.mode == .lens { lensSettings } else { panelSettings }
        }.formStyle(.grouped)
            .id(values.mode)
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button("Reset all") {
                        values.reset()
                        position = .zero
                    }
                    Spacer()
                    Button {
                        showCode = true
                    } label: {
                        Label("View code", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                    .buttonStyle(.borderedProminent)
                }.controlSize(.large).padding(12).background(.regularMaterial)
            }
    }

    @ViewBuilder private var lensSettings: some View {
        Section {
            ForEach(OpticsValues.lensFields) { field in
                LabSlider(
                    title: field.label, value: $values.lens[dynamicMember: field.path],
                    initial: GlassMagnifierOptions()[keyPath: field.path], range: field.range, step: field.step)
            }
            Button("Center lens") { position = .zero }
        } header: {
            Text("Magnifier")
        } footer: {
            Text("Drag the lens or use the arrow keys. Hold Shift to move in larger steps.")
        }
    }

    @ViewBuilder private var panelSettings: some View {
        Section("Appearance") {
            Picker("Appearance", selection: $appearance) {
                Text("Auto").tag(nil as ColorScheme?)
                Text("Light").tag(ColorScheme?.some(.light))
                Text("Dark").tag(ColorScheme?.some(.dark))
            }.pickerStyle(.segmented).labelsHidden()
            let choices = values.presets
            Menu {
                ForEach(choices.indices, id: \.self) { i in
                    Button {
                        values.panel = choices[i].1
                    } label: {
                        if choices[i].1 == values.panel {
                            Label(choices[i].0, systemImage: "checkmark")
                        } else {
                            Text(choices[i].0)
                        }
                    }
                }
            } label: {
                HStack {
                    Text("Preset")
                    Spacer()
                    Text(choices.first { $0.1 == values.panel }?.0 ?? "Custom").foregroundStyle(.secondary)
                }
            }.accessibilityIdentifier("optics.presets")
            if values.mode == .dialog {
                LabSlider(
                    title: "Dim", value: $values.dim, initial: 0.3, range: LabScale.dim.range, step: LabScale.dim.step)
            }
        }
        Section(scheme == .dark ? "Dark glass" : "Light glass") {
            let base = fallback.tone(for: scheme)
            RGBRow(title: "Tint", rgb: tone.tint, initial: base.tint)
            LabSlider(title: "Tint opacity", value: tone.tintAlpha, initial: base.tintAlpha, range: 0...1, step: 0.01)
            RGBRow(title: "Border", rgb: tone.border, initial: base.border)
            LabSlider(
                title: "Border opacity", value: tone.borderAlpha, initial: base.borderAlpha, range: 0...1, step: 0.01)
            LabSlider(
                title: "Border width", value: $values.panel.borderWidth, initial: fallback.borderWidth,
                range: LabScale.borderWidth.range,
                step: LabScale.borderWidth.step)
            LabSlider(
                title: "Rim shine (bezel)", value: tone.shine, initial: base.shine, range: LabScale.shine.range,
                step: LabScale.shine.step)
        }
        ForEach(OpticsValues.groups.indices, id: \.self) { i in
            let group = OpticsValues.groups[i]
            Section {
                if group.0 == "Refraction" {
                    Picker("Bend mode", selection: $values.panel.bendMode) {
                        ForEach([GlassBendMode.radial, .edge, .bezel], id: \.self) {
                            Text($0.rawValue.capitalized).tag($0)
                        }
                    }.pickerStyle(.segmented).labelsHidden()
                }
                ForEach(group.1) { field in
                    LabSlider(
                        title: field.label, value: $values.panel[dynamicMember: field.path],
                        initial: fallback[keyPath: field.path], range: field.range, step: field.step)
                }
                if group.0 == "Light" { Toggle("Rim follows the cursor", isOn: $values.panel.cursorLight) }
            } header: {
                Text(group.0)
            } footer: {
                if group.0 == "Frost" {
                    Text("The blur is half the frosted radius, currently \(values.panel.blur,specifier:"%.2f") points.")
                }
            }
        }
    }

    private var code: some View {
        let source = showJSON ? (try? values.json()) ?? "" : values.swift()
        return VStack(spacing: 16) {
            HStack {
                Picker("Format", selection: $showJSON) {
                    Text("Swift").tag(false)
                    Text("JSON").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 200)
                Spacer()
                Button("Done") { showCode = false }.keyboardShortcut(.defaultAction)
            }
            ScrollView([.horizontal, .vertical]) {
                Text(source).font(.system(size: 13, design: .monospaced)).lineSpacing(4).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            HStack {
                ShareLink(item: source)
                Spacer()
                Button(copied ? "Copied" : "Copy values") {
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(source, forType: .string)
                    #else
                    UIPasteboard.general.string = source
                    #endif
                    copied = true
                }.buttonStyle(.borderedProminent)
            }
        }
        .padding(22)
        .onChange(of: showJSON) { _, _ in copied = false }
        .task(id: copied) {
            guard copied else { return }
            do {
                try await Task.sleep(for: .milliseconds(1600))
                copied = false
            } catch {}
        }
        #if os(macOS)
        .frame(width: 560, height: 460)
        #endif
    }
}

struct LabSlider: View {
    let title: String
    @Binding var value: Double
    let initial: Double
    let range: ClosedRange<Double>
    let step: Double
    private var safe: Binding<Double> {
        Binding(
            get: { value },
            set: { number in
                if number.isFinite {
                    value = min(range.upperBound, max(range.lowerBound, (number * 10000).rounded() / 10000))
                }
            })
    }
    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(title).font(.system(size: 13, weight: .medium))
                Spacer()
                if abs(value - initial) > 0.00001 {
                    Button {
                        value = initial
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(.borderless).accessibilityLabel("Reset " + title)
                }
                TextField(title, value: safe, format: .number.precision(.fractionLength(0...3))).labelsHidden()
                    .multilineTextAlignment(.trailing).textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced)).frame(width: 62)
                    .accessibilityLabel(title + " value")
            }
            Slider(value: safe, in: range, step: step).labelsHidden().accessibilityLabel(title)
        }.padding(.vertical, 2)
    }
}

struct RGBRow: View {
    let title: String
    @Binding var rgb: UInt32
    let initial: UInt32
    @Environment(\.self) private var environment
    private var binding: Binding<Color> {
        Binding(
            get: { Color(glassHex: rgb) },
            set: { c in
                let components = c.resolve(in: environment)
                func byte(_ value: Float) -> UInt32 { UInt32((255 * min(max(value, 0), 1)).rounded()) }
                rgb = byte(components.red) << 16 | byte(components.green) << 8 | byte(components.blue)
            })
    }
    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if rgb != initial {
                Button {
                    rgb = initial
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless).accessibilityLabel("Reset " + title)
            }
            Text(String(format: "#%06X", rgb)).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
            ColorPicker(title, selection: binding, supportsOpacity: false).labelsHidden()
        }
    }
}
