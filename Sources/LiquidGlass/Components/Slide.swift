import SwiftUI
import Metal

struct SlideSpringState: Equatable {
    var x = GlassSpringState(0), tail = GlassSpringState(0), swell = GlassSpringState(0), press = GlassSpringState(0)
    var collapse = GlassSpringState(0), spin = GlassSpringState(0), dissolve = GlassSpringState(0),
        morph = GlassSpringState(0)
    var popX = GlassSpringState(0), popY = GlassSpringState(0)
    var greeted = false
    var swap = GlassSpringState(0), glow = GlassSpringState(0), spread = GlassSpringState(0)
    var light = GlassSpringState(0), hold = 0.0
    var hotspot = CGPoint.zero
    mutating func update(
        goal: Double, diameter: Double, dragging: Bool, homing: Bool, state: GlassActionState, dt: Double, still: Bool,
        springs: GlassTuning.Springs = .init(), tuning: GlassTuning = .init(), customIcon: Bool = false,
        lensOn: Bool = true
    ) -> Bool {
        var active = false
        func advance(_ v: inout GlassSpringState, _ to: Double, _ spring: GlassSpring) {
            if still { v = GlassSpringState(to) } else if v.step(to: to, spring: spring, dt: dt) { active = true }
        }
        advance(&x, goal, dragging ? springs.drag : homing ? .init(22, 0.75) : springs.slide)
        let open = lensOn && !still && (dragging || abs(x.x - goal) > diameter * 0.06)
        advance(&press, open ? 1 : 0, springs.press)
        advance(&tail, x.x, .init(17, 0.8))
        advance(&swell, dragging && !still ? 1 : 0, .init(24, 0.32))
        advance(&collapse, state == .idle ? 0 : 1, .init(13.4, 1))
        let success = state == .success && collapse.x > 0.99
        let g = tuning.glow.resolved(for: .init(width: diameter, height: diameter), brief: true)
        let l = tuning.light
        if success && !greeted && !still {
            popX.velocity += 29
            popY.velocity += 18.7
            hold = g.hold
            spread = GlassSpringState(0)
        }
        let lit = hold > 0 && !still
        hold = max(0, hold - dt)
        advance(&glow, lit ? 1 : 0, .init(lit ? g.riseSpeed : g.fadeSpeed, 1))
        if lit || glow.x > 0.004 { advance(&spread, 1, .init(g.spreadSpeed, 1)) }
        let down = dragging && !still && l.on
        advance(&light, down ? l.press : 0, .init(period: down ? l.rise : l.fade, bounce: down ? l.riseBounce : 0))
        greeted = success
        let spinGoal = state == .pending && collapse.x > 0.6
        advance(&spin, spinGoal ? 1 : 0, .init(spinGoal ? 18 : 40, 1))
        let filled = success || (state != .success && dissolve.x > 0.5 && collapse.x > 0.75)
        advance(&dissolve, filled ? 1 : 0, .init(40, 1))
        advance(&morph, success ? 1 : 0, .init(20, 1))
        advance(&swap, filled ? 1 : 0, .init(customIcon ? 30 : 40, 1))
        advance(&popX, 0, springs.hoverX)
        advance(&popY, 0, springs.hoverY)
        return active || hold > 0
    }
    static func dragGoal(_ x: Double, diameter: Double, travel: Double) -> Double {
        x < 0 ? 4 * x / (diameter / 2 - x) : min(x, travel)
    }
    static func shouldConfirm(_ distance: Double, travel: Double, threshold: Double, velocity: Double) -> Bool {
        guard travel > 0 else { return false }
        let fraction = distance / travel
        return fraction >= clamp(threshold) || (fraction >= 0.5 && velocity >= 600)
    }
}

@MainActor public struct GlassSlideToConfirm: View {
    let title: String
    let pending, success, error: String?
    let threshold, resetAfter: Double
    let hint, shimmer, fill, mirror, disabled: Bool
    let icon: AnyView?
    let size: GlassSize
    let color, ink: Color
    private var paint: ((Double) -> AnyView)?
    let onError: @MainActor (Error) -> Void
    let action: @MainActor () async throws -> Void
    let external: GlassActionController?
    let sweep: GlassActionSweep?
    @Environment(\.glassSweepController) private var page
    @State private var token: UUID?
    @State private var frame = CGRect.zero
    @State private var local = GlassActionController()
    @State private var state = SlideSpringState()
    @State private var clock = GlassFrameClock()
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassViewport) private var viewport
    @State private var goal = 0.0
    @Environment(\.scenePhase) private var phase
    @State private var visible = true
    @State private var shimmerStart = Date.now
    @State private var touched = false
    @State private var committed = false
    @State private var submitted = false
    @State private var homing = false
    @State private var start: Double?
    @State private var pointer: CGPoint?
    @State private var lastStatus = ""
    @State private var releases = [(Double, Double)]()
    @State private var holding = false
    @State private var kick = 0
    @GestureState private var dragging = false
    @FocusState private var focused: Bool
    @State private var keyboardFocus = false
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.isEnabled) private var enabled
    public init(
        _ title: String, pendingLabel: String? = nil, successLabel: String? = nil, errorLabel: String? = nil,
        threshold: Double = 0.9, resetAfter: TimeInterval = 0, hint: Bool = true, shimmer: Bool = true,
        icon: AnyView? = nil,
        size: GlassSize = .md, fill: Bool = true, fillColor: Color = .glassBlue, fillInk: Color = .white,
        mirror: Bool = false,
        disabled: Bool = false, controller: GlassActionController? = nil, sweep: GlassActionSweep? = nil,
        onConfirmError: @escaping @MainActor (Error) -> Void = { _ in },
        onConfirm: @escaping @MainActor () async throws -> Void
    ) {
        self.title = title
        pending = pendingLabel
        success = successLabel
        error = errorLabel
        self.threshold = threshold
        self.resetAfter = resetAfter
        self.hint = hint
        self.shimmer = shimmer
        self.icon = icon
        self.size = size
        self.fill = fill
        self.color = fillColor
        ink = fillInk
        self.mirror = mirror
        self.disabled = disabled
        external = controller
        self.sweep = sweep
        self.onError = onConfirmError
        action = onConfirm
    }
    /// Replace the pulled fill with custom SwiftUI artwork. The argument
    /// ranges from 0 to 1 as the thumb moves. The lens samples the same
    /// artwork, and fillColor remains the tint of the success state.
    public func glassSlideFill<Fill: View>(@ViewBuilder _ artwork: @escaping (Double) -> Fill) -> Self {
        var result = self
        result.paint = { AnyView(artwork($0)) }
        return result
    }

    var model: GlassActionController { external ?? local }
    var height: Double { size.pick(40, 48, 56, 96) }
    var d: Double { height - 8 }
    var label: String { model.failed ? error ?? title : title }
    var available: Bool { enabled && !disabled && !committed && model.state == .idle }
    var status: String {
        model.state == .pending ? pending ?? "" : model.state == .success ? success ?? "" : lastStatus
    }
    private var shimmers: Bool {
        shimmer && !still && !model.failed && !disabled && enabled && visible && phase != .background
    }
    private struct Hint: Equatable { var active: Bool, pace: GlassTuning.Slide }
    struct Goal: Equatable {
        var x: Double
        var dragging, holding, committed: Bool
        var action: GlassActionState
        var kick: Int
        var travel: Double
    }
    public var body: some View {
        GeometryReader { g in
            let w = g.size.width, t = max(1, w - height)
            let layout = SlideGeometry(width: w, height: height, state: state, dragging: dragging && start != nil)
            let cue = Hint(
                active: !touched && hint && !still && enabled && !disabled && visible && phase != .background,
                pace: tuning.slide)
            let target = Goal(
                x: goal, dragging: dragging && start != nil, holding: holding, committed: committed,
                action: model.state, kick: kick, travel: t)
            ZStack(alignment: .leading) {
                bed(layout)
                thumb(layout, in: g.frame(in: .global))
                mark.offset(x: layout.head + 4)
            }.frame(width: w, height: height, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(gesture(t))
                .glassPointerChanges { pointer = $0.location }
                .onContinuousHover { phase in
                    if case let .active(p) = phase { pointer = p } else { pointer = nil }
                }
                .overlay {
                    if focused && keyboardFocus {
                        Canvas { context, size in
                            let rect = CGRect(origin: .zero, size: size)
                            let ring = Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: rect.height / 2 - 1)
                            let gap = Path(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerRadius: rect.height / 2 - 3)
                            context.stroke(gap, with: .color(.white), lineWidth: 2)
                            context.stroke(ring, with: .color(.glassBlue), lineWidth: 2)
                        }
                        .padding(-4).allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .focusable(!disabled && enabled).focusEffectDisabled(keyboardFocus).focused($focused)
                .onKeyPress(
                    keys: [
                        .space, .return, .leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .pageUp, .pageDown,
                    ], phases: [.down, .up, .repeat]
                ) { key in
                    handleKey(key, t)
                }
                .onChange(of: focused) { _, on in
                    if !on {
                        keyboardFocus = false
                        release()
                    }
                }
                .onChange(of: dragging) { _, on in
                    if !on {
                        start = nil
                        release()
                    }
                }
                .onChange(of: model.state) { _, v in
                    if v == .idle {
                        homing = true
                        committed = false
                        goal = 0
                    } else if !status.isEmpty {
                        lastStatus = status
                    }
                }
                .onChange(of: g.frame(in: .global), initial: true) { _, f in frame = f }
                .task(id: target) { await update(target) }
                .task(id: cue) {
                    guard cue.active && cue.pace.hintEvery > 0 else { return }
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .seconds(max(0.1, cue.pace.hintEvery))) } catch { return }
                        guard available, !dragging && !holding else { continue }
                        state.x.velocity = cue.pace.hintSpeed * d
                        kick += 1
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(title)
                .accessibilityValue(
                    model.state == .idle
                        ? "\(Int((clamp(state.x.x/t)*100).rounded()))%" : status.isEmpty ? "100%" : status
                )
                .accessibilityAdjustableAction { dir in
                    guard available else { return }
                    goal = clamp(goal + (dir == .increment ? 0.1 : -0.1), 0, 1)
                    if goal >= 0.999 { commit() }
                }
                .accessibilityAction(named: Text("Confirm")) { commit() }
        }
        .glassFont(size: size.pick(13, 14, 15, 20), weight: .medium)
        .frame(minWidth: height + 24).frame(height: height)
        .opacity(!enabled || disabled ? 0.4 : 1)
        .onGeometryChange(for: Bool.self, of: { $0.glassVisibleShare > 0 }) { visible = $0 }
        .onChange(of: shimmers, initial: true) { _, on in
            if on { shimmerStart = .now }
        }
        .glassSweepSource(token, endingSlide: true)
        .task(id: touched) {
            guard let sweep, let page, !still, !touched, sweep.options.warm > 0 else { return }
            do { try await Task.sleep(for: .milliseconds(sweep.options.warm)) } catch { return }
            if !page.isPlaying { page.warmSweep() }
        }
        .onDisappear {
            if let token, model.state != .success && (external == nil || model.state == .idle) { page?.cancel(token) }
            if external == nil { local.reset() }
            committed = false
            holding = false
            goal = 0
        }
    }
    private func gesture(_ t: Double) -> some Gesture {
        DragGesture(minimumDistance: 0).updating($dragging) { _, v, _ in v = true }
            .onChanged { v in
                guard available else { return }
                if start == nil {
                    guard abs(v.startLocation.x - 4 - d / 2 - state.x.x) <= d / 2 + 10 else { return }
                    touched = true
                    keyboardFocus = false
                    focused = true
                    homing = false
                    start = state.x.x
                    releases = [(v.time.timeIntervalSinceReferenceDate, state.x.x)]
                    state.hotspot = CGPoint(
                        x: v.startLocation.x - height / 2 - state.x.x, y: v.startLocation.y - height / 2)
                }
                let x = (start ?? 0) + v.translation.width
                let time = v.time.timeIntervalSinceReferenceDate
                releases.append((time, x))
                while releases.count > 2 && time - releases[0].0 > 0.08 { releases.removeFirst() }
                if x >= t {
                    commit()
                    self.start = nil
                    return
                }
                goal = SlideSpringState.dragGoal(x, diameter: d, travel: t) / t
            }
            .onEnded { v in
                guard let start, available else { return }
                let x = start + v.translation.width
                let first = releases.first ?? (0, x)
                let dt = v.time.timeIntervalSinceReferenceDate - first.0
                let speed = dt > 0 && dt <= 0.16 ? (x - first.1) / dt : 0
                if SlideSpringState.shouldConfirm(x, travel: t, threshold: threshold, velocity: speed) {
                    commit()
                } else {
                    goal = 0
                }
                self.start = nil
            }
    }
    private func release() {
        if !committed {
            goal = 0
            holding = false
        }
    }
    private func commit() {
        guard available else { return }
        touched = true
        holding = false
        submitted = false
        committed = true
        goal = 1
    }
    private func handleKey(_ e: KeyPress, _ t: Double) -> KeyPress.Result {
        guard available else { return .ignored }
        guard !dragging && start == nil else { return .handled }
        keyboardFocus = true
        touched = true
        if e.key == .space || e.key == .return {
            if e.phase == .up {
                release()
            } else if e.phase == .down {
                goal = clamp(state.x.x / t)
                holding = true
            }
        } else if e.phase != .up {
            if holding {
                holding = false
                goal = 0
            }
            switch e.key {
            case .home: goal = 0
            case .end: goal = 1
            case .pageUp: goal += 0.25
            case .pageDown: goal -= 0.25
            case .rightArrow, .upArrow: goal += 0.1
            default: goal -= 0.1
            }
            goal = clamp(goal)
            if goal >= 0.999 { commit() }
        }
        return .handled
    }
    private func update(_ target: Goal) async {
        var value = target.x
        await animateFrames { age, step in
            let t = target.travel
            let dt = clock.tick(age: age, step: step)
            if target.holding { value = min(1, value + dt / max(0.01, tuning.slide.holdDuration)) }
            if target.holding && (value >= 1 || still) {
                commit()
                return false
            }
            let locked = target.committed || (homing && state.collapse.x > 0.09)
            let moving = state.update(
                goal: locked ? t : value * t, diameter: d, dragging: target.dragging || target.holding,
                homing: homing, state: target.action, dt: dt, still: still,
                springs: tuning.springs, tuning: tuning, customIcon: icon != nil, lensOn: touched)
            if touched, !still, !homing, !submitted, let sweep, let page, model.state == .idle {
                let source = GlassSweepSource(frame, options: sweep.options, endingSlide: true)
                let progress = clamp(state.x.x / t)
                if progress > 0 || token != nil {
                    token = page.pullPage(progress, at: source.frame, options: source.options)
                }
            }
            if target.committed && committed && !submitted && model.state == .idle && abs(state.x.x - t) <= d * 0.06 {
                // Consume the gesture before running user code. A timed reset
                // can publish idle before SwiftUI cancels this animation task.
                submitted = true
                submit()
            }
            if !moving && homing {
                homing = false
                submitted = false
            }
            let active = moving || target.holding || (locked && homing)
            if !active { clock.reset() }
            return active
        }
    }
    private func submit() {
        if let sweep {
            let source = GlassSweepSource(frame, options: sweep.options, endingSlide: true)
            token = page?.begin(at: source.frame, options: source.options)
        }
        let id = token
        model.run(
            resetAfter: resetAfter,
            onError: { error in
                if let id { page?.cancel(id) }
                homing = true
                committed = false
                goal = 0
                onError(error)
            },
            onCancel: { [weak page] in
                if let id { page?.cancel(id) }
            },
            onSuccess: {
                if let id { page?.finish(id) }
                sweep?.change()
            },
            action: {
                try await action()
                if let id {
                    await page?.strike(id, beforeBeat: { model.showSuccess() })
                } else if let delay = sweep?.options.fallbackBeat, delay > 0 {
                    model.showSuccess()
                    try await Task.sleep(for: .milliseconds(delay))
                }
            })
    }
    private var statusText: some View {
        GlassText(status, size: size.pick(13, 14, 15, 20), weight: .medium, lineHeight: size.pick(19.5, 20, 22.5, 30))
    }
    private var copy: some View {
        Text(label).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 8)
    }
    @ViewBuilder private func bed(_ layout: SlideGeometry, at sample: Date? = nil) -> some View {
        let c = clamp(state.collapse.x)
        let dark = scheme == .dark
        let accent = dark ? Color.white : Color.black
        let glint = shimmers
        let plain = Color(glassHex: dark ? 0xd4d4d4 : 0x525252)
        let dim = Color(glassHex: dark ? 0x737373 : 0xa3a3a3)
        let text = model.failed ? Color.red : glint ? dim : plain
        ZStack(alignment: .trailing) {
            layout.outline(fill: false).fill(accent.opacity(dark ? 0.1 : 0.06))
                .opacity(1 - clamp(state.dissolve.x))
            if layout.labelOpacity > 0.001 {
                copy.foregroundStyle(text)
                    .overlay {
                        if glint {
                            if let sample {
                                shimmerLabel(at: sample)
                            } else {
                                TimelineView(.animation(minimumInterval: 1 / 60)) { t in
                                    shimmerLabel(at: t.date)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity).padding(.leading, height)
                    .offset(x: layout.shift).opacity(layout.labelOpacity)
            }
            if fill && layout.fillOpacity > 0.01 {
                ZStack {
                    if let paint {
                        paint(layout.progress).allowsHitTesting(false)
                    } else {
                        color
                    }
                    copy.foregroundStyle(ink).frame(maxWidth: .infinity).padding(.leading, height)
                        .offset(x: layout.shift).opacity(layout.labelOpacity)
                }
                .frame(width: layout.width, height: height + 16)
                .mask { layout.outline(fill: true).fill().offset(y: 8) }
                .opacity(layout.fillOpacity)
            }
            if c > 0.5 && !status.isEmpty {
                Group {
                    if sample != nil { statusText } else { GlassSwap(status) { statusText } }
                }
                .lineLimit(1).foregroundStyle(dark ? .white : Color(glassHex: 0x171717))
                .fixedSize()
                .opacity(smooth(0.5, 1, c))
                .offset(x: layout.trackStart - layout.width - 12)
            }
        }
        .frame(width: layout.width, height: height)
        .accessibilityHidden(true)
    }
    private func shimmerLabel(at time: Date) -> some View {
        copy.foregroundStyle(scheme == .dark ? .white : .black).mask {
            GeometryReader { g in
                let band = tuning.slide.band(
                    at: time.timeIntervalSince(shimmerStart), width: max(0, g.size.width - 16),
                    letters: label.utf16.count)
                LinearGradient(colors: [.clear, .black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: band.width)
                    .offset(x: 8 + band.center - band.width / 2)
            }
        }.allowsHitTesting(false)
    }
    @ViewBuilder private func thumb(_ layout: SlideGeometry, in box: CGRect) -> some View {
        let f = lens(layout)
        if shimmers && state.press.x > 0.05 && layout.labelOpacity > 0.001 {
            // A held lens needs a fresh picture even after its springs stop.
            TimelineView(.animation(minimumInterval: 1 / 60)) { t in
                renderThumb(f, layout, in: box, at: t.date)
            }
        } else {
            renderThumb(f, layout, in: box, at: .now)
        }
    }
    private func renderThumb(_ f: GlassFrame, _ layout: SlideGeometry, in box: CGRect, at time: Date) -> some View {
        let bg = state.press.x > 0.001 ? texture(f, layout, at: time) : nil
        return GlassRaster(frame: f, custom: bg, customOrigin: box.origin)
            .offset(x: f.box.minX)
            .allowsHitTesting(false)
    }
    private func lens(_ layout: SlideGeometry) -> GlassFrame {
        let p = clamp(state.press.x, -0.12, 1.15), pc = clamp(p), dark = scheme == .dark
        let w = d * (1 + 0.12 * p) * layout.scaleX * (1 + 0.12 * state.popX.x)
        let h = d * (1 + 0.12 * p) * layout.scaleY * (1 + 0.12 * state.popY.x)
        let rect = CGRect(x: layout.center - w / 2, y: (height - h) / 2, width: w, height: h)
        let rgba = color.rgba(dark)
        let blend = clamp(state.dissolve.x)
        let tint = Color(
            .sRGB, red: mix(1, Double(rgba.x), blend), green: mix(1, Double(rgba.y), blend),
            blue: mix(1, Double(rgba.z), blend))
        let o = GlassOptics(
            tintColor: tint, clearBlur: mix(4, 0.35, pc), clearBlurEdge: mix(4, 2.2, pc),
            dispersion: 0.12 * pc, magnify: 0.12 * pc, mirror: mirror ? 1 : 0)
        var f = GlassFrame(
            box: rect, scale: min(scale, 2), dark: dark, surface: surface ?? (dark ? .black : .white), tint: 1 - pc,
            optics: o, restHeight: d)
        let spill: Double = model.state != .idle || state.glow.x > 0.004 ? 72 : 0
        f.pad = EdgeInsets(
            top: ceil(d * 0.3 + 6) + spill, leading: ceil(d * 0.75 + 28) + spill, bottom: ceil(d * 1.1 + 8) + spill,
            trailing: ceil(d * 0.75 + 28) + spill)
        if f.optics.bendMode == .radial { f.viewport = viewport }
        f.tuning = tuning
        f.designHeight = 80
        let glow = tuning.glow.resolved(for: .init(width: d, height: d), brief: true)
        f.pointer = pointer.map { CGPoint(x: $0.x - rect.midX, y: $0.y - rect.midY) }
        f.lightPoint = state.hotspot
        f.light = clamp(state.light.x)
        f.flash = state.glow.x > 0.004 ? state.glow.x * glow.amount : 0
        f.glowPoint = .zero
        f.glowHeight = d
        f.glowRadius = glow.radius(height: 1, progress: state.spread.x, choice: false)
        f.haloAmount = glow.halo
        f.showHalo = f.flash > 0
        f.overrides = .init(
            bevel: mix(33.6, 55.8, pc), refraction: mix(6, 37, pc) * 0.9 * mix(0.06, 1, pc),
            strength: 1, shadow: 0.12 * mix(0.55, 1, pc), shadowSoftness: 30.6 * mix(0.6, 1, pc),
            shadowOffset: 19.8 * mix(0.5, 1, pc), edgeClear: 0)
        return f
    }
    private func texture(_ f: GlassFrame, _ layout: SlideGeometry, at time: Date) -> MTLTexture? {
        let image = ImageRenderer(
            content: bed(layout, at: time)
                .glassFont(size: size.pick(13, 14, 15, 20), weight: .medium)
                .offset(x: -f.canvas.minX, y: -f.canvas.minY)
                .frame(width: f.canvas.width, height: f.canvas.height, alignment: .topLeading)
                .environment(\.colorScheme, scheme))
        image.scale = f.scale
        guard let cg = image.cgImage else { return nil }
        return GlassRenderer.shared?.texture(cg)
    }
    private func glyph(_ t: Double, side: Double) -> some View {
        Path { path in
            let k = side / 24
            path.move(to: CGPoint(x: mix(9.5, 4.5, t) * k, y: mix(5.5, 12.75, t) * k))
            path.addLine(to: CGPoint(x: mix(16, 10.5, t) * k, y: mix(12, 18.75, t) * k))
            path.addLine(to: CGPoint(x: mix(9.5, 19.5, t) * k, y: mix(18.5, 5.25, t) * k))
        }.stroke(
            style: StrokeStyle(lineWidth: side * (icon == nil ? 2.25 : 2.5) / 24, lineCap: .round, lineJoin: .round)
        )
        .frame(width: side, height: side)
    }
    private var mark: some View {
        let t = clamp(state.morph.x), spin = clamp(state.spin.x), v = clamp(state.swap.x)
        let side = size.pick(16.0, 18, 20, 32)
        let moving = dragging || state.press.x > 0.5
        let color = moving ? (fill ? ink : scheme == .dark ? .white : .black) : Color(glassHex: 0x171717)
        return ZStack {
            if v < 1 && spin < 1 {
                Group {
                    if let icon {
                        icon.frame(width: side, height: side).scaleEffect(1 - 0.75 * v).blur(radius: 4 * v)
                    } else {
                        glyph(t, side: side)
                    }
                }
                .foregroundStyle(color).opacity((1 - spin) * (1 - v))
                .shadow(color: .white.opacity(mirror ? 0.35 * clamp(state.press.x) : 0), radius: 5)
            }
            if v > 0 {
                glyph(icon == nil ? t : 1, side: side)
                    .foregroundStyle(ink).opacity((1 - spin) * v)
                    .scaleEffect(icon == nil ? 1 : 0.25 + 0.75 * v)
                    .blur(radius: icon == nil ? 0 : 4 * (1 - v))
            }
            if spin > 0.001 {
                GlassSpinner(width: side * 2.5 / 24, arc: 0.8)
                    .frame(width: side * 0.75, height: side * 0.75)
                    .foregroundStyle(color).opacity(spin)
            }
        }
        .frame(width: d, height: d).accessibilityHidden(true)
    }
}
