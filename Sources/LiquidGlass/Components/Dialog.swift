import SwiftUI

/// A native equivalent of a dialog's returnValue and close reason. The Boolean
/// is independent so existing confirmation flows can also return a named choice.
public struct GlassDialogResult: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        case closePress, action, outsidePress, escapeKey, swipe, imperative, cancelled, replaced, unmount
    }
    public let accepted: Bool
    public let value: String?
    public let reason: Reason
    public init(accepted: Bool = false, value: String? = nil, reason: Reason = .closePress) {
        self.accepted = accepted
        self.value = value
        self.reason = reason
    }
}

/// A controller can be used just as a binding, or awaited for a named result.
/// A cancelled, unmounted or superseded request resolves exactly once.
@MainActor @Observable public final class GlassDialogController {
    public var isPresented = false {
        didSet {
            if !isPresented, oldValue {
                resolve(closing ?? .init(reason: .imperative))
                closing = nil
            }
        }
    }
    public var payload: Any?
    public private(set) var lastResult: GlassDialogResult?
    public var isPending: Bool { activity.isPending }
    public var error: (any Error)? { activity.error }
    let activity = GlassButtonActivity()
    @ObservationIgnored private var closing: GlassDialogResult?
    @ObservationIgnored private var waiting: CheckedContinuation<GlassDialogResult, Never>?
    @ObservationIgnored private var request: UUID?
    public init() {}
    public var binding: Binding<Bool> { Binding(get: { self.isPresented }, set: { self.isPresented = $0 }) }

    public func present(payload: Any? = nil) {
        self.payload = payload
        isPresented = true
    }
    public func close(_ result: Bool = false) {
        finish(.init(accepted: result, reason: .imperative))
    }
    public func close(value: String) {
        finish(.init(accepted: value == "confirm", value: value, reason: .imperative))
    }
    public func toggle() {
        if isPresented { close() } else { present(payload: payload) }
    }
    func finish(_ result: GlassDialogResult) {
        guard isPresented else { return }
        closing = result
        isPresented = false
    }
    private func resolve(_ result: GlassDialogResult) {
        activity.cancel()
        lastResult = result
        let old = waiting
        waiting = nil
        request = nil
        old?.resume(returning: result)
    }
    public func open(payload: Any? = nil) async -> GlassDialogResult {
        guard !Task.isCancelled else { return .init(reason: .cancelled) }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if isPresented { resolve(.init(reason: .replaced)) }
                waiting = continuation
                request = id
                present(payload: payload)
            }
        } onCancel: {
            Task { @MainActor in if self.request == id { self.finish(.init(reason: .cancelled)) } }
        }
    }
    public func confirm(payload: Any? = nil) async -> Bool {
        await open(payload: payload).accepted
    }
}
public typealias GlassAlertDialogController = GlassDialogController
@MainActor public func createDialogController() -> GlassDialogController { .init() }
@MainActor public func createAlertDialogController() -> GlassDialogController { .init() }
@MainActor public func createConfirm() -> GlassDialogController { .init() }

private enum AnswerKey: EnvironmentKey { static var defaultValue: (Bool) -> Void { { _ in } } }
extension EnvironmentValues {
    public var answerGlassDialog: (Bool) -> Void {
        get { self[AnswerKey.self] }
        set { self[AnswerKey.self] = newValue }
    }
}

/// Policy and callbacks for answers from the presented content. Programmatic
/// controller changes remain available even when the pane is waiting on work.
public struct GlassDialogOptions {
    public var pendingAnnouncement: String
    public var shouldClose: (GlassDialogResult) -> Bool
    public var onResult: (GlassDialogResult) -> Void
    public init(
        pendingAnnouncement: String = "Pending",
        shouldClose: @escaping (GlassDialogResult) -> Bool = { _ in true },
        onResult: @escaping (GlassDialogResult) -> Void = { _ in }
    ) {
        self.pendingAnnouncement = pendingAnnouncement
        self.shouldClose = shouldClose
        self.onResult = onResult
    }
}
private enum DialogOptionsKey: EnvironmentKey { static var defaultValue: GlassDialogOptions { .init() } }
private enum DialogActivityKey: EnvironmentKey { static let defaultValue: GlassButtonActivity? = nil }
private enum DialogResultKey: EnvironmentKey { static var defaultValue: (GlassDialogResult) -> Void { { _ in } } }
private enum DialogWidthKey: EnvironmentKey { static let defaultValue: Double? = nil }
private enum DialogPendingKey: EnvironmentKey { static let defaultValue = false }
public extension EnvironmentValues {
    var glassDialogOptions: GlassDialogOptions {
        get { self[DialogOptionsKey.self] }
        set { self[DialogOptionsKey.self] = newValue }
    }
    /// True throughout the dialog while any close action is awaiting its result.
    var isGlassDialogPending: Bool {
        get { self[DialogPendingKey.self] }
        set { self[DialogPendingKey.self] = newValue }
    }
    /// Send a named result from custom content or submit a validated native form.
    var finishGlassDialog: (GlassDialogResult) -> Void {
        get { self[DialogResultKey.self] }
        set { self[DialogResultKey.self] = newValue }
    }
    internal var glassDialogActivity: GlassButtonActivity? {
        get { self[DialogActivityKey.self] }
        set { self[DialogActivityKey.self] = newValue }
    }
    internal var glassDialogWidth: Double? {
        get { self[DialogWidthKey.self] }
        set { self[DialogWidthKey.self] = newValue }
    }
}
public extension View {
    func glassDialogOptions(_ options: GlassDialogOptions) -> some View {
        environment(\.glassDialogOptions, options)
    }
}

struct GlassDialogMotion {
    static let entry = [
        0.0, 0.094, 0.303, 0.54, 0.752, 0.914, 1.02, 1.076, 1.094, 1.089, 1.07, 1.048, 1.027, 1.011, 1, 0.993, 0.991,
        0.991, 0.993, 0.995, 1,
    ]
    var opacity = 0.0, scale = 0.92, shade = 0.0
    mutating func set(_ time: Double, from start: Self, present: Bool, still: Bool, style: GlassTuning.Dialog = .init())
    {
        if present {
            let ratio = clamp(time / max(0.001, style.enterDuration))
            let p = ratio * Double(Self.entry.count - 1), i = min(Self.entry.count - 2, Int(p))
            let sample = mix(Self.entry[i], Self.entry[i + 1], p - Double(i))
            let amount = style.spring == .press ? sample : ratio >= 1 ? 1 : style.spring.response(at: ratio * 0.6)
            scale = still ? 1 : mix(start.scale, 1, amount)
            opacity = mix(start.opacity, 1, cubicTiming(time / max(0.001, style.enterFade), 0, 0, 0.58, 1))
            shade = opacity
        } else {
            let t = cubicTiming(time / max(0.001, style.exitDuration), 0.23, 1, 0.32, 1)
            scale = still ? 1 : mix(start.scale, style.exitScale, t)
            opacity = mix(start.opacity, 0, t)
            shade = mix(start.shade, 0, cubicTiming(time / max(0.001, style.exitDuration), 0, 0, 0.58, 1))
        }
    }
}

@MainActor public struct GlassDialog<Trigger: View, Content: View>: View {
    @Binding var isPresented: Bool
    let alert, modal, inline: Bool
    let width: Double?, dim: Double, tint: Double, blur: Double, optics: GlassOptics
    private var panel: GlassPanelStyle?
    private var controller: GlassDialogController?
    @State private var own = GlassButtonActivity()
    @Environment(\.glassDialogOptions) private var policy
    @Environment(\.colorScheme) private var scheme
    let trigger: Trigger, content: Content
    let onAnswer: (Bool) -> Void
    @State private var mounted = false
    @State private var motion = GlassDialogMotion()
    @Environment(\.glassTuning) private var tuning
    @Environment(\.prefersGlassSheet) private var sheet
    @Environment(\.glassPresentationOptions) private var options
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassSource) private var source
    @Environment(\.glassSurfaceColor) private var surface
    @FocusState private var triggerFocus: Bool
    public init(
        isPresented: Binding<Bool>, alert: Bool = false, modal: Bool = true, inline: Bool = false,
        width: Double? = nil, dim: Double = 0.3, tint: Double = 0.6, blur: Double = 10.25,
        optics: GlassOptics = .init(),
        onAnswer: @escaping (Bool) -> Void = { _ in }, @ViewBuilder trigger: () -> Trigger,
        @ViewBuilder content: () -> Content
    ) {
        self._isPresented = isPresented
        self.alert = alert
        self.modal = alert || modal
        self.inline = inline
        self.width = width
        self.dim = dim
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.trigger = trigger()
        self.content = content()
        self.onAnswer = onAnswer
    }
    public init(
        isPresented: Binding<Bool>, style: GlassPanelStyle, alert: Bool = false, modal: Bool = true,
        inline: Bool = false,
        width: Double? = nil, dim: Double = 0.3, optics: GlassOptics = .init(),
        onAnswer: @escaping (Bool) -> Void = { _ in }, @ViewBuilder trigger: () -> Trigger,
        @ViewBuilder content: () -> Content
    ) {
        self.init(
            isPresented: isPresented, alert: alert, modal: modal, inline: inline, width: width, dim: dim,
            blur: style.blur,
            optics: optics, onAnswer: onAnswer, trigger: trigger, content: content)
        panel = style
    }
    public init(
        controller: GlassDialogController, alert: Bool = false, modal: Bool = true, inline: Bool = false,
        width: Double? = nil, dim: Double = 0.3, tint: Double = 0.6, blur: Double = 10.25,
        optics: GlassOptics = .init(),
        @ViewBuilder trigger: () -> Trigger, @ViewBuilder content: () -> Content
    ) {
        self.init(
            isPresented: controller.binding, alert: alert, modal: modal, inline: inline, width: width, dim: dim,
            tint: tint,
            blur: blur, optics: optics, trigger: trigger, content: content)
        self.controller = controller
    }
    public init(
        controller: GlassDialogController, style: GlassPanelStyle, alert: Bool = false, modal: Bool = true,
        inline: Bool = false,
        width: Double? = nil, dim: Double = 0.3, optics: GlassOptics = .init(),
        @ViewBuilder trigger: () -> Trigger, @ViewBuilder content: () -> Content
    ) {
        self.init(
            controller: controller, alert: alert, modal: modal, inline: inline, width: width, dim: dim,
            blur: style.blur,
            optics: optics, trigger: trigger, content: content)
        panel = style
    }

    private var activity: GlassButtonActivity { controller?.activity ?? own }
    private func finish(_ result: GlassDialogResult) {
        guard isPresented else { return }
        if activity.isPending || !policy.shouldClose(result) {
            switch result.reason {
            case .escapeKey: options.onDismissAttempt(.escape)
            case .outsidePress: options.onDismissAttempt(.outsidePress)
            default: break
            }
            return
        }
        if let controller { controller.finish(result) } else { isPresented = false }
        onAnswer(result.accepted)
        policy.onResult(result)
    }
    private var dialogContent: some View {
        content.environment(\.answerGlassDialog, { finish(.init(accepted: $0)) })
            .environment(\.dismissGlass, { finish(.init()) })
            .environment(\.glassDialogActivity, activity)
            .environment(\.isGlassDialogPending, activity.isPending)
            .environment(\.finishGlassDialog, finish)
            .environment(\.glassDialogOptions, policy)
    }
    public var body: some View {
        presentation
            .onChange(of: isPresented) { _, open in if !open { activity.cancel() } }
            .onDisappear {
                activity.cancel()
                controller?.finish(.init(reason: .unmount))
            }
    }
    @ViewBuilder private var presentation: some View {
        if sheet {
            let showing = Binding(
                get: { isPresented },
                set: { show in
                    if show { isPresented = true } else { finish(.init(reason: .swipe)) }
                })
            trigger.focused($triggerFocus).sheet(
                isPresented: showing,
                onDismiss: {
                    if options.restoreFocus { triggerFocus = true }
                    options.onOpenChangeComplete(false)
                }
            ) {
                GlassSheet(
                    options: options, alert: alert, close: { finish(.init()) }, content: dialogContent,
                    escape: { finish(.init(reason: .escapeKey)) }, pending: activity.isPending)
            }
        } else {
            anchor
        }
    }
    private var anchor: some View {
        let modal = alert || (options.modal ?? self.modal)
        let settings = panel?.optics(for: scheme).applying(optics) ?? optics
        let opacity = panel?.tone(for: scheme).tintAlpha ?? tint
        return trigger.focused($triggerFocus).accessibilityHidden(modal && mounted)
            .allowsHitTesting(!modal || !mounted)
            .modifier(
                GlassPortalModifier(visible: mounted, inline: inline, keepMounted: options.keepMounted) { _, v in
                    DialogPane(
                        viewport: v, motion: $motion, modal: modal, alert: alert, dim: dim, width: width, tint: opacity,
                        blur: blur,
                        optics: settings, answer: finish, content: dialogContent, options: options
                    )
                    .glassTuning(tuning).environment(\.glassSource, source).environment(\.glassSurfaceColor, surface)
                    .allowsHitTesting(isPresented)
                }
            )
            .task(id: isPresented) {
                let style = tuning.dialog
                if isPresented && !mounted {
                    motion.scale = style.enterScale
                    mounted = true
                }
                guard mounted else { return }
                let start = motion, opening = isPresented
                let duration =
                    opening ? (still ? style.enterFade : max(style.enterDuration, style.enterFade)) : style.exitDuration
                // Don't skip the entire entry when laying out a newly mounted
                // dialog takes longer than a refresh, or the app resumes.
                var elapsed = 0.0
                await animateFrames { time, step in
                    if time > 0 { elapsed += step * max(0.01, style.rate) }
                    motion.set(elapsed, from: start, present: opening, still: still, style: style)
                    return elapsed < duration
                }
                guard !Task.isCancelled else { return }
                if !opening {
                    mounted = false
                    motion = GlassDialogMotion()
                    triggerFocus = options.restoreFocus
                }
                options.onOpenChangeComplete(opening)
            }
    }
}
@MainActor private struct DialogPane<Content: View>: View {
    let viewport: CGRect
    // Invalidate the pane directly, even if its anchor preference did not change.
    @Binding var motion: GlassDialogMotion
    let modal: Bool, alert: Bool, dim: Double, width: Double?
    let tint: Double, blur: Double, optics: GlassOptics, answer: (GlassDialogResult) -> Void, content: Content
    let options: GlassPresentationOptions
    @Environment(\.glassPortalActive) private var active
    @FocusState private var focus: Bool
    private func attempt(_ reason: GlassDismissReason) {
        options.attempt(reason, alert: alert) { answer(.init(reason: reason == .escape ? .escapeKey : .outsidePress)) }
    }
    private var inside: some View {
        // The reference's clear card reserves a one-point transparent border.
        VStack(alignment: .leading, spacing: 16) { content }
            .glassFont(size: 15).padding(.horizontal, 23).padding(.top, 24).padding(.bottom, 15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(
                \.glassDialogWidth, max(1, min(max(1, viewport.width - 32), width ?? (alert ? 320 : 448)) - 46))
    }
    var body: some View {
        let w = min(max(1, viewport.width - 32), width ?? (alert ? 320 : 448))
        let h = max(1, viewport.height - 32)
        let wantsFocus = options.requestsFocus(active: active, revealed: motion.opacity >= 0.999)
        ZStack {
            if modal {
                GlassOutsideLayer(
                    opacity: motion.shade * clamp(dim), options: options, action: { attempt(.outsidePress) }
                )
                .frame(width: viewport.width, height: viewport.height)
            }
            ViewThatFits(in: .vertical) {
                inside.fixedSize(horizontal: false, vertical: true)
                ScrollView { inside }.clipShape(RoundedRectangle(cornerRadius: 38))
            }
            .frame(width: w).frame(maxHeight: h)
            .fixedSize(horizontal: false, vertical: true)
            .background {
                GlassLayer(tint: tint, blur: blur, corners: .init(38), swell: false, optics: optics.forPane(tint: tint))
                    .background { CardShadow(corners: .init(38), style: .dialog) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 38))
            .scaleEffect(motion.scale).opacity(motion.opacity)
            .focusable().focusEffectDisabled().focused($focus)
            .onChange(of: wantsFocus, initial: true) { _, value in focus = value }
            .glassOutsidePress(excluding: options.persistentElements) {
                if !modal && options.closeOnOutsidePress { attempt(.outsidePress) }
            }
            .background {
                GlassCancelShortcut(enabled: active && !wantsFocus && !focus, options: options) { attempt(.escape) }
            }
            .onKeyPress(.escape) {
                attempt(.escape)
                return .handled
            }
            .onKeyPress(keys: ["."], phases: .down) { key in
                guard key.modifiers.contains(.command) else { return .ignored }
                attempt(.escape)
                return .handled
            }
            .accessibilityAction(.escape) { attempt(.escape) }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(modal ? .isModal : [])
            .glassPresentationHost()
        }
        .frame(width: viewport.width, height: viewport.height)
        .position(x: viewport.midX, y: viewport.midY)
    }
}

public extension View {
    @MainActor func glassDialog<Content: View>(
        isPresented: Binding<Bool>, alert: Bool = false, modal: Bool = true,
        inline: Bool = false, width: Double? = nil, dim: Double = 0.3, tint: Double = 0.6, blur: Double = 10.25,
        optics: GlassOptics = .init(),
        onAnswer: @escaping (Bool) -> Void = { _ in }, @ViewBuilder content: () -> Content
    ) -> some View {
        GlassDialog(
            isPresented: isPresented, alert: alert, modal: modal, inline: inline, width: width, dim: dim,
            tint: tint, blur: blur, optics: optics, onAnswer: onAnswer
        ) {
            self
        } content: {
            content()
        }
    }
}

public struct GlassDialogIcon<Content: View>: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        content.glassFont(size: 24).frame(width: 48, height: 48)
            .background(.primary.opacity(0.08), in: Circle()).padding(.bottom, -4).accessibilityHidden(true)
    }
}
public struct GlassDialogTitle: View {
    @Environment(\.glassDialogWidth) private var width
    let title: String
    public init(_ title: String) { self.title = title }
    public var body: some View {
        GlassText(title, size: 17, weight: .semibold, lineHeight: 22, maxWidth: width, alignment: .leading)
            .avoidsWidows().accessibilityAddTraits(.isHeader)
    }
}
public struct GlassDialogDescription: View {
    @Environment(\.glassDialogWidth) private var width
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        GlassText(text, size: 15, lineHeight: 20, maxWidth: width, alignment: .leading).avoidsWidows().opacity(0.7)
            .padding(.top, -10)
    }
}

private struct DialogFooterLayout: Layout {
    let stack: Bool?
    func stacked(_ width: Double, _ subviews: Subviews) -> Bool {
        if stack == true || (stack == nil && subviews.count > 2) { return true }
        let room = (width - 10 * Double(max(0, subviews.count - 1))) / Double(max(1, subviews.count))
        return subviews.contains { $0.sizeThatFits(.unspecified).width > room }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.reduce(0) { $0 + $1.sizeThatFits(.unspecified).width + 10 }
        let n = stacked(width, subviews) ? subviews.count : min(1, subviews.count)
        return CGSize(width: width, height: max(0, Double(n) * 58 - 10))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let vertical = stacked(bounds.width, subviews)
        let w = vertical ? bounds.width : max(0, (bounds.width + 10) / Double(max(1, subviews.count)) - 10)
        for (i, s) in subviews.enumerated() {
            let x = bounds.minX + (vertical ? 0 : Double(i) * (w + 10))
            let y = vertical ? bounds.maxY - 48 - Double(i) * 58 : bounds.minY
            s.place(at: .init(x: x, y: y), anchor: .topLeading, proposal: .init(width: w, height: 48))
        }
    }
}
public struct GlassDialogFooter<Content: View>: View {
    let stack: Bool?, content: Content
    public init(stack: Bool? = nil, @ViewBuilder content: () -> Content) {
        self.stack = stack
        self.content = content()
    }
    public var body: some View {
        DialogFooterLayout(stack: stack) { content }.padding(.horizontal, -8).padding(.top, 10)
    }
}

public enum GlassDialogVariant: Sendable { case quiet, solid, destructive }
public struct GlassDialogActionStyle: ButtonStyle {
    public init(_ variant: GlassDialogVariant = .solid) { self.variant = variant }
    let variant: GlassDialogVariant
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isGlassButtonPending) private var pending
    @State private var hover = false
    public func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        let solid = variant == .solid
        let foreground: Color =
            solid ? .white : variant == .destructive ? Color(glassHex: dark ? 0xff4245 : 0xff383c) : .primary
        let back: Color = solid ? Color(glassHex: dark ? 0x0091ff : 0x0088ff) : .primary.opacity(hover ? 0.15 : 0.10)
        configuration.label.glassFont(size: 15, weight: .semibold).lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, 20).frame(maxWidth: .infinity).frame(height: 48)
            .background(back, in: Capsule()).contentShape(Capsule())
            .brightness(hover && solid ? (dark ? 0.08 : -0.05) : 0)
            .scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .onHover { hover = $0 }.opacity(pending ? 0.6 : enabled ? 1 : 0.4)
            .animation(still ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
@MainActor public struct GlassDialogClose<Label: View>: View {
    let variant: GlassDialogVariant
    private let response: GlassDialogResult
    private let action: () -> Void
    private let validate: () -> Bool
    private var operation: (@MainActor () async throws -> Void)?
    private var onError: @MainActor (any Error) -> Void = { _ in }
    private let label: Label
    private var title: String?
    @State private var id = UUID()
    @Environment(\.glassDialogActivity) private var activity
    @Environment(\.glassDialogOptions) private var options
    @Environment(\.finishGlassDialog) private var finish
    @Environment(\.answerGlassDialog) private var answer

    public init(
        variant: GlassDialogVariant = .quiet, result: Bool? = nil, value: String? = nil,
        validate: @escaping () -> Bool = { true }, action: @escaping () -> Void = {}, @ViewBuilder label: () -> Label
    ) {
        self.variant = variant
        let accepted = result ?? (value.map { $0 == "confirm" } ?? (variant != .quiet))
        response = .init(accepted: accepted, value: value)
        self.validate = validate
        self.action = action
        self.label = label()
    }
    public init(
        variant: GlassDialogVariant = .quiet, result: Bool? = nil, value: String? = nil,
        validate: @escaping () -> Bool = { true }, onError: @escaping @MainActor (any Error) -> Void = { _ in },
        asyncAction: @escaping @MainActor () async throws -> Void, @ViewBuilder label: () -> Label
    ) {
        self.init(variant: variant, result: result, value: value, validate: validate, label: label)
        operation = asyncAction
        self.onError = onError
    }
    private func activate() {
        guard activity?.isPending != true, validate() else { return }
        if let operation, let activity {
            activity.run(id: id, announcement: options.pendingAnnouncement, operation: operation, onError: onError) {
                finish(.init(accepted: response.accepted, value: response.value, reason: .action))
            }
        } else {
            action()
            if activity != nil { finish(response) } else { answer(response.accepted) }
        }
    }
    public var body: some View {
        let pending = activity?.pending == id
        let error = activity?.failedButton == id ? activity?.error?.localizedDescription : nil
        Button(role: variant == .destructive ? .destructive : nil, action: activate) {
            if let title { GlassText(title, size: 15, weight: .semibold, lineHeight: 22.5) } else { label }
        }
        .buttonStyle(GlassDialogActionStyle(variant))
        .environment(\.isGlassButtonPending, pending)
        .disabled(activity?.isPending == true)
        .accessibilityValue(error ?? (pending ? options.pendingAnnouncement : ""))
    }
}
public extension GlassDialogClose where Label == Text {
    init(
        _ title: String, variant: GlassDialogVariant = .quiet, result: Bool? = nil, value: String? = nil,
        action: @escaping () -> Void = {}
    ) {
        self.init(title, variant: variant, result: result, value: value, validate: { true }, action: action)
    }
    init(
        _ title: String, variant: GlassDialogVariant = .quiet, result: Bool? = nil, value: String? = nil,
        validate: @escaping () -> Bool, action: @escaping () -> Void = {}
    ) {
        self.init(variant: variant, result: result, value: value, validate: validate, action: action) { Text(title) }
        self.title = title
    }
    init(
        _ title: String, variant: GlassDialogVariant = .quiet, result: Bool? = nil, value: String? = nil,
        validate: @escaping () -> Bool = { true }, onError: @escaping @MainActor (any Error) -> Void = { _ in },
        asyncAction: @escaping @MainActor () async throws -> Void
    ) {
        self.init(
            variant: variant, result: result, value: value, validate: validate, onError: onError,
            asyncAction: asyncAction
        ) { Text(title) }
        self.title = title
    }
}
public extension ButtonStyle where Self == GlassDialogActionStyle {
    static func glassDialog(_ variant: GlassDialogVariant) -> GlassDialogActionStyle { .init(variant) }
}
