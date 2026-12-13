import SwiftUI

public extension GlassCanvasController {
    /// Repaint the picture without forcing a layout or a new reflection.
    func repaint() { if !isDisposed { repaintRevision &+= 1 } }

    /// While nearby content is moving, keep the last rim picture. Call again
    /// without arguments when it settles to blend into the new reflection.
    func surroundingsChanged(moving: Bool = false) {
        guard !isDisposed else { return }
        reflectionsPaused = moving
        if !moving { reflectionRevision &+= 1 }
    }

    /// Drive an animation using the same display clock as the components.
    /// Return false to finish, or cancel the returned task.
    @discardableResult func drive(
        _ step: @MainActor @escaping (TimeInterval) -> Bool
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            await animateFrames { _, dt in
                guard let self, !self.isDisposed else { return false }
                let more = step(dt)
                self.repaint()
                return more
            }
        }
    }

    /// Set a light at an offset from the lens center. For a flash outside the
    /// primary shape use the optional highlight with explicit radius and halo.
    func light(at point: CGPoint = .zero, amount: Double = 1, glow: GlassHighlight? = nil) {
        if !isDisposed { surfaceLight = SurfaceLightState(point: point, amount: clamp(amount), glow: glow) }
    }
    var lit: Bool { surfaceLight.amount > 0 || (surfaceLight.glow?.amount ?? 0) > 0 }

    /// Resolve a dynamic SwiftUI color to unpremultiplied sRGB components.
    static func resolveColor(_ color: Color, theme: ColorScheme = .light) -> SIMD4<Float> {
        color.rgba(theme == .dark)
    }

    /// Render a standalone surface. The pointer is local to the canvas. The
    /// caller controls step timing and invalidation when rendering offscreen.
    func render(
        _ spec: GlassSurfaceSpec, scale: Double = 2, theme: ColorScheme = .light,
        surface: Color? = nil, pointer: CGPoint? = nil, tuning: GlassTuning = .init()
    ) -> CGImage? {
        let start = CACurrentMediaTime()
        let origin = spec.origin ?? .zero
        guard let prepared = prepare(spec, scale: scale, theme: theme, origin: origin) else { return nil }
        let center = prepared.center(at: origin)
        surfaceCenter = center
        let light = lighting(for: prepared.lens, at: center)
        configure(prepared.storage)
        var frame = prepared.lens.frame(
            spec, scale: prepared.scale, theme: theme, surface: surface, tuning: tuning,
            light: light)
        frame.pointer = pointer.map { CGPoint(x: $0.x - frame.box.midX, y: $0.y - frame.box.midY) }
        let image = prepared.storage.render(
            prepared.lens, frame,
            viewport: spec.viewport ?? prepared.size, origin: origin, near: [], refresh: prepared.refresh,
            reduced: false, now: start, lightingOnly: false, deferReadback: false)
        if image != nil {
            record(seconds: CACurrentMediaTime() - start)
            spec.drawn?()
        } else {
            spec.lost?()
        }
        return image
    }
}

@MainActor private struct PreparedSurface {
    let lens: GlassSurfaceLens
    let storage: SurfaceStorage
    let size: CGSize
    let scale: Double
    let refresh: Bool
    let id = UUID()
    func center(at origin: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + lens.rect.midX, y: origin.y + lens.rect.midY)
    }
}

extension GlassCanvasController {
    func lighting(for lens: GlassSurfaceLens, at center: CGPoint) -> SurfaceLightState {
        guard let other = lens.lightOf, other !== self else { return surfaceLight }
        var light = other.surfaceLight
        if let from = other.surfaceCenter {
            light.point.x += from.x - center.x
            light.point.y += from.y - center.y
        }
        // Only the pointer light is shared. Each body keeps its own button flash.
        light.glow = surfaceLight.glow
        return light
    }
    func configure(_ storage: SurfaceStorage) {
        storage.reflectionRevision = reflectionRevision
        storage.reflectionsPaused = reflectionsPaused
    }
}

private extension GlassCanvasController {
    func prepare(
        _ spec: GlassSurfaceSpec, scale requested: Double, theme: ColorScheme, origin: CGPoint
    ) -> PreparedSurface? {
        let scale = spec.scale ?? requested
        guard !isDisposed, spec.visible, spec.valid, scale.isFinite, scale > 0 else { return nil }
        let w = (spec.width * scale).rounded(), h = (spec.height * scale).rounded()
        guard w >= 1, h >= 1, w <= 16384, h <= 16384, w * h <= 16_000_000 else { return nil }
        let storage = surfaceStorage ?? SurfaceStorage()
        surfaceStorage = storage
        let size = CGSize(width: spec.width, height: spec.height)
        let refresh = storage.refresh(
            .init(size: size, scale: scale, unit: spec.unit, theme: theme, origin: origin, revision: revision))
        guard let lens = spec.lens(refresh, theme), !lens.rect.isEmpty, !lens.rect.isInfinite,
            lens.rect.midX.isFinite, lens.rect.midY.isFinite
        else { return nil }
        return PreparedSurface(lens: lens, storage: storage, size: size, scale: scale, refresh: refresh)
    }
}

/// The custom surface engine. Attach hit testing and accessibility to a native
/// control containing this view. Each canvas has an independent texture cache.
/// Pass a controller to redraw after changes in unobserved state.
@MainActor public struct GlassSurfaceCanvas: View {
    public var spec: GlassSurfaceSpec
    public var controller: GlassCanvasController?
    @State private var local = GlassCanvasController()
    @State private var tick: UInt64 = 0
    @State private var origin = CGPoint.zero
    @Environment(\.displayScale) private var scale
    @Environment(\.colorScheme) private var theme
    @Environment(\.scenePhase) private var phase
    @Environment(\.glassReducedMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque

    public init(_ spec: GlassSurfaceSpec, controller: GlassCanvasController? = nil) {
        self.spec = spec
        self.controller = controller
    }

    private struct Schedule: Equatable {
        var revision: UInt64
        var owner: ObjectIdentifier
        var active, reduced, continuous, animated: Bool
    }

    public var body: some View {
        let handle = controller ?? local
        let position = spec.origin ?? origin
        let _ = tick
        let _ = handle.repaintRevision
        if !handle.isDisposed, spec.valid, spec.visible {
            let prepared = handle.prepare(spec, scale: min(2, max(1, scale)), theme: theme, origin: position)
            let live = prepared?.lens.reflection?.live == true
            let plan = Schedule(
                revision: handle.revision, owner: ObjectIdentifier(handle), active: phase == .active,
                reduced: reduced, continuous: spec.alwaysRender || live, animated: spec.step != nil)
            Group {
                if let prepared {
                    SurfacePresentation(
                        prepared: prepared, spec: spec, handle: handle, origin: position, opaque: opaque
                    ).id(plan.owner)
                } else {
                    Color.clear
                }
            }
            .frame(width: spec.width, height: spec.height)
            .onGeometryChange(for: CGPoint.self, of: { $0.frame(in: .global).origin }) { origin = $0 }
            .glassPointerScope()
            .task(id: plan) {
                guard plan.active, plan.animated || plan.continuous else { return }
                var previous = -Double.infinity
                var animating = plan.animated
                await animateFrames { age, dt in
                    guard !handle.isDisposed else { return false }
                    if animating || spec.alwaysRender {
                        animating = spec.step?(dt, reduced) ?? false
                        tick &+= 1
                    } else if !opaque && age - previous >= 0.4 {
                        previous = age
                        tick &+= 1
                    }
                    return animating || spec.alwaysRender || (!opaque && live)
                }
            }
        }
    }
}

/// Light and mirror updates reuse the two painted layers. Keep them in a
/// child so a moving pointer does not rerun an application's drawing closure.
@MainActor private struct SurfacePresentation: View {
    let prepared: PreparedSurface
    let spec: GlassSurfaceSpec
    let handle: GlassCanvasController
    let origin: CGPoint
    let opaque: Bool
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.glassCursor) private var cursor
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassNeighbors) private var neighbors
    @Environment(\.glassReducedMotion) private var reduced
    @Environment(\.colorScheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var id = UUID()
    @State private var contact: Contact?
    @State private var motion = GlassMotionState()
    @State private var automaticLight = false
    @State private var time = 0.0
    @GestureState private var drag = CGSize.zero

    private struct Contact: Equatable {
        let point: CGPoint
        let choice: CGRect?
    }
    private struct Press: Equatable {
        var contact: Contact?
        var allowed, button, pull, brief: Bool
    }
    private var joins: Bool { spec.joinsNeighbors ?? spec.button }
    private var pulled: GlassSurfacePull {
        guard !reduced, enabled else { return .init() }
        return .init(x: motion.dx.x, y: motion.dy.x, sx: motion.stretch.width, sy: motion.stretch.height)
    }

    private func draw(_ frame: GlassFrame, near: [(GlassFrame, Bool)], at origin: CGPoint) -> CGImage? {
        let local = near.map { neighbor, under in
            var f = neighbor
            f.box.origin.x -= origin.x
            f.box.origin.y -= origin.y
            return (f, under)
        }
        let store = prepared.storage
        handle.configure(store)
        let lightingOnly = store.submission == prepared.id
        let start = CACurrentMediaTime()
        let result = store.render(
            prepared.lens, frame, viewport: spec.viewport ?? viewport ?? prepared.size,
            origin: origin, near: local, refresh: !lightingOnly && prepared.refresh, reduced: reduced,
            now: max(start, time), lightingOnly: lightingOnly,
            deferReadback: spec.lost == nil && spec.drawn == nil ? nil : false)
        store.submission = prepared.id
        if result != nil { handle.record(seconds: CACurrentMediaTime() - start) }
        return result
    }

    private func change(_ p: GlassPointer) {
        guard let point = p.press else {
            contact = nil
            return
        }
        guard contact == nil else { return }
        let lens = prepared.lens
        let body = lens.rect.offsetBy(dx: lens.bodyX, dy: 0)
        let panel = lens.blob?.bounds.offsetBy(dx: lens.rect.midX, dy: lens.rect.midY)
        let choice = spec.choices ? spec.choiceAreas.first(where: { $0.contains(point) }) : nil
        let inside = body.contains(point) || panel?.contains(point) == true || choice != nil
        if spec.pressArea?.contains(point) ?? inside {
            contact = Contact(point: point, choice: choice)
        }
    }

    private func resetMotion() {
        if automaticLight {
            handle.light(amount: 0)
            automaticLight = false
        }
        if handle.held { handle.held = false }
        if handle.pulled != .init() { handle.pulled = .init() }
        motion = GlassMotionState()
    }

    private func animatePress(_ press: Press) async {
        guard press.allowed else {
            resetMotion()
            return
        }
        guard press.contact != nil || motion.wasDown || automaticLight else { return }
        let lens = prepared.lens, rect = lens.rect
        let choice = press.contact?.choice
        let local = press.contact.map { CGPoint(x: $0.point.x - rect.minX, y: $0.point.y - rect.minY) }
        let g = tuning.glow.resolved(for: rect.size, brief: spec.brief, choice: choice != nil)
        let down = local != nil
        handle.held = down
        automaticLight = true
        await animateFrames { _, dt in
            guard !handle.isDisposed else { return false }
            let input = GlassInteraction(down: down, location: local, drag: drag)
            let more = motion.step(
                dt, input: input, box: rect, droplet: .none, swell: press.button || press.pull, pull: press.pull,
                pulseHold: nil, settings: tuning, brief: spec.brief, selection: choice != nil)
            // The raw engine can accept presses on an attached shape outside the main body.
            if let point = press.contact?.point {
                motion.spot = CGPoint(x: point.x - rect.midX, y: point.y - rect.midY)
            }
            let glow =
                motion.glow.x > 0.004
                ? GlassHighlight(
                    point: motion.spot,
                    radius: g.radius(
                        height: Double(choice?.height ?? rect.height), progress: motion.spread.x, choice: choice != nil),
                    amount: motion.glow.x * g.amount, haloAmount: g.halo) : nil
            handle.light(at: motion.spot, amount: motion.light.x, glow: glow)
            if handle.pulled != pulled { handle.pulled = pulled }
            if !more && !down { automaticLight = false }
            return more
        }
    }

    @ViewBuilder private func picture(_ image: CGImage?, _ frame: GlassFrame) -> some View {
        if let image {
            Image(decorative: image, scale: prepared.scale).resizable()
        } else {
            FlatGlassSurface(frame: frame, opaque: opaque, horizontalDrop: prepared.lens.droplet)
        }
    }

    var body: some View {
        let lens = prepared.lens
        let offset = pulled
        let position = CGPoint(x: origin.x + offset.x, y: origin.y + offset.y)
        let center = prepared.center(at: position)
        let light = handle.lighting(for: lens, at: center)
        let frame = lens.frame(
            spec, scale: prepared.scale, theme: theme, surface: surface, tuning: tuning, light: light
        )
        .lit(by: cursor, origin: position, reduced: reduced)
        let world: GlassFrame = {
            var f = frame
            f.box = f.box.offsetBy(dx: position.x, dy: position.y)
            return f
        }()
        let near = joins ? world.nearby(neighbors, id: id) : []
        let image = opaque ? nil : draw(frame, near: near, at: position)
        let fading = prepared.storage.fading && !opaque && !reduced
        let press = Press(
            contact: contact,
            allowed: enabled && !reduced && !opaque && (lens.pointerLight || spec.pull || spec.button),
            button: spec.button, pull: spec.pull, brief: spec.brief)
        let anchor = UnitPoint(x: lens.rect.midX / spec.width, y: lens.rect.midY / spec.height)
        let pulling = DragGesture(minimumDistance: 0, coordinateSpace: .global).updating($drag) { value, state, _ in
            state = value.translation
        }
        picture(image, frame)
            .scaleEffect(x: spec.grow * offset.sx, y: spec.grow * offset.sy, anchor: anchor)
            .offset(x: offset.x, y: offset.y)
            .preference(key: NeighborKey.self, value: joins ? [GlassNeighbor(id: id, frame: world)] : [])
            .onChange(of: center, initial: true) { _, c in if !handle.isDisposed { handle.surfaceCenter = c } }
            .onChange(of: near.map { $0.0.box }, initial: true) { _, boxes in
                if !handle.isDisposed { handle.near = boxes }
            }
            .glassPointerChanges(spec.button || spec.pull ? .control : .surface, change)
            .simultaneousGesture(spec.pull && press.allowed ? pulling : nil)
            .task(id: prepared.id) {
                guard !Task.isCancelled, !handle.isDisposed, !opaque else { return }
                if image != nil { spec.drawn?() } else { spec.lost?() }
            }
            .task(id: fading) {
                guard fading else { return }
                await animateFrames { _, _ in
                    time = CACurrentMediaTime()
                    return prepared.storage.fading
                }
            }
            .task(id: press) { await animatePress(press) }
            .onDisappear {
                resetMotion()
                handle.near = []
                handle.surfaceCenter = nil
            }
    }
}
