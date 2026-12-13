import SwiftUI
import Metal

@MainActor @Observable public final class GlassSweepController {
    struct Turn: Identifiable {
        var id = UUID()
        var at: CGRect
        var options: SweepOptions
        var start = CACurrentMediaTime()
        var ready: Double?
        var pulled: Double?
        var idleGather = 0.0
        var exitSample: SweepSample?
        var rate: Double { clamp(gatherOnly ? gatherOptions.rate : options.rate, 0.01, 10) }
        var timeline: SweepTimeline {
            var t = SweepTimeline(settings: options)
            t.fromDrag = drag ?? pulled
            return t
        }
        func sample(_ now: Double) -> SweepSample {
            if let release {
                let age = (now - release) * rate
                if canceled {
                    let by = pow(1 - clamp(age / 0.32), max(0.1, options.wave.returnSpeed))
                    return (exitSample ?? .init()).scaled(by)
                }
                return timeline.running(ms: age * 1000)
            }
            if let manual { return manual }
            if gatherOnly { return gatherOptions.sample(ms: (now - start) * rate * 1000, from: idleGather) }
            if drag != nil { return timeline.initial }
            if let ready { return timeline.snapping(ms: (now - ready) * rate * 1000) }
            return timeline.waiting(ms: (now - start) * rate * 1000)
        }
        var release: Double?
        var canceled = false
        var drag: Double?
        var manual: SweepSample?
        var automaticOverlay = true
        var frozen = false
        var gatherOnly = false
        var gatherOptions = GATHER
        var original: GlassPicture?
    }
    private(set) var turn: Turn?
    @ObservationIgnored var capture: ((SweepOptions) -> GlassPicture?)?
    @ObservationIgnored var bounds = CGRect.zero
    @ObservationIgnored var exclusions: [CGRect] = []
    @ObservationIgnored private var cleanup: Task<Void, Never>?
    @ObservationIgnored var reduced = false
    /// Supply a picture in host coordinates to substitute a custom canvas or
    /// mask private data. Returning nil disables the page texture.
    @ObservationIgnored public var snapshot: ((CGSize, Double) -> CGImage?)?
    public init(snapshot: ((CGSize, Double) -> CGImage?)? = nil) { self.snapshot = snapshot }
    public var isPlaying: Bool { turn != nil }
    public func warmSweep() {
        guard !reduced else { return }
        _ = GlassRenderer.shared?.pipeline(.gather)
        _ = GlassRenderer.shared?.pipeline(.wave)
        _ = GlassRenderer.shared?.pipeline(.waveFilter)
        _ = GlassRenderer.shared?.pipeline(.band)
    }
    /// Warm pipelines after an idle delay, without taking a picture or retaining a view.
    @discardableResult public func warmSweep(after delay: TimeInterval) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, delay))) } catch { return }
            guard !Task.isCancelled, self?.isPlaying == false else { return }
            self?.warmSweep()
        }
    }

    /// Convert all host rectangles from SwiftUI's global point space at the same instant.
    private func localOptions(_ options: SweepOptions, origin: CGRect) -> SweepOptions {
        var opts = options
        let x = -bounds.minX, y = -bounds.minY
        opts.skip = localExclusions(opts.skip)
        opts.keep = opts.keep?.offsetBy(dx: x, dy: y) ?? origin
        opts.under = opts.coverSource ? nil : opts.under?.offsetBy(dx: x, dy: y) ?? opts.keep
        if let focus = opts.focus { opts.focus = CGPoint(x: focus.x + x, y: focus.y + y) }
        if opts.above > 0 { opts.above = max(0, opts.above + y) }
        if opts.above >= origin.midY { opts.above = 0 }
        if opts.span == nil {
            var span = min(bounds.width, bounds.height)
            if opts.from == .center && opts.above < origin.midY {
                span = min(span, (origin.midY - opts.above) / max(0.01, opts.rippleSettings.reach))
            }
            opts.span = max(1, span)
        }
        return opts
    }

    /// Origin and keep rectangles are expressed in global SwiftUI points.
    /// A pending pull on this control hands its existing snapshot to the sweep.
    @discardableResult public func begin(at frame: CGRect, options: SweepOptions = .init()) -> UUID? {
        guard !reduced, capture != nil else { return nil }
        let local = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        let opts = localOptions(options, origin: local)
        if var active = turn {
            guard let amount = active.drag, active.release == nil, active.at.intersects(local) || active.at == local
            else { return nil }
            active.options = opts
            active.at = local
            active.start = CACurrentMediaTime()
            active.drag = nil
            active.pulled = amount
            turn = active
            return active.id
        }
        cleanup?.cancel()
        var t = Turn(at: local, options: opts)
        guard let original = capture?(opts) else { return nil }
        t.original = original
        t.start = CACurrentMediaTime()
        turn = t
        return t.id
    }

    /// Call while dragging a slider. Pass zero to release without confirming.
    /// Pass the same anchor to sweepPage to continue from the current displacement.
    @discardableResult public func pullPage(
        _ amount: Double, at frame: CGRect, options: SweepOptions = .init()
    ) -> UUID? {
        guard amount.isFinite, options.drag > 0 else { return nil }
        if turn == nil && amount > 0 {
            guard let token = begin(at: frame, options: options) else { return nil }
            turn?.drag = clamp(amount)
            return token
        }
        let local = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        guard let active = turn, active.drag != nil, active.release == nil,
            active.at.intersects(local) || active.at == local
        else { return nil }
        if amount <= 0 {
            cancel(active.id)
            return nil
        }
        turn?.drag = clamp(amount)
        return active.id
    }

    private func localExclusions(_ rectangles: [CGRect]) -> [CGRect] {
        (rectangles + exclusions).compactMap { rect in
            let clipped = rect.intersection(bounds)
            guard !clipped.isNull, !clipped.isEmpty else { return nil }
            return clipped.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        }
    }

    /// Availability of a mounted capture host and the Metal gather effect.
    /// A custom snapshot provider can still decline the actual capture.
    public var canGather: Bool { !reduced && capture != nil && GlassRenderer.shared != nil }

    /// Prepare the effect without capturing the page.
    public func warmLean() {
        if !reduced { _ = GlassRenderer.shared?.pipeline(.gather) }
    }

    /// Drive the distortion from your own clock, at a global SwiftUI point.
    /// Use zero refreshInterval for static content or refresh it by hand.
    public func leanPage(
        at point: CGPoint, options: GlassGatherOptions = .init(),
        refreshInterval: TimeInterval = 0.12, automaticOverlay: Bool = true
    ) -> GlassPageLean? {
        let frame = CGRect(origin: point, size: .zero)
        guard let id = startGather(at: frame, options: options, manual: true) else { return nil }
        turn?.automaticOverlay = automaticOverlay
        if refreshInterval.isFinite, refreshInterval > 0 {
            cleanup = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(clamp(refreshInterval, 1 / 60, 3600))) } catch { return }
                    guard let self, isActiveLean(id), let sample = turn?.manual, turn?.frozen == false else { return }
                    if sample.gather > 0 || sample.haze > 0 || sample.ring > 0 { _ = refreshLean(id) }
                }
            }
        }
        return GlassPageLean(id: id, controller: self)
    }
    func isActiveLean(_ id: UUID) -> Bool {
        turn?.id == id && turn?.manual != nil && turn?.release == nil
    }
    func adjustLean(_ id: UUID, change: (inout SweepSample) -> Void) {
        guard isActiveLean(id), var updated = turn?.manual else { return }
        change(&updated)
        if updated != turn?.manual { turn?.manual = updated }
    }
    func refreshLean(_ id: UUID) -> Bool {
        guard isActiveLean(id), let t = turn, !t.frozen, let next = capture?(t.options),
            isActiveLean(id), turn?.frozen == false
        else { return false }
        turn?.original = next
        return true
    }
    func freezeLean(_ id: UUID) {
        guard isActiveLean(id) else { return }
        cleanup?.cancel()
        turn?.frozen = true
    }
    func endLean(_ id: UUID) {
        if isActiveLean(id) { stop() }
    }
    func pageMoved() {
        if let t = turn, t.gatherOnly, !t.frozen { stop() }
    }

    /// Run a single ripple at a global SwiftUI point.
    @discardableResult public func gatherPage(at point: CGPoint, options: GlassGatherOptions = .init()) -> UUID? {
        gather(at: CGRect(origin: point, size: .zero), options: options)
    }

    /// Play just the gathering ripple, as when a toast arrives.
    @discardableResult public func gather(at frame: CGRect, options: GlassGatherOptions = .init()) -> UUID? {
        startGather(at: frame, options: options, manual: false)
    }
    private func startGather(at frame: CGRect, options: GlassGatherOptions, manual: Bool) -> UUID? {
        guard canGather, turn == nil || turn?.gatherOnly == true,
            frame.midX.isFinite, frame.midY.isFinite
        else { return nil }
        let at = frame.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        var o = SweepOptions(from: .center, look: .band)
        o.keep = options.keep?.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        o.keepPadding = 0
        o.keepRadius = options.keepRadius
        o.keepSoftness = max(0, options.soft)
        o.skip = localExclusions(options.skip)
        o.above = options.above > 0 ? max(0, options.above - bounds.minY) : 0
        var t = Turn(at: at, options: o)
        t.idleGather = turn?.sample(CACurrentMediaTime()).gather ?? 0
        guard let original = capture?(o) else { return nil }
        cleanup?.cancel()
        t.gatherOnly = true
        t.gatherOptions = options
        t.original = original
        t.start = CACurrentMediaTime()
        if manual { t.manual = SweepSample() }
        turn = t
        if !manual { schedule(t.id, after: (options.attack + options.run) / 1000 / t.rate) }
        return t.id
    }

    /// Wait for the full gather and the task, then finish with the short, faster pull.
    public func strike(_ token: UUID) async {
        await strike(token, beforeBeat: {})
    }

    func strike(_ token: UUID, beforeBeat: @MainActor () -> Void) async {
        guard let t = turn, t.id == token, !t.canceled, t.release == nil, t.ready == nil else { return }
        let wait = t.timeline.waitAfterWork(ms: (CACurrentMediaTime() - t.start) * t.rate * 1000) / t.rate
        let beat = max(0, t.options.beat) / t.rate
        do {
            try await Task.sleep(for: .milliseconds(max(0, wait - beat)))
            if beat > 0 {
                guard turn?.id == token, turn?.release == nil, !Task.isCancelled else { return }
                beforeBeat()
                try await Task.sleep(for: .milliseconds(beat))
            }
        } catch {
            cancel(token)
            return
        }
        guard turn?.id == token, turn?.release == nil else { return }
        turn?.ready = CACurrentMediaTime()
        do { try await Task.sleep(for: .milliseconds(t.timeline.snapLength / t.rate)) } catch { cancel(token) }
    }

    public func finish(_ token: UUID) {
        guard var t = turn, t.id == token, !t.canceled, t.release == nil else { return }
        // Refresh if the initiating control or other page content changed while work ran.
        if !t.gatherOnly, let latest = capture?(t.options) {
            // Capturing can synchronously finish layout of a pending label.
            // Keep the last geometry, even if its width changed during capture.
            guard let active = turn, active.id == token, active.release == nil else { return }
            t = active
            t.original = latest
        }
        t.release = CACurrentMediaTime()
        turn = t
        schedule(token, after: t.timeline.duration / t.rate)
    }
    public func cancel(_ token: UUID) {
        guard var t = turn, t.id == token, !t.canceled else { return }
        let now = CACurrentMediaTime()
        t.exitSample = t.sample(now)
        t.canceled = true
        t.release = now
        turn = t
        schedule(token, after: 0.32 / t.rate)
    }
    /// Dismiss the picture immediately after the page has changed.
    public func dismiss() {
        guard turn?.release != nil, turn?.gatherOnly == false else { return }
        cleanup?.cancel()
        turn = nil
    }
    func adjust(keep rect: CGRect, for token: UUID) {
        guard var t = turn, t.id == token, !t.canceled, t.release == nil else { return }
        let box = rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        guard t.options.keep != box else { return }
        if t.options.under == t.options.keep { t.options.under = box }
        t.options.keep = box
        turn = t
    }
    private func schedule(_ id: UUID, after: Double) {
        cleanup?.cancel()
        cleanup = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(max(0, after)))
            guard !Task.isCancelled, self?.turn?.id == id else { return }
            self?.turn = nil
        }
    }
    public func stop() {
        cleanup?.cancel()
        turn = nil
    }
    func detach() {
        stop()
        capture = nil
        exclusions = []
    }
}

private struct SweepKey: EnvironmentKey { static let defaultValue: GlassSweepController? = nil }
public extension EnvironmentValues {
    var glassSweepController: GlassSweepController? {
        get { self[SweepKey.self] }
        set { self[SweepKey.self] = newValue }
    }
}

@MainActor public func sweepPage(
    controller: GlassSweepController?, at frame: CGRect, options: SweepOptions = .init(),
    work: @MainActor () async throws -> Void, change: @MainActor () -> Void
) async throws {
    let token = controller?.begin(at: frame, options: options)
    do {
        try await work()
        if let token { await controller?.strike(token) }
        try Task.checkCancellation()
        if let token { controller?.finish(token) }
        change()
    } catch {
        if let token { controller?.cancel(token) }
        throw error
    }
}

private struct SweepExclusions: PreferenceKey {
    static var defaultValue: [CGRect] { [] }
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value += nextValue() }
}

@MainActor public struct GlassSweepHost<Content: View>: View {
    @State private var own = GlassSweepController()
    let controller: GlassSweepController?
    let content: Content
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.scenePhase) private var phase
    @Environment(\.glassSource) private var source
    @Environment(\.glassReducedMotion) private var still
    public init(controller: GlassSweepController? = nil, @ViewBuilder content: () -> Content) {
        self.controller = controller
        self.content = content()
    }
    private var page: GlassSweepController { controller ?? own }
    public var body: some View {
        content.environment(\.glassSweepController, page)
            .onPreferenceChange(SweepExclusions.self) { page.exclusions = $0 }
            .transformPreference(SweepExclusions.self) { $0 = [] }
            .overlay {
                GeometryReader { g in
                    let frame = g.frame(in: .global)
                    let size = g.size
                    let dpr = min(scale, 2, sqrt(9_000_000 / max(1, size.width * size.height)))
                    PageCapture(
                        controller: page, frame: frame, scale: dpr, reduced: still, source: source,
                        overlay: AnyView(overlay(size: size, scale: dpr).environment(\.colorScheme, scheme))
                    )
                    .frame(width: size.width, height: size.height)
                    .onChange(of: frame) { _, _ in page.pageMoved() }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
            .simultaneousGesture(SpatialTapGesture().onEnded { _ in page.dismiss() })
            .onChange(of: still) { _, value in if value { page.stop() } }
            .onChange(of: phase) { _, phase in if phase != .active { page.stop() } }
            .onDisappear { page.detach() }
    }
    @ViewBuilder private func overlay(size: CGSize, scale: Double) -> some View {
        if let t = page.turn, t.automaticOverlay, !still {
            SweepOverlay(turn: t, size: size, scale: scale, dark: scheme == .dark, controller: page)
                .id(t.id)
        } else {
            Color.clear
        }
    }
}
public extension View {
    /// Keep this region live and out of a surrounding sweep or gather overlay.
    /// A registered backdrop supplies the pixels behind it in the captured image.
    func glassSweepExcluded(_ excluded: Bool = true) -> some View {
        background {
            GeometryReader { g in
                Color.clear.preference(key: SweepExclusions.self, value: excluded ? [g.frame(in: .global)] : [])
            }
        }
    }
    @MainActor func glassSweeps(_ controller: GlassSweepController? = nil) -> some View {
        GlassSweepHost(controller: controller) { self }
    }
}

@MainActor struct SweepOverlay: View {
    let turn: GlassSweepController.Turn
    let size: CGSize
    let scale: Double
    let dark: Bool
    let controller: GlassSweepController
    @State private var revealed: GlassPicture?
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: turn.manual != nil && turn.release == nil)) { _ in
            frame(CACurrentMediaTime())
        }
        .task(id: turn.release) {
            guard turn.options.look == .wave, turn.release != nil, !turn.canceled, !turn.gatherOnly else { return }
            // Let the binding update commit before reading the revealed page.
            do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
            guard controller.turn?.id == turn.id else { return }
            revealed = controller.capture?(turn.options)
        }
    }
    var origin: CGPoint {
        let point = CGPoint(x: turn.at.midX, y: turn.at.midY)
        switch turn.options.from {
        case .center: return point
        case .top: return CGPoint(x: point.x, y: turn.options.above)
        case .bottom: return CGPoint(x: point.x, y: size.height)
        case .left: return CGPoint(x: 0, y: point.y)
        case .right: return CGPoint(x: size.width, y: point.y)
        }
    }
    @ViewBuilder func frame(_ now: Double) -> some View {
        let since = max(0, now - (turn.release ?? now)) * turn.rate
        let o = turn.options
        let space = max(0, o.keepPadding)
        let window = o.keep?.insetBy(dx: -space, dy: -space)
        let d = GlassField(
            size: size, scale: scale, point: origin, keep: window, options: gatherOptions,
            keepRadius: o.keepRadius.map { $0 + space }, keepSoftness: o.keepSoftness)
        let sample = turn.sample(now)
        let running = turn.release != nil && !turn.canceled
        ZStack {
            if !running {
                lean(d, sample)
                if !turn.gatherOnly && turn.drag == nil && o.look == .band {
                    let band = GlassBand(
                        size: size, scale: scale, point: origin, options: o, time: (now - turn.start) * turn.rate,
                        dark: dark, phase: sample, released: false)
                    image(GlassRenderer.shared?.render(.band, size: band.pixels, uniforms: band.uniforms, textures: []))
                }
            } else if o.look == .wave {
                let wave = GlassWaveFrame(size: size, at: turn.at, options: o, time: since)
                ZStack {
                    if wave.radius <= wave.crossed {
                        oldPage(d, sample).mask { wave.mask().fill(style: FillStyle(eoFill: true)) }
                    }
                    GlassWaveLayer(wave: wave, picture: turn.original, revealed: revealed, scale: scale, dark: dark)
                }.mask { sourceMask(wave.keepOpacity) }
            } else {
                let band = GlassBand(
                    size: size, scale: scale, point: origin, options: o, time: (now - turn.start) * turn.rate,
                    dark: dark, phase: sample)
                oldPage(d, sample).mask {
                    band.mask().fill(style: FillStyle(eoFill: true))
                        .blur(radius: min(256, band.softness * 0.42), opaque: true)
                }.mask { sourceMask(band.keepOpacity) }
                image(GlassRenderer.shared?.render(.band, size: band.pixels, uniforms: band.uniforms, textures: []))
            }
        }.frame(width: size.width, height: size.height).clipped()
            .mask {
                if o.skip.isEmpty {
                    Rectangle()
                } else {
                    Canvas { context, size in
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                        context.blendMode = .destinationOut
                        for r in o.skip { context.fill(Path(r), with: .color(.white)) }
                    }
                }
            }
    }
    @ViewBuilder func sourceMask(_ opacity: Double) -> some View {
        if turn.options.from == .center, let under = turn.options.under, opacity > 0 {
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                context.blendMode = .destinationOut
                let extra = turn.options.under == turn.options.keep ? 4.0 : 0
                let r = clamp(turn.options.underRadius ?? .infinity, 0, min(under.width, under.height) / 2)
                context.fill(
                    Path(roundedRect: under.insetBy(dx: -extra, dy: -extra), cornerRadius: r + extra),
                    with: .color(.white.opacity(opacity)))
            }
        } else {
            Rectangle()
        }
    }
    @ViewBuilder func oldPage(_ field: GlassField, _ sample: SweepSample) -> some View {
        if let picture = turn.original {
            ZStack {
                image(picture.image)
                lean(field, sample)
            }
        }
    }
    @ViewBuilder func lean(_ field: GlassField, _ sample: SweepSample) -> some View {
        if sample.gather > 0.0001 || sample.haze > 0.0001 || sample.ring > 0.0001 {
            let top = clamp(turn.options.above, 0, size.height)
            image(
                field.draw(
                    turn.original?.lean, gather: sample.gather, haze: sample.haze, progress: sample.front,
                    ring: sample.ring)
            )
            .mask(alignment: .bottom) { Rectangle().frame(height: size.height - top) }
        }
    }
    @ViewBuilder func image(_ frame: CGImage?) -> some View {
        if let frame {
            Image(decorative: frame, scale: scale).resizable().frame(width: size.width, height: size.height)
        }
    }
    var gatherOptions: GlassGatherOptions {
        if turn.gatherOnly { return turn.gatherOptions }
        var g = turn.options.rippleSettings
        g.span = turn.options.span ?? min(size.width, size.height)
        return g
    }
}

/// Geometry for a page turn initiated by a button or by a slider's final disc.
/// The keep rectangle stays fixed while the page leans in toward the origin.
public struct GlassSweepSource: Sendable {
    public var frame: CGRect
    public var options: SweepOptions
    public init(_ frame: CGRect, options: SweepOptions = .init(), endingSlide: Bool = false) {
        self.frame = frame
        self.options = options
        if self.options.keep == nil { self.options.keep = frame }
        if endingSlide && options.from == .center {
            let side = min(frame.width, frame.height)
            self.frame = CGRect(x: frame.maxX - side, y: frame.midY - side / 2, width: side, height: side)
            if !options.coverSource && options.under == nil { self.options.under = self.frame.insetBy(dx: 4, dy: 4) }
        } else if !options.coverSource && options.under == nil {
            self.options.under = frame
        }
    }
}

public func sweepFrom(_ control: CGRect, from: SweepFrom = .top, endingSlide: Bool = false) -> GlassSweepSource {
    .init(control, options: .init(from: from), endingSlide: endingSlide)
}

@MainActor public func sweepPage(
    controller: GlassSweepController?, source: GlassSweepSource,
    work: @MainActor () async throws -> Void, change: @MainActor () -> Void
) async throws {
    try await sweepPage(controller: controller, at: source.frame, options: source.options, work: work, change: change)
}

private struct GlassSink: ViewModifier {
    var token: UUID?
    var endingSlide: Bool
    @Environment(\.glassSweepController) private var controller
    func body(content: Content) -> some View {
        let t = token.flatMap { token in
            controller?.turn.flatMap { turn in turn.id == token && turn.options.sink > 0 ? turn : nil }
        }
        TimelineView(.animation(paused: t == nil)) { _ in
            let amount = t?.sample(CACurrentMediaTime()).gather ?? 0
            let scale = t?.timeline.scale(lean: amount) ?? 1
            content.scaleEffect(scale, anchor: anchor(t))
        }
    }
    func anchor(_ turn: GlassSweepController.Turn?) -> UnitPoint {
        guard let turn, let keep = turn.options.keep, !keep.isEmpty, let bounds = controller?.bounds else {
            return .center
        }
        let x = (turn.at.midX - keep.minX) / keep.width, y = (turn.at.midY - keep.minY) / keep.height
        switch turn.options.from {
        case .top: return .init(x: x, y: (turn.options.above - keep.minY) / keep.height)
        case .bottom: return .init(x: x, y: (bounds.height - keep.minY) / keep.height)
        case .left: return .init(x: -keep.minX / keep.width, y: y)
        case .right: return .init(x: (bounds.width - keep.minX) / keep.width, y: y)
        case .center: return endingSlide ? .init(x: x, y: y) : .center
        }
    }
}
public extension View {
    /// Apply the configured sink scale to a custom sweep initiator.
    func glassSweepSource(_ token: UUID?, endingSlide: Bool = false) -> some View {
        modifier(GlassSink(token: token, endingSlide: endingSlide))
    }
}
