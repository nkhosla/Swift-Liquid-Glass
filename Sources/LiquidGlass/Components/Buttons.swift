import SwiftUI

public enum GlassIconPosition: Sendable { case start, end }

/// A keyed symbol or view enters as a unit. The text-only initializer uses
/// a separate reveal for each character, preserving a single accessible label.
@MainActor public struct GlassSwap<Key: Hashable, Content: View>: View {
    private let key: Key
    private let content: Content
    private let text: String?
    @State private var initial: Key?
    @Environment(\.glassTempo) private var tempo
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTuning) private var tuning
    public init(_ key: Key, @ViewBuilder content: () -> Content) {
        self.key = key
        self.content = content()
        text = nil
        _initial = State(initialValue: .some(key))
    }
    public var body: some View {
        let quick = (tempo ?? GlassDefaults.shared.tempo) == .quick
        let changed = initial != .some(key)
        Group {
            if changed, let text {
                GlassLetters(text, quick: quick)
            } else if changed {
                SwapEntrance(content: content, style: tuning.swap, quick: quick, still: still)
            } else {
                content
            }
        }.id(key).onChange(of: key) { _, _ in initial = nil }
    }
}
public extension GlassSwap where Key == String, Content == Text {
    init(_ text: String) {
        key = text
        content = Text(text)
        self.text = text
        _initial = State(initialValue: .some(text))
    }
}

extension GlassSwap where Key == String, Content == GlassText {
    init(_ text: String, buttonSize size: GlassSize) {
        key = text
        self.text = text
        content = GlassText(text, size: size.font, weight: .semibold, lineHeight: size.pick(19.5, 20, 22.5, 27))
        _initial = State(initialValue: .some(text))
    }
}

private struct SwapEntrance<Content: View>: View {
    let content: Content
    let style: GlassSwapStyle
    let quick, still: Bool
    @State private var shown = false
    var body: some View {
        content.opacity(shown ? 1 : 0)
            .offset(y: shown || still ? 0 : style.distance)
            .blur(radius: shown || still ? 0 : max(0, style.blur))
            .animation(style.animation(quick: quick, still: still), value: shown)
            .onAppear { shown = true }
    }
}

/// Measures both views, then clips the word at the moving trailing edge.
/// Keeping both children mounted also preserves accessibility and layout
/// when the text changes under a collapsed icon.
private struct RevealLayout: Layout {
    var amount: Double
    let keep: Bool
    let gap: Double
    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let mark = subviews[0].sizeThatFits(.unspecified)
        let word = subviews[1].sizeThatFits(.unspecified)
        let width = keep ? mark.width + gap + word.width : word.width
        return CGSize(width: max(0, mix(mark.width, width, amount)), height: max(mark.height, word.height))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let offset = keep ? subviews[0].sizeThatFits(.unspecified).width + gap : 0
        subviews[0].place(at: .init(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
        subviews[1].place(at: .init(x: bounds.minX + offset, y: bounds.midY), anchor: .leading, proposal: .unspecified)
    }
}

@MainActor public struct GlassReveal<Content: View>: View {
    private let word: AnyView
    private let shown, keep: Bool
    private let gap: Double
    private let content: Content
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTuning) private var tuning
    public init(_ word: String, shown: Bool, keep: Bool = false, gap: Double = 7, @ViewBuilder content: () -> Content) {
        self.init(shown: shown, keep: keep, gap: gap, word: { Text(word) }, content: content)
    }
    public init<Word: View>(
        shown: Bool, keep: Bool = false, gap: Double = 7,
        @ViewBuilder word: () -> Word, @ViewBuilder content: () -> Content
    ) {
        self.word = AnyView(word())
        self.shown = shown
        self.keep = keep
        self.gap = gap
        self.content = content()
    }
    public var body: some View {
        RevealLayout(amount: shown ? 1 : 0, keep: keep, gap: gap) {
            ZStack { content }.fixedSize()
                .opacity(shown && !keep ? 0 : 1)
                .allowsHitTesting(!shown || keep)
                .accessibilityHidden(shown && !keep)
            ZStack { word }.fixedSize()
                .opacity(shown ? 1 : 0)
                .allowsHitTesting(shown)
                .accessibilityHidden(!shown)
        }
        .clipped()
        .animation(still ? nil : tuning.reveal.animation, value: shown)
    }
}
public extension GlassReveal where Content == EmptyView {
    init(_ word: String, shown: Bool) { self.init(word, shown: shown, content: { EmptyView() }) }
}

struct GlassLetters: View {
    let word: String
    var quick = true
    var delay: TimeInterval
    @State private var shown = false
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTuning) private var tuning
    init(_ word: String, quick: Bool = true, delay: TimeInterval = 0) {
        self.word = word
        self.quick = quick
        self.delay = delay
    }
    var body: some View {
        let style = tuning.swap
        HStack(spacing: 0) {
            ForEach(Array(word.enumerated()), id: \.offset) { i, c in
                Text(String(c)).fixedSize().opacity(shown ? 1 : 0)
                    .blur(radius: shown || still ? 0 : max(0, style.letterBlur))
                    .brightness(shown || still ? 0 : -style.letterDarkness)
                    .animation(
                        style.animation(quick: quick, letters: true, still: still)
                            .delay(still ? 0 : max(0, delay + Double(i) * style.stagger)), value: shown)
            }
        }
        .padding(2 * max(0, style.letterBlur)).drawingGroup().padding(-2 * max(0, style.letterBlur))
        .accessibilityElement(children: .ignore).accessibilityLabel(word).onAppear { shown = true }
    }
}
@MainActor public struct GlassButtonStyle: ButtonStyle {
    let material: GlassMaterial
    let size: GlassSize
    let tint: Double
    let corners: GlassCorners
    let pull: Bool
    let optics: GlassOptics
    let iconOnly: Bool
    let padding: Bool
    var droplet: GlassDroplet = .none
    var pulse: Int = 0
    var hold: Double = 0.2
    var busy = false
    public init(
        material: GlassMaterial = .clear, size: GlassSize = .md, tint: Double = 0.6, corners: GlassCorners = .capsule,
        pull: Bool = true, optics: GlassOptics = .init(), iconOnly: Bool = false, padding: Bool = true
    ) {
        self.material = material
        self.size = size
        self.tint = tint
        self.corners = corners
        self.pull = pull
        self.optics = optics
        self.iconOnly = iconOnly
        self.padding = padding
    }
    public func makeBody(configuration: Configuration) -> some View {
        GlassButtonFace(style: self, pressed: configuration.isPressed, label: configuration.label)
    }
}

@MainActor struct GlassButtonFace<Label: View>: View {
    let style: GlassButtonStyle
    let pressed: Bool
    let label: Label
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @State private var hover: CGPoint?
    @GestureState private var drag: DragGesture.Value?
    @State private var pointerDown: CGPoint?
    private var down: Bool { enabled && (pressed || pointerDown != nil || drag != nil) && !style.busy }
    var body: some View {
        let s = style.size
        // Clear buttons reserve a one-point border inside the fixed height.
        let edge = style.material == .clear ? 1.0 : 0.0
        let text =
            label
            .glassFont(size: s.font, weight: .semibold).lineLimit(1)
            .padding(.horizontal, style.padding && !style.iconOnly ? s.height / 2 + edge : 0)
            .frame(width: style.iconOnly ? s.height : nil, height: style.padding ? s.height : nil)
        let layer = GlassLayer(
            material: style.material, droplet: style.droplet, tint: style.tint, corners: style.corners,
            pulse: style.pulse, pulseHold: style.pulse > 0 ? style.hold : nil, pull: style.pull, optics: style.optics,
            pressed: down, hovered: hover != nil, pointer: drag?.startLocation ?? pointerDown ?? hover,
            translation: drag?.translation ?? .zero)
        AnimatedGlass(layer: layer, content: text)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let pt): hover = pt
                case .ended: hover = nil
                }
            }
            .glassPointerChanges(menuTrigger: !style.busy) { pointer in
                hover = pointer.location
                pointerDown = pointer.press
            }
            .simultaneousGesture(DragGesture(minimumDistance: 5).updating($drag) { value, state, _ in state = value })
            .opacity(enabled || style.busy ? 1 : 0.4)
    }
}

/// Native Button semantics, including keyboard activation, roles and focus.
@MainActor public struct GlassButton<Label: View>: View {
    let style: GlassButtonStyle
    let role: ButtonRole?
    let action: () -> Void
    let label: Label
    let tempo: GlassTempo?
    private var operation: GlassPressOperation?
    @Environment(\.glassTempo) private var inherited
    public init(
        material: GlassMaterial = .clear, size: GlassSize = .md, tint: Double = 0.6, corners: GlassCorners = .capsule,
        pull: Bool = true, tempo: GlassTempo? = nil, optics: GlassOptics = .init(), iconOnly: Bool = false,
        role: ButtonRole? = nil,
        action: @escaping () -> Void, @ViewBuilder label: () -> Label
    ) {
        self.style = .init(
            material: material, size: size, tint: tint, corners: corners, pull: pull, optics: optics, iconOnly: iconOnly
        )
        self.tempo = tempo
        self.role = role
        self.action = action
        self.label = label()
    }
    public init(
        material: GlassMaterial = .clear, size: GlassSize = .md, tint: Double = 0.6, corners: GlassCorners = .capsule,
        pull: Bool = true, tempo: GlassTempo? = nil, optics: GlassOptics = .init(), iconOnly: Bool = false,
        role: ButtonRole? = nil,
        activity: GlassButtonActivity? = nil, pendingAnnouncement: String = "Pending",
        onError: @escaping @MainActor (any Error) -> Void = { _ in },
        asyncAction: @escaping @MainActor () async throws -> Void, @ViewBuilder label: () -> Label
    ) {
        self.init(
            material: material, size: size, tint: tint, corners: corners, pull: pull, tempo: tempo, optics: optics,
            iconOnly: iconOnly, role: role, action: {}, label: label)
        operation = .init(announcement: pendingAnnouncement, activity: activity, perform: asyncAction, onError: onError)
    }

    public var body: some View {
        Group {
            if let operation {
                GlassPressButton(operation: operation, role: role) { label }
            } else {
                Button(role: role, action: action) { label }
            }
        }.buttonStyle(style).environment(\.glassTempo, tempo ?? inherited)
    }
}
public extension GlassButton where Label == AnyView {
    init(
        _ title: String, systemImage: String? = nil, iconPosition: GlassIconPosition = .end,
        material: GlassMaterial = .clear,
        size: GlassSize = .md, tint: Double = 0.6, corners: GlassCorners = .capsule, pull: Bool = true,
        tempo: GlassTempo? = nil,
        optics: GlassOptics = .init(), role: ButtonRole? = nil, activity: GlassButtonActivity? = nil,
        pendingAnnouncement: String = "Pending",
        onError: @escaping @MainActor (any Error) -> Void = { _ in },
        asyncAction: @escaping @MainActor () async throws -> Void
    ) {
        self.init(
            title, systemImage: systemImage, iconPosition: iconPosition, material: material, size: size, tint: tint,
            corners: corners, pull: pull, tempo: tempo, optics: optics, role: role, action: {})
        operation = .init(announcement: pendingAnnouncement, activity: activity, perform: asyncAction, onError: onError)
    }

    init(
        _ title: String, systemImage: String? = nil, iconPosition: GlassIconPosition = .end,
        material: GlassMaterial = .clear,
        size: GlassSize = .md, tint: Double = 0.6, corners: GlassCorners = .capsule, pull: Bool = true,
        tempo: GlassTempo? = nil,
        optics: GlassOptics = .init(), role: ButtonRole? = nil, action: @escaping () -> Void
    ) {
        self.init(
            material: material, size: size, tint: tint, corners: corners, pull: pull, tempo: tempo, optics: optics,
            iconOnly: title.isEmpty, role: role, action: action
        ) {
            AnyView(
                HStack(spacing: size.pick(6, 8, 8, 10)) {
                    if let systemImage, iconPosition == .start {
                        GlassSwap(systemImage) { GlassIcon(systemImage, size: size.icon, strokeWidth: 1.5) }
                    }
                    if !title.isEmpty { GlassPopupText(title, buttonSize: size) }
                    if let systemImage, iconPosition == .end {
                        GlassSwap(systemImage) { GlassIcon(systemImage, size: size.icon, strokeWidth: 1.5) }
                    }
                })
        }
    }
}

@MainActor public struct GlassCard<Content: View>: View {
    let material: GlassMaterial
    let tint: Double?
    let blur: Double
    let live: Bool
    let corners: GlassCorners
    let optics: GlassOptics
    let content: Content
    let shadow: Bool
    private var panel: GlassPanelStyle?
    private var appearance: GlassCardAppearance?
    @Environment(\.colorScheme) private var scheme
    public init(
        material: GlassMaterial = .clear, tint: Double? = nil, blur: Double = 3, live: Bool = false,
        corners: GlassCorners = .init(28), optics: GlassOptics = .init(), shadow: Bool = true,
        @ViewBuilder content: () -> Content
    ) {
        self.material = material
        self.tint = tint
        self.blur = blur
        self.live = live
        self.corners = corners
        self.optics = optics
        self.content = content()
        self.shadow = shadow
    }
    /// Set both sets of colors at once. Explicit optics override the selected tone.
    public init(
        appearance: GlassCardAppearance, live: Bool = false, corners: GlassCorners = .init(28),
        optics: GlassOptics = .init(), shadow: Bool = true, @ViewBuilder content: () -> Content
    ) {
        self.init(blur: appearance.blur, live: live, corners: corners, optics: optics, shadow: shadow, content: content)
        self.appearance = appearance
    }
    /// Apply a two-appearance panel from the original optics tuner.
    public init(
        style: GlassPanelStyle, live: Bool = false, corners: GlassCorners = .init(28),
        optics: GlassOptics = .init(), shadow: Bool = true, @ViewBuilder content: () -> Content
    ) {
        self.init(blur: style.blur, live: live, corners: corners, optics: optics, shadow: shadow, content: content)
        panel = style
    }
    public var body: some View {
        let alpha = panel?.tone(for: scheme).tintAlpha ?? appearance?.tone(for: scheme).tint ?? tint
        let style = panel?.optics(for: scheme) ?? appearance?.optics(for: scheme)
        let settings = style?.applying(optics) ?? optics
        content.background {
            GlassLayer(
                material: material, tint: alpha ?? 0.85, blur: blur, live: live, corners: corners, swell: false,
                optics: settings.forCard(tint: alpha)
            )
            .background { if shadow { CardShadow(corners: corners) } }
        }
    }
}
