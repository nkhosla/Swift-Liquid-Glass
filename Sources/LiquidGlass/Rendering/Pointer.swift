import SwiftUI

struct GlassPointer: Equatable {
    /// Only a hovering cursor has a location. A finger has a press but no hover.
    var location: CGPoint?
    var press: CGPoint?
    func local(in rect: CGRect) -> Self {
        func point(_ p: CGPoint?) -> CGPoint? {
            guard let p, rect.contains(p) else { return nil }
            return .init(x: p.x - rect.minX, y: p.y - rect.minY)
        }
        return .init(location: point(location), press: point(press))
    }
}

/// A press belongs to the innermost glass at the front. A button in a card
/// gets a flash without lighting the whole card. An open portal sits above
/// both, even when its drawing extends outside the original control.
struct GlassPointerTargets {
    enum Kind { case hover, surface, control, shield }
    struct Region {
        var bounds: CGRect
        var level: Int
        var kind: Kind
        var order: UInt64 = 0
    }
    private var regions = [UUID: Region]()
    private var serial: UInt64 = 0
    mutating func set(_ id: UUID, _ value: Region?) {
        guard var value, value.kind != .hover, !value.bounds.isEmpty else {
            regions[id] = nil
            return
        }
        serial &+= 1
        value.order = regions[id]?.order ?? serial
        regions[id] = value
    }
    func target(at point: CGPoint?) -> UUID? {
        guard let point else { return nil }
        var picked: UUID?
        var best: Region?
        func better(_ candidate: Region, _ old: Region) -> Bool {
            if candidate.level != old.level { return candidate.level > old.level }
            if (candidate.kind == .shield) != (old.kind == .shield) { return old.kind == .shield }
            let area = candidate.bounds.width * candidate.bounds.height
            let other = old.bounds.width * old.bounds.height
            if area != other { return area < other }
            if candidate.kind != old.kind { return candidate.kind == .control }
            return candidate.order > old.order
        }
        for (id, r) in regions where r.bounds.contains(point) {
            if let best, !better(r, best) { continue }
            best = r
            picked = id
        }
        return picked
    }
}

@MainActor @Observable private final class PointerState {
    let cursor = GlassCursor()
    private var value = GlassPointer()
    private var pressed: UUID?
    @ObservationIgnored var regions = GlassPointerTargets()
    func hover(_ point: CGPoint?) {
        #if os(macOS)
        if release != nil, point.map({ pressBounds.contains($0) }) != true { leftTrigger = true }
        #endif
        cursor.move(point)
        if value.location != point { value.location = point }
    }
    #if os(macOS)
    @ObservationIgnored private var downAt = 0.0
    @ObservationIgnored private var release: ((CGPoint?, Double, Bool) -> Void)?
    @ObservationIgnored private var pressBounds = CGRect.zero
    @ObservationIgnored private var leftTrigger = false
    func capture(_ menu: MenuPress, in rect: CGRect) {
        guard release == nil, let start = value.press, !menu.open.wrappedValue else { return }
        pressBounds = rect
        leftTrigger = false
        release = menu.begin(in: rect, at: start, time: downAt)
    }
    #endif
    func press(_ point: CGPoint?, time: Double = CACurrentMediaTime(), releasedAt: CGPoint? = nil) {
        #if os(macOS)
        let finish = release
        release = nil
        finish?(releasedAt, time, leftTrigger)
        downAt = time
        #endif
        pressed = regions.target(at: point)
        value.press = point
    }
    func clear() {
        press(nil)
        hover(nil)
    }
    var pressLocation: CGPoint? { value.press }
    var hoverLocation: CGPoint? { value.location }
    func read(_ id: UUID, in rect: CGRect, kind: GlassPointerTargets.Kind) -> GlassPointer {
        var local = GlassPointer()
        if kind != .surface { local.location = value.local(in: rect).location }
        if kind != .hover, pressed == id { local.press = value.local(in: rect).press }
        return local
    }
}
private enum PointerKey: EnvironmentKey { static let defaultValue: PointerState? = nil }
private enum PointerPlane: EnvironmentKey { static let defaultValue = 0 }
private extension EnvironmentValues {
    var glassPointer: PointerState? {
        get { self[PointerKey.self] }
        set { self[PointerKey.self] = newValue }
    }
    var glassPointerPlane: Int {
        get { self[PointerPlane.self] }
        set { self[PointerPlane.self] = newValue }
    }
}

#if os(macOS)
/// The observer is local to this app, never consumes events and forwards
/// only the coordinates of this view's own window.
private struct PointerReporter: NSViewRepresentable {
    var pointer: PointerState
    var frame: CGRect
    final class Reporter: NSView {
        var pointer: PointerState?
        var origin = CGPoint.zero
        var observer: Any?
        private var tracking: NSTrackingArea?
        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let tracking { removeTrackingArea(tracking) }
            let area = NSTrackingArea(
                rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .inVisibleRect, .activeInKeyWindow],
                owner: self, userInfo: nil)
            addTrackingArea(area)
            tracking = area
        }
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            observer = NSEvent.addLocalMonitorForEvents(matching: [
                .mouseMoved, .leftMouseDown, .leftMouseUp, .leftMouseDragged, .mouseExited,
            ]) {
                [weak self] event in
                self?.handle(event)
                return event
            }
        }
        func stop() {
            if let observer {
                NSEvent.removeMonitor(observer)
                self.observer = nil
            }
        }
        func handle(_ event: NSEvent) {
            guard let window, event.window === window, let pointer else { return }
            let local = convert(event.locationInWindow, from: nil)
            let point: CGPoint? = bounds.contains(local) ? CGPoint(x: origin.x + local.x, y: origin.y + local.y) : nil
            pointer.hover(point)
            if event.type == .leftMouseDown { pointer.press(point, time: event.timestamp) }
            if event.type == .leftMouseUp {
                let end = CGPoint(x: origin.x + local.x, y: origin.y + local.y)
                pointer.press(nil, time: event.timestamp, releasedAt: end)
            } else if event.type == .mouseMoved {
                pointer.press(nil)
            }
        }
    }
    func makeNSView(context: Context) -> Reporter { Reporter() }
    func updateNSView(_ view: Reporter, context: Context) {
        view.pointer = pointer
        view.origin = frame.origin
    }
    static func dismantleNSView(_ view: Reporter, coordinator: ()) { view.stop() }
}
#else
/// This recognizer only reports coordinates. It cannot recognize, cancel or
/// delay a touch. Native buttons, text selection and scrolling own the gesture.
private struct PointerReporter: UIViewRepresentable {
    var pointer: PointerState
    var frame: CGRect
    final class Listener: UIGestureRecognizer {
        weak var reporter: Reporter?
        weak var active: UITouch?
        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard active == nil, let reporter, let touch = touches.first else { return }
            let p = touch.location(in: reporter)
            guard reporter.bounds.contains(p) else { return }
            active = touch
            reporter.pointer?.press(.init(x: p.x + reporter.origin.x, y: p.y + reporter.origin.y))
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            if let active, touches.contains(active) { releasePress() }
            if self.active == nil { state = .failed }
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            releasePress()
            state = .failed
        }
        override func reset() {
            super.reset()
            releasePress()
        }
        func releasePress() {
            guard active != nil else { return }
            active = nil
            reporter?.pointer?.press(nil)
        }
    }
    final class Reporter: UIView {
        var pointer: PointerState?
        var origin = CGPoint.zero
        private let listener = Listener(target: nil, action: nil)
        private lazy var hover: UIHoverGestureRecognizer = {
            let recognizer = UIHoverGestureRecognizer(target: self, action: #selector(moved(_:)))
            recognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
            recognizer.cancelsTouchesInView = false
            return recognizer
        }()
        @objc private func moved(_ hover: UIHoverGestureRecognizer) {
            let p = hover.location(in: self)
            let inside = (hover.state == .began || hover.state == .changed) && bounds.contains(p)
            pointer?.hover(inside ? CGPoint(x: p.x + origin.x, y: p.y + origin.y) : nil)
        }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            stop()
            guard let window else { return }
            listener.reporter = self
            listener.delaysTouchesBegan = false
            listener.delaysTouchesEnded = false
            listener.cancelsTouchesInView = false
            window.addGestureRecognizer(listener)
            window.addGestureRecognizer(hover)
        }
        func stop() {
            listener.releasePress()
            listener.view?.removeGestureRecognizer(listener)
            hover.view?.removeGestureRecognizer(hover)
        }
    }
    func makeUIView(context: Context) -> Reporter {
        let v = Reporter()
        v.isUserInteractionEnabled = false
        return v
    }
    func updateUIView(_ view: Reporter, context: Context) {
        view.pointer = pointer
        view.origin = frame.origin
    }
    static func dismantleUIView(_ view: Reporter, coordinator: ()) { view.stop() }
}
#endif

private struct PointerScope: ViewModifier {
    @Environment(\.glassPointer) private var parent
    @Environment(\.scenePhase) private var phase
    @State private var pointer = PointerState()
    func body(content: Content) -> some View {
        let state = parent ?? pointer
        content.environment(\.glassPointer, state).environment(\.glassCursor, state.cursor).background {
            if parent == nil {
                GeometryReader { g in PointerReporter(pointer: pointer, frame: g.frame(in: .global)) }
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .task(id: pointer.cursor.active) {
                        await animateFrames { _, dt in pointer.cursor.step(dt) }
                    }
                    .onChange(of: phase) { _, value in if value != .active { pointer.clear() } }
                    .onDisappear { pointer.clear() }
            }
        }
    }
}

private enum PortalActiveKey: EnvironmentKey { static let defaultValue = true }
extension EnvironmentValues {
    var glassPortalActive: Bool {
        get { self[PortalActiveKey.self] }
        set { self[PortalActiveKey.self] = newValue }
    }
}

private struct PointerObserver: ViewModifier {
    @Environment(\.glassPortalActive) private var active
    @Environment(\.glassPointer) private var pointer
    @Environment(\.glassPointerPlane) private var plane
    @State private var id = UUID()
    #if os(macOS)
    @Environment(\.glassMenuPress) private var menu
    @Environment(\.isEnabled) private var enabled
    @Environment(\.glassLabelOnly) private var labelOnly
    #endif
    var kind: GlassPointerTargets.Kind
    var menuTrigger: Bool
    var change: (GlassPointer) -> Void
    func body(content: Content) -> some View {
        content.background {
            if let pointer, active {
                GeometryReader { g in
                    let rect = g.frame(in: .global)
                    let state = pointer.read(id, in: rect, kind: kind)
                    Color.clear
                        .onAppear { pointer.regions.set(id, .init(bounds: rect, level: plane, kind: kind)) }
                        .onChange(of: rect) { _, r in
                            pointer.regions.set(id, .init(bounds: r, level: plane, kind: kind))
                        }
                        .onChange(of: state, initial: true) { previous, value in
                            change(value)
                            #if os(macOS)
                            if menuTrigger, enabled, !labelOnly, previous.press == nil, value.press != nil, let menu {
                                pointer.capture(menu, in: rect)
                            }
                            #endif
                        }
                        .onDisappear { pointer.regions.set(id, nil) }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}
/// Menu rows react to physical pointer motion, not geometry changes. In
/// particular a menu that opens over the trigger must not select by itself.
private struct GlassCursorMovement: ViewModifier {
    @Environment(\.glassPortalActive) private var active
    @Environment(\.glassPointer) private var pointer
    let moved: (CGPoint?) -> Void
    @ViewBuilder func body(content: Content) -> some View {
        #if os(macOS)
        if let pointer, active {
            content.background {
                GeometryReader { g in
                    Color.clear.onChange(of: pointer.hoverLocation) { old, new in
                        let rect = g.frame(in: .global)
                        if let new, rect.contains(new) { moved(new) } else if let old, rect.contains(old) { moved(nil) }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        } else {
            native(content)
        }
        #else
        native(content)
        #endif
    }
    private func native(_ content: Content) -> some View {
        content.onContinuousHover(coordinateSpace: .global) { phase in
            switch phase {
            case .active(let point): moved(point)
            case .ended: moved(nil)
            }
        }
    }
}

private struct GlassOutsidePress: ViewModifier {
    @Environment(\.glassPortalActive) private var active
    @Environment(\.glassPointer) private var pointer
    var action: () -> Void
    var excluded: [CGRect]
    func body(content: Content) -> some View {
        content.background {
            if let pointer, active {
                GeometryReader { g in
                    Color.clear.onChange(of: pointer.pressLocation) { _, point in
                        if let point, !g.frame(in: .global).contains(point),
                            !excluded.contains(where: { $0.contains(point) })
                        {
                            action()
                        }
                    }
                }.allowsHitTesting(false).accessibilityHidden(true)
            }
        }
    }
}

extension View {
    func glassCursorMovement(_ moved: @escaping (CGPoint?) -> Void) -> some View {
        modifier(GlassCursorMovement(moved: moved))
    }
    func glassOutsidePress(excluding regions: [CGRect] = [], _ action: @escaping () -> Void) -> some View {
        modifier(GlassOutsidePress(action: action, excluded: regions))
    }
    func glassPointerChanges(
        _ kind: GlassPointerTargets.Kind = .control, menuTrigger: Bool = false,
        _ change: @escaping (GlassPointer) -> Void
    ) -> some View {
        modifier(PointerObserver(kind: kind, menuTrigger: menuTrigger, change: change))
    }
    func glassPointerOverlay(active: Bool = true) -> some View {
        // Offscreen retained content must not mask presses in the main scene.
        glassPointerChanges(.shield) { _ in }
            .transformEnvironment(\.glassPointerPlane) { $0 += 1 }
            .transformEnvironment(\.glassPortalActive) { $0 = $0 && active }
            .opacity(active ? 1 : 0)
            .disabled(!active)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
    }
}

public extension View {
    /// Attach once at the scene level for immediate mouse and touch feedback.
    /// Included in GlassScene, glassPresentationHost and glassCohesion.
    func glassPointerScope() -> some View { modifier(PointerScope()) }
}
