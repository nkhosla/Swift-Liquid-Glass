import SwiftUI

/// A search field with cancellable providers, completion and a row of filters
/// that separate from the same refracting surface as the text.
@MainActor public struct GlassSearch: View {
    public typealias Action = @MainActor (GlassSearchItem, GlassSearchLayer) async throws -> Void
    let layers: [GlassSearchLayer]
    let label: String, placeholder: String
    let onAction: Action
    let onQueryChange: (String) -> Void
    let onLayerChange: (String?) -> Void
    let layersAfter: TimeInterval, arrive: Bool, empty: AnyView, limit: Int
    let material: GlassMaterial, tint: Double, blur: Double, optics: GlassOptics, tempo: GlassTempo?
    let options: GlassSearchOptions
    let boundQuery: Binding<String>?
    let boundLayer: Binding<String?>?
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTempo) private var inherited
    @Environment(\.isEnabled) private var enabled
    @FocusState private var focused: Bool
    @State private var hover = false
    @State private var rested = false
    @State private var arrived = false
    @State private var internalQuery = ""
    @State private var internalLayer: String?
    @State private var pending: SearchRow.ID?
    @State private var selected: SearchRow.ID?
    @State private var last = SearchResults()
    @State private var replies = [String: Reply]()
    @State private var height = GlassSpringState(48)
    @State private var buds = GlassBudMotion()
    @Environment(\.glassTuning) private var tuning
    private var budSettings: GlassBudOptions { options.buds == GlassBudOptions() ? tuning.buds : options.buds }
    @State private var melting = false
    @State private var actionTask: Task<Void, Never>?
    private struct Request: Equatable { var text: String, layer: String? }
    private struct Reply { var request: Request, items: [GlassSearchItem] }
    private struct Update: Equatable { var request: Request, ids: [SearchRow.ID], loading: Bool }
    private struct FilterState: Equatable { var count: Int, apart: Bool, still: Bool, settings: GlassBudOptions }
    public init(
        layers: [GlassSearchLayer], label: String, placeholder: String = "", query: Binding<String>? = nil,
        layer: Binding<String?>? = nil, defaultLayer: String? = nil, layersAfter: TimeInterval? = nil,
        arrive: Bool = false, empty: AnyView = AnyView(Text("No results")), limit: Int = 50,
        material: GlassMaterial = .clear, tint: Double? = nil, blur: Double? = nil, optics: GlassOptics = .init(),
        tempo: GlassTempo? = nil, options: GlassSearchOptions = .init(),
        onQueryChange: @escaping (String) -> Void = { _ in }, onLayerChange: @escaping (String?) -> Void = { _ in },
        onAction: @escaping Action = { _, _ in }
    ) {
        self.layers = layers
        self.label = label
        self.placeholder = placeholder
        self.onAction = onAction
        self.onQueryChange = onQueryChange
        self.onLayerChange = onLayerChange
        self.boundQuery = query
        self.boundLayer = layer
        self._internalLayer = State(initialValue: defaultLayer)
        self.layersAfter = layersAfter ?? options.layersAfter
        self.arrive = arrive
        self.empty = empty
        self.limit = limit
        self.material = material
        self.tint = tint ?? options.appearance?.tint ?? 0.74
        self.blur = blur ?? options.appearance?.blur ?? 3.5
        self.optics = options.appearance?.optics.applying(optics) ?? optics
        self.tempo = tempo
        self.options = options
    }
    private var query: Binding<String> { boundQuery ?? $internalQuery }
    private var layer: Binding<String?> { boundLayer ?? $internalLayer }
    private var text: String { query.wrappedValue }
    private var chosen: GlassSearchLayer? { layers.first { $0.id == layer.wrappedValue } }
    private var request: Request { .init(text: text, layer: chosen?.id) }
    private var active: Bool { !text.isEmpty || chosen != nil }
    private var quick: Bool { (tempo ?? inherited ?? GlassDefaults.shared.tempo) == .quick }
    private var providers: [GlassSearchLayer] {
        active ? layers.filter { $0.search != nil && (chosen == nil || $0.id == chosen?.id) } : []
    }
    private var loading: Bool { providers.contains { replies[$0.id]?.request != request } }
    private var results: SearchResults {
        guard active else { return .init() }
        return SearchResults(
            layers: layers, layer: chosen?.id, query: text,
            remote: replies.filter { $0.value.request == request }.mapValues(\.items), limit: limit)
    }
    private func pick(_ value: String?) {
        layer.wrappedValue = value
        focused = true
    }
    private func perform(_ row: SearchRow) {
        guard !row.item.disabled, pending == nil else { return }
        let original = request
        pending = row.id
        actionTask = Task { @MainActor in
            defer { pending = nil }
            do {
                try await onAction(row.item, row.layer)
                if !Task.isCancelled && original == request { query.wrappedValue = "" }
            } catch {}
        }
    }
    public var body: some View {
        let matches = results
        let open = active && (!matches.rows.isEmpty || !loading)
        let list = open ? matches : last
        let listHeight = min(
            options.maxResultsHeight, list.rows.reduce(12.0) { $0 + ($1.item.description == nil ? 44 : 48) })
        let extra = 1 + (list.chips.isEmpty ? 0.0 : 38.0) + (list.rows.isEmpty ? 68 : listHeight)
        let goal = 48 + (open && !melting ? extra : 0)
        GeometryReader { g in
            field(g.size.width, matches: matches, list: list, open: open, listHeight: listHeight)
        }
        .frame(idealWidth: 320, maxWidth: .infinity).frame(height: 48).zIndex(open || height.x > 48 ? 20 : 0)
        .opacity(enabled ? 1 : 0.4)
        .scaleEffect(arrive && !arrived && !still ? options.arriveScale : 1)
        .opacity(arrive && !arrived ? 0 : 1)
        .blur(radius: arrive && !arrived && !still ? max(0, options.arriveBlur) : 0)
        .onAppear {
            let enter: Animation =
                still
                ? .easeOut(duration: 0.15)
                : .timingCurve(0.2, 0.9, 0.3, 1.12, duration: max(0, options.arriveDuration) / options.playback)
            withAnimation(arrive ? enter : nil) { arrived = true }
        }
        .onDisappear { actionTask?.cancel() }
        .onChange(of: text) { _, value in onQueryChange(value) }
        .onChange(of: layer.wrappedValue) { _, value in onLayerChange(value) }
        .onChange(of: Update(request: request, ids: matches.rows.map(\.id), loading: loading), initial: true) {
            old, new in
            if open { last = matches }
            if old.request != new.request || !matches.rows.contains(where: { $0.id == selected && !$0.item.disabled }) {
                selected = matches.rows.first { !$0.item.disabled }?.id
            }
            if !active { replies = [:] }
        }
        .task(id: goal) { await grow(goal: goal, open: open) }
        .background {
            ForEach(providers) { provider in
                Color.clear.task(id: request) {
                    let asked = request
                    guard let search = provider.search else { return }
                    let response = (try? await search(asked.text)) ?? []
                    guard !Task.isCancelled, request == asked else { return }
                    replies[provider.id] = Reply(request: asked, items: response)
                }
            }
        }
    }
    private func grow(goal: Double, open: Bool) async {
        if still || (open && abs(height.velocity) <= 0.5 && height.x > 48.5) {
            height = GlassSpringState(goal)
            return
        }
        let timing =
            quick ? (open ? options.quickOpening : options.quickClosing) : (open ? options.opening : options.closing)
        let spring = timing.spring
        await animateFrames { _, dt in height.step(to: goal, spring: spring, dt: dt * options.playback) }
    }
    private func field(
        _ width: Double, matches: SearchResults, list: SearchResults, open: Bool, listHeight: Double
    ) -> some View {
        let stride = max(48, 48 + options.gap)
        let fit = min(4, layers.count, max(0, Int(floor((width - options.bodyMin) / stride))))
        let count = fit > 1 ? fit : 0
        let idle = (hover || focused) && !active && count > 0 && enabled
        let apart = idle && rested
        let rowDuration =
            quick ? (apart ? options.quickRow : options.quickRowBack) : (apart ? options.row : options.rowBack)
        let first = width / 2 - 24 - Double(max(0, count - 1)) * stride
        let shapes = (0..<count).map { i in
            buds.shape(
                index: i, first: first, target: .init(x: first + Double(i) * stride, y: 24 - height.x / 2, radius: 24),
                height: 48)
        }
        let room = Double(count) * stride
        let h = max(40.8, height.x)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                topRow(matches)
                    .padding(.leading, 16).padding(.trailing, apart ? room + 8 : 14)
                    .frame(height: 48)
                    .contentShape(Rectangle())
                    .onTapGesture { if enabled { focused = true } }
                    .accessibilityElement(children: .contain)
                    .animation(
                        still ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: max(0, rowDuration) / options.playback),
                        value: apart)
                if open || h > 48 {
                    resultsList(list, height: listHeight).allowsHitTesting(open).accessibilityHidden(!open)
                }
            }
            .frame(width: width, height: h, alignment: .top).clipShape(
                RoundedRectangle(cornerRadius: 24, style: .circular)
            )
            .background {
                GlassLayer(
                    material: material, tint: tint, blur: blur, corners: .init(24), swell: false, pull: false,
                    restHeight: 48, optics: .field.applying(optics), drops: shapes.filter { $0.radius > 0 },
                    shrink: room * clamp(buds.body.x, 0, 1.2))
            }
            ForEach(0..<count, id: \.self) { i in
                if shapes[i].radius > 0.1 {
                    filterButton(layers[i], shape: shapes[i], progress: buds.buds[i].x, apart: apart, width: width)
                }
            }
        }
        .frame(width: width, height: h, alignment: .topLeading)
        .onHover { hover = $0 }
        .glassPointerChanges(.hover) { hover = $0.location != nil }
        .glassOutsidePress {
            focused = false
            hover = false
        }
        .task(id: idle) {
            rested = false
            guard idle, layersAfter.isFinite else { return }
            do { try await Task.sleep(for: .seconds(max(0, layersAfter))) } catch { return }
            rested = true
        }
        .onChange(of: apart) { old, new in melting = old && !new && !still }
        .task(id: melting) {
            guard melting else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, options.melt) / options.playback))
                melting = false
            } catch {}
        }
        .task(id: FilterState(count: count, apart: apart, still: still, settings: budSettings)) {
            buds.options = budSettings
            if still {
                buds.settle(apart: apart)
                return
            }
            await animateFrames { _, dt in buds.advance(apart: apart, count: count, dt: dt * options.playback) }
        }
    }
    private func filterButton(
        _ l: GlassSearchLayer, shape: GlassDrop, progress: Double, apart: Bool, width: Double
    ) -> some View {
        let focus = clamp((progress - options.iconFrom) / max(0.01, options.iconTo - options.iconFrom))
        return Button {
            pick(l.id)
        } label: {
            l.icon.font(.system(size: 20)).opacity(focus)
                .scaleEffect(mix(options.iconScale, 1, focus)).blur(radius: (1 - focus) * options.iconBlur)
                .frame(width: 48, height: 48).contentShape(Circle())
        }.buttonStyle(.plain).scaleEffect(shape.radius / 24).accessibilityLabel(l.label)
            .help(l.label).disabled(!apart).accessibilityHidden(!apart).allowsHitTesting(apart)
            .position(x: width / 2 + shape.x, y: 24)
    }
    private func topRow(_ results: SearchResults) -> some View {
        HStack(spacing: 10) {
            if let chosen {
                chip(chosen, remove: true)
            } else {
                SearchLens().opacity(0.6).onTapGesture { focused = true }
            }
            TextField(label, text: query, prompt: Text(""))
                .textFieldStyle(.plain).glassFont(size: 16, weight: .medium).focused($focused)
                .accessibilityLabel(label).submitLabel(.search)
                .onSubmit { if let row = results.rows.first(where: { $0.id == selected }) { perform(row) } }
                .onKeyPress(phases: [.down, .repeat]) { press in handle(press, results: results) }
                .overlay(alignment: .leading) {
                    if text.isEmpty {
                        SearchPlaceholder(text: placeholder, options: options).opacity(0.5).allowsHitTesting(false)
                    } else if let suffix = results.completion(for: text), let best = results.rows.first {
                        HStack(spacing: 0) {
                            Text(text).hidden().fixedSize()
                            Text(suffix).background(.primary.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
                            Text(" — " + best.layer.label).fontWeight(.regular).opacity(0.5)
                        }.glassFont(size: 16, weight: .medium).lineLimit(1).clipped().allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
            if let top = results.rows.first {
                (top.item.icon ?? top.layer.icon).font(.system(size: 20)).frame(width: 24).accessibilityHidden(true)
            } else if loading {
                ProgressView().controlSize(.small)
            }
        }.frame(maxWidth: .infinity)
    }
    private func handle(_ key: KeyPress, results: SearchResults) -> KeyPress.Result {
        switch key.key {
        case .upArrow, .downArrow:
            let ids = results.rows.filter { !$0.item.disabled }.map(\.id)
            guard !ids.isEmpty else { return .ignored }
            let index = ids.firstIndex(where: { $0 == selected }) ?? -1
            selected = ids[(index + ids.count + (key.key == .downArrow ? 1 : -1)) % ids.count]
        case .escape:
            if !text.isEmpty { query.wrappedValue = "" } else if chosen != nil { pick(nil) } else { return .ignored }
        case .delete, .deleteForward:
            guard text.isEmpty, chosen != nil else { return .ignored }
            pick(nil)
        case .tab, .rightArrow:
            guard key.modifiers.isEmpty, results.completion(for: text) != nil, let best = results.rows.first else {
                return .ignored
            }
            query.wrappedValue = best.item.label
        default: return .ignored
        }
        return .handled
    }
    private func chip(_ layer: GlassSearchLayer, remove: Bool = false) -> some View {
        Button {
            pick(remove ? nil : layer.id)
        } label: {
            HStack(spacing: 6) {
                layer.icon.font(.system(size: 14))
                Text(layer.label).glassFont(size: 13, weight: .medium).lineLimit(1)
                if remove { GlassCross(size: 14) }
            }.padding(.leading, 8).padding(.trailing, 10).frame(height: 28)
                .background(.primary.opacity(0.1), in: Capsule())
        }.buttonStyle(.plain).accessibilityLabel((remove ? "Remove " : "") + layer.label)
    }
    private func resultsList(_ list: SearchResults, height: Double) -> some View {
        VStack(spacing: 0) {
            Rectangle().opacity(0.1).frame(height: 1).padding(.horizontal, 16)
            if !list.chips.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) { ForEach(list.chips) { chip($0) } }.padding(.horizontal, 12)
                }.frame(height: 28).padding(.top, 10)
            }
            if list.rows.isEmpty {
                empty.opacity(0.6).glassFont(size: 14).frame(height: 68)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 0) { ForEach(list.rows) { row in result(row, root: list.root).id(row.id) } }
                            .padding(6)
                    }.frame(height: height).scrollBounceBehavior(.basedOnSize)
                        .onChange(of: selected) { _, id in if let id { proxy.scrollTo(id) } }
                }
            }
        }
    }
    private func result(_ row: SearchRow, root: Bool) -> some View {
        Button {
            perform(row)
        } label: {
            HStack(spacing: 12) {
                (row.item.icon ?? row.layer.icon).font(.system(size: 20)).frame(width: 28, height: 28)
                VStack(alignment: .leading, spacing: 0) {
                    Text(row.item.label).glassFont(size: 15, weight: .medium).frame(height: 20)
                    if let description = row.item.description {
                        Text(description).glassFont(size: 12).opacity(0.6).frame(height: 16)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if root { Text(row.layer.label).glassFont(size: 12).opacity(0.5).padding(.trailing, 4) }
            }.lineLimit(1).padding(.horizontal, 10).padding(.vertical, 6).frame(minHeight: 44)
                .contentShape(Rectangle()).background(
                    .primary.opacity(row.id == selected ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(.plain).disabled(row.item.disabled)
            .opacity(row.item.disabled ? 0.4 : pending == row.id ? 0.6 : 1)
            .onHover { if $0 && !row.item.disabled { selected = row.id } }
            .accessibilityAddTraits(row.id == selected ? .isSelected : [])
    }
}

private struct SearchLens: View {
    var body: some View {
        Path { p in
            p.addEllipse(in: .init(x: 3, y: 3, width: 10.5, height: 10.5))
            p.move(to: .init(x: 15, y: 15))
            p.addLine(to: .init(x: 12.375, y: 12.375))
        }.stroke(style: .init(lineWidth: 1.5, lineCap: .round)).frame(width: 18, height: 18)
    }
}
private struct SearchPlaceholder: View {
    let text: String, options: GlassSearchOptions
    @State private var width = 0.0
    @Environment(\.glassReducedMotion) private var still
    var body: some View {
        GeometryReader { g in
            let flowing = width > g.size.width + 0.5 && !still && options.flowSpeed > 0
            TimelineView(.animation(paused: !flowing)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let offset =
                    flowing
                    ? (t * options.flowSpeed * options.playback).truncatingRemainder(
                        dividingBy: max(1, width + options.flowGap)) : 0
                HStack(spacing: options.flowGap) {
                    Text(text).background {
                        GeometryReader { s in
                            Color.clear.onChange(of: s.size.width, initial: true) { _, w in width = w }
                        }
                    }
                    if flowing { Text(text) }
                }.glassFont(size: 16).fixedSize().offset(x: -offset)
                    .frame(width: max(0, g.size.width), height: g.size.height, alignment: .leading)
                    .mask {
                        if flowing {
                            HStack(spacing: 0) {
                                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 14)
                                Color.black
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: 14)
                            }
                        } else {
                            Rectangle()
                        }
                    }
            }
        }.accessibilityHidden(true)
    }
}
