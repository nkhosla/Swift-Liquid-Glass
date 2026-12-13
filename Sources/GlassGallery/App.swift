import SwiftUI
import LiquidGlass

@main struct GalleryApp: App {
    var body: some Scene {
        WindowGroup("Liquid Glass") {
            RootView()
                #if os(macOS)
            .frame(minWidth: 780, minHeight: 580)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 1100, height: 780)
        .windowResizability(.contentMinSize)
        #endif
    }
}

struct RootView: View {
    private var args: [String] { ProcessInfo.processInfo.arguments }
    private func argument(_ flag: String) -> String? {
        guard let i = args.firstIndex(of: flag), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }
    var body: some View {
        if let example = argument("--fixture"), let demo = Demo.find(example) {
            DemoStage(demo: demo)
                .glassTempo(args.contains("--quick") ? .quick : .default)
                .preferredColorScheme(args.contains("--dark") || demo.family == "wave-lab" ? .dark : .light)
                .ignoresSafeArea(
                    .container,
                    edges: ["toast", "lab", "mirror", "wave-lab", "canvas", "surface"].contains(demo.family)
                        ? .horizontal : .all
                )
                .background((args.contains("--dark") ? Color(glassHex: 0x121315) : Palette.gray).ignoresSafeArea())
                #if os(iOS) && DEBUG && targetEnvironment(simulator)
            .modifier(
                TouchFixture(
                    name: argument("--touch-record"), demo: demo.id,
                    duration: argument("--touch-duration").flatMap(Double.init)))
                #endif
        } else {
            Catalog().task { await GlassRendering.prepare() }
        }
    }
}

struct Catalog: View {
    @AppStorage("dev.liquidglass.gallery.highFrameRate") private var highFrameRate = false
    @State private var selection: String? = "button"
    @State private var compact: NavigationSplitViewColumn = .detail
    @State private var example = 0
    @State private var search = ""
    @State private var dark: Bool?
    @State private var quick = false
    @State private var restart = 0
    @State private var studio = StudioValues.gallery()
    @State private var tuning = false
    @State private var source: ExampleSource?
    @Environment(\.colorScheme) private var scheme
    var chosen: Family { Family.all.first { $0.id == selection } ?? Family.all[0] }
    var body: some View {
        NavigationSplitView(preferredCompactColumn: $compact) {
            List(selection: $selection) {
                ForEach(Family.sections, id: \.self) { section in
                    let groups = Family.all.filter {
                        $0.section == section && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search))
                    }
                    if !groups.isEmpty {
                        Section(section) {
                            ForEach(groups) { group in
                                NavigationLink(value: group.id) {
                                    Label(group.title, systemImage: group.symbol)
                                }.accessibilityIdentifier("family." + group.id)
                            }
                        }
                    }
                }
            }.listStyle(.sidebar)
                .navigationSplitViewColumnWidth(min: 190, ideal: 216, max: 320)
                .searchable(text: $search, prompt: "Find a component")
                .navigationTitle("Liquid Glass")
        } detail: {
            detail
        }
        .onChange(of: highFrameRate, initial: true) { _, enabled in
            GlassRendering.prefersHighFrameRate = enabled
        }
        .onChange(of: selection) { _, v in
            if v != nil {
                example = 0
                compact = .detail
            }
        }
        .preferredColorScheme(dark.map { $0 ? .dark : .light })
        .glassTempo(quick ? .quick : .default)
        .tint(.glassBlue)
    }
    private func sourceButton(for demo: Demo) -> some View {
        Button {
            source = ExampleSource.all.first { $0.id == demo.id }
        } label: {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .frame(minWidth: 26, minHeight: 40)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Show Swift example").help("Show Swift example")
        .accessibilityIdentifier("example.source")
        .keyboardShortcut("e", modifiers: [.command, .shift])
    }
    private var detail: some View {
        let group = chosen
        let demo = group.demos[min(group.demos.count - 1, example)]
        return VStack(spacing: 0) {
            if group.id == "lab" {
                OpticsLab(persist: true).id(restart)
            } else {
                DemoStage(demo: demo).id(demo.id + "-\(restart)")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                HStack(spacing: 12) {
                    if group.demos.count > 1 {
                        Menu {
                            Picker("Example", selection: $example) {
                                ForEach(Array(group.demos.enumerated()), id: \.element.id) { i, item in
                                    Text(item.name).tag(i)
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(demo.name)
                                Image(systemName: "chevron.up.chevron.down").font(.caption)
                            }
                        }.menuStyle(.borderlessButton).fixedSize().accessibilityIdentifier("example.menu")
                    } else {
                        Text(demo.name).foregroundStyle(.secondary)
                    }
                    sourceButton(for: demo)
                    Spacer(minLength: 0)
                    if group.demos.count > 1 {
                        Text("\(example+1) / \(group.demos.count)").monospacedDigit().foregroundStyle(.secondary)
                        Button {
                            example = (example + group.demos.count - 1) % group.demos.count
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .accessibilityLabel("Previous example")
                        Button {
                            example = (example + 1) % group.demos.count
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                        .accessibilityLabel("Next example")
                    }
                }.buttonStyle(.plain).font(.system(size: 14, weight: .medium)).padding(.horizontal, 20).frame(
                    height: 54)
            }
        }
        .environment(\.studio, studio)
        .onChange(of: studio.cardSettings) { _, values in UserDefaults.standard.set(values, forKey: WaveLabSettings.key)
        }
        .glassTuning(studio.tuning)
        .glassReelStyle(studio.reel)
        .glassBadgeMotion(studio.badge)
        .inspector(isPresented: $tuning) {
            TuningPanel(values: $studio, presented: $tuning, family: group.id)
                .inspectorColumnWidth(min: 286, ideal: 320, max: 380)
                #if os(iOS)
            .presentationDetents([.height(340), .medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            .presentationDragIndicator(.visible)
                #endif
        }
        .sheet(item: $source) { item in
            ExampleSheet(example: item)
        }
        .navigationTitle(group.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if group.id == "lab" { sourceButton(for: demo) }
                Button {
                    tuning.toggle()
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Tune controls").help("Tune controls")
                Button {
                    restart += 1
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .accessibilityLabel("Reset example").help("Reset example")
                Button {
                    quick.toggle()
                } label: {
                    Image(systemName: quick ? "hare.fill" : "tortoise")
                }
                .accessibilityLabel(quick ? "Use default tempo" : "Use quick tempo").help(
                    quick ? "Quick tempo" : "Default tempo")
                Button {
                    dark = scheme != .dark
                } label: {
                    Image(systemName: scheme == .dark ? "sun.max" : "moon")
                }
                .accessibilityLabel("Toggle light and dark").help("Toggle light and dark")
            }
        }
    }
}
