import SwiftUI

public enum GlassAccordionVariant: Sendable { case pills, tiles }
@MainActor @Observable public final class GlassAccordionController {
    public var value: Set<String>
    public var multiple: Bool
    public var collapsible: Bool
    public init(_ value: Set<String> = [], multiple: Bool = false, collapsible: Bool = true) {
        self.value = value
        self.multiple = multiple
        self.collapsible = collapsible
    }
    public func open(_ id: String) { if multiple { value.insert(id) } else { value = [id] } }
    public func toggle(_ id: String) {
        if !value.contains(id) { open(id) } else if collapsible || value.count > 1 { value.remove(id) }
    }
    public func close() { if collapsible { value = [] } }
}
@MainActor public func createAccordionController(
    _ value: Set<String> = [], multiple: Bool = false, collapsible: Bool = true
) -> GlassAccordionController {
    .init(value, multiple: multiple, collapsible: collapsible)
}
private struct AccordionEntry: Equatable {
    let id: String, enabled: Bool
}
private struct AccordionEntries: PreferenceKey {
    static var defaultValue: [AccordionEntry] { [] }
    static func reduce(value: inout [AccordionEntry], nextValue: () -> [AccordionEntry]) { value += nextValue() }
}
private struct AccordionContext {
    var variant: GlassAccordionVariant = .pills
    var bounce = true, quick = false
    var tint = 0.6, blur = 10.25, optics = GlassOptics()
    var value = Set<String>()
    var order = [AccordionEntry]()
    var focus: FocusState<String?>.Binding?
    var toggle: (String) -> Void = { _ in }
    var step: (Int) -> Void = { _ in }
    var active: String? { order.first { value.contains($0.id) }?.id }
    var enabled: [String] { order.filter(\.enabled).map(\.id) }
    func neighbor(_ step: Int) -> String? {
        guard let active, let index = enabled.firstIndex(of: active), enabled.indices.contains(index + step) else {
            return nil
        }
        return enabled[index + step]
    }
    func tileEdges(_ id: String) -> (Bool, Bool, Bool) {
        guard let i = order.firstIndex(where: { $0.id == id }) else { return (true, true, false) }
        let first = i == 0, last = i == order.count - 1
        let before = first || value.contains(order[i - 1].id)
        let after = last || value.contains(order[i + 1].id)
        return (before || value.contains(id), after || value.contains(id), !before && !value.contains(id))
    }
}
private enum AccordionKey: EnvironmentKey { static var defaultValue: AccordionContext { AccordionContext() } }
private extension EnvironmentValues {
    var glassAccordion: AccordionContext {
        get { self[AccordionKey.self] }
        set { self[AccordionKey.self] = newValue }
    }
}

@MainActor public struct GlassAccordion<Content: View>: View {
    let variant: GlassAccordionVariant, bounce: Bool, tempo: GlassTempo?, tint: Double, blur: Double,
        optics: GlassOptics
    let multiple: Bool, collapsible: Bool, content: Content
    let external: Binding<Set<String>>?
    let controller: GlassAccordionController?
    @State private var internalValue: Set<String>
    @State private var order = [AccordionEntry]()
    @FocusState private var focus: String?
    @Environment(\.glassTempo) private var inherited
    public init(
        variant: GlassAccordionVariant = .pills, value: Binding<Set<String>>? = nil, defaultValue: Set<String> = [],
        controller: GlassAccordionController? = nil, multiple: Bool = false, collapsible: Bool = true,
        bounce: Bool = true,
        tempo: GlassTempo? = nil, tint: Double = 0.6, blur: Double = 10.25, optics: GlassOptics = .init(),
        @ViewBuilder content: () -> Content
    ) {
        self.variant = variant
        self.external = value
        self._internalValue = State(initialValue: defaultValue)
        self.controller = controller
        self.multiple = multiple
        self.collapsible = collapsible
        self.bounce = bounce
        self.tempo = tempo
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.content = content()
    }
    private var values: Binding<Set<String>> {
        if let controller { return Binding(get: { controller.value }, set: { controller.value = $0 }) }
        return external ?? $internalValue
    }
    private func toggle(_ id: String) {
        if let controller {
            controller.toggle(id)
        } else if values.wrappedValue.contains(id) {
            if collapsible || values.wrappedValue.count > 1 { values.wrappedValue.remove(id) }
        } else if multiple {
            values.wrappedValue.insert(id)
        } else {
            values.wrappedValue = [id]
        }
    }
    private func step(_ offset: Int) {
        let ctx = context
        guard let id = ctx.active else { return }
        if offset == 0 {
            if controller?.collapsible ?? collapsible {
                values.wrappedValue = []
                focus = id
            }
        } else if let next = ctx.neighbor(offset) {
            values.wrappedValue = [next]
            focus = next
        }
    }
    private var context: AccordionContext {
        .init(
            variant: variant, bounce: bounce, quick: (tempo ?? inherited ?? GlassDefaults.shared.tempo) == .quick,
            tint: tint, blur: blur,
            optics: optics, value: values.wrappedValue, order: order, focus: $focus, toggle: toggle, step: step)
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: variant == .tiles ? 0 : 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onPreferenceChange(AccordionEntries.self) { order = $0 }
            .environment(\.glassAccordion, context)
            .environment(\.glassTempo, tempo ?? inherited)
            .onKeyPress(phases: [.down, .repeat]) { key in
                let ids = context.enabled
                guard let focus, let i = ids.firstIndex(of: focus) else { return .ignored }
                switch key.key {
                case .home: self.focus = ids.first
                case .end: self.focus = ids.last
                case .upArrow: self.focus = ids[(i + ids.count - 1) % ids.count]
                case .downArrow: self.focus = ids[(i + 1) % ids.count]
                case .escape: step(0)
                default: return .ignored
                }
                return .handled
            }
    }
}

public struct GlassAccordionList<Content: View>: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DisclosureLayout: Layout {
    var progress: Double
    let tile: Bool
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    struct Sizes { var label: CGSize, body: CGSize }
    func makeCache(subviews: Subviews) -> Sizes { .init(label: .zero, body: .zero) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let width = max(1, proposal.width ?? 400)
        let bodyWidth = tile ? width : min(400, width)
        let labelSize = subviews[0].sizeThatFits(.init(width: width, height: nil))
        let ideal = subviews[1].sizeThatFits(.unspecified).width
        // CSS w-max caps the ideal width. A wrapped line may be shorter
        // than that cap without shrinking the card around the line.
        let offered = tile ? width : min(bodyWidth, ideal)
        var answer = subviews[1].sizeThatFits(.init(width: offered, height: nil))
        answer.width = offered
        cache = Sizes(label: labelSize, body: answer)
        if tile { return CGSize(width: width, height: max(1, labelSize.height + progress * answer.height)) }
        return CGSize(
            width: mix(min(width, labelSize.width), min(bodyWidth, answer.width), progress),
            height: mix(labelSize.height, answer.height, progress))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Sizes) {
        guard subviews.count == 2 else { return }
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: .init(cache.label))
        subviews[1].place(
            at: CGPoint(x: bounds.minX, y: bounds.minY + (tile ? cache.label.height : 0)), anchor: .topLeading,
            proposal: .init(cache.body))
    }
}
private struct TileBackdrop: View, Animatable {
    nonisolated var top: Double, bottom: Double
    let options: AccordionContext
    nonisolated var animatableData: AnimatablePair<Double, Double> {
        get { .init(top, bottom) }
        set {
            top = newValue.first
            bottom = newValue.second
        }
    }
    var body: some View {
        let c = GlassCorners(
            topLeft: max(0, top), topRight: max(0, top), bottomRight: max(0, bottom), bottomLeft: max(0, bottom))
        GlassLayer(
            tint: options.tint, blur: options.blur, corners: c, swell: false,
            optics: options.optics.forPane(tint: options.tint))
    }
}

@MainActor public struct GlassAccordionItem<Label: View, Content: View>: View {
    let value: String, label: Label, content: Content
    private var title: String?
    private let showsDisclosureIcon: Bool
    @Environment(\.glassAccordion) private var ctx
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassReducedMotion) private var still
    @State private var hover = false
    public init(
        _ value: String, showsDisclosureIcon: Bool = true, @ViewBuilder trigger: () -> Label,
        @ViewBuilder content: () -> Content
    ) {
        self.value = value
        self.label = trigger()
        self.content = content()
        self.showsDisclosureIcon = showsDisclosureIcon
    }
    private var open: Bool { ctx.value.contains(value) }
    private var tile: Bool { ctx.variant == .tiles }
    private var morph: Animation? {
        if still { return nil }
        if tile {
            return .interpolatingSpring(
                mass: 1, stiffness: ctx.quick ? 545 : 300,
                damping: ctx.quick ? (ctx.bounce ? 35 : 47) : (ctx.bounce ? 20 : 35), initialVelocity: 0)
        }
        return .timingCurve(0.645, 0.045, 0.355, 1, duration: ctx.quick ? (open ? 0.3 : 0.25) : 0.45)
    }
    private var heading: some View {
        Button {
            ctx.toggle(value)
        } label: {
            if tile {
                HStack(alignment: .top, spacing: 16) {
                    Group {
                        if let title {
                            GlassText(title, size: 16, weight: .semibold, lineHeight: 24, alignment: .leading)
                                .overlay(alignment: .bottom) {
                                    if hover, enabled { Rectangle().frame(height: 1).offset(y: -2) }
                                }
                        } else {
                            label.underline(hover)
                        }
                    }.frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                    if showsDisclosureIcon {
                        GlassIcon("chevron-down", size: 16, strokeWidth: 2)
                            .frame(width: 16, height: 24).opacity(0.6).rotationEffect(.degrees(open ? 180 : 0))
                            .accessibilityHidden(true)
                    }
                }.glassFont(size: 16, weight: .semibold).padding(.vertical, 11).padding(.horizontal, 25).contentShape(
                    Rectangle())
            } else {
                HStack(spacing: 12) {
                    if showsDisclosureIcon {
                        GlassIcon("plus-circle", size: 28, strokeWidth: 1.5).accessibilityHidden(true)
                    }
                    if let title { GlassText(title, size: 16, weight: .medium, lineHeight: 24) } else { label }
                }.glassFont(size: 16, weight: .medium).lineLimit(1).frame(height: 56)
                    .padding(.leading, 14).padding(.trailing, 32).contentShape(Capsule())
            }
        }.buttonStyle(.plain).multilineTextAlignment(.leading)
            .onHover { hover = $0 }
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            .opacity(!tile && open ? 0 : enabled ? 1 : 0.4)
            .scaleEffect(!tile && open && !still ? 0.9 : 1, anchor: .leading)
            .animation(
                still || tile
                    ? nil : .easeOut(duration: open || ctx.quick ? 0.15 : 0.3).delay(open ? 0 : ctx.quick ? 0.15 : 0.2),
                value: open
            )
            .allowsHitTesting(tile || !open).accessibilityHidden(!tile && open)
    }
    private var panel: some View {
        let time = tile ? 0.3 : ctx.quick ? (open ? 0.2 : 0.12) : (open ? 0.4 : 0.15)
        let delay = tile || !open ? 0.0 : ctx.quick ? 0.1 : 0.15
        return VStack(alignment: .leading, spacing: 12) { content }
            .glassFont(size: 16).lineSpacing(tile ? 6 : 3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, tile ? 25 : 28)
            .padding(.top, tile ? -1 : 28).padding(.bottom, tile ? 11 : 28)
            .opacity(open ? (tile ? 0.7 : 1) : 0)
            .offset(y: tile || open || still ? 0 : 16)
            .blur(radius: tile && !open && !still ? 2 : 0)
            .animation(still ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: time).delay(delay), value: open)
            .accessibilityHidden(!open).allowsHitTesting(open)
    }
    public var body: some View {
        let (top, bottom, overlap) = ctx.tileEdges(value)
        let r: Double = tile ? 18 : 28
        DisclosureLayout(progress: open ? 1 : 0, tile: tile) {
            heading
            panel
        }.clipped()
            .background { TileBackdrop(top: !tile || top ? r : 0, bottom: !tile || bottom ? r : 0, options: ctx) }
            .padding(.top, tile ? (open ? 10 : overlap ? -1 : 0) : 0)
            .padding(.bottom, tile && open ? 10 : 0)
            .animation(morph, value: ctx.value)
            .preference(key: AccordionEntries.self, value: [.init(id: value, enabled: enabled)])
            .modifier(ItemFocus(binding: ctx.focus, value: value))
            .accessibilityAction(.escape) { ctx.step(0) }
    }
    private struct ItemFocus: ViewModifier {
        let binding: FocusState<String?>.Binding?, value: String
        @ViewBuilder func body(content: Self.Content) -> some View {
            if let binding { content.focused(binding, equals: value) } else { content }
        }
    }
}
public extension GlassAccordionItem where Label == Text {
    init(_ value: String, title: String, showsDisclosureIcon: Bool = true, @ViewBuilder content: () -> Content) {
        self.init(value, showsDisclosureIcon: showsDisclosureIcon, trigger: { Text(title) }, content: content)
        self.title = title
    }
}

@MainActor public struct GlassAccordionControl: View {
    public enum Direction: Int { case previous = -1, close = 0, next = 1 }
    let direction: Direction
    let size: Double
    let material: GlassMaterial
    let tint: Double
    let label: AnyView?
    let onPress: () -> Void
    let pull: Bool
    let optics: GlassOptics
    let corners: GlassCorners
    let tempo: GlassTempo?
    @Environment(\.glassTempo) private var inherited
    @Environment(\.glassAccordion) private var ctx
    @Environment(\.glassReducedMotion) private var still
    public init(
        _ direction: Direction, size: Double = 36, material: GlassMaterial = .clear, tint: Double = 0.6,
        pull: Bool = false, corners: GlassCorners = .capsule, tempo: GlassTempo? = nil, optics: GlassOptics = .init(),
        label: AnyView? = nil, onPress: @escaping () -> Void = {}
    ) {
        self.pull = pull
        self.optics = optics
        self.corners = corners
        self.tempo = tempo
        self.direction = direction
        self.size = size
        self.material = material
        self.tint = tint
        self.label = label
        self.onPress = onPress
    }
    public var body: some View {
        let shown = ctx.active != nil
        Button {
            ctx.step(direction.rawValue)
            onPress()
        } label: {
            Group {
                if let label {
                    label
                } else {
                    GlassIcon(direction == .close ? "close" : "chevron-down", size: 20, strokeWidth: 2.5)
                        .rotationEffect(.degrees(direction == .previous ? 180 : 0))
                }
            }.frame(width: size, height: size)
        }.buttonStyle(
            GlassButtonStyle(
                material: material, tint: tint, corners: corners, pull: pull, optics: optics, padding: false)
        )
        .environment(\.glassTempo, tempo ?? inherited)
        .accessibilityLabel(direction == .close ? "Close" : direction == .next ? "Next" : "Previous")
        .glassDisabled(direction != .close && ctx.neighbor(direction.rawValue) == nil, focusableWhenDisabled: true)
        .disabled(!shown)
        .opacity(shown ? 1 : 0).scaleEffect(shown || still ? 1 : 0.9)
        .animation(still ? nil : .easeOut(duration: shown ? 0.25 : 0.15), value: shown)
        .accessibilityHidden(!shown)
    }
}
@MainActor public func GlassAccordionPrevious() -> GlassAccordionControl { .init(.previous) }
@MainActor public func GlassAccordionNext() -> GlassAccordionControl { .init(.next) }
@MainActor public func GlassAccordionClose() -> GlassAccordionControl { .init(.close) }
