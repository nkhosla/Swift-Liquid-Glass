import SwiftUI

public enum GlassCarouselChange: Sendable {
    case previousPress, nextPress, itemPress, listNavigation, swipe, scroll, timeout, contentResize, imperative,
        togglePress, focusIn
}

@MainActor @Observable public final class GlassCarouselController {
    public private(set) var page: Int
    public private(set) var pageCount: Int = 0
    public private(set) var isPlaying: Bool
    public internal(set) var progress = 0.0
    public internal(set) var loop = false
    public private(set) var reason: GlassCarouselChange = .imperative
    public private(set) var playReason: GlassCarouselChange = .imperative
    public init(page: Int = 1, playing: Bool = false) {
        self.page = max(1, page)
        self.isPlaying = playing
    }
    public var canNext: Bool { pageCount > 1 && (loop || page < pageCount) }
    public var canPrevious: Bool { pageCount > 1 && (loop || page > 1) }
    func attach(count: Int, loop: Bool) {
        self.pageCount = max(0, count)
        self.loop = loop
        if page > max(1, count) { setPage(max(1, count), reason: .contentResize) }
    }
    func bounded(_ index: Int) -> Int {
        guard pageCount > 0 else { return max(1, index) }
        if loop { return ((index - 1) % pageCount + pageCount) % pageCount + 1 }
        return min(pageCount, max(1, index))
    }
    @discardableResult public func setPage(_ index: Int, reason: GlassCarouselChange = .imperative) -> Bool {
        let next = bounded(index)
        if reason != .imperative && reason != .timeout && reason != .contentResize { setPlaying(false, reason: reason) }
        guard next != page else { return false }
        self.reason = reason
        page = next
        progress = 0
        return true
    }
    @discardableResult public func next(reason: GlassCarouselChange = .imperative) -> Bool {
        setPage(page + 1, reason: reason)
    }
    @discardableResult public func previous(reason: GlassCarouselChange = .imperative) -> Bool {
        setPage(page - 1, reason: reason)
    }
    @discardableResult public func setPlaying(_ flag: Bool, reason: GlassCarouselChange = .imperative) -> Bool {
        guard isPlaying != flag else { return false }
        playReason = reason
        isPlaying = flag
        return true
    }
    @discardableResult public func play() -> Bool { setPlaying(true) }
    @discardableResult public func pause() -> Bool { setPlaying(false) }
}
@MainActor public func createCarouselController(page: Int = 1, playing: Bool = false) -> GlassCarouselController {
    .init(page: page, playing: playing)
}

public struct GlassCarouselOptions: Equatable, Sendable {
    public var scale = 0.9, dim = 0.5, dot = 8.0, bar = 24.0, smallDot = 6.0, smallBar = 18.0, narrow = 420.0
    public var morph = 0.4, slop = 6.0, gap = 16.0, glide = 5.0, blur = 16.0
    public var edge: Double?
    public var edgeShare = 0.2, edgeMax = 240.0
    public var blurLayers = 4
    public var rise = 40.0, arrival = GlassSpring(10, 0.8), part = 0.15
    public var bud = GlassBudOptions()
    public var iconFrom = 0.7, iconTo = 0.99, iconScale = 0.4, iconBlur = 7.0
    public init() {}
}
public let CAROUSEL = GlassCarouselOptions()

public struct GlassCarouselItemState: Identifiable, Equatable, Sendable {
    public var id: Int { page }
    /// Zero-based index for an array. Page numbers and the controller are one-based.
    public var index: Int { page - 1 }
    public let page: Int
    public let count: Int
    public let selected: Bool
    public let visible: Bool
    public let distance: Double
}
struct CarouselDimensions {
    let vertical: Bool
    let full: Double
    let slideLength: Double
    let slide: CGSize
    let viewport: CGSize
    let disc: Double
    let stride: Double
    init(axis: Axis, width: Double, height: Double?, length: Double?, controls: Bool, options: GlassCarouselOptions) {
        vertical = axis == .vertical
        full = vertical ? height ?? 512 : width
        disc = full <= options.narrow ? 32 : 48
        slideLength = max(1, min(full, length ?? min((vertical ? 0.6 : 0.72) * full, 308)))
        let across = vertical ? max(1, width - (controls ? 2 * (disc + 16) : 0)) : max(1, height ?? slideLength)
        slide = vertical ? CGSize(width: across, height: slideLength) : CGSize(width: slideLength, height: across)
        viewport = vertical ? CGSize(width: across, height: full) : CGSize(width: full, height: across)
        stride = max(1, slideLength + options.gap)
    }
    func delta(_ page: Int, from position: Double, count: Int, loop: Bool) -> Double {
        let d = Double(page) - position
        if !loop || count <= 1 { return d }
        return d - Double(count) * (d / Double(count)).rounded(.toNearestOrEven)
    }
    func frames(count: Int, position: Double, loop: Bool, options: GlassCarouselOptions) -> [CarouselSlideFrame] {
        guard count > 0 else { return [] }
        let center = CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        return (1...count).compactMap { page in
            let distance = delta(page, from: position, count: count, loop: loop)
            guard abs(distance) * stride <= full / 2 + slideLength else { return nil }
            let offset = distance * stride
            let at = CGPoint(x: center.x + (vertical ? 0 : offset), y: center.y + (vertical ? offset : 0))
            return CarouselSlideFrame(
                index: page - 1, center: at, scale: mix(1, options.scale, clamp(abs(distance))),
                opacity: mix(1, options.dim, clamp(abs(distance))))
        }
    }
}
