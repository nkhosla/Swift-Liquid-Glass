import SwiftUI

public struct GlassSelectOption<Value: Hashable>: Identifiable {
    public var id: Value { value }
    public let value: Value
    public let label: AnyView
    public let name: String
    public var disabled: Bool
    private var title: String?
    @MainActor func text(selected: Bool) -> AnyView {
        if let title {
            return AnyView(
                GlassText(
                    title, size: 15, weight: selected ? .semibold : .medium, lineHeight: 22.5, alignment: .leading
                ).lineLimit(1))
        }
        return label
    }
    public init(_ value: Value, _ title: String, disabled: Bool = false) {
        self.value = value
        name = title
        label = AnyView(Text(title))
        self.disabled = disabled
        self.title = title
    }
    public init(_ value: Value, name: String, disabled: Bool = false, @ViewBuilder label: () -> some View) {
        self.value = value
        self.name = name
        self.disabled = disabled
        self.label = AnyView(label())
    }
}

@MainActor public struct GlassSelect<Value: Hashable>: View {
    let label: String
    private var customLabel: AnyView?
    let name, form: String?
    let options: [GlassSelectOption<Value>]
    private let bound: Binding<Value?>?
    @State private var selection: Value?
    private var value: Value? {
        get {
            if let bound { return bound.wrappedValue }
            return selection
        }
        nonmutating set { if let bound { bound.wrappedValue = newValue } else { selection = newValue } }
    }
    let placeholder: String
    let disabled: Bool
    let width: Double
    let tempo: GlassTempo?
    let external: Binding<Bool>?
    let change: (Value?) -> Void
    @State private var local = false
    private var open: Binding<Bool> { external ?? $local }
    @State private var interaction = MenuInteraction()
    @State private var typeahead = MenuTypeahead()
    @Environment(\.glassCursor) private var cursor
    @Environment(\.isEnabled) private var enabled
    public init(
        _ label: String, options: [GlassSelectOption<Value>], value: Binding<Value?>? = nil, defaultValue: Value? = nil,
        placeholder: String = "Select…",
        disabled: Bool = false, name: String? = nil, form: String? = nil, width: Double = 256, tempo: GlassTempo? = nil,
        isPresented: Binding<Bool>? = nil,
        onValueChange: @escaping (Value?) -> Void = { _ in }
    ) {
        self.name = name
        self.form = form
        self.label = label
        self.options = options
        self.bound = value
        self._selection = State(initialValue: defaultValue)
        self.placeholder = placeholder
        self.disabled = disabled
        self.width = width
        self.tempo = tempo
        external = isPresented
        self.change = onValueChange
    }
    /// Replace the visible label while keeping the plain title as the
    /// accessible name of the trigger.
    public func glassSelectLabel<Label: View>(@ViewBuilder _ content: () -> Label) -> Self {
        var copy = self
        copy.customLabel = AnyView(content())
        return copy
    }
    private var selected: GlassSelectOption<Value>? { options.first { $0.value == value } }
    private func key(_ event: KeyPress) -> KeyPress.Result {
        guard enabled, !disabled, !open.wrappedValue,
            event.modifiers.intersection([.option, .control, .command]).isEmpty
        else { return .ignored }
        if (event.key == .space && !typeahead.active(at: CACurrentMediaTime())) || event.key == .return {
            interaction.entry = .automatic
            open.wrappedValue = true
            return .handled
        }
        guard event.characters.count == 1, event.key != .escape,
            event.characters.unicodeScalars.allSatisfy({ $0.value >= 32 && !(0xf700...0xf8ff).contains($0.value) })
        else { return .ignored }
        let current = options.firstIndex { $0.value == value }
        let candidates = options.indices.filter { !options[$0].disabled }
        if let i = typeahead.find(event.characters, labels: options.map(\.name), enabled: candidates, current: current),
            i != current
        {
            value = options[i].value
            change(options[i].value)
        }
        return .handled
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let customLabel {
                customLabel.glassFont(size: 14, weight: .medium)
            } else if !label.isEmpty {
                GlassText(label, size: 14, weight: .medium, lineHeight: 20).inColumn()
            }
            GlassPopup(isPresented: open, layout: .init(sideOffset: 12), tempo: tempo) {
                Button {
                    #if os(iOS)
                    interaction.entry = cursor?.active == true ? .automatic : .touch
                    #endif
                    interaction.trigger(open).wrappedValue.toggle()
                } label: {
                    HStack {
                        if let selected {
                            selected.text(selected: false)
                        } else {
                            GlassText(placeholder, size: 15, weight: .medium, lineHeight: 22.5).inColumn()
                        }
                        Spacer()
                        GlassIcon("chevron-down", size: 16, strokeWidth: 2).opacity(0.6)
                    }.glassFont(size: 15, weight: .medium).padding(.leading, 21).padding(.trailing, 17)
                        .frame(width: max(8, width), height: 48)
                }.buttonStyle(GlassButtonStyle(size: .lg, padding: false))
                    .accessibilityLabel(label).accessibilityValue(selected?.name ?? placeholder)
                    .modifier(MenuTriggerKeys(state: interaction, open: open, select: true))
                    .onKeyPress(phases: [.down, .repeat], action: key)
            } content: {
                MenuList(
                    items: options.map { option in
                        .custom(
                            option.name, disabled: option.disabled, selected: option.value == value,
                            label: option.text(selected: option.value == value),
                            action: {
                                value = option.value
                                change(option.value)
                            })
                    }, width: width, selectedIndex: options.firstIndex { $0.value == value }, maxHeight: 300,
                    interaction: interaction, select: true
                ) { open.wrappedValue = false }
            }.listFocus()
        }
        .frame(width: width, alignment: .leading)
        .glassFormField(name, value: value.map { String(describing: $0) }, form: form).disabled(disabled)
    }
}

/// Placement and motion for one submenu. By default its first row aligns
/// with its parent row with eight points between the two panes.
public struct GlassSubmenuStyle: Sendable {
    public var width: Double?
    public var maxHeight: Double?
    public var layout: GlassPopupLayout
    public var tint: Double
    public var blur: Double
    public var optics: GlassOptics
    public var scale: Double
    public var enterDuration, exitDuration: TimeInterval
    public init(
        width: Double? = nil, maxHeight: Double? = nil,
        layout: GlassPopupLayout = .init(side: .right, align: .start, sideOffset: 14, alignOffset: -6),
        tint: Double = 0.6, blur: Double = 10.25, optics: GlassOptics = .init(), scale: Double = 0.97,
        enterDuration: TimeInterval = 0.15, exitDuration: TimeInterval = 0.10
    ) {
        self.width = width
        self.maxHeight = maxHeight
        self.layout = layout
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.scale = scale
        self.enterDuration = enterDuration
        self.exitDuration = exitDuration
    }

    func transition(at origin: UnitPoint, still: Bool) -> AnyTransition {
        let change = AnyTransition.scale(scale: still ? 1 : max(0.01, scale), anchor: origin).combined(with: .opacity)
        return .asymmetric(
            insertion: change.animation(.timingCurve(0.23, 1, 0.32, 1, duration: max(0, enterDuration))),
            removal: change.animation(.timingCurve(0.23, 1, 0.32, 1, duration: max(0, exitDuration))))
    }
}

public indirect enum GlassMenuItem {
    case action(
        String, systemImage: String? = nil, shortcut: String? = nil, destructive: Bool = false, disabled: Bool = false,
        closeOnSelect: Bool = true, value: String? = nil, perform: () -> Void = {})
    case command(GlassMenuCommand)
    case checkbox(
        String, checked: Binding<Bool>, shortcut: String? = nil, disabled: Bool = false, closeOnSelect: Bool = false,
        value: String? = nil)
    case radio(
        String, value: String, selection: Binding<String>, disabled: Bool = false, closeOnSelect: Bool = false,
        group: String? = nil)
    case submenu(
        String, systemImage: String? = nil, disabled: Bool = false, style: GlassSubmenuStyle = .init(),
        items: [GlassMenuItem])
    case group(String, items: [GlassMenuItem])
    case separator
    case label(String)
    case custom(
        String, disabled: Bool = false, selected: Bool = false, label: AnyView, closeOnSelect: Bool = true,
        action: () -> Void)

    var name: String {
        switch self {
        case .command(let item): item.title
        case .action(let s, _, _, _, _, _, _, _), .checkbox(let s, _, _, _, _, _), .radio(let s, _, _, _, _, _),
            .submenu(let s, _, _, _, _), .group(let s, _),
            .label(let s), .custom(let s, _, _, _, _, _):
            s
        case .separator: ""
        }
    }
    var selectable: Bool {
        switch self {
        case .command(let item): !item.disabled
        case .action(_, _, _, _, let d, _, _, _), .checkbox(_, _, _, let d, _, _), .radio(_, _, _, let d, _, _),
            .submenu(_, _, let d, _, _),
            .custom(_, let d, _, _, _, _):
            !d
        default: false
        }
    }
    var isSubmenu: Bool {
        if case .submenu = self { return true }
        return false
    }
    var isChecked: Bool {
        switch self {
        case .checkbox(_, let v, _, _, _, _): v.wrappedValue
        case .radio(_, let v, let b, _, _, _): b.wrappedValue == v
        case .custom(_, _, let v, _, _, _): v
        default: false
        }
    }
    var height: Double {
        switch self {
        case .separator: 9
        case .label: 28
        default: 40
        }
    }
    var flattened: [GlassMenuItem] {
        if case let .group(name, items) = self {
            return (name.isEmpty ? [] : [.label(name)]) + items.flatMap(\.flattened)
        }
        return [self]
    }
    func activate() {
        guard selectable else { return }
        switch self {
        case .action(_, _, _, _, _, _, _, let action), .custom(_, _, _, _, _, let action): action()
        case .checkbox(_, let b, _, _, _, _): b.wrappedValue.toggle()
        case .radio(_, let v, let b, _, _, _): b.wrappedValue = v
        default: break
        }
    }
}

// Only the outer row applies the disabled opacity. The platform's plain
// button style would dim its contents a second time on some OS versions.
private struct MenuRowAppearance: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

@MainActor struct MenuList: View {
    let items: [GlassMenuItem]
    @Environment(\.glassInSheet) private var inSheet
    private var width: Double { min(inSheet ? max(264, widthLimit) : widthLimit, room.width) }
    let selectedIndex: Int?
    let interaction: MenuInteraction?
    let select: Bool
    @State private var paneID = UUID()
    private let heightLimit: Double
    private let widthLimit: Double
    @Environment(\.glassMenuSpace) private var room
    private var maxHeight: Double { min(heightLimit, room.height) }
    let close: () -> Void
    let shared: GlassMenuActivity?
    @State private var localActivity = GlassMenuActivity()
    private var activity: GlassMenuActivity { shared ?? localActivity }
    @Environment(\.glassMenuOptions) private var options
    @Environment(\.layoutDirection) private var direction
    private var ink: Color { scheme == .dark ? .white : Color(glassHex: 0x171717) }
    private var danger: Color { Color(glassHex: scheme == .dark ? 0xff6467 : 0xe7000b) }
    private func highlightColor(_ item: GlassMenuItem) -> Color {
        if select { return scheme == .dark ? .white.opacity(0.12) : .black.opacity(0.08) }
        switch item {
        case .action(_, _, _, true, _, _, _, _): return danger.opacity(0.10)
        case .command(let command) where command.destructive: return danger.opacity(0.10)
        default: return ink.opacity(0.10)
        }
    }
    @Environment(\.glassPresentationOptions) private var behavior
    @State private var hoverTarget: Int?
    @State private var corridor: MenuCorridor?
    @State private var deferred: HoverDelay?
    @State private var childFrame = CGRect.zero
    private struct HoverDelay: Equatable {
        var index: Int
        var point: CGPoint
    }
    var back: (() -> Void)?
    @State private var highlight: Int?
    @State private var sub: Int?
    @State private var typeahead = MenuTypeahead()
    @FocusState private var focused: Bool
    @Environment(\.glassArrival) private var arrival
    @Environment(\.glassPortalActive) private var visible
    @Environment(\.glassMenuInput) private var interactive
    @Environment(\.glassTuning) private var tuning
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassReducedMotion) private var still
    init(
        items: [GlassMenuItem], width: Double, selectedIndex: Int? = nil, maxHeight: Double = 428,
        activity: GlassMenuActivity? = nil, back: (() -> Void)? = nil,
        interaction: MenuInteraction? = nil, select: Bool = false, close: @escaping () -> Void
    ) {
        self.shared = activity
        self.interaction = interaction
        self.select = select
        self.items = items.flatMap(\.flattened)
        self.widthLimit = width
        self.selectedIndex = selectedIndex
        self.heightLimit = maxHeight
        self.close = close
        self.back = back
    }
    var valid: [Int] { items.indices.filter { items[$0].selectable } }
    var height: Double { items.reduce(12) { $0 + $1.height } }
    var body: some View {
        if inSheet, let sub, items.indices.contains(sub), case .submenu(let title, _, _, _, let children) = items[sub] {
            VStack(spacing: 2) {
                Button {
                    self.sub = nil
                    focused = true
                } label: {
                    HStack {
                        Image(systemName: "chevron.left")
                        Text(title)
                        Spacer()
                    }.frame(width: max(1, width - 40), height: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Back")
                AnyView(
                    MenuList(
                        items: children, width: width, activity: activity,
                        back: {
                            self.sub = nil
                            focused = true
                        }, close: close))
            }
        } else {
            list
        }
    }
    private var list: some View {
        ScrollViewReader { proxy in
            Group {
                if height > maxHeight {
                    ScrollView { rows }.frame(height: max(40, maxHeight - 12)).scrollIndicators(.hidden)
                } else {
                    rows
                }
            }
            .onChange(of: highlight, initial: true) { _, index in
                if let index { proxy.scrollTo(index, anchor: .center) }
            }
        }
        .padding(6).frame(width: width)
        .modifier(
            MenuTrackingPane(id: paneID, state: options.pressDrag ? interaction : nil, active: visible && !inSheet)
        )
        .preference(key: PopupItemCount.self, value: items.count)
        .focusable().focusEffectDisabled().focused($focused)
        .onChange(of: visible, initial: true) { _, open in
            let entry = back == nil ? interaction?.entry ?? .automatic : .automatic
            highlight = entry.index(
                in: valid, selected: selectedIndex, select: select, highlightTouch: options.highlightOnTouch)
            if !open { typeahead.reset() }
        }
        .onChange(of: behavior.requestsFocus(active: visible, revealed: interactive), initial: true) { _, requested in
            focused = requested
        }
        .onChange(of: interactive) { _, enabled in
            if !enabled {
                sub = nil
                hoverTarget = nil
                corridor = nil
                deferred = nil
            }
        }
        .glassCursorMovement { point in
            guard point == nil else { return }
            if sub == nil, !select { highlight = nil }
            deferred = nil
        }
        .task(id: deferred) {
            guard let deferred else { return }
            do { try await Task.sleep(for: .seconds(max(0, options.submenuGrace))) } catch { return }
            guard interactive, self.deferred == deferred else { return }
            highlightRow(deferred.index, at: deferred.point)
        }
        .task(id: hoverTarget) {
            guard let target = hoverTarget, items.indices.contains(target), items[target].isSubmenu else { return }
            do { try await Task.sleep(for: .seconds(max(0, options.delay))) } catch { return }
            if interactive, highlight == target {
                withAnimation(still ? nil : GlassSpring.slide.animation) { sub = target }
            }
        }
        .onKeyPress(phases: [.down, .repeat], action: keyboard)
        .accessibilityElement(children: .contain)
    }
    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                row(i, items[i]).id(i)
            }
        }.frame(width: max(1, width - 12))
    }
    @ViewBuilder private func row(_ i: Int, _ item: GlassMenuItem) -> some View {
        let amount =
            still ? 1 : clamp((arrival - Double(i) * tuning.stretch.itemsGap) / max(0.01, tuning.stretch.itemsFade))
        Group {
            switch item {
            case .label(let title):
                GlassText(title, size: 12, weight: .medium, lineHeight: 16, alignment: .leading)
                    .foregroundStyle(ink.opacity(0.55)).padding(.top, 4)
                    .padding(.horizontal, 14).frame(maxWidth: .infinity, alignment: .leading)
            case .separator: Rectangle().fill(ink.opacity(0.15)).frame(height: 1).padding(.horizontal, 14)
            default:
                Button {
                    activate(i)
                } label: {
                    HStack(spacing: 10) {
                        rowLabel(item)
                        if activity.pending.contains(item.key) {
                            Spacer(minLength: 0)
                            ProgressView().controlSize(.small)
                        } else if activity.errors[item.key] != nil {
                            Spacer(minLength: 0)
                            Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
                        }
                    }.padding(.horizontal, 14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .background(
                            (highlight == i || sub == i ? highlightColor(item) : .clear),
                            in: RoundedRectangle(cornerRadius: 16, style: .circular))
                }
                .modifier(
                    MenuTrackingRow(id: paneID, state: options.pressDrag ? interaction : nil) {
                        if visible, !item.isSubmenu, item.selectable { activate(i) }
                    }
                )
                .foregroundStyle(ink).buttonStyle(MenuRowAppearance()).modifier(
                    MenuShortcut(hint: options.itemShortcuts ? item.shortcut : nil)
                ).disabled(!item.selectable || activity.pending.contains(item.key))
                .accessibilityValue(
                    activity.errors[item.key]
                        ?? (activity.pending.contains(item.key) ? options.pendingAnnouncement : "")
                )
                .opacity(item.selectable ? 1 : 0.4)
                .accessibilityLabel(item.name).accessibilityAddTraits(item.isChecked ? .isSelected : [])
                .glassCursorMovement { point in hover(i, at: point) }
            }
        }
        .frame(height: item.height).opacity(amount).offset(y: 8 * (1 - amount))
        .modifier(
            GlassPortalModifier(visible: !inSheet && interactive && sub == i, inline: false) { anchor, viewport in
                submenu(i, anchor: anchor, viewport: viewport)
            })
    }
    private func rowText(_ name: String) -> some View {
        GlassText(name, size: 15, weight: .medium, lineHeight: 22.5, alignment: .leading).lineLimit(1)
    }
    private func shortcutLabel(_ key: String) -> some View {
        GlassText(MenuKey(key)?.legend ?? key, size: 13, lineHeight: 19.5, tracking: 0.325)
            .opacity(0.5).lineLimit(1)
    }
    @ViewBuilder private func rowLabel(_ item: GlassMenuItem) -> some View {
        switch item {
        case .command(let cmd):
            Group {
                if let icon = cmd.icon { GlassIcon(icon, size: 16, strokeWidth: 1.5) }
                rowText(cmd.title)
            }.foregroundStyle(cmd.destructive ? danger : ink)
            if let key = cmd.shortcut {
                Spacer()
                shortcutLabel(key)
            }
        case .action(let name, let icon, let key, let destructive, _, _, _, _):
            Group {
                if let icon { GlassIcon(icon, size: 16, strokeWidth: 1.5) }
                rowText(name)
            }.foregroundStyle(destructive ? danger : ink)
            if let key {
                Spacer()
                shortcutLabel(key)
            }
        case .custom(_, _, let selected, let view, _, _):
            view.fontWeight(selected ? .semibold : .medium)
            if selected && !select {
                Spacer()
                GlassIcon("check", size: 16)
            }
        case .checkbox(let name, _, let key, _, _, _):
            rowText(name)
            Spacer(minLength: 4)
            if let key { shortcutLabel(key) }
            if item.isChecked { GlassIcon("check", size: 16, strokeWidth: 2.4) }
        case .radio(let name, _, _, _, _, _):
            rowText(name)
            Spacer(minLength: 4)
            if item.isChecked { Circle().fill(.primary).frame(width: 8, height: 8) }
        case .submenu(let name, let icon, _, _, _):
            if let icon { GlassIcon(icon, size: 16, strokeWidth: 1.5) }
            rowText(name)
            Spacer()
            GlassIcon("chevron-down", size: 16, strokeWidth: 2)
                .rotationEffect(.degrees(direction == .rightToLeft ? 90 : -90)).opacity(0.5)
        default: EmptyView()
        }
    }
    // Nested menus are siblings of the clipped pane. Anchor to the real row
    // after scrolling and flip or overlap near a window edge.
    @ViewBuilder private func submenu(_ i: Int, anchor: CGRect, viewport: CGRect) -> some View {
        if items.indices.contains(i), case .submenu(_, _, _, let style, let children) = items[i] {
            let layout = style.layout
            let space = layout.menuSpace(anchor: anchor, viewport: viewport)
            let childWidth = min(space.width, max(1, style.width ?? max(176, width)))
            let available = min(space.height, max(40, style.maxHeight ?? maxHeight))
            let child = MenuList(
                items: children, width: childWidth, maxHeight: available,
                activity: activity,
                back: {
                    self.sub = nil
                    focused = true
                }, interaction: interaction, close: close)
            // A submenu uses the clear card's own one-point transparent
            // border. Its first row is inset by a further six points.
            let size = CGSize(width: childWidth, height: min(child.height, available) + 2)
            let rect = layout.destination(anchor: anchor, size: size, viewport: viewport)
            let origin = UnitPoint(
                x: (rect.midX >= anchor.midX ? rect.minX : rect.maxX) / max(1, viewport.width),
                y: rect.minY / max(1, viewport.height))
            AnyView(
                GlassCard(
                    tint: style.tint, blur: style.blur, corners: .init(layout.radius),
                    optics: style.optics.forPane(tint: style.tint)
                ) {
                    child.environment(\.glassMenuSpace, CGSize(width: max(1, childWidth - 2), height: available))
                        .padding(1)
                }
            )
            .glassFont(size: 15, weight: .medium)
            .background {
                GeometryReader { g in
                    Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, frame in childFrame = frame }
                }
            }
            .glassCursorMovement { point in
                if point != nil {
                    corridor = nil
                    deferred = nil
                }
            }
            .position(x: rect.midX, y: rect.midY)
            .transition(style.transition(at: origin, still: still))
            .zIndex(5)
        }
    }
    private func hover(_ i: Int, at point: CGPoint?) {
        guard !inSheet else { return }
        guard let point else {
            if hoverTarget == i { hoverTarget = nil }
            if deferred?.index == i { deferred = nil }
            return
        }
        guard interactive, items.indices.contains(i), items[i].selectable else { return }
        if let sub, sub != i, options.submenuGrace > 0, let corridor {
            var path = corridor
            if path.contains(point, toward: childFrame) {
                self.corridor = path
                deferred = HoverDelay(index: i, point: point)
                return
            }
        }
        highlightRow(i, at: point)
    }
    private func highlightRow(_ i: Int, at point: CGPoint) {
        deferred = nil
        corridor = nil
        guard items.indices.contains(i), items[i].selectable else { return }
        highlight = i
        if sub != i { sub = nil }
        if items[i].isSubmenu {
            hoverTarget = i
            corridor = MenuCorridor(from: point)
        } else {
            hoverTarget = nil
        }
    }
    private func activate(_ i: Int) {
        guard items.indices.contains(i), items[i].selectable else { return }
        if items[i].isSubmenu {
            withAnimation(still ? nil : GlassSpring.slide.animation) { sub = i }
            return
        }
        activity.run(items[i], options: options, close: close)
    }
    private func keyboard(_ e: KeyPress) -> KeyPress.Result {
        deferred = nil
        corridor = nil
        hoverTarget = nil
        if e.key == .escape {
            if let back { back() } else { behavior.attempt(.escape, close: close) }
            return .handled
        }
        guard !valid.isEmpty else { return .ignored }
        switch e.key {
        case .downArrow: highlight = options.next(1, current: highlight, indices: valid)
        case .upArrow: highlight = options.next(-1, current: highlight, indices: valid)
        case .home, .pageUp: highlight = valid.first
        case .end, .pageDown: highlight = valid.last
        case .return, .space: if let highlight { activate(highlight) }
        case direction == .rightToLeft ? .leftArrow : .rightArrow:
            if let highlight, items[highlight].isSubmenu { activate(highlight) }
        case direction == .rightToLeft ? .rightArrow : .leftArrow: back?()
        default:
            guard !e.characters.isEmpty, e.modifiers.intersection([.control, .command, .option]).isEmpty else {
                return .ignored
            }
            if let match = typeahead.find(e.characters, labels: items.map(\.name), enabled: valid, current: highlight) {
                highlight = match
            }
        }
        return .handled
    }
}

@MainActor public struct GlassMenu<Trigger: View>: View {
    let items: [GlassMenuItem]
    let width: Double
    let layout: GlassPopupLayout
    let tempo: GlassTempo?
    @State private var activity = GlassMenuActivity()
    @State private var interaction = MenuInteraction()
    let trigger: (Binding<Bool>) -> Trigger
    let external: Binding<Bool>?
    @State private var local = false
    public init(
        items: [GlassMenuItem], isPresented: Binding<Bool>? = nil, width: Double = 176, side: GlassPopupSide = .bottom,
        align: GlassPopupAlignment = .start, sideOffset: Double = 8, alignOffset: Double = 0, tempo: GlassTempo? = nil,
        @ViewBuilder trigger: @escaping (Binding<Bool>) -> Trigger
    ) {
        self.items = items
        external = isPresented
        self.width = width
        self.tempo = tempo
        self.trigger = trigger
        self.layout = .init(opening: .grow, side: side, align: align, sideOffset: sideOffset, alignOffset: alignOffset)
    }
    public var body: some View {
        let open = external ?? $local
        GlassPopup(isPresented: open, layout: layout, tempo: tempo) {
            trigger(interaction.trigger(open)).modifier(MenuTriggerKeys(state: interaction, open: open))
        } content: {
            MenuList(items: items, width: width, activity: activity, interaction: interaction) {
                open.wrappedValue = false
            }
        }.listFocus().modifier(GlassMenuShortcuts(items: items, activity: activity, open: open))
    }
}
public extension GlassMenu where Trigger == GlassButton<AnyView> {
    init(
        _ title: String, systemImage: String? = nil, items: [GlassMenuItem], isPresented: Binding<Bool>? = nil,
        width: Double = 176,
        side: GlassPopupSide = .bottom, align: GlassPopupAlignment = .start, sideOffset: Double = 8,
        alignOffset: Double = 0, tempo: GlassTempo? = nil
    ) {
        self.init(
            items: items, isPresented: isPresented, width: width, side: side, align: align, sideOffset: sideOffset,
            alignOffset: alignOffset, tempo: tempo
        ) { open in
            GlassButton(title, systemImage: systemImage, size: .lg) { open.wrappedValue.toggle() }
        }
    }
}

@MainActor public struct GlassDropdownMenu<Trigger: View>: View {
    let items: [GlassMenuItem]
    let width: Double
    let layout: GlassPopupLayout
    let tempo: GlassTempo?
    @State private var activity = GlassMenuActivity()
    @State private var interaction = MenuInteraction()
    let trigger: (Binding<Bool>) -> Trigger
    let external: Binding<Bool>?
    @State private var local = false
    public init(
        items: [GlassMenuItem], isPresented: Binding<Bool>? = nil, width: Double = 176, over: GlassPopupOver? = nil,
        from: GlassPopupFrom = .top, side: GlassPopupSide = .bottom, align: GlassPopupAlignment = .center,
        sideOffset: Double = 12, alignOffset: Double = 0, tempo: GlassTempo? = nil,
        @ViewBuilder trigger: @escaping (Binding<Bool>) -> Trigger
    ) {
        self.items = items
        external = isPresented
        self.width = width
        self.tempo = tempo
        self.trigger = trigger
        layout = .init(
            opening: over == nil ? .stretch : .morph, from: from, side: side, align: align, over: over,
            sideOffset: sideOffset, alignOffset: alignOffset)
    }
    public var body: some View {
        let open = external ?? $local
        GlassPopup(isPresented: open, layout: layout, tempo: tempo) {
            trigger(interaction.trigger(open)).modifier(MenuTriggerKeys(state: interaction, open: open))
        } content: {
            MenuList(items: items, width: width, activity: activity, interaction: interaction) {
                open.wrappedValue = false
            }
        }.listFocus().modifier(GlassMenuShortcuts(items: items, activity: activity, open: open))
    }
}
public extension GlassDropdownMenu where Trigger == GlassButton<AnyView> {
    init(
        _ title: String, systemImage: String? = "chevron.down", items: [GlassMenuItem],
        isPresented: Binding<Bool>? = nil, width: Double = 176,
        over: GlassPopupOver? = nil, from: GlassPopupFrom = .top, side: GlassPopupSide = .bottom,
        align: GlassPopupAlignment = .center,
        sideOffset: Double = 12, alignOffset: Double = 0, tempo: GlassTempo? = nil
    ) {
        self.init(
            items: items, isPresented: isPresented, width: width, over: over, from: from, side: side, align: align,
            sideOffset: sideOffset, alignOffset: alignOffset, tempo: tempo
        ) { open in
            GlassButton(title, systemImage: systemImage) { open.wrappedValue.toggle() }
        }
    }
}
