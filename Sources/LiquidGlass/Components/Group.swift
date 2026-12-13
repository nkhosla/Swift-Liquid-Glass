import SwiftUI

private struct GroupStyle {
    var size: GlassSize = .md
    var axis: Axis = .horizontal
    var focus: FocusState<UUID?>.Binding?
    var open = false
    var itemHeight: Double { size.pick(28, 32, 40, 52) }
    var itemPadding: Double { size.pick(12, 14, 18, 22) }
}
private enum GroupStyleKey: EnvironmentKey { static var defaultValue: GroupStyle { GroupStyle() } }
private extension EnvironmentValues {
    var glassGroup: GroupStyle {
        get { self[GroupStyleKey.self] }
        set { self[GroupStyleKey.self] = newValue }
    }
}
private enum HasInnerGroup: PreferenceKey {
    static var defaultValue: Bool { false }
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}
private enum GroupItems: PreferenceKey {
    static var defaultValue: [UUID] { [] }
    static func reduce(value: inout [UUID], nextValue: () -> [UUID]) { value += nextValue() }
}

/// Keep the real control disabled in SwiftUI, including any shortcuts and
/// assistive actions. Its keyboard stop can stay in the group's traversal order.
private struct DisabledFocus: ViewModifier {
    let disabled: Bool
    @State private var id = UUID()
    @FocusState private var control: Bool
    @FocusState private var proxy: Bool
    @Environment(\.glassGroup) private var style
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassPortalActive) private var active
    @Environment(\.glassLabelOnly) private var labelOnly
    private struct Status: Equatable {
        var disabled, control, proxy: Bool
    }
    func body(content: Content) -> some View {
        let available = enabled && active && !labelOnly
        let inOrder = disabled && available
        let marker = Color.clear
            #if os(macOS)
        .contentShape(.focusEffect, Capsule())
            #endif
            .focusable(inOrder)
            .focused($proxy)
            .onKeyPress(keys: [.space, .return]) { _ in .handled }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        content.focused($control)
            .disabled(disabled)
            .overlay {
                if let binding = style.focus {
                    marker.focused(binding, equals: id)
                        .preference(key: GroupItems.self, value: inOrder ? [id] : [])
                } else {
                    marker
                }
            }
            .onChange(of: Status(disabled: disabled, control: control, proxy: proxy)) { old, new in
                guard old.disabled != new.disabled, available else { return }
                if new.disabled && old.control { proxy = true } else if !new.disabled && old.proxy { control = true }
            }
    }
}
public extension View {
    /// Disable a control and optionally preserve its keyboard stop, as for the
    /// Previous and Next buttons at the ends of an accordion. An enclosing
    /// disabled group still removes all of its items from keyboard navigation.
    @ViewBuilder func glassDisabled(_ disabled: Bool, focusableWhenDisabled: Bool = false) -> some View {
        if focusableWhenDisabled { modifier(DisabledFocus(disabled: disabled)) } else { self.disabled(disabled) }
    }
}

/// A single refracting body with independently focusable native buttons.
@MainActor public struct GlassButtonGroup<Content: View>: View {
    let orientation: Axis
    let size: GlassSize
    let material: GlassMaterial
    let tint: Double
    let loop: Bool
    let tempo: GlassTempo?
    let optics: GlassOptics
    let expanded: Bool
    let content: Content
    @Environment(\.glassPopupTrigger) private var popup
    @Environment(\.glassLabelOnly) private var labelOnly
    @State private var hasGroups = false
    private var anchorFill: Color? {
        if popup, case let .tinted(color) = material { return color }
        return nil
    }
    @Environment(\.glassGroup) private var parent
    @FocusState private var focus: UUID?
    @State private var items: [UUID] = []
    @Environment(\.glassTempo) private var inherited
    public init(
        orientation: Axis = .horizontal, size: GlassSize = .md, material: GlassMaterial = .tinted(.white),
        tint: Double = 0.6,
        loop: Bool = true, tempo: GlassTempo? = nil, optics: GlassOptics = .init(), expanded: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.orientation = orientation
        self.size = size
        self.material = material
        self.tint = tint
        self.loop = loop
        self.tempo = tempo
        self.optics = optics
        self.expanded = expanded
        self.content = content()
    }
    public var body: some View {
        let vertical = orientation == .vertical
        let spacing: Double = hasGroups ? 8 : 0
        let layout = vertical ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        let stacked = GlassOptics(shadowSoftness: 0.35, shadowOffset: 0.35)
        let row = layout { content }.fixedSize()
        let appearance = vertical ? stacked.applying(optics) : optics
        let layer = GlassLayer(
            material: anchorFill == nil ? material : .clear, tint: anchorFill == nil ? tint : 1,
            corners: vertical ? .init(size.height / 2) : .capsule,
            optics: anchorFill.map {
                GlassOptics(tintColor: $0, dark: .init(tint: 1, tintColor: $0)).applying(appearance)
            } ?? appearance)
        Group {
            if hasGroups {
                row
            } else {
                row.glassFont(size: size.font, weight: .semibold).lineLimit(1)
                    // The clear fallback reserves a one-point border even after
                    // the shader takes over its paint.
                    .padding((size == .sm ? 2 : 4) + (material == .clear ? 1 : 0))
                    .glassEffectLayer(layer)
                    .preference(key: PopupFill.self, value: anchorFill)
            }
        }
        .onPreferenceChange(HasInnerGroup.self) { hasGroups = $0 }
        .transformPreference(HasInnerGroup.self) { $0 = true }
        .environment(
            \.glassGroup,
            GroupStyle(size: size, axis: orientation, focus: labelOnly ? nil : (parent.focus ?? $focus), open: expanded)
        )
        .environment(\.glassTempo, tempo ?? inherited)
        .onPreferenceChange(GroupItems.self) { items = $0 }
        .onKeyPress(phases: [.down, .repeat]) { key in
            guard let current = focus, let i = items.firstIndex(of: current) else { return .ignored }
            let n: Int
            switch key.key {
            case .home: n = 0
            case .end: n = items.count - 1
            case vertical ? .downArrow : .rightArrow: n = i + 1
            case vertical ? .upArrow : .leftArrow: n = i - 1
            default: return .ignored
            }
            if loop || items.indices.contains(n) { focus = items[(n + items.count) % items.count] }
            return .handled
        }
        .accessibilityElement(children: .contain)
    }
}

private struct GroupItemStyle: ViewModifier {
    @Environment(\.glassGroup) private var style
    @Environment(\.isEnabled) private var enabled
    @State private var id = UUID()
    @ViewBuilder func body(content: Content) -> some View {
        Group {
            if let binding = style.focus { content.focused(binding, equals: id) } else { content }
        }
        .preference(key: GroupItems.self, value: enabled ? [id] : [])
        .opacity(enabled ? 1 : 0.4)
    }
}
public extension View {
    /// Insert an existing button, link or custom focusable item into a group.
    func glassButtonGroupItem() -> some View { buttonStyle(.plain).modifier(GroupItemStyle()) }
}

@MainActor public struct GlassButtonGroupItem<Label: View>: View {
    let label: Label
    let action: () -> Void
    let reveal: String?
    private var word: String?
    @Environment(\.glassTuning) private var tuning
    let horizontalPadding: Double?
    let role: ButtonRole?
    @Environment(\.glassGroup) private var style
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isFocused) private var focused
    @State private var hover = false
    @State private var touched = false
    @State private var activation = 0
    public init(
        reveal: String? = nil, role: ButtonRole? = nil, horizontalPadding: Double? = nil, action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.reveal = reveal
        self.horizontalPadding = horizontalPadding
        self.role = role
        self.action = action
        self.label = label()
    }
    public var body: some View {
        let open = style.open || hover || touched || focused
        Button(role: role) {
            activation += 1
            action()
        } label: {
            Group {
                if let reveal {
                    GlassReveal(shown: open, keep: true, gap: style.size.pick(6, 8, 8, 10)) {
                        GlassText(
                            reveal, size: style.size.font, weight: .semibold,
                            lineHeight: style.size.pick(19.5, 20, 22.5, 27))
                    } content: {
                        label
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(reveal)
                } else if let word {
                    GlassSwap(word, buttonSize: style.size)
                } else {
                    label
                }
            }.padding(.horizontal, horizontalPadding ?? (reveal == nil || open ? style.itemPadding : 0))
                .frame(minWidth: style.itemHeight, minHeight: style.itemHeight)
                .contentShape(Capsule())
        }
        .glassButtonGroupItem()
        .onHover { hover = $0 }
        .glassPointerChanges(.hover) { hover = $0.location != nil }
        .animation(still ? nil : tuning.reveal.animation, value: open)
        .task(id: activation) {
            guard activation > 0, reveal != nil else { return }
            touched = true
            do {
                try await Task.sleep(for: .seconds(max(0, tuning.reveal.touchHold)))
                touched = false
            } catch {}
        }
    }
}
public extension GlassButtonGroupItem where Label == Text {
    init(_ title: String, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(title) }
        word = title
    }
}
public struct GlassButtonGroupSeparator: View {
    @Environment(\.glassGroup) private var style
    public init() {}
    public var body: some View {
        Group {
            if style.axis == .vertical {
                Rectangle().frame(height: 1).padding(.horizontal, 10).padding(.vertical, 2)
            } else {
                Rectangle().frame(width: 1, height: style.itemHeight / 2).padding(.horizontal, 2)
            }
        }.opacity(0.2).accessibilityHidden(true)
    }
}
public struct GlassButtonGroupText<Label: View>: View {
    let label: Label
    @Environment(\.glassGroup) private var style
    public init(@ViewBuilder label: () -> Label) { self.label = label() }
    public var body: some View {
        label.fontWeight(.medium).opacity(0.7).padding(.horizontal, style.itemPadding).frame(
            minWidth: style.itemHeight, minHeight: style.itemHeight)
    }
}
public extension GlassButtonGroupText where Label == Text {
    init(_ text: String) { self.init { Text(text) } }
}
