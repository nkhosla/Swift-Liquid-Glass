import SwiftUI

/// A native text or secure field with optional leading and trailing controls.
/// Attach .onSubmit, .textContentType and keyboard modifiers as to a TextField.
@MainActor public struct GlassInput: View {
    let label, accessibilityName: String
    let name, form: String?
    let inputStyle: ((AnyView) -> AnyView)?
    @State private var local: GlassInputController
    @State private var attached: GlassInputController?
    private let external: GlassInputController?
    private var connection: GlassInputConnection
    private var model: GlassInputController { external ?? local }
    private var text: String { connection.binding?.wrappedValue ?? model.value }
    private var invalid: Bool { markedInvalid || model.isInvalid }
    let size: GlassSize
    let start, end: AnyView?
    let secure, readOnly, clearable, shake, markedInvalid: Bool
    let clearLabel: String
    let material: GlassMaterial
    let tint, blur: Double
    let optics: GlassOptics
    let attempt: Int
    let onClear: () -> Void
    let externalFocus: FocusState<Bool>.Binding?
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTuning) private var tuning
    private var motion: GlassInputMotion { tuning.input }
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @State private var shift = 0.0
    @State private var refused: String?
    @State private var hover: CGPoint?
    public init(
        _ placeholder: String = "", text: Binding<String>? = nil, defaultValue: String? = nil,
        controller: GlassInputController? = nil, rules: GlassInputRules? = nil, accessibilityLabel: String? = nil,
        name: String? = nil, form: String? = nil, size: GlassSize = .md, start: AnyView? = nil, end: AnyView? = nil,
        secure: Bool = false, readOnly: Bool = false, clearable: Bool = true, clearLabel: String = "Clear",
        shake: Bool = true,
        invalid: Bool = false, attempt: Int = 0, material: GlassMaterial = .clear, tint: Double = 0.74,
        blur: Double = 3.5,
        optics: GlassOptics = .init(), focus: FocusState<Bool>.Binding? = nil,
        inputStyle: ((AnyView) -> AnyView)? = nil,
        onValueChange: GlassInputChangeHandler? = nil, onClear: @escaping () -> Void = {}
    ) {
        self.name = name
        self.form = form
        self.inputStyle = inputStyle
        self.label = placeholder
        self.accessibilityName = accessibilityLabel ?? placeholder
        self.size = size
        self.start = start
        self.end = end
        self.secure = secure
        self.readOnly = readOnly
        _local = State(initialValue: GlassInputController(defaultValue ?? ""))
        self.external = controller
        self.connection = GlassInputConnection(
            binding: text, onValueChange: onValueChange, rules: rules, defaultValue: defaultValue)
        self.clearable = clearable
        self.clearLabel = clearLabel
        self.shake = shake
        self.markedInvalid = invalid
        self.attempt = attempt
        self.material = material
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.externalFocus = focus
        self.onClear = onClear
    }
    private var focus: FocusState<Bool>.Binding { externalFocus ?? $focused }
    private var out: Bool { !text.isEmpty && clearable && enabled && !readOnly }
    @ViewBuilder private var input: some View {
        // A native editor applies keystrokes before sending the new string
        // to the binding. Reconcile it even if a veto leaves the model unchanged.
        let binding = Binding(
            get: { refused ?? text },
            set: { next in
                if !readOnly { model.setValue(next, reason: .inputChange) }
                refused = text == next ? nil : next
            })
        Group {
            if secure {
                SecureField(label, text: binding, prompt: Text(""))
            } else {
                TextField(label, text: binding, prompt: Text(""))
            }
        }.textFieldStyle(.plain).glassFont(size: fieldSize, weight: .medium).focused(focus)
            .overlay(alignment: .leading) {
                if text.isEmpty {
                    // The placeholder shares the baseline of a single-line editor.
                    GlassText(label, size: fieldSize, alignment: .leading)
                        .lineLimit(1).offset(y: 1).opacity(0.5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .onChange(of: refused) { _, pending in if pending != nil { refused = nil } }
            .accessibilityLabel(accessibilityName)
            .accessibilityHint(invalid ? "Invalid entry" : "")
    }
    private var fieldSize: Double {
        #if os(iOS)
        if horizontalSizeClass == .compact { return max(16, size.font) }
        #endif
        return size.pick(13, 14, 16, 18)
    }
    public var body: some View {
        let h = size.height
        // A clear input keeps its one-point border inside the field bounds.
        let pad: Double = size.pick(12, 16, 18, 22) + (material == .clear ? 1 : 0)
        let animation = Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: max(0, motion.clearDuration))
        HStack(spacing: 8) {
            start.opacity(0.6).fixedSize()
            if let inputStyle { inputStyle(AnyView(input)) } else { input }
            end.opacity(0.6).fixedSize()
        }.font(.system(size: size.icon))
            .padding(.leading, pad)
            .padding(.trailing, out ? 1.25 * h + pad / 2 : pad)
            .frame(idealWidth: 288, maxWidth: .infinity).frame(height: h)
            .animation(still ? nil : animation, value: out)
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = true }
            .accessibilityElement(children: .contain)
            .contentShape(.accessibility, Rectangle())
            .overlay(alignment: .trailing) {
                if clearable {
                    Button {
                        if model.setValue("", reason: .clearPress) { onClear() }
                        focus.wrappedValue = true
                    } label: {
                        GlassCross(size: size.icon)
                            .opacity(out ? 0.7 : 0)
                            .scaleEffect(out || still ? 1 : motion.clearScale)
                            .blur(radius: out || still ? 0 : max(0, motion.clearBlur))
                            .animation(
                                still
                                    ? nil
                                    : out
                                        ? animation.delay(max(0, motion.clearDelay))
                                        : .easeOut(duration: max(0, motion.clearExit)), value: out
                            )
                            .frame(width: h, height: h).contentShape(Circle())
                    }.buttonStyle(.plain).accessibilityLabel(clearLabel).accessibilityHidden(!out)
                        .allowsHitTesting(out).disabled(!out)
                        .offset(x: material == .clear ? 1 : 0)
                }
            }
            .background {
                GlassLayer(
                    material: material, droplet: clearable ? (out ? .apart : .merged) : .none, tint: tint, blur: blur,
                    swell: false, pull: false, optics: .field.applying(optics), hovered: hover != nil, pointer: hover)
            }
            .onContinuousHover { phase in if case .active(let p) = phase { hover = p } else { hover = nil } }
            .opacity(enabled ? 1 : 0.4)
            .glassFormField(name, value: text, form: form)
            .offset(x: shift)
            .onChange(of: ObjectIdentifier(model), initial: true) { _, _ in
                attached?.detach(connection.attachment)
                model.attach(connection.attachment)
                attached = model
            }
            .onDisappear {
                attached?.detach(connection.attachment)
                attached = nil
            }
            .onChange(of: model.focusRequest) { _, _ in if enabled { focus.wrappedValue = true } }
            .onChange(of: connection.binding?.wrappedValue) { _, next in model.boundValueChanged(next) }
            .onSubmit { if enabled && !readOnly { model.validate() } }
            .task(id: Invalidation(invalid: invalid, attempt: attempt &+ model.attempt)) {
                shift = 0
                guard invalid, shake, !still else { return }
                await animateFrames { time, _ in
                    shift = motion.shakeOffset(at: time)
                    return motion.shakeDuration.isFinite && time < motion.shakeDuration
                }
            }
    }
}
private struct Invalidation: Equatable {
    let invalid: Bool
    let attempt: Int
}
struct GlassCross: View {
    let size: Double
    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: 7, y: 7))
            p.addLine(to: CGPoint(x: 17, y: 17))
            p.move(to: CGPoint(x: 17, y: 7))
            p.addLine(to: CGPoint(x: 7, y: 17))
        }.applying(.init(scaleX: size / 24, y: size / 24))
            .stroke(style: .init(lineWidth: size * 2.25 / 24, lineCap: .round)).frame(width: size, height: size)
    }
}

/// Present directly under the field, or in a bottom overlay. Increment attempt
/// to repeat the announcement and shake for the same validation failure.
@MainActor public struct GlassInputError<Content: View>: View {
    private let supplied: Bool
    private let run: Int
    private let controller: GlassInputController?
    private let target: GlassInputIssue?
    private var match: Bool {
        guard let controller else { return supplied }
        return controller.isInvalid && (target == nil || controller.issue == target)
    }
    private var attempt: Int { controller?.attempt ?? run }
    private let hideAfter: TimeInterval?
    private var lifetime: TimeInterval? {
        // An omitted lifetime inherits the environment. An explicit nil pins the message.
        if hideAfter?.isNaN == true { return motion.hideAfter }
        return hideAfter
    }
    let onShownChange: (Bool) -> Void
    let content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTuning) private var tuning
    private var motion: GlassInputMotion { tuning.input }
    @State private var shown = false
    @State private var number = 0
    public init(
        match: Bool = true, attempt: Int = 0, hideAfter: TimeInterval? = TimeInterval.nan,
        onShownChange: @escaping (Bool) -> Void = { _ in },
        @ViewBuilder content: () -> Content
    ) {
        self.supplied = match
        self.run = attempt
        controller = nil
        target = nil
        self.hideAfter = hideAfter
        self.onShownChange = onShownChange
        self.content = content()
    }
    public init(
        controller: GlassInputController, match: GlassInputIssue? = nil, hideAfter: TimeInterval? = TimeInterval.nan,
        onShownChange: @escaping (Bool) -> Void = { _ in }, @ViewBuilder content: () -> Content
    ) {
        supplied = false
        run = 0
        self.controller = controller
        target = match
        self.hideAfter = hideAfter
        self.onShownChange = onShownChange
        self.content = content()
    }
    public var body: some View {
        let dark = scheme == .dark
        Color.clear.frame(height: 0).overlay(alignment: .top) {
            ZStack {
                if shown {
                    content.glassFont(size: 14).tracking(0.28)
                        .foregroundStyle(Color(glassHex: dark ? 0xffa3ac : 0xa12d39))
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(
                            Color(glassHex: dark ? 0xff5c6c : 0xce2c3c).opacity(dark ? 0.16 : 0.12), in: Capsule()
                        )
                        .id(number)
                        .transition(
                            still
                                ? .opacity
                                : .asymmetric(
                                    insertion: .modifier(
                                        active: ErrorEffect(
                                            y: motion.fromY, scale: motion.fromScale, blur: motion.fromBlur, opacity: 0),
                                        identity: ErrorEffect()
                                    ).animation(motion.errorSpring.animation),
                                    removal: .modifier(
                                        active: ErrorEffect(
                                            y: motion.leaveY, scale: motion.leaveScale, blur: motion.leaveBlur,
                                            opacity: 0), identity: ErrorEffect()
                                    ).animation(motion.leaveEase.animation(duration: motion.leaveDuration))))
                }
            }.fixedSize().offset(y: 4)
        }
        .allowsHitTesting(false).zIndex(10)
        .task(id: Invalidation(invalid: match, attempt: attempt)) {
            withAnimation(.easeOut(duration: 0.15)) {
                if match { number += 1 }
                shown = match
            }
            guard match, let hideAfter = lifetime, hideAfter > 0, hideAfter.isFinite else { return }
            do { try await Task.sleep(for: .seconds(hideAfter)) } catch { return }
            withAnimation(.easeOut(duration: 0.15)) { shown = false }
        }
        .onChange(of: shown) { _, v in onShownChange(v) }
    }
}
public extension GlassInputError where Content == Text {
    init(
        _ message: String, controller: GlassInputController, match: GlassInputIssue? = nil,
        hideAfter: TimeInterval? = TimeInterval.nan,
        onShownChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.init(controller: controller, match: match, hideAfter: hideAfter, onShownChange: onShownChange) {
            Text(message)
        }
    }
    init(
        _ message: String, match: Bool = true, attempt: Int = 0, hideAfter: TimeInterval? = TimeInterval.nan,
        onShownChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.init(match: match, attempt: attempt, hideAfter: hideAfter, onShownChange: onShownChange) { Text(message) }
    }
}
private struct ErrorEffect: ViewModifier {
    var y = 0.0, scale = 1.0, blur = 0.0, opacity = 1.0
    func body(content: Content) -> some View {
        content.offset(y: y).scaleEffect(scale).opacity(opacity).blur(radius: max(0, blur))
    }
}
