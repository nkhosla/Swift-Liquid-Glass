import SwiftUI

public enum GlassActionState: String, Sendable { case idle, pending, success }
public typealias GlassSlideState = GlassActionState

/// A single-flight task whose late result cannot overwrite a newer attempt.
@MainActor @Observable public final class GlassActionController {
    public private(set) var state: GlassActionState = .idle
    public private(set) var failed = false
    public private(set) var landed = 0
    private var generation = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var cancellation: (@MainActor () -> Void)?
    public init() {}
    public func reset() {
        let cancel = cancellation
        cancellation = nil
        generation += 1
        task?.cancel()
        task = nil
        state = .idle
        failed = false
        cancel?()
    }
    // The landing slide shows its check before the page changes. Finishing
    // the same task after the beat must not count a second landing.
    func showSuccess() {
        guard state == .pending, !Task.isCancelled else { return }
        state = .success
        landed += 1
    }
    public func run(
        resetAfter: TimeInterval = 0,
        onError: @escaping @MainActor (Error) -> Void = { _ in },
        onCancel: (@MainActor () -> Void)? = nil,
        onSuccess: @escaping @MainActor () -> Void = {},
        action: @escaping @MainActor () async throws -> Void
    ) {
        guard state == .idle else { return }
        generation += 1
        let id = generation
        cancellation = onCancel
        failed = false
        state = .pending
        task = Task { @MainActor [weak self] in
            do {
                try await action()
                guard let self, self.generation == id, !Task.isCancelled else { return }
                self.cancellation = nil
                self.showSuccess()
                onSuccess()
                if resetAfter > 0 {
                    try await Task.sleep(for: .seconds(resetAfter))
                    if self.generation == id { self.reset() }
                }
            } catch {
                guard let self, self.generation == id, !Task.isCancelled else { return }
                self.cancellation = nil
                self.state = .idle
                self.failed = true
                onError(error)
            }
        }
    }
}

// Shared by the action, slide and toast indicators. Angles wrap on
// multiples of a full turn, and reduced motion leaves only the opacity wave.
struct GlassSpinPhase: Equatable {
    var angle, opacity: Double
    init(time: TimeInterval, still: Bool) {
        let phase = max(0, time).truncatingRemainder(dividingBy: 1.6) / 0.8
        let breath = still ? cubicTiming(1 - abs(phase - 1), 0.42, 0, 0.58, 1) : 0
        angle = still ? 0 : phase * 360
        opacity = 1 - 0.65 * breath
    }
}

struct GlassSpin: ViewModifier {
    @State private var start = Date()
    @Environment(\.glassReducedMotion) private var still
    func body(content: Content) -> some View {
        TimelineView(.animation(minimumInterval: still ? 1 / 30 : nil)) { frame in
            let phase = GlassSpinPhase(time: frame.date.timeIntervalSince(start), still: still)
            content.rotationEffect(.degrees(phase.angle)).opacity(phase.opacity)
        }
    }
}

struct GlassSpinner: View {
    var width = 2.0, arc = 0.8
    var body: some View {
        Circle().trim(from: 0, to: arc)
            .stroke(style: StrokeStyle(lineWidth: width, lineCap: .round))
            .modifier(GlassSpin())
    }
}

/// The same 25-unit dash crosses both checks. The shorter notification
/// check therefore finishes earlier than the full-size button stroke.
struct GlassCheck: View {
    enum Kind: Sendable { case action, toast }
    var kind: Kind = .action
    @State private var drawn = false
    @Environment(\.glassReducedMotion) private var still

    struct Mark: Shape {
        let kind: Kind
        var progress: Double
        var animatableData: Double {
            get { progress }
            set { progress = newValue }
        }
        func path(in rect: CGRect) -> Path {
            let path =
                kind == .action ? Path("4.5 12.75 m 10.5 18.75 l 19.5 5.25 l") : Path("8 12.5 m 10.75 15.25 l 16 9.5 l")
            let style = StrokeStyle(
                lineWidth: kind == .action ? 2.5 : 2, lineCap: .round, lineJoin: .round,
                dash: [25, 25], dashPhase: 25 * (1 - clamp(progress)))
            return (path ?? Path()).strokedPath(style)
                .applying(.init(scaleX: rect.width / 24, y: rect.height / 24)).offsetBy(dx: rect.minX, dy: rect.minY)
        }
    }
    var body: some View {
        Mark(kind: kind, progress: drawn || still ? 1 : 0)
            .animation(still ? nil : .timingCurve(0.65, 0, 0.35, 1, duration: 0.42).delay(0.12), value: drawn)
            .onAppear { drawn = true }
    }
}

@MainActor public struct GlassActionButton: View {
    let title: String
    let pendingLabel, successLabel, errorLabel: String?
    let resetAfter: TimeInterval
    let resetKey: AnyHashable?
    let icon: AnyView?
    let material: GlassMaterial
    let size: GlassSize
    let tint: Double
    let optics: GlassOptics
    let action: @MainActor () async throws -> Void
    let onError: @MainActor (Error) -> Void
    let renderLabel: ((GlassActionState, Bool) -> AnyView)?
    let external: GlassActionController?
    let sweep: GlassActionSweep?
    @State private var local = GlassActionController()
    @State private var touched = false
    @State private var frame = CGRect.zero
    @State private var turn: UUID?
    @Environment(\.glassSweepController) private var page
    @Environment(\.glassReducedMotion) private var still
    public init(
        _ title: String, pendingLabel: String? = nil, successLabel: String? = nil, errorLabel: String? = nil,
        resetAfter: TimeInterval = 0, resetKey: AnyHashable? = nil, icon: AnyView? = nil,
        sweep: GlassActionSweep? = nil,
        material: GlassMaterial = .clear, size: GlassSize = .md, tint: Double = 0.6, optics: GlassOptics = .init(),
        controller: GlassActionController? = nil, renderLabel: ((GlassActionState, Bool) -> AnyView)? = nil,
        onActionError: @escaping @MainActor (Error) -> Void = { _ in },
        onAction: @escaping @MainActor () async throws -> Void
    ) {
        self.title = title
        self.pendingLabel = pendingLabel
        self.successLabel = successLabel
        self.errorLabel = errorLabel
        self.resetAfter = resetAfter
        self.resetKey = resetKey
        self.icon = icon
        var transition = sweep
        if material == .clear, sweep?.options.under == nil { transition?.options.coverSource = true }
        self.sweep = transition
        self.material = material
        self.size = size
        self.tint = tint
        self.optics = optics
        external = controller
        self.renderLabel = renderLabel
        action = onAction
        onError = onActionError
    }
    private var model: GlassActionController { external ?? local }
    private var label: String {
        switch model.state {
        case .idle: model.failed ? errorLabel ?? title : title
        case .pending: pendingLabel ?? title
        case .success: successLabel ?? title
        }
    }
    private var style: GlassButtonStyle {
        var s = GlassButtonStyle(material: material, size: size, tint: tint, optics: optics, padding: false)
        s.droplet = model.state == .idle ? .apart : .merged
        s.pulse = model.landed
        s.hold = max(0.54, 0.25 + 0.01 * Double(max(0, label.count - 1))) + 0.6
        s.busy = model.state != .idle
        return s
    }
    public var body: some View {
        let idle = model.state == .idle
        Button(action: run) {
            Group {
                if let renderLabel {
                    GlassSwap(model.state) { renderLabel(model.state, model.failed) }
                } else if touched {
                    GlassLetters(label).id(label)
                } else {
                    GlassText(label, size: size.font, weight: .semibold, lineHeight: size.pick(20, 20, 22.5, 28))
                        .fixedSize()
                }
            }
            .padding(.leading, size.height / 2)
            .padding(.trailing, idle ? size.height * 1.625 : size.pick(30, 36, 42, 54))
            .frame(height: size.height)
            .overlay(alignment: .trailing) {
                GlassSwap(model.state) {
                    switch model.state {
                    case .idle: icon ?? AnyView(GlassIcon("action-arrow", size: size.icon))
                    case .pending:
                        GlassSpinner(width: size.icon * 2.5 / 24).frame(
                            width: size.icon * 0.75, height: size.icon * 0.75)
                    case .success: GlassCheck()
                    }
                }.frame(width: size.icon, height: size.icon)
                    .frame(width: size.height, height: size.height).offset(x: idle ? 0 : -3)
            }
            .animation(still ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3), value: label)
            .animation(still ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.3), value: idle)
        }
        .buttonStyle(style)
        .glassTempo(.quick)
        .accessibilityLabel(title).accessibilityValue(idle && !model.failed ? "" : label)
        .accessibilityAddTraits(idle ? [] : .updatesFrequently)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
        .glassSweepSource(turn)
        .onChange(of: frame) { _, rect in
            if let turn, sweep?.options.keep == nil { page?.adjust(keep: rect, for: turn) }
        }
        .onChange(of: model.state) { _, state in
            if state == .idle && model.failed, let turn { page?.cancel(turn) }
        }
        .onChange(of: resetKey) { _, _ in cancel() }
        .onDisappear { if external == nil && model.state == .pending { cancel() } }
    }
    private func cancel() {
        if let turn { page?.cancel(turn) }
        turn = nil
        model.reset()
    }
    private func run() {
        guard model.state == .idle else { return }
        touched = true
        if let sweep { turn = page?.begin(at: frame, options: sweep.options) }
        let token = turn
        model.run(
            resetAfter: resetAfter,
            onError: { error in
                if let token { page?.cancel(token) }
                onError(error)
            },
            onCancel: { [weak page] in
                if let token { page?.cancel(token) }
            },
            onSuccess: {
                if let token { page?.finish(token) }
                sweep?.change()
            },
            action: {
                try await action()
                if let token { await page?.strike(token) }
            })
    }
}
