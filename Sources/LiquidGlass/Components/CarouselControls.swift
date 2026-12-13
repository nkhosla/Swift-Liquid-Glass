import SwiftUI

struct CarouselContext {
    var controller: GlassCarouselController
    var dimensions: CarouselDimensions
    var options: GlassCarouselOptions
    var play: Bool
    var steps: Bool
}
private enum CarouselContextKey: EnvironmentKey { static let defaultValue: CarouselContext? = nil }
private enum JoiningKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var glassCarousel: CarouselContext? {
        get { self[CarouselContextKey.self] }
        set { self[CarouselContextKey.self] = newValue }
    }
    fileprivate var joiningControls: Bool {
        get { self[JoiningKey.self] }
        set { self[JoiningKey.self] = newValue }
    }
}

@MainActor public struct GlassCarouselControls: View {
    enum Part { case all, leading, trailing }
    let part: Part
    let custom: AnyView?
    @State private var customParts: [Int] = []
    @Environment(\.glassCarousel) private var context
    public init() {
        part = .all
        custom = nil
    }
    public init<C: View>(@ViewBuilder content: () -> C) {
        part = .all
        custom = AnyView(content())
    }
    init(part: Part) {
        self.part = part
        custom = nil
    }
    public var body: some View {
        if let ctx = context {
            let d = ctx.dimensions, gap: Double = d.full <= 340 ? 4 : 8
            let layout = d.vertical ? AnyLayout(VStackLayout(spacing: gap)) : AnyLayout(HStackLayout(spacing: gap))
            layout {
                if let custom {
                    CarouselPair(ctx: ctx, joined: customParts == [0, 2]) {
                        layout { custom }
                    }.onPreferenceChange(CarouselParts.self) { customParts = $0 }
                } else {
                    if part != .trailing {
                        CarouselPair(ctx: ctx, joined: ctx.play) {
                            layout {
                                if ctx.play { GlassCarouselPlay() }
                                GlassCarouselIndicators()
                            }
                        }
                    }
                    if ctx.steps && part != .leading {
                        if part == .all { Spacer(minLength: 0) }
                        CarouselPair(ctx: ctx, joined: true) {
                            layout {
                                GlassCarouselPrevious()
                                GlassCarouselNext()
                            }
                        }
                    }
                }
            }
            .frame(minWidth: d.vertical ? d.disc : min(d.full, d.slideLength))
            .fixedSize(horizontal: !d.vertical, vertical: d.vertical)
        }
    }
}

/// The custom-controls builder can put a play button immediately before
/// the indicators. Read their order without inspecting SwiftUI internals.
private enum CarouselParts: PreferenceKey {
    static var defaultValue: [Int] { [] }
    static func reduce(value: inout [Int], nextValue: () -> [Int]) { value += nextValue() }
}

/// During arrival the first disc grows out of the indicator capsule. Once
/// separated, the individual native buttons take over hover, press and drag.
private struct CarouselPair<Content: View>: View {
    let ctx: CarouselContext, joined: Bool
    @ViewBuilder let content: Content
    @State private var rise = GlassSpringState(1)
    @State private var bud = GlassBudMotion()
    @State private var done = false
    @State private var parted = false
    @State private var seen = false
    @State private var fade = 0.0
    private struct Entry: Equatable { let seen, still, joined: Bool }
    @Environment(\.glassReducedMotion) private var still
    var body: some View {
        let active = joined && !done && !still
        let o = ctx.options, d = ctx.dimensions
        let amount = active ? clamp((bud.buds[0].x - o.iconFrom) / max(0.01, o.iconTo - o.iconFrom)) : 1
        content
            .environment(\.joiningControls, active)
            .environment(\.carouselArrival, amount)
            .background {
                if active {
                    GeometryReader { g in
                        let space = (d.disc + (d.full <= 340 ? 4 : 8)) * clamp(bud.body.x, 0, 1.1)
                        let end = d.vertical ? g.size.height : g.size.width
                        let place = -(end + space - d.disc) / 2
                        let shape = bud.shape(
                            index: 0, first: place, target: .init(x: place, radius: d.disc / 2), height: d.disc)
                        let bead = GlassDrop(
                            x: d.vertical ? 0 : place, y: d.vertical ? place : 0, radius: shape.radius,
                            softness: shape.softness)
                        GlassLayer(swell: false, restHeight: d.disc, drops: shape.radius > 0 ? [bead] : [])
                            .frame(
                                width: max(1, g.size.width - (d.vertical ? 0 : space)),
                                height: max(1, g.size.height - (d.vertical ? space : 0))
                            )
                            .offset(x: d.vertical ? 0 : space, y: d.vertical ? space : 0)
                    }
                }
            }
            .opacity(still ? fade : clamp((1 - rise.x) / 0.6))
            .offset(y: still ? 0 : rise.x * o.rise)
            .onGeometryChange(for: Bool.self, of: { $0.glassVisibleShare >= 0.6 }) { visible in
                if visible { seen = true }
            }
            .task(id: Entry(seen: seen, still: still, joined: joined)) {
                guard seen else { return }
                guard !done else {
                    fade = 1
                    rise = .init(0)
                    return
                }
                if still {
                    done = true
                    rise = .init(0)
                    withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.3)) { fade = 1 }
                    return
                }
                bud.options = o.bud
                var rested = 0.0
                await animateFrames { _, dt in
                    let moving = rise.step(to: 0, spring: o.arrival, dt: dt)
                    if abs(rise.x) < o.part { parted = true }
                    let separating = joined && parted && bud.advance(apart: true, count: 1, dt: dt)
                    rested = !moving && !separating ? rested + dt : 0
                    done = rested >= 0.1
                    return !done
                }
            }
    }
}
private enum ArrivalKey: EnvironmentKey { static let defaultValue = 1.0 }
private extension EnvironmentValues {
    var carouselArrival: Double {
        get { self[ArrivalKey.self] }
        set { self[ArrivalKey.self] = newValue }
    }
}

@MainActor public struct GlassCarouselIndicators: View {
    let material: GlassMaterial, tint: Double, count: Int?, label: (Int) -> String
    @Environment(\.glassCarousel) private var context
    @Environment(\.joiningControls) private var joining
    @Environment(\.glassReducedMotion) private var still
    public init(
        material: GlassMaterial = .clear, tint: Double = 0.6, count: Int? = nil,
        label: @escaping (Int) -> String = { "Slide \($0)" }
    ) {
        self.material = material
        self.tint = tint
        self.count = count
        self.label = label
    }
    public var body: some View {
        if let ctx = context {
            let d = ctx.dimensions, o = ctx.options, n = max(0, count ?? ctx.controller.pageCount)
            let layout = d.vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
            let small = d.full <= o.narrow, compact = d.full <= 340
            let dot = small ? o.smallDot : o.dot, bar = small ? o.smallBar : o.bar
            let outer: Double = compact ? 6 : small ? 8 : 12
            let pad: Double = compact ? 4 : small ? 6 : 8
            let available =
                d.full - (ctx.steps && !d.vertical ? 2 * d.disc + 16 : 0) - (ctx.play ? d.disc + 8 : 0) - 2 * outer
            let padding = min(pad, max(1, (available - Double(n) * dot - (bar - dot)) / (2 * Double(max(1, n)))))
            layout {
                ForEach(0..<n, id: \.self) { i in
                    CarouselDot(
                        controller: ctx.controller, vertical: d.vertical, page: i + 1, dot: dot, bar: bar, pad: padding,
                        disc: d.disc, label: label(i + 1))
                }
            }.animation(
                still ? nil : .timingCurve(0.645, 0.045, 0.355, 1, duration: o.morph), value: ctx.controller.page
            )
            .padding(d.vertical ? .vertical : .horizontal, outer)
            .background { if !joining { GlassLayer(material: material, tint: tint, swell: false, restHeight: d.disc) } }
            .preference(key: CarouselParts.self, value: [2])
        }
    }
}
private struct CarouselDot: View {
    @State private var hovered = false
    let controller: GlassCarouselController, vertical: Bool, page: Int, dot: Double, bar: Double, pad: Double,
        disc: Double, label: String
    var body: some View {
        let active = controller.page == page
        let length = active ? bar : dot
        let progress = controller.isPlaying ? controller.progress : 1
        Button {
            controller.setPage(page, reason: .itemPress)
        } label: {
            Capsule().fill(.primary.opacity(hovered ? 0.6 : 0.35))
                .overlay(alignment: vertical ? .top : .leading) {
                    if active {
                        Capsule().frame(
                            width: vertical ? dot : max(dot, length * progress),
                            height: vertical ? max(dot, length * progress) : dot
                        )
                        .foregroundStyle(.primary)
                    }
                }.frame(width: vertical ? dot : length, height: vertical ? length : dot)
                .padding(vertical ? .vertical : .horizontal, pad)
                .frame(width: vertical ? disc : nil, height: vertical ? nil : disc).contentShape(Rectangle())
        }.buttonStyle(.plain).onHover { hovered = $0 }.accessibilityLabel(label).accessibilityAddTraits(
            active ? .isSelected : [])
    }
}
@MainActor private struct CarouselDisc: View {
    let type: Int, material: GlassMaterial, tint: Double, label: AnyView?, play: String, pause: String
    @Environment(\.glassCarousel) private var context
    @Environment(\.joiningControls) private var joining
    @Environment(\.carouselArrival) private var arrival
    private func perform(_ c: GlassCarouselController) {
        switch type {
        case 0: c.setPlaying(!c.isPlaying, reason: .togglePress)
        case -1: c.previous(reason: .previousPress)
        default: c.next(reason: .nextPress)
        }
    }
    public var body: some View {
        if let ctx = context {
            let d = ctx.dimensions, c = ctx.controller, o = ctx.options
            let disabled = type == 0 ? false : type < 0 ? !c.canPrevious : !c.canNext
            let amount = type > 0 ? 1 : arrival
            let symbol = type == 0 ? (c.isPlaying ? "pause" : "play") : "chevron-down"
            let angle: Double = type == 0 ? 0 : d.vertical ? (type < 0 ? 180 : 0) : (type < 0 ? 90 : -90)
            let face = Group {
                if let label {
                    label
                } else {
                    GlassSwap(symbol) {
                        GlassIcon(symbol, size: d.disc < 40 ? 14 : 18, strokeWidth: type == 0 ? 1.5 : 1.75)
                            .rotationEffect(.degrees(angle))
                    }
                }
            }
            .opacity(amount).scaleEffect(mix(o.iconScale, 1, amount)).blur(radius: (1 - amount) * o.iconBlur)
            .frame(width: d.disc, height: d.disc).contentShape(Circle())
            Group {
                if joining {
                    Button {
                        perform(c)
                    } label: {
                        face
                    }.buttonStyle(.plain)
                } else {
                    Button {
                        perform(c)
                    } label: {
                        face
                    }.buttonStyle(GlassButtonStyle(material: material, tint: tint, padding: false))
                }
            }.disabled(disabled).accessibilityLabel(
                type == 0 ? (c.isPlaying ? pause : play) : type < 0 ? "Previous slide" : "Next slide"
            )
            .preference(key: CarouselParts.self, value: [type])
        }
    }
}
public struct GlassCarouselPlay: View {
    let material: GlassMaterial, tint: Double, play: String, pause: String
    public init(
        material: GlassMaterial = .clear, tint: Double = 0.6, play: String = "Start slide rotation",
        pause: String = "Pause slide rotation"
    ) {
        self.material = material
        self.tint = tint
        self.play = play
        self.pause = pause
    }
    public var body: some View {
        CarouselDisc(type: 0, material: material, tint: tint, label: nil, play: play, pause: pause)
    }
}
public struct GlassCarouselPrevious: View {
    let material: GlassMaterial, tint: Double, label: AnyView?
    public init(material: GlassMaterial = .clear, tint: Double = 0.6, label: AnyView? = nil) {
        self.material = material
        self.tint = tint
        self.label = label
    }
    public var body: some View {
        CarouselDisc(type: -1, material: material, tint: tint, label: label, play: "", pause: "")
    }
}
public struct GlassCarouselNext: View {
    let material: GlassMaterial, tint: Double, label: AnyView?
    public init(material: GlassMaterial = .clear, tint: Double = 0.6, label: AnyView? = nil) {
        self.material = material
        self.tint = tint
        self.label = label
    }
    public var body: some View {
        CarouselDisc(type: 1, material: material, tint: tint, label: label, play: "", pause: "")
    }
}
