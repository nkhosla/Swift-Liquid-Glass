import SwiftUI
import LiquidGlass

struct FieldExamples: View {
    @Environment(\.studio) private var studio
    let family: String, variant: String, size: CGSize, center: GlassToastCenter
    @State private var checked = [true, true, true, true]
    @State private var circle = false
    @State private var brightness = 40.0
    @State private var values = [30.0, 45, 60, 75]
    @State private var email = ""
    @State private var issue = ""
    @State private var shown = false
    @State private var subscribed = false
    @State private var attempts = 0
    @State private var opened = ""
    @State private var selected = 1
    @State private var tool = 0
    @State private var count = 420.0
    @State private var focus: Int? = 1
    @State private var pickedDate: Date?
    @Environment(\.galleryDate) private var referenceTime
    private var now: Date { referenceTime ?? Date() }
    private var at: Date { pickedDate ?? Self.tomorrow(after: now) }
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var scheme
    static func tomorrow(after day: Date) -> Date {
        let cal = Calendar.current
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: cal.date(byAdding: .day, value: 1, to: day) ?? day)
            ?? day
    }
    @FocusState private var fieldFocused: Bool
    private var maxWidth: Double { max(1, size.width - 32) }
    var body: some View {
        switch family {
        case "input":
            if variant == "validation" { ValidatedAddress().frame(width: min(maxWidth, 364)) } else { form }
        case "search":
            GlassSearch(
                layers: Self.layers, label: "Search",
                placeholder: opened.isEmpty ? "Search" : "Opened \(opened). Search again",
                arrive: variant == "arrival", limit: 3,
                options: studio.searchOptions,
                onAction: { item, _ in
                    opened = item.label
                }
            ).frame(width: min(448, maxWidth))
                #if os(iOS)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
                #endif
        case "tabs": tabs
        case "counter":
            VStack(spacing: 40) {
                GlassCounter(value: count, fontSize: 60, weight: .semibold)
                HStack(spacing: 16) {
                    GlassButton("", systemImage: "minus", size: .lg) { count -= 1 }.accessibilityLabel("Subtract")
                    GlassButton("Randomize", material: .tinted(Palette.cobalt), size: .lg) {
                        count = Double(Int.random(in: 1...9999))
                    }.foregroundStyle(.white)
                    GlassButton("", systemImage: "plus", size: .lg) { count += 1 }.accessibilityLabel("Add")
                }
            }
        case "lens": lens
        case "date-reel": dateReel
        default: controls
        }
    }
    @ViewBuilder private var controls: some View {
        if variant == "colors" {
            VStack(alignment: .leading, spacing: family == "range-slider" ? 32 : 20) {
                ForEach(0..<4) { i in
                    let name = Palette.names[i]
                    let tint = Palette.swatches[i]
                    if family == "checkbox" {
                        GlassCheckbox(checked: $checked[i], label: name, color: tint)
                    } else if family == "switch" {
                        GlassSwitch(checked: $checked[i], label: name, color: tint)
                    } else {
                        GlassRangeSlider(value: $values[i], label: name, color: tint).frame(width: min(384, size.width))
                    }
                }
            }
        } else if family == "checkbox" {
            VStack(alignment: .leading, spacing: 16) {
                GlassCheckbox(checked: $checked[0])
                GlassCheckbox(checked: $circle, label: "Circle", shape: .circle)
            }
        } else if family == "switch" {
            GlassSwitch(checked: $checked[0], description: "Banners and sounds")
        } else {
            GlassRangeSlider(value: $brightness, label: "Brightness", startIcon: "moon", endIcon: "sun").frame(
                width: min(384, size.width))
        }
    }
    private var lens: some View {
        GlassLens(value: $focus) {
            HStack(spacing: 4) {
                ForEach(0..<4) { i in
                    let name = ["house", "magnifyingglass", "heart", "person"][i]
                    Button {
                        focus = i
                    } label: {
                        Image(systemName: name).font(.system(size: 20, weight: .medium))
                            .foregroundStyle(focus == i ? Palette.blue : .secondary)
                            .frame(width: 64, height: 48).contentShape(Rectangle())
                    }.buttonStyle(.plain).glassLensItem(i)
                }
            }
        }.padding(5).background(.primary.opacity(0.06), in: Capsule()).glassBackdrop { SampleGrid(rows: 7) }
    }
    private var dateReel: some View {
        VStack(spacing: 20) {
            GlassDateReel(
                date: Binding(get: { at }, set: { pickedDate = $0 }), locale: locale, minuteStep: 5, label: "Send at",
                options: studio.date)
            let layout = maxWidth < 352 ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                ForEach(0..<3) { i in
                    GlassButton(
                        ["In an hour", "Tomorrow, 9:00", "Monday, 9:00"][i],
                        material: i == 1
                            ? .clear : .tinted(i == 0 ? Color(glassHex: 0xff6900) : Color(glassHex: 0x9810fa)),
                        size: .sm
                    ) {
                        let cal = Calendar.current
                        if i == 0 {
                            pickedDate =
                                cal.date(
                                    bySettingHour: min(23, cal.component(.hour, from: now) + 1), minute: 0, second: 0,
                                    of: now) ?? at
                        } else if i == 1 {
                            pickedDate = Self.tomorrow(after: now)
                        } else {
                            pickedDate =
                                cal.nextDate(
                                    after: Self.tomorrow(after: now).addingTimeInterval(-1),
                                    matching: DateComponents(hour: 9, minute: 0, weekday: 2), matchingPolicy: .nextTime)
                                ?? at
                        }
                    }.foregroundStyle(i == 1 ? Color.primary : .white)
                }
            }
            Text(
                pickedDate != nil
                    ? at.formatted(.dateTime.locale(locale).weekday(.wide).month(.wide).day().hour().minute()) : ""
            )
            .glassFont(size: 14).monospacedDigit().foregroundStyle(.secondary).frame(height: 20)
        }
    }
    @ViewBuilder private var tabs: some View {
        switch variant {
        case "vertical":
            let names = ["Select", "Crop", "Type", "Layers"]
            let symbols = ["cursorarrow", "crop", "textformat", "square.3.layers.3d"]
            let notes = [
                "Move, align and resize\nlayers", "Trim frame to 16:9 or 4:5", "Add heading or caption\ntext",
                "Group, mask and reorder",
            ]
            HStack(spacing: 32) {
                GlassTabs(
                    options: (0..<4).map { GlassTabOption($0, names[$0], systemImage: symbols[$0]) }, value: $tool,
                    label: "Tools", orientation: .vertical, size: .lg)
                VStack(alignment: .leading, spacing: 4) {
                    GlassText(names[tool], size: 14, weight: .semibold, lineHeight: 20, alignment: .leading)
                        .foregroundStyle(Color(glassHex: scheme == .dark ? 0xffffff : 0x171717)).frame(height: 20)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(notes[tool].split(separator: "\n"), id: \.self) { line in
                            GlassText(String(line), size: 12, lineHeight: 19.5, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 19.5)
                        }
                    }.foregroundStyle(Color(glassHex: scheme == .dark ? 0xa1a1a1 : 0x737373))
                        .accessibilityElement(children: .combine)
                }.padding(16).frame(width: 176, alignment: .leading)
                    .background(
                        .primary.opacity(scheme == .dark ? 0.06 : 0.04),
                        in: RoundedRectangle(cornerRadius: 16, style: .circular))
            }
        case "icons":
            VStack(spacing: 32) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: selected == 1 ? 3 : 1),
                    spacing: 8
                ) {
                    ForEach(0..<[4, 6, 2][selected], id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 8, style: .circular).fill(.primary.opacity(0.1)).frame(
                            height: selected == 0 ? 24 : 56)
                    }
                }.frame(width: 288, height: 120, alignment: .top)
                GlassTabs(
                    options: [
                        .init(0, "List", systemImage: "list.bullet"), .init(1, "Grid", systemImage: "square.grid.2x2"),
                        .init(2, "Rows", systemImage: "rectangle.split.1x2"),
                    ], value: $selected, label: "Layout", size: .lg)
            }
        default:
            let names = ["Day", "Week", "Month", "Year"]
            VStack(spacing: 32) {
                VStack(spacing: 8) {
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        GlassCounter(
                            value: [8.4, 52.1, 214, 2480][selected], locale: Locale(identifier: "en_US"), fontSize: 60,
                            weight: .semibold
                        ).tracking(-1.5)
                        Text("km").glassFont(size: 24, weight: .medium).tracking(-1.5).foregroundStyle(
                            Color(glassHex: 0x737373))
                    }
                    GlassText("Distance this \(names[selected].lowercased())", size: 14, lineHeight: 20)
                        .foregroundStyle(Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x525252))
                }
                GlassTabs(
                    options: names.enumerated().map { GlassTabOption($0.offset, $0.element) }, value: $selected,
                    label: "Range", size: size.width < 360 ? .sm : .lg)
            }
        }
    }
    private func submit() {
        let components = email.split(separator: "@", omittingEmptySubsequences: false)
        if email.isEmpty {
            issue = "Enter your email address."
        } else if components.count != 2 || components.contains(where: { $0.isEmpty })
            || email.contains(where: \.isWhitespace)
        {
            issue = "Enter a valid email address."
        } else {
            issue = ""
            subscribed = true
            fieldFocused = false
        }
        attempts += 1
    }
    private var form: some View {
        let compact = size.width < 640
        let layout = compact ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            GlassInput(
                "you@example.com", text: $email, accessibilityLabel: "Email", size: .lg,
                start: AnyView(GlassIcon("envelope", size: 18, strokeWidth: 1.5)), clearable: false,
                invalid: !issue.isEmpty, attempt: attempts, focus: $fieldFocused
            )
            .onSubmit(submit)
            #if os(iOS)
            .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            #endif
            .frame(width: min(compact ? 448 : 320, size.width))
            .onChange(of: email) { _, _ in
                issue = ""
                subscribed = false
            }
            .overlay(alignment: .topLeading) {
                GlassText("Email", size: 14, weight: .medium, lineHeight: 20).padding(.horizontal, 16).offset(y: -28)
            }
            .overlay(alignment: .bottom) {
                GlassInputError(issue, match: !issue.isEmpty, attempt: attempts, onShownChange: { shown = $0 }).offset(
                    y: 8)
            }
            GlassButton(
                subscribed ? "Subscribed" : "Subscribe", material: .tinted(Color(glassHex: 0x007aff)), size: .lg,
                action: submit
            )
            .foregroundStyle(.white).offset(y: compact && shown ? 44 : 0).animation(
                .easeOut(duration: 0.25), value: shown)
        }
    }
    private struct ValidatedAddress: View {
        @State private var controller = GlassInputController(
            "you@example.com", rules: .init(required: true, format: .email))
        @State private var accepted = false
        var body: some View {
            VStack(spacing: 0) {
                HStack {
                    Text("Email").glassFont(size: 14, weight: .medium)
                    Spacer()
                    if accepted {
                        Label("Valid address", systemImage: "checkmark.circle.fill")
                            .glassFont(size: 13, weight: .medium).foregroundStyle(.green)
                    }
                }.padding(.horizontal, 12).padding(.bottom, 10)
                GlassInput(
                    "name@example.com", controller: controller, accessibilityLabel: "Address", size: .lg,
                    start: AnyView(GlassIcon("envelope", size: 18, strokeWidth: 1.5)),
                    clearLabel: "Clear address",
                    onValueChange: { next, change in
                        if next.contains(where: \.isWhitespace) { change.cancel() }
                    }
                )
                .onChange(of: controller.value) { _, _ in accepted = false }
                .onSubmit { accepted = controller.rules.issue(for: controller.value) == nil }
                #if os(iOS)
                .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
                #endif
                .submitLabel(.done)
                GlassInputError("Enter an address", controller: controller, match: .valueMissing)
                GlassInputError("Check the address", controller: controller, match: .typeMismatch)
                HStack(spacing: 8) {
                    GlassButton("Reset", size: .md) {
                        controller.reset()
                        accepted = false
                    }
                    GlassButton("Focus", size: .md) { controller.focus() }
                    GlassButton("Check", material: .tinted(Palette.cobalt), size: .md) {
                        accepted = controller.validate()
                    }
                    .foregroundStyle(.white)
                }.padding(.top, 50)
            }
        }
    }
    private static let layers: [GlassSearchLayer] = [
        .init(
            "apps", label: "Apps", systemImage: "square.grid.2x2",
            items: [
                .init("calendar", label: "Calendar", keywords: ["hijri"]), .init("maps", label: "Maps"),
                .init("notes", label: "Notes"),
                .init("prayer-times", label: "Prayer times", keywords: ["salah", "adhan"]),
                .init("qibla", label: "Qibla", keywords: ["compass", "kaaba"]),
                .init("quran", label: "Quran", keywords: ["mushaf"]),
            ]),
        .init(
            "files", label: "Files", systemImage: "folder",
            search: { query in
                try await Task.sleep(for: .milliseconds(500))
                return [
                    "Friday khutbah notes.md", "Hajj checklist.pdf", "Nawawi forty hadith.pdf", "Ramadan plan.md",
                    "Sirah reading list.md", "Zakat sheet.xlsx",
                ]
                .filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }.map {
                    GlassSearchItem($0, description: "Documents")
                }
            }),
        .init(
            "people", label: "People", systemImage: "person.2",
            items: [
                .init("bilal", label: "Bilal ibn Rabah", description: "The first muezzin"),
                .init("muadh", label: "Muadh ibn Jabal", description: "Teacher of Yemen"),
                .init("musab", label: "Musab ibn Umayr", description: "Envoy to Medina"),
                .init("umar", label: "Umar ibn al-Khattab", description: "Al-Faruq"),
            ]),
        .init(
            "actions", label: "Actions", systemImage: "bolt",
            items: [
                .init("new-note", label: "New note", keywords: ["create", "write"]),
                .init("sadaqah", label: "Give sadaqah", keywords: ["charity", "donate"]),
                .init("mute", label: "Mute for prayer", keywords: ["silence", "quiet"]),
                .init("night", label: "Night mode", keywords: ["dark"]),
            ]),
    ]
}
