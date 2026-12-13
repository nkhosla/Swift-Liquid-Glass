import SwiftUI

/// A one-based carousel. Use the slide state's zero-based index to address an array.
@MainActor public struct GlassCarousel<Slide: View>: View {
    let count: Int, orientation: Axis, slideSize: Double?, height: Double?
    let page: Binding<Int>?, playing: Binding<Bool>?, interval: Double?, loop: Bool, skipSnaps: Bool, dragFree: Bool,
        drag: Bool
    let fade: Bool, bend: GlassCarouselBend?, showsControls: Bool, showsPlay: Bool, showsSteps: Bool
    let options: GlassCarouselOptions, label: String, revision: Int
    let given: GlassCarouselController?
    let slide: (GlassCarouselItemState) -> Slide
    let controls: ((GlassCarouselController) -> AnyView)?
    let onPageChange: (Int, GlassCarouselChange) -> Void, onPageChangeComplete: (Int) -> Void,
        onPlayingChange: (Bool, GlassCarouselChange) -> Void
    @State private var own: GlassCarouselController
    @State private var width = 420.0
    @State private var track: GlassSpringState
    @State private var dragStart: Double?
    @State private var wheelStart: Double?
    @State private var wheel = 0
    @State private var destination: Double
    @State private var turn = 0
    @State private var hovered = false
    @State private var atlas: CarouselAtlas?
    @FocusState private var focused: Bool
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    @Environment(\.isEnabled) private var enabled
    @Environment(\.scenePhase) private var phase
    private struct Rotation: Equatable { var page: Int, active: Bool, interval: Double }
    private struct CacheKey: Equatable {
        var size: CGSize, count: Int, revision: Int, dark: Bool, scale: Double, selected: Int, required: Bool,
            window: [Int]
    }
    private var controller: GlassCarouselController { given ?? own }
    private var dims: CarouselDimensions {
        .init(
            axis: orientation, width: width, height: height, length: slideSize, controls: showsControls,
            options: options)
    }
    public init(
        count: Int, orientation: Axis = .horizontal, slideSize: Double? = nil, height: Double? = nil,
        page: Binding<Int>? = nil, defaultPage: Int = 1, playing: Binding<Bool>? = nil, defaultPlaying: Bool = false,
        interval: TimeInterval? = nil, loop: Bool = false, skipSnaps: Bool = false, dragFree: Bool = false,
        drag: Bool = true,
        controller: GlassCarouselController? = nil, fade: Bool = true, bend: GlassCarouselBend? = nil,
        showsControls: Bool = true, showsPlay: Bool? = nil, showsSteps: Bool = true, label: String = "Carousel",
        options: GlassCarouselOptions = .init(), revision: Int = 0,
        onPageChange: @escaping (Int, GlassCarouselChange) -> Void = { _, _ in },
        onPageChangeComplete: @escaping (Int) -> Void = { _ in },
        onPlayingChange: @escaping (Bool, GlassCarouselChange) -> Void = { _, _ in },
        controls: ((GlassCarouselController) -> AnyView)? = nil,
        @ViewBuilder slide: @escaping (GlassCarouselItemState) -> Slide
    ) {
        self.count = max(0, count)
        self.orientation = orientation
        self.slideSize = slideSize
        self.height = height
        self.page = page
        self.playing = playing
        self.interval = interval
        self.loop = loop
        self.skipSnaps = skipSnaps
        self.dragFree = dragFree
        self.drag = drag
        self.given = controller
        self.fade = fade
        self.bend = bend
        self.showsControls = showsControls
        self.showsPlay =
            showsPlay ?? (interval != nil || playing != nil || defaultPlaying || controller?.isPlaying == true)
        self.showsSteps = showsSteps
        self.options = options
        self.label = label
        self.revision = revision
        self.onPageChange = onPageChange
        self.onPageChangeComplete = onPageChangeComplete
        self.onPlayingChange = onPlayingChange
        self.controls = controls
        self.slide = slide
        let start = min(max(1, count), max(1, page?.wrappedValue ?? controller?.page ?? defaultPage))
        self._own = State(
            initialValue: GlassCarouselController(page: start, playing: playing?.wrappedValue ?? defaultPlaying))
        self._track = State(initialValue: GlassSpringState(Double(start)))
        self._destination = State(initialValue: Double(start))
    }
    public var body: some View {
        let d = dims
        let timing = Rotation(
            page: controller.page,
            active: controller.isPlaying && !hovered && !focused && phase == .active && count > 1 && enabled,
            interval: max(0.05, interval ?? 5))
        Group {
            if d.vertical {
                HStack(spacing: 16) {
                    if showsControls && controls == nil { GlassCarouselControls(part: .leading) }
                    viewport(d)
                    if showsControls {
                        if let controls {
                            controls(controller)
                        } else if showsSteps {
                            GlassCarouselControls(part: .trailing)
                        } else {
                            Color.clear.frame(width: d.disc)
                        }
                    }
                }.frame(height: d.full)
            } else {
                VStack(spacing: 16) {
                    viewport(d)
                    if showsControls {
                        if let controls { controls(controller) } else { GlassCarouselControls() }
                    }
                }
            }
        }
        .environment(
            \.glassCarousel,
            .init(controller: controller, dimensions: d, options: options, play: showsPlay, steps: showsSteps)
        )
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = max(1, $0) }
        .onChange(of: count, initial: true) { _, n in controller.attach(count: n, loop: loop) }
        .onChange(of: loop) { _, l in controller.loop = l }
        .onChange(of: page?.wrappedValue, initial: true) { _, new in if let new { controller.setPage(new) } }
        .onChange(of: playing?.wrappedValue, initial: true) { _, new in if let new { controller.setPlaying(new) } }
        .onChange(of: controller.page) { _, new in
            page?.wrappedValue = new
            onPageChange(new, controller.reason)
            if ![.swipe, .scroll].contains(controller.reason) { snap(new) }
        }
        .onChange(of: controller.isPlaying) { _, new in
            playing?.wrappedValue = new
            onPlayingChange(new, controller.playReason)
        }
        .task(id: timing) { if timing.active { await rotate(timing) } }
        .task(id: turn) { if turn > 0 { await settle() } }
        .task(id: wheel) {
            guard wheel > 0 else { return }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
            guard wheelStart != nil else { return }
            wheelStart = nil
            release(projected: track.x, reason: .scroll)
        }
    }
    private func state(_ index: Int, d: CarouselDimensions) -> GlassCarouselItemState {
        let distance = d.delta(index + 1, from: track.x, count: count, loop: loop)
        return .init(
            page: index + 1, count: count, selected: controller.page == index + 1,
            visible: abs(distance) * d.stride < (d.full + d.slideLength) / 2, distance: distance)
    }
    private func viewport(_ d: CarouselDimensions) -> some View {
        let frames = d.frames(count: count, position: track.x, loop: loop, options: options)
        let key = CacheKey(
            size: d.slide, count: count, revision: revision, dark: scheme == .dark, scale: scale,
            selected: controller.page, required: bend != nil || (fade && options.blur > 0),
            window: CarouselAtlas.window(count: count, position: track.x, loop: loop))
        let native = ZStack(alignment: .topLeading) {
            ForEach(frames, id: \.index) { f in
                let item = state(f.index, d: d)
                slide(item)
                    .frame(width: d.slide.width, height: d.slide.height)
                    .scaleEffect(f.scale).opacity(f.opacity)
                    .contentShape(Rectangle())
                    .simultaneousGesture(
                        TapGesture().onEnded { if !item.selected { controller.setPage(item.page, reason: .itemPress) } }
                    )
                    .position(f.center).accessibilityHidden(!item.visible)
                    .accessibilityAddTraits(item.selected ? .isSelected : [])
                    .accessibilityIdentifier("Slide \(item.page)")
            }
        }.frame(width: d.viewport.width, height: d.viewport.height, alignment: .topLeading)
        return edgeEffects(native, d: d, frames: frames)
            .frame(width: d.viewport.width, height: d.viewport.height).clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(dragGesture(d), including: drag && enabled ? .all : .subviews)
            .glassScrollWheel(enabled: enabled && drag) { delta in scroll(delta, d: d) }
            .onHover { hovered = $0 }
            .glassPointerChanges(.hover) { hovered = $0.location != nil }
            .focusable().focusEffectDisabled().focused($focused)
            .onChange(of: focused) { _, v in if v { controller.setPlaying(false, reason: .focusIn) } }
            .onKeyPress(phases: [.down, .repeat]) { key in navigate(key, vertical: d.vertical) }
            .accessibilityElement(children: .contain).accessibilityLabel(label)
            .accessibilityValue("\(controller.page) of \(count)")
            .accessibilityAdjustableAction { direction in
                controller.setPage(controller.page + (direction == .increment ? 1 : -1), reason: .listNavigation)
            }
            .task(id: key) {
                if !key.required {
                    atlas = nil
                    return
                }
                atlas = CarouselAtlas(size: d.slide, indices: key.window, scale: scale) { i in
                    AnyView(slide(state(i, d: d)).environment(\.colorScheme, scheme).environment(\.displayScale, scale))
                }
            }
    }
    @ViewBuilder private func edgeEffects<V: View>(
        _ view: V, d: CarouselDimensions, frames: [CarouselSlideFrame]
    ) -> some View {
        let edge = fade ? clamp(options.edge ?? min(d.full * options.edgeShare, options.edgeMax), 0, d.full / 2) : 0
        let ratio = min(2, scale)
        let effects =
            edge > 0 && options.blur > 0
            ? GlassEdgeBlur(
                edge: edge, radius: options.blur, scale: ratio,
                layers: options.blurLayers, vertical: d.vertical) : nil
        let image =
            (bend != nil || effects != nil)
            ? atlas?.bend(
                bend ?? .init(), size: d.viewport,
                slide: d.slide, vertical: d.vertical, ratio: ratio, slides: frames, flat: bend == nil, edges: effects)
            : nil
        if let (picture, depth, meet) = image {
            let limit = bend == nil ? edge : max(edge, meet)
            let cut = effects == nil ? depth : limit - 1 / ratio
            let end = effects == nil ? meet : limit
            view.mask { EdgeRamp(vertical: d.vertical, length: d.full, from: cut, to: end) }
                .overlay {
                    let copy = Image(decorative: picture, scale: ratio).resizable()
                        .allowsHitTesting(false).accessibilityHidden(true)
                    if effects == nil {
                        copy
                    } else {
                        copy.mask { EdgeRamp(vertical: d.vertical, length: d.full, from: cut, to: end, inverted: true) }
                    }
                }
                .mask { EdgeRamp(vertical: d.vertical, length: d.full, from: 0, to: edge) }
        } else {
            view.mask { EdgeRamp(vertical: d.vertical, length: d.full, from: 0, to: edge) }
        }
    }
    private func rotate(_ timing: Rotation) async {
        var last = CACurrentMediaTime()
        while let time = await GlassDisplayClock.shared.next(), !Task.isCancelled {
            controller.progress = min(1, controller.progress + (time - last) / timing.interval)
            last = time
            if controller.progress >= 1 {
                controller.setPage(controller.page >= count ? 1 : controller.page + 1, reason: .timeout)
                return
            }
        }
    }
    private func navigate(_ press: KeyPress, vertical: Bool) -> KeyPress.Result {
        switch press.key {
        case vertical ? .downArrow : .rightArrow: controller.next(reason: .listNavigation)
        case vertical ? .upArrow : .leftArrow: controller.previous(reason: .listNavigation)
        case .home: controller.setPage(1, reason: .listNavigation)
        case .end: controller.setPage(count, reason: .listNavigation)
        case .space:
            guard showsPlay else { return .ignored }
            controller.setPlaying(!controller.isPlaying, reason: .togglePress)
        default: return .ignored
        }
        return .handled
    }
    private func scroll(_ delta: CGSize, d: CarouselDimensions) -> Bool {
        guard count > 1, (d.vertical ? abs(delta.height) > abs(delta.width) : abs(delta.width) > abs(delta.height))
        else { return false }
        if wheelStart == nil {
            wheelStart = track.x
            controller.setPlaying(false, reason: .scroll)
        }
        track.x = bounded(track.x + (d.vertical ? delta.height : delta.width) / d.stride)
        wheel += 1
        return true
    }
    private func bounded(_ value: Double) -> Double {
        guard !loop else { return value }
        let edge = clamp(value, 1, Double(max(1, count)))
        return edge + glassRubberBand(value - edge, limit: 0.6)
    }
    private func dragGesture(_ d: CarouselDimensions) -> some Gesture {
        DragGesture(minimumDistance: options.slop).onChanged { v in
            guard count > 1 else { return }
            let t = v.translation
            let along = d.vertical ? t.height : t.width
            if dragStart == nil {
                guard abs(along) > abs(d.vertical ? t.width : t.height) else { return }
                dragStart = track.x
                wheelStart = nil
                controller.setPlaying(false, reason: .swipe)
            }
            track = GlassSpringState(bounded((dragStart ?? track.x) - along / d.stride))
        }.onEnded { v in
            guard let start = dragStart else { return }
            let t = v.predictedEndTranslation
            dragStart = nil
            release(projected: start - (d.vertical ? t.height : t.width) / d.stride, reason: .swipe)
        }
    }
    private func release(projected: Double, reason: GlassCarouselChange) {
        let next =
            skipSnaps || dragFree
            ? projected : clamp(projected, Double(controller.page - 1), Double(controller.page + 1))
        let target = loop ? next : clamp(next, 1, Double(max(1, count)))
        let index = Int(target.rounded())
        controller.setPage(index, reason: reason)
        destination = dragFree ? target : Double(index)
        turn += 1
    }
    private func snap(_ page: Int) {
        destination = track.x + dims.delta(page, from: track.x, count: count, loop: loop)
        turn += 1
    }
    private func settle() async {
        let dragging = controller.reason == .scroll || controller.reason == .swipe
        let pace = dragging ? GlassSpring(17.5, 1) : GlassSpring(options.glide, 1)
        await animateFrames { _, dt in
            guard dragStart == nil, wheelStart == nil else { return false }
            if !still && track.step(to: destination, spring: pace, dt: dt) { return true }
            let value =
                dragFree && dragging
                ? destination - Double(Int(destination.rounded()) - controller.page) : Double(controller.page)
            track = GlassSpringState(value)
            onPageChangeComplete(controller.page)
            return false
        }
    }
}

struct EdgeRamp: View {
    let vertical: Bool, length: Double, from: Double, to: Double
    var inverted = false
    var body: some View {
        let a: Color = inverted ? .black : .clear, b: Color = inverted ? .clear : .black
        let minPoint = clamp(from / max(1, length), 0, 0.5), maxPoint = clamp(to / max(1, length), minPoint, 0.5)
        if to > from {
            LinearGradient(
                stops: [
                    .init(color: a, location: minPoint), .init(color: b, location: maxPoint),
                    .init(color: b, location: 1 - maxPoint), .init(color: a, location: 1 - minPoint),
                ],
                startPoint: vertical ? .top : .leading, endPoint: vertical ? .bottom : .trailing)
        } else {
            b
        }
    }
}
