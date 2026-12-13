import SwiftUI
import LiquidGlass

@MainActor struct TuningPanel: View {
    @Binding var values: StudioValues
    @Binding var presented: Bool
    var family: String
    @AppStorage("dev.liquidglass.gallery.presets.v1") private var stored = Data()
    @AppStorage("dev.liquidglass.gallery.highFrameRate") private var highFrameRate = false
    @AppStorage(WaveLabSettings.axis) private var direction = SweepFrom.center
    @State private var naming = false
    @State private var proposedName = ""
    @State private var selection = "swell"
    @State private var query = ""
    @State private var showingCode = false
    @State private var changedOnly = false
    @State private var copied = false
    @State private var searching = false
    @Environment(\.horizontalSizeClass) private var horizontal
    private var compact: Bool { horizontal == .compact }

    private var active: StudioGroup {
        StudioGroup.all.first { $0.id == selection } ?? StudioGroup.all[0]
    }
    private var changed: Int {
        StudioGroup.all.reduce(0) { result, group in result + group.controls.filter { $0.changed(values) }.count }
    }
    private var sections: [StudioGroup] {
        if query.isEmpty && !changedOnly { return [active] }
        return StudioGroup.all.compactMap { group in
            let controls = group.controls.filter { c in
                (!changedOnly || c.changed(values))
                    && (query.isEmpty || group.title.localizedCaseInsensitiveContains(query)
                        || c.title.localizedCaseInsensitiveContains(query)
                        || c.id.localizedCaseInsensitiveContains(query))
            }
            guard !controls.isEmpty else { return nil }
            return StudioGroup(id: group.id, title: group.title, hint: group.hint, controls: controls)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if compact {
                    picker.lineLimit(1).minimumScaleFactor(0.72).layoutPriority(1)
                } else {
                    Text("Tuning").font(.headline)
                }
                Spacer()
                if compact {
                    Button {
                        searching.toggle()
                        query = ""
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel("Find a setting")
                    filter
                }
                presets
                Button {
                    presented = false
                } label: {
                    Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.hierarchical)
                }
                .buttonStyle(.plain).accessibilityLabel("Close tuning")
            }
            .padding(.bottom, 14)
            if !compact || searching {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a setting", text: $query).textFieldStyle(.plain)
                        .accessibilityIdentifier("tuning.search")
                        .autocorrectionDisabled()
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                        }.buttonStyle(.plain)
                            .accessibilityLabel("Clear search")
                    }
                }
                .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
                .padding(.bottom, compact ? 10 : 0)
            }
            if !compact {
                HStack {
                    picker
                    Spacer()
                    filter
                }.padding(.vertical, 12)
            }
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if sections.isEmpty {
                        Text(
                            changedOnly && changed == 0
                                ? "All settings have their default values." : "No matching settings."
                        )
                        .foregroundStyle(.secondary)
                    }
                    ForEach(sections) { group in
                        if changedOnly || !query.isEmpty { Text(group.title).font(.headline).padding(.top, 6) }
                        Text(group.hint).font(.callout).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                        ForEach(group.controls) { dial in
                            DialRow(values: $values, dial: dial)
                        }
                    }
                }.padding(.vertical, 16).padding(.horizontal, 2)
            }
            .id(selection + query + String(changedOnly))
            Divider()
            HStack {
                Menu {
                    Button("Reset \(active.title)") { for dial in active.controls { dial.reset(&values) } }
                    Button("Reset all") {
                        values = StudioValues()
                        changedOnly = false
                    }
                } label: {
                    Text("Reset")
                }.fixedSize()
                Spacer()
                Button {
                    showingCode = true
                    copied = false
                } label: {
                    Label("Swift code", systemImage: "chevron.left.forwardslash.chevron.right")
                }
                .buttonStyle(.borderedProminent).disabled(changed == 0)
            }.padding(.vertical, 12)
        }
        .padding(.top, 18).padding(.horizontal, 16)
        .onChange(of: family, initial: true) { _, v in
            selection = v == "wave-lab" && direction != .center ? "labEdge" : StudioGroup.suggested(v)
        }
        .onChange(of: direction) { _, v in
            if family == "wave-lab" { selection = v == .center ? "labCenter" : "labEdge" }
        }
        .sheet(isPresented: $showingCode) { export }
        .alert("Save preset", isPresented: $naming) {
            TextField("Preset name", text: $proposedName)
            Button("Save") {
                let item = StudioPreset(name: proposedName, values: values)
                guard !item.name.isEmpty else { return }
                save([item] + saved)
            }
            .disabled(!validName)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Choose a new name for these settings. Presets stay on this device.")
        }
    }
    private var saved: [StudioPreset] {
        (try? JSONDecoder().decode([StudioPreset].self, from: stored)) ?? []
    }
    private var validName: Bool {
        let name = proposedName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && !saved.contains { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }
    private func save(_ items: [StudioPreset]) {
        if let data = try? JSONEncoder().encode(items) { stored = data }
    }
    private var presets: some View {
        Menu {
            Button("Popup lab") {
                values.tuning.applyPopupLab()
                selection = "popup"
                query = ""
                changedOnly = false
            }
            Menu("Preview speed") {
                ForEach([1.0, 0.5, 0.25, 0.1], id: \.self) { speed in
                    Button(speed.formatted() + "×") { values.setPreviewRate(speed) }
                }
            }
            Toggle("Prefer 120 Hz", isOn: $highFrameRate)
            Button("Save preset…") {
                proposedName = ""
                naming = true
            }
            .disabled(changed == 0)
            if !saved.isEmpty {
                Section("Saved settings") {
                    ForEach(saved) { preset in
                        Button(preset.name) {
                            values = preset.restore()
                            changedOnly = true
                            query = ""
                        }
                    }
                }
                Menu("Delete preset") {
                    ForEach(saved) { preset in
                        Button(preset.name, role: .destructive) { save(saved.filter { $0.id != preset.id }) }
                    }
                }
            }
        } label: {
            Image(systemName: "bookmark")
        }
        .accessibilityLabel("Presets").help("Presets")
        .fixedSize()
    }
    private var picker: some View {
        Picker("Settings", selection: $selection) {
            ForEach(StudioGroup.all) { g in Text(g.title).tag(g.id) }
        }
        .pickerStyle(.menu).labelsHidden().fixedSize(horizontal: false, vertical: true)
        .disabled(!query.isEmpty || changedOnly)
    }
    private var filter: some View {
        Button {
            changedOnly.toggle()
        } label: {
            Label(
                "\(changed)",
                systemImage: changedOnly
                    ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .help("Show changed settings only")
        .accessibilityLabel(changedOnly ? "Show all settings" : "Show changed settings")
        .accessibilityValue("\(changed)")
    }
    private var export: some View {
        let code = StudioGroup.code(values)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Swift code").font(.headline)
                Spacer()
                Button("Done") { showingCode = false }.keyboardShortcut(.defaultAction)
            }
            ScrollView([.horizontal, .vertical]) {
                Text(verbatim: code).font(.system(.callout, design: .monospaced)).textSelection(.enabled).padding()
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Text("\(changed) changed").foregroundStyle(.secondary)
                Spacer()
                Button {
                    #if os(macOS)
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(code, forType: .string)
                    #else
                    UIPasteboard.general.string = code
                    copied = true
                    #endif
                } label: {
                    Label(copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 540, height: 380)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }
}

@MainActor private struct DialRow: View {
    @Binding var values: StudioValues
    let dial: StudioControl
    private var value: Binding<Double> {
        Binding(get: { dial.value(in: values) }, set: { dial.update(&values, to: $0) })
    }
    var body: some View {
        let changed = dial.changed(values)
        if dial.color {
            RGBRow(
                title: dial.title,
                rgb: Binding(get: { UInt32(value.wrappedValue) }, set: { value.wrappedValue = Double($0) }),
                initial: UInt32(dial.baseline)
            ).accessibilityIdentifier(dial.id).help(dial.id)
        } else {
            dialEditor(changed: changed)
        }
    }
    private func dialEditor(changed: Bool) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(dial.title).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if changed {
                    Button {
                        dial.reset(&values)
                    } label: {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                    }
                    .buttonStyle(.plain).foregroundStyle(.tint)
                    .accessibilityLabel("Reset " + dial.title).help("Restore the default")
                }
                if dial.toggle {
                    Toggle(
                        dial.title,
                        isOn: Binding(get: { value.wrappedValue > 0.5 }, set: { value.wrappedValue = $0 ? 1 : 0 })
                    )
                    .labelsHidden().toggleStyle(.switch).accessibilityIdentifier(dial.id)
                } else {
                    TextField(
                        dial.title, value: value, format: .number.precision(.fractionLength(0...6)).grouping(.never)
                    )
                    .multilineTextAlignment(.trailing).monospacedDigit()
                    .textFieldStyle(.roundedBorder).frame(width: 82)
                    .accessibilityIdentifier(dial.id + ".number")
                }
            }
            if !dial.toggle {
                Slider(value: value, in: dial.range, step: dial.step) { Text(dial.title) }
                    .labelsHidden().accessibilityIdentifier(dial.id)
            }
        }.help(dial.id)
    }
}
