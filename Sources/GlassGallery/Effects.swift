import SwiftUI
import LiquidGlass

struct ToastRegion: View {
    @Environment(\.studio) private var studio
    let variant: String, center: GlassToastCenter
    var body: some View {
        if variant == "custom" {
            GlassToaster(
                toaster: center, tint: studio.toastTint, blur: studio.toastBlur, side: .bottom, align: .center,
                label: "Messages", motion: studio.toast
            ) {
                item, _ in
                guard let i = item.data as? Int, (0..<3).contains(i) else {
                    return AnyView(GlassToast(item, toaster: center))
                }
                let color = Color(glassHex: [UInt32(0x2563eb), 0xdb2777, 0x059669][i])
                return AnyView(
                    HStack(spacing: 12) {
                        GlassText(["HG", "IM", "TR"][i], size: 12, weight: .semibold, lineHeight: 16)
                            .foregroundStyle(.white).frame(width: 36, height: 36)
                            .background(color, in: Circle()).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            GlassToastTitle()
                            GlassToastDescription()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        GlassToastActionButton()
                    }
                )
            }
        } else {
            GlassToaster(
                toaster: center, title: variant == "types" ? nil : AnyView(Text("Notifications")),
                tint: studio.toastTint, blur: studio.toastBlur, side: variant == "types" ? .bottom : .top,
                motion: studio.toast)
        }
    }
}
/// Reproduce the alternating outcome of the upload demo without making a request.
/// Each gallery window owns its own attempt count. An action can outlive the view.
@MainActor final class ExampleUploads {
    private var count = 0
    private let delay: Duration
    init(delay: Duration = .seconds(2)) { self.delay = delay }

    func send(to center: GlassToastCenter) {
        count += 1
        let fail = count.isMultiple(of: 2)
        let retry = GlassToastAction("Retry") { [weak center] in
            if let center { self.send(to: center) }
        }
        center.promise(
            loading: "Uploading photos…",
            success: { _ in .init("Photos uploaded", description: "12 photos added to Summer trip") },
            error: { _ in
                .init("Upload failed", description: "Check your connection and try again.", action: retry)
            }
        ) { [delay] in
            try await Task.sleep(for: delay)
            if fail { throw URLError(.networkConnectionLost) }
        }
    }
}

struct EffectExamples: View {
    @Environment(\.studio) private var studio
    let family: String, variant: String, size: CGSize, center: GlassToastCenter, sweep: GlassSweepController
    @State private var uploads = ExampleUploads()
    @State private var step = 0
    @State private var paid = false
    @State private var reply = ""
    @State private var from = SweepFrom.top
    @State private var palette = 2
    @State private var band = false
    @State private var swiftCode = false
    @State private var custom: [Color]?
    @State private var turning = false
    @Environment(\.self) private var environment
    @State private var button = CGRect.zero
    @State private var changed = false
    @Environment(\.colorScheme) private var scheme
    private var sets: [SweepColorSet] {
        variant == "wave"
            ? [.kit, .green, .ocean, .sunset, .candy, .mono, .orange] : [.kit, .green, .ocean, .sunset, .candy, .mono]
    }
    var body: some View {
        if family == "toast" {
            notifications
        } else if variant == "basic" {
            payment
        } else if variant == "ripple" {
            RippleExample(size: size, options: studio.toast.gather)
        } else {
            options
        }
    }
    @ViewBuilder private var notifications: some View {
        switch variant {
        case "custom":
            VStack(spacing: 16) {
                GlassButton("New message", systemImage: "envelope", iconPosition: .start, size: .lg) {
                    let i = step % 3
                    let name = ["Hollis Grant", "Inès Moreau", "Tomás Rey"][i]
                    let message = [
                        "Can you review the draft before noon?", "The invoice went out this morning.",
                        "Lunch at one? The usual place.",
                    ][i]
                    center(
                        .init(
                            name, description: message, duration: 8,
                            action: .init("Reply") { reply = "Replying to " + name }, data: i))
                    step += 1
                }
                Text(reply).opacity(0.7).frame(height: 20)
            }
        case "types":
            VStack(spacing: 12) {
                let layout =
                    size.width < 376 ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    HStack(spacing: 12) {
                        GlassButton("Success") { center.success("Changes saved") }
                        GlassButton("Info") {
                            center.info(.init("A new version is ready", description: "Reload the page to use it."))
                        }
                    }
                    HStack(spacing: 12) {
                        GlassButton("Warning") { center.warning("Storage is almost full") }
                        GlassButton("Error") {
                            center.error(
                                .init("Changes not saved", description: "You are offline. Reconnect, then try again."))
                        }
                    }
                }
                GlassButton("Promise") { uploads.send(to: center) }
            }
        default:
            GlassButton("Notify", systemImage: "bell", iconPosition: .start, size: .lg) {
                let data = [
                    ("Event created", "Friday, June 12 at 10:00", "Undo"),
                    ("Message sent", "To the whole design team", "Undo"),
                    ("Hollis joined the board", "They can edit the launch plan", "Open"),
                    ("Invoice sent", "Inès Moreau · $240.00", "View"),
                ]
                let item = data[step % data.count]
                center(item.0, description: item.1, action: .init(item.2))
                step += 1
            }
        }
    }
    private var payment: some View {
        let dark = scheme == .dark
        let greens: [Color] = [UInt32(0x009646), 0x35ba00, 0x8ceb5a, 0xc4ff78].map { Color(glassHex: $0) }
        return VStack(spacing: 24) {
            GlassText(
                paid ? "Paid" : "$48.00", size: 36, weight: .semibold, lineHeight: 40, tracking: -0.9, tabular: true)
            GlassActionButton(
                "Pay now", pendingLabel: "Paying", successLabel: "Paid", resetKey: step,
                icon: AnyView(GlassIcon("arrow.up", size: 18, strokeWidth: 1.5)),
                sweep: .init(options: studio.sweepOptions(from: .center, colors: greens), change: { paid = true }),
                material: .tinted(paid ? Palette.green : dark ? .white : Palette.carbon), size: .lg
            ) {
                try await Task.sleep(for: .milliseconds(600))
            }.foregroundStyle(paid || dark ? Palette.carbon : Color.white)
            Group {
                if paid {
                    Button("Back to the order") {
                        paid = false
                        step += 1
                    }.buttonStyle(.plain).underline()
                } else {
                    GlassText("Two tickets, Friday at 20:00", size: 14, lineHeight: 20)
                }
            }.glassFont(size: 14).foregroundStyle(Color(glassHex: dark ? 0xa3a3a3 : 0x525252)).frame(
                height: 40, alignment: .top)
        }
    }
    private var swatches: [Color] { custom ?? sets[palette].swatches }
    private var useKit: Bool { custom == nil && palette == 0 }
    private func hex(_ color: Color) -> String {
        let rgb = color.resolve(in: environment)
        let channels = [rgb.red, rgb.green, rgb.blue].map {
            String(format: "%02x", Int((max(0, min(1, $0)) * 255).rounded()))
        }
        return "0x" + channels.joined()
    }
    private func copy(_ text: String) {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
    }

    private var referenceCode: String {
        let list = useKit ? "null" : "['" + swatches.map { "#" + hex($0).dropFirst(2) }.joined(separator: "', '") + "']"
        return "sweepPage({ ...sweepFrom(button, '\(from.rawValue)'), colors: \(list), work, change })"
    }
    private var code: String {
        let list = useKit ? "nil" : "[" + swatches.map(hex).joined(separator: ", ") + "].map { Color(glassHex: $0) }"
        return "SweepOptions(from: .\(from.rawValue), look: .\(band ? "band" : "wave"), colors: \(list))"
    }
    private func presets(_ indices: Range<Int>) -> some View {
        let dark = scheme == .dark
        return HStack(spacing: 4) {
            ForEach(indices, id: \.self) { i in
                let selected = custom == nil && i == palette
                Button {
                    palette = i
                    custom = nil
                } label: {
                    GlassText(sets[i].rawValue.capitalized, size: 12, weight: .medium, lineHeight: 16)
                        .foregroundStyle(
                            selected
                                ? (dark ? Palette.carbon : Color.white)
                                : Color(glassHex: dark ? 0xa3a3a3 : 0x525252)
                        )
                        .padding(.horizontal, 12).frame(height: 28)
                        .background(
                            selected
                                ? (dark ? Color.white : Palette.carbon)
                                : (dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)), in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.fixedSize()
    }
    private var colorControls: some View {
        VStack(spacing: 12) {
            GlassTabs(
                options: SweepFrom.allCases.map { .init($0, $0 == .center ? "Button" : $0.rawValue.capitalized) },
                value: $from, label: "Where the wave comes from", size: .sm)
            if size.width < 640 {
                VStack(spacing: 4) {
                    presets(0..<3)
                    presets(3..<sets.count)
                }
            } else {
                presets(0..<sets.count)
            }
            HStack(spacing: 8) {
                ForEach(0..<4) { i in
                    Circle().fill(swatches[i]).frame(width: 36, height: 36).overlay {
                        ColorPicker(
                            "Colour \(i+1)",
                            selection: Binding(
                                get: { swatches[i] },
                                set: { color in
                                    var updated = swatches
                                    updated[i] = color
                                    custom = updated
                                }), supportsOpacity: false
                        ).labelsHidden()
                            .controlSize(.large).opacity(0.025)
                    }
                }
            }
            if variant == "wave" {
                Picker("Effect", selection: $band) {
                    Text("Wave").tag(false)
                    Text("Band").tag(true)
                }.pickerStyle(.segmented).frame(width: 184)
            }
        }
    }
    private var options: some View {
        VStack(spacing: 24) {
            colorControls.frame(maxHeight: .infinity, alignment: .bottom)
            GlassButton(changed ? "Play it back" : "Play", size: .lg) {
                guard !turning else { return }
                turning = true
                let settings = studio.sweepOptions(
                    from: from, look: band ? .band : .wave, colors: useKit ? nil : swatches)
                Task {
                    defer { turning = false }
                    try? await sweepPage(
                        controller: sweep, at: button, options: settings,
                        work: { try await Task.sleep(for: .milliseconds(300)) },
                        change: { changed.toggle() })
                }
            }.background {
                GeometryReader { g in
                    Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, v in button = v }
                }
            }
            VStack(spacing: 12) {
                GlassText(changed ? "Page two" : "Page one", size: 14, weight: .medium, lineHeight: 20)
                Group {
                    if swiftCode || variant == "wave" {
                        Text(code).glassFont(size: 12, role: .mono).multilineTextAlignment(.center).lineSpacing(1)
                            .textSelection(.enabled)
                    } else {
                        GlassText(
                            referenceCode, size: 12, role: .mono, lineHeight: 16, maxWidth: min(576, size.width) - 32)
                    }
                }
                .foregroundStyle(Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x525252))
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
                .contextMenu {
                    if variant != "wave" {
                        Button(swiftCode ? "Show original" : "Show Swift") { swiftCode.toggle() }
                        Button("Copy original") { copy(referenceCode) }
                    }
                    Button("Copy Swift") { copy(code) }
                }
            }.frame(maxHeight: .infinity, alignment: .top)
        }.frame(maxWidth: 576).frame(height: min(max(size.height, 360), variant == "wave" ? 520 : 432))
    }
}

/// A separate, bounded capture lets the sliders stay live as the picture bends.
private struct RippleExample: View {
    let size: CGSize
    let options: GlassGatherOptions
    @State private var field = GlassSweepController()
    @State private var manual: GlassPageLean?
    @State private var region = CGRect.zero
    @State private var pull = 0.0
    @State private var crest = 0.0
    @Environment(\.glassReducedMotion) private var still
    private var point: CGPoint { .init(x: region.midX, y: region.midY) }
    private var tuning: GlassGatherOptions {
        var settings = options
        if settings.span == GATHER.span { settings.span = max(90, region.width * 0.36) }
        return settings
    }
    private func apply() {
        guard pull > 0 || crest > 0 else {
            manual?.end()
            manual = nil
            return
        }
        if manual?.isActive != true { manual = field.leanPage(at: point, options: tuning, refreshInterval: 0) }
        manual?.lean(pull / 50, haze: pull / 130)
        manual?.ripple(crest / 100, strength: crest == 0 ? 0 : 1.3)
    }
    private func reset() {
        manual?.end()
        manual = nil
        field.stop()
        pull = 0
        crest = 0
    }
    var body: some View {
        let narrow = size.height < 445
        VStack(spacing: narrow ? 12 : 24) {
            ZStack {
                Canvas { context, canvas in
                    let box = CGRect(origin: .zero, size: canvas)
                    context.fill(
                        Path(box),
                        with: .linearGradient(
                            .init(colors: [
                                Color(glassHex: 0x131546), Color(glassHex: 0x3b4cff), Color(glassHex: 0x1de7eb),
                            ]),
                            startPoint: .zero, endPoint: CGPoint(x: canvas.width, y: canvas.height)))
                    let r = canvas.width * 0.036
                    for x in -6...6 {
                        for y in -5...5 {
                            let p = CGPoint(x: box.midX + Double(x) * r * 2.25, y: box.midY + Double(y) * r * 2.25)
                            let inset = 0.3 + 0.22 * sin(Double(x - y) * 0.74)
                            let radius = r * (1 - inset)
                            let circle = CGRect(x: p.x - radius, y: p.y - radius, width: radius * 2, height: radius * 2)
                            context.fill(Path(ellipseIn: circle), with: .color(.white.opacity(0.14 + 0.22 * inset)))
                        }
                    }
                }
                Text("Ripple").glassFont(size: min(narrow ? 56 : 90, size.width * 0.2), role: .display)
                    .foregroundStyle(.white).tracking(-2).accessibilityHidden(true)
            }
            .background {
                GeometryReader { g in
                    Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, rect in
                        region = rect
                        if manual != nil { reset() }
                    }
                }
            }
            .glassSweeps(field)
            .frame(height: min(216, max(60, size.height - (narrow ? 240 : 290))))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            VStack(spacing: 16) {
                GlassRangeSlider(value: $pull, label: "Pull", onChange: { _ in apply() })
                GlassRangeSlider(value: $crest, label: "Crest", onChange: { _ in apply() })
            }
            HStack(spacing: 12) {
                GlassButton("Reset") { reset() }
                GlassButton("Ripple", material: .tinted(Palette.cobalt)) {
                    if manual == nil { field.stop() }
                    _ = field.gatherPage(at: point, options: tuning)
                    manual = nil
                    pull = 0
                    crest = 0
                }.foregroundStyle(.white)
            }
            if still { Text("Reduce Motion is on").glassFont(size: 13).foregroundStyle(.secondary) }
        }
        .frame(width: max(1, min(380, size.width - 40)))
        .onChange(of: options) { _, _ in
            manual?.end()
            manual = nil
            apply()
        }
        .onAppear { field.warmLean() }
        .onDisappear { reset() }
    }
}
