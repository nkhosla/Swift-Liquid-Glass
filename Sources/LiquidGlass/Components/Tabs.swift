import SwiftUI
import Metal

private enum TabSizeKey: EnvironmentKey { static let defaultValue: GlassSize = .md }
private extension EnvironmentValues {
    var glassTabSize: GlassSize {
        get { self[TabSizeKey.self] }
        set { self[TabSizeKey.self] = newValue }
    }
}
private struct TabTitle: View {
    let text: String
    let image: String?
    @Environment(\.glassTabSize) private var size
    var body: some View {
        HStack(spacing: size.pick(6, 6, 8)) {
            if let image { GlassIcon(image, size: size.pick(14, 16, 16), strokeWidth: 1.5) }
            if !text.isEmpty {
                GlassText(text, size: size.pick(12, 13, 14), weight: .semibold, lineHeight: size.pick(16, 19.5, 20))
            }
        }
    }
}
public struct GlassTabOption<Value: Hashable>: Identifiable {
    public var id: Value { value }
    public var value: Value
    fileprivate var standard = false
    public var label: AnyView {
        didSet { standard = false }
    }
    public var accessibilityLabel: String
    public var disabled: Bool
    public init(
        _ value: Value, _ label: String, systemImage: String? = nil, accessibilityLabel: String? = nil,
        disabled: Bool = false
    ) {
        self.value = value
        self.accessibilityLabel = accessibilityLabel ?? label
        self.disabled = disabled
        self.label = AnyView(TabTitle(text: label, image: systemImage))
        standard = true
    }
    public init(_ value: Value, accessibilityLabel: String, disabled: Bool = false, @ViewBuilder label: () -> some View)
    {
        self.value = value
        self.accessibilityLabel = accessibilityLabel
        self.disabled = disabled
        self.label = AnyView(label())
    }
}

private struct LensRects: PreferenceKey {
    static var defaultValue: [AnyHashable: CGRect] { [:] }
    static func reduce(value: inout [AnyHashable: CGRect], nextValue: () -> [AnyHashable: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
private enum LensSpace: EnvironmentKey { static let defaultValue = UUID() }
extension EnvironmentValues {
    fileprivate var lensSpace: UUID {
        get { self[LensSpace.self] }
        set { self[LensSpace.self] = newValue }
    }
}
private struct UnavailableItems: PreferenceKey {
    static var defaultValue: Set<AnyHashable> { [] }
    static func reduce(value: inout Set<AnyHashable>, nextValue: () -> Set<AnyHashable>) {
        value.formUnion(nextValue())
    }
}
private struct LensItem: ViewModifier {
    var id: AnyHashable
    var disabled: Bool
    @Environment(\.lensSpace) var space
    @Environment(\.isEnabled) var enabled
    func body(content: Content) -> some View {
        content.background {
            GeometryReader { g in
                Color.clear.preference(key: LensRects.self, value: [id: g.frame(in: .named(space))])
                    .preference(key: UnavailableItems.self, value: disabled || !enabled ? [id] : [])
            }
        }
    }
}
public extension View {
    /// Marks one option. A disabled item still occupies space but can never be selected by a drag.
    func glassLensItem(_ value: some Hashable, disabled: Bool = false) -> some View {
        modifier(LensItem(id: AnyHashable(value), disabled: disabled))
    }
}

/// Keep a selection in a stack on the stack's axis. In a grid, the distance
/// across the axis carries four times the weight to favor the current row.
struct LensLayout {
    var boxes: [AnyHashable: CGRect]
    var orientation: Axis?
    var column: Bool {
        guard boxes.count > 1 else { return false }
        let rects = boxes.values
        return (rects.map(\.minX).max() ?? 0) < (rects.map(\.maxX).min() ?? 0)
            && (rects.map(\.midY).max() ?? 0) - (rects.map(\.midY).min() ?? 0) > 0.5
    }
    var vertical: Bool { orientation.map { $0 == .vertical } ?? column }
    func nearest(_ pt: CGPoint) -> (key: AnyHashable, value: CGRect)? {
        let vertical = self.vertical, inColumn = vertical && column
        func score(_ r: CGRect) -> Double {
            let x = abs(r.midX - pt.x), y = abs(r.midY - pt.y)
            return vertical ? y + (inColumn ? 0 : 4 * max(0, x - r.width / 2)) : x + 4 * y
        }
        return boxes.min { score($0.value) < score($1.value) }
    }
    func goal(at pt: CGPoint) -> CGRect? {
        guard var r = nearest(pt)?.value else { return nil }
        if vertical {
            let positions = boxes.values.map(\.midY)
            r.origin.y = clamp(pt.y, positions.min() ?? pt.y, positions.max() ?? pt.y) - r.height / 2
        } else {
            let positions = boxes.values.map(\.midX)
            r.origin.x = clamp(pt.x, positions.min() ?? pt.x, positions.max() ?? pt.x) - r.width / 2
        }
        return r
    }
}

struct TravelingState {
    var x, y, w, h: GlassSpringState
    var press = GlassSpringState(0), bud = GlassSpringState(1)
    var flash = 0.0
    var traveling = false
    init(_ box: CGRect) {
        x = .init(box.midX)
        y = .init(box.midY)
        w = .init(box.width)
        h = .init(box.height)
    }
    var box: CGRect { CGRect(x: x.x - w.x / 2, y: y.x - h.x / 2, width: w.x, height: h.x) }
    mutating func step(
        _ goal: CGRect, vertical: Bool, held: Bool, dragging: Bool, leaving: Bool = false, dt: Double,
        tuning: GlassTuning = .init()
    ) -> Bool {
        let spring: GlassSpring = dragging ? tuning.springs.drag : tuning.springs.slide
        let a = x.step(to: goal.midX, spring: spring, dt: dt), b = y.step(to: goal.midY, spring: spring, dt: dt)
        let c = w.step(to: goal.width, spring: spring, dt: dt), d = h.step(to: goal.height, spring: spring, dt: dt)
        let moving = !dragging && hypot(x.x - goal.midX, y.x - goal.midY) > (vertical ? goal.height : goal.width) * 0.06
        if traveling && !moving && !held && !leaving { flash = tuning.glow.wide.select }
        traveling = moving
        let open = held || moving || leaving
        let e = press.step(to: open ? 1 : 0, spring: tuning.springs.press, dt: dt)
        let f = bud.step(to: leaving ? 0 : 1, spring: tuning.springs.press, dt: dt)
        if leaving && bud.x < 0.02 { return false }
        flash *= exp(-tuning.glow.briefFade * dt)
        return a || b || c || d || e || f || flash > 0.002
    }
}

/// The standard tab labels do not change as the lens moves. Cache a single
/// snapshot for this instance of the label tree. Rebuilding the parent (for
/// selection, hover, fonts, theme or icons) gives the new tree its own cache.
@MainActor private final class LensLabels {
    private var size: CGSize = .zero
    private var canvas: CGSize = .zero
    private var scale: CGFloat = 0
    private var picture: MTLTexture?
    func texture(size: CGSize, frame: GlassFrame, draw: () -> MTLTexture?) -> MTLTexture? {
        if self.size == size, canvas == frame.pixels, scale == frame.scale, let picture { return picture }
        let result = draw()
        self.size = size
        canvas = frame.pixels
        scale = frame.scale
        picture = result
        return result
    }
}

@MainActor public struct GlassLens<Value: Hashable, Content: View>: View {
    @Binding var value: Value?
    @Environment(\.self) private var environment
    @State private var prepared = false
    private var labels: LensLabels?
    fileprivate func standardLabels(_ useCache: Bool) -> Self {
        var copy = self
        if useCache { copy.labels = LensLabels() }
        return copy
    }
    let orientation: Axis?
    let holdDelay: Double
    let disabled: Bool
    let highlight: Color?
    let radius: Double?
    let optics: GlassOptics
    let content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.displayScale) private var scale
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isEnabled) private var enabled
    @State private var space = UUID()
    @State private var boxes: [AnyHashable: CGRect] = [:]
    @State private var state: TravelingState?
    @State private var moving = false
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassViewport) private var viewport
    @State private var clock = GlassFrameClock()
    @State private var held = false
    @State private var drag: CGPoint?
    @State private var holdTask: Task<Void, Never>?
    @State private var didDrag = false
    @State private var graceTask: Task<Void, Never>?
    @State private var apart = false
    @State private var leaving = false
    @State private var unavailable = Set<AnyHashable>()
    @State private var keyboardTime = -1.0
    @GestureState private var touching = false
    public init(
        value: Binding<Value?>, orientation: Axis? = nil, disabled: Bool = false, highlight: Color? = nil,
        holdDelay: Double = 0.1,
        cornerRadius: Double? = nil, optics: GlassOptics = .init(), @ViewBuilder content: () -> Content
    ) {
        self._value = value
        self.orientation = orientation
        self.holdDelay = max(0, holdDelay)
        self.disabled = disabled
        self.highlight = highlight
        self.radius = cornerRadius
        self.optics = optics
        self.content = content()
    }
    private var layout: LensLayout { LensLayout(boxes: boxes, orientation: orientation) }
    private var vertical: Bool { layout.vertical }
    private var target: CGRect? { value.flatMap { boxes[AnyHashable($0)] } }
    private var fill: Color { highlight ?? (scheme == .dark ? Color(glassHex: 0x404040) : .white) }
    private var goal: CGRect? { drag.flatMap { layout.goal(at: $0) } ?? target }
    struct Target: Equatable {
        var rect: CGRect?
        var held, dragging, still, leaving: Bool
    }
    public var body: some View {
        content.environment(\.lensSpace, space)
            .background(alignment: .topLeading) {
                if let r = target {
                    RoundedRectangle(cornerRadius: radius ?? min(r.width, r.height) / 2, style: .circular).fill(fill)
                        .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                        .opacity(!moving || leaving ? 1 : 0)
                        .animation(
                            still || !(apart || leaving) ? nil : .easeOut(duration: 0.14), value: !moving || leaving)
                }
            }
            .overlay {
                GeometryReader { g in
                    if moving, let state {
                        traveling(state, size: g.size, origin: g.frame(in: .global).origin)
                    } else if labels != nil, !prepared, let target, !still, !disabled, enabled,
                        !environment.accessibilityReduceTransparency
                    {
                        // Mount the renderer and upload the initial labels at
                        // rest so a first press can move on its first frame.
                        Color.clear.task {
                            await Task.yield()
                            guard !Task.isCancelled, !prepared, !moving, g.size.width > 0, g.size.height > 0 else {
                                return
                            }
                            let initial = travelingFrame(TravelingState(target), size: g.size)
                            _ = texture(initial, g.size)
                            _ = GlassRenderer.shared?.pipeline(.surface)
                            prepared = true
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .coordinateSpace(name: space)
            .onPreferenceChange(LensRects.self) { boxes = $0 }
            .onPreferenceChange(UnavailableItems.self) { unavailable = $0 }
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { _ in
                keyboardTime = CACurrentMediaTime()
                return .ignored
            }
            .onChange(of: value) { _, _ in
                graceTask?.cancel()
                apart = false
                leaving = false
                if !held { drag = nil }
            }
            .simultaneousGesture(gesture, including: disabled || !enabled || still ? .subviews : .all)
            .onChange(of: touching) { _, v in if !v && (held || holdTask != nil) { release(cancelled: true) } }
            .onDisappear {
                holdTask?.cancel()
                graceTask?.cancel()
            }
            .task(
                id: Target(
                    rect: goal, held: held, dragging: drag != nil && held, still: still || disabled || !enabled,
                    leaving: leaving)
            ) {
                guard let goal else {
                    moving = false
                    state = nil
                    return
                }
                guard var s = state, !still, !disabled, enabled, CACurrentMediaTime() - keyboardTime > 0.12 else {
                    moving = false
                    state = TravelingState(goal)
                    return
                }
                if s.box == goal && !held && !moving { return }
                moving = true
                await animateFrames { age, step in
                    let more = s.step(
                        goal, vertical: vertical, held: held, dragging: drag != nil && held, leaving: leaving,
                        dt: clock.tick(age: age, step: step), tuning: tuning)
                    state = s
                    if !more && !held {
                        if leaving {
                            drag = nil
                            leaving = false
                            apart = false
                            state = target.map(TravelingState.init)
                        }
                        if !apart { moving = false }
                        clock.reset()
                    }
                    return more
                }
            }
    }
    private func beginDrag(at point: CGPoint) {
        guard let item = layout.nearest(point), let goal = layout.goal(at: point), let target else { return }
        if !moving, item.value != target, !unavailable.contains(item.key) {
            var lens = TravelingState(goal)
            lens.bud.x = 0
            lens.press.x = 1
            state = lens
            apart = true
        }
        held = true
        drag = point
    }
    private func release(cancelled: Bool) {
        holdTask?.cancel()
        holdTask = nil
        held = false
        didDrag = false
        if apart {
            // A regular button action can arrive after the gesture has ended.
            // Allow it to update the binding before retracting an unchosen lens.
            graceTask?.cancel()
            graceTask = Task { @MainActor in
                if !cancelled { try? await Task.sleep(for: .milliseconds(80)) }
                guard !Task.isCancelled, apart, !held else { return }
                leaving = true
            }
        } else {
            drag = nil
        }
    }
    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0).updating($touching) { _, v, _ in v = true }
            .onChanged { v in
                let distance = vertical ? abs(v.translation.height) : abs(v.translation.width)
                if !held && holdTask == nil {
                    graceTask?.cancel()
                    if apart || leaving {
                        apart = false
                        leaving = false
                        drag = nil
                        moving = false
                        if let target { state = TravelingState(target) }
                    }
                    guard let item = layout.nearest(v.startLocation), item.value.contains(v.startLocation) else {
                        return
                    }
                    if item.value == target || moving {
                        held = true
                    } else if !unavailable.contains(item.key) {
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(holdDelay))
                            guard !Task.isCancelled else { return }
                            beginDrag(at: v.location)
                        }
                    } else {
                        return
                    }
                }
                if didDrag || distance >= 4 {
                    holdTask?.cancel()
                    if !held { beginDrag(at: v.location) }
                    didDrag = true
                    drag = v.location
                }
            }
            .onEnded { v in
                if held, didDrag, let item = layout.nearest(v.location), !unavailable.contains(item.key),
                    let id = item.key.base as? Value
                {
                    value = id
                    if value == id {
                        apart = false
                        leaving = false
                    }
                }
                release(cancelled: false)
            }
    }
    private func travelingFrame(_ s: TravelingState, size: CGSize) -> GlassFrame {
        let p = clamp(s.press.x, -0.12, 1.15), pc = clamp(s.press.x)
        let bud = clamp(s.bud.x, 0.02, 1.15)
        let w = s.w.x * (1 + 0.12 * p) * bud, h = s.h.x * (1 + 0.35 * p) * bud
        let rect = CGRect(x: s.x.x - w / 2, y: s.y.x - h / 2, width: w, height: h)
        let pad = EdgeInsets(
            top: rect.minY + size.height * 0.3 + 6, leading: rect.minX + 16,
            bottom: size.height - rect.maxY + s.h.x * 1.1 + 8,
            trailing: size.width - rect.maxX + 16)
        return lens(rect, pad, s, pc, bud)
    }
    @ViewBuilder private func traveling(_ s: TravelingState, size: CGSize, origin: CGPoint) -> some View {
        let frame = travelingFrame(s, size: size)
        let rect = frame.box
        let pic = texture(frame, size)
        GlassRaster(frame: frame, custom: pic, front: pic, cursorOrigin: origin).position(x: rect.midX, y: rect.midY)
    }
    private func lens(
        _ r: CGRect, _ pad: EdgeInsets, _ state: TravelingState, _ pc: Double, _ bud: Double
    ) -> GlassFrame {
        let dark = scheme == .dark
        let o = GlassOptics(
            tintColor: fill, clearBlur: mix(4, 0.35, pc), clearBlurEdge: mix(4, 2.2, pc), dispersion: 0.12 * pc,
            magnify: 0.12 * pc
        ).applying(optics)
        var f = GlassFrame(
            box: r, scale: min(2, scale), dark: dark,
            surface: surface ?? (dark ? Color(glassHex: 0x282828) : Color(glassHex: 0xe0e0e2)),
            corners: GlassCorners(radius ?? 999), tint: 1 - pc, optics: o, restHeight: state.h.x * bud)
        if f.optics.bendMode == .radial { f.viewport = viewport }
        f.tuning = tuning
        f.designHeight = 80
        f.pad = pad
        f.flash = state.flash
        f.overrides = .init(
            bevel: mix(33.6, 55.8, pc), refraction: mix(6, 37, pc) * 0.9 * mix(0.06, 1, pc),
            strength: pc, shadow: 0.12 * mix(0.55, 1, pc), shadowSoftness: 30.6 * mix(0.6, 1, pc),
            shadowOffset: 19.8 * mix(0.5, 1, pc), edgeClear: 0)
        return f
    }
    private func texture(_ frame: GlassFrame, _ size: CGSize) -> MTLTexture? {
        guard !environment.accessibilityReduceTransparency else { return nil }
        if let labels {
            return labels.texture(size: size, frame: frame) { drawLabels(frame, size) }
        }
        return drawLabels(frame, size)
    }
    private func drawLabels(_ frame: GlassFrame, _ size: CGSize) -> MTLTexture? {
        let image = ImageRenderer(
            content: content.frame(width: size.width, height: size.height)
                .frame(width: frame.canvas.width, height: frame.canvas.height, alignment: .topLeading)
                .offset(x: -frame.canvas.minX, y: -frame.canvas.minY)
                .environment(\.self, environment).environment(\.glassPortalActive, false))
        image.scale = frame.scale
        guard let cg = image.cgImage else { return nil }
        return GlassRenderer.shared?.texture(cg)
    }
}

@MainActor public struct GlassTabs<Value: Hashable>: View {
    @Binding var value: Value?
    @Environment(\.self) private var environment
    let options: [GlassTabOption<Value>]
    @State private var hover: Value?
    let label: String
    let name, form: String?
    let size: GlassSize
    let orientation: Axis
    let highlight: Color?
    let backgroundColor: Color?
    let radius: Double?
    let optics: GlassOptics
    public init(
        options: [GlassTabOption<Value>], value: Binding<Value?>, label: String, name: String? = nil,
        form: String? = nil, orientation: Axis = .horizontal,
        size: GlassSize = .md, highlight: Color? = nil, background: Color? = nil, cornerRadius: Double? = nil,
        optics: GlassOptics = .init()
    ) {
        self.name = name
        self.form = form
        self.options = options
        self._value = value
        self.label = label
        self.orientation = orientation
        self.size = size
        self.highlight = highlight
        self.backgroundColor = background
        self.radius = cornerRadius
        self.optics = optics
    }
    public init(
        options: [GlassTabOption<Value>], value: Binding<Value>, label: String, name: String? = nil,
        form: String? = nil, orientation: Axis = .horizontal,
        size: GlassSize = .md, highlight: Color? = nil, background: Color? = nil, cornerRadius: Double? = nil,
        optics: GlassOptics = .init()
    ) {
        self.init(
            options: options,
            value: Binding<Value?>(get: { value.wrappedValue }, set: { if let v = $0 { value.wrappedValue = v } }),
            label: label, name: name, form: form,
            orientation: orientation, size: size, highlight: highlight, background: background,
            cornerRadius: cornerRadius, optics: optics)
    }
    private func hoverItem(_ option: GlassTabOption<Value>, over: Bool) {
        guard !option.disabled else { return }
        if over { hover = option.value } else if hover == option.value { hover = nil }
    }
    private var vertical: Bool { orientation == .vertical }
    public var body: some View {
        // Invalidate cached labels when the inherited environment changes.
        let scheme = environment.colorScheme
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
        GlassLens(value: $value, orientation: orientation, highlight: highlight, cornerRadius: radius, optics: optics) {
            layout {
                ForEach(options) { option in
                    Button {
                        value = option.value
                    } label: {
                        option.label.environment(\.glassTabSize, size).glassFont(
                            size: size.pick(12, 13, 14), weight: .semibold
                        )
                        .foregroundStyle(
                            value == option.value || hover == option.value
                                ? Color(glassHex: scheme == .dark ? 0xffffff : 0x171717)
                                : Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x737373)
                        )
                        .animation(.easeInOut(duration: 0.2), value: hover)
                        .padding(.horizontal, size.pick(12, 14, 16)).frame(height: size.pick(28, 32, 40))
                        .frame(maxWidth: vertical ? .infinity : nil).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(option.disabled)
                        .accessibilityLabel(option.accessibilityLabel)
                        .accessibilityAddTraits(value == option.value ? .isSelected : [])
                        .glassLensItem(option.value, disabled: option.disabled)
                        .onHover { over in hoverItem(option, over: over) }
                        .glassPointerChanges(.hover) { event in hoverItem(option, over: event.location != nil) }
                }
            }.fixedSize()
        }
        .standardLabels(options.allSatisfy(\.standard))
        .padding(4)
        .background(
            backgroundColor ?? (scheme == .dark ? .white.opacity(0.08) : .black.opacity(0.05)),
            in: RoundedRectangle(
                cornerRadius: radius.map { $0 + 4 } ?? (vertical ? size.pick(18, 20, 24) : 999), style: .circular)
        )
        .accessibilityElement(children: .contain).accessibilityLabel(label)
        .glassFormField(name, value: value.map { String(describing: $0) }, form: form)
        .onKeyPress(keys: vertical ? [.upArrow, .downArrow] : [.leftArrow, .rightArrow]) { key in
            let active = options.filter { !$0.disabled }
            guard !active.isEmpty else { return .ignored }
            let dir = key.key == .leftArrow || key.key == .upArrow ? -1 : 1
            let i = active.firstIndex { $0.value == value } ?? 0
            value = active[(i + dir + active.count) % active.count].value
            return .handled
        }
    }
}
