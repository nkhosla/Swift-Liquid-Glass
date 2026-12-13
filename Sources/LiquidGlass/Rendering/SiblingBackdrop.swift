import SwiftUI

/// Optional controls for taking a picture of a separate native view. Geometry
/// uses points from the top-left of its bounds on both platforms.
@MainActor public struct GlassSnapshotOptions {
    /// Origin of the destination context when using draw(in:).
    public var origin: CGPoint = .zero
    /// Default area of the source. A nil area uses the view's bounds.
    public var region: CGRect?
    /// Restrict a pinned view to this area. When absent the full region is used.
    public var pinnedIn: CGRect?
    public var isPinned: ((GlassPlatformView) -> Bool)?
    /// Mask this subview's rectangular bounds, including all its children.
    public var skip: ((GlassPlatformView) -> Bool)?
    /// Optional clean image of the entire source to put under masked regions.
    /// When absent, excluded pixels become transparent.
    public var replacement: CGImage?
    /// A changed key forces a new sample even at a zero frame rate.
    public var cacheKey: String?
    /// Called when explicitly invalidated or when the options change.
    public var onStale: (() -> Void)?
    public init() {}
}

public struct GlassSnapshotInfo: Sendable, Equatable {
    /// Identities only. Sampling does not retain any descendant views.
    public internal(set) var pinned = [ObjectIdentifier]()
    public internal(set) var touched = false
    public internal(set) var loose = false
}

/// An existing AppKit or UIKit sibling view. Keep it mounted in its current
/// hierarchy. Only this view supplies pixels, never the enclosing window.
/// For ordinary SwiftUI backgrounds use GlassScene or glassBackdrop instead.
@MainActor @Observable public final class GlassBackdropSource {
    @ObservationIgnored public private(set) weak var view: GlassPlatformView?
    @ObservationIgnored public private(set) var found = GlassSnapshotInfo()
    @ObservationIgnored private var pending: Task<Void, Never>?
    public private(set) var revision: UInt64 = 0
    public var options: GlassSnapshotOptions { didSet { invalidate() } }

    public init(_ view: GlassPlatformView, options: GlassSnapshotOptions? = nil) {
        self.view = view
        self.options = options ?? .init()
    }

    /// Use after new artwork loads, after the view scrolls or when layout changes
    /// outside SwiftUI. A live sample also refreshes automatically.
    public func invalidate() {
        pending?.cancel()
        pending = nil
        revision &+= 1
        options.onStale?()
    }

    /// Coalesce repeated changes such as scroll events into one final sample.
    public func invalidateAfterSettling(delay: Duration = .milliseconds(120)) {
        pending?.cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for: delay) } catch { return }
            self?.invalidate()
        }
    }

    /// Return a transparent-padded crop using top-left coordinates. Layout
    /// changes are confined to the source's normal layout pass. Exclusions
    /// do not hide, move or modify any native views.
    public func image(in area: CGRect? = nil, scale: Double = 2) -> CGImage? {
        found = .init()
        guard let root = view else { return nil }
        #if os(macOS)
        root.layoutSubtreeIfNeeded()
        #else
        root.layoutIfNeeded()
        #endif
        let bounds = CGRect(origin: .zero, size: root.bounds.size)
        let region = area ?? options.region ?? bounds
        let visible = region.intersection(bounds)
        guard GlassViewSnapshot.valid(rect: region, scale: scale), !visible.isEmpty else { return nil }
        let rect = Self.convert(visible, at: root, toNative: true)
        guard let picture = GlassViewSnapshot.image(in: root, rect: rect, scale: scale) else { return nil }
        var masks = [CGRect]()
        let pinnedRegion = options.pinnedIn?.intersection(region) ?? region
        func inspect(_ child: GlassPlatformView) {
            guard !child.isHidden else { return }
            #if os(macOS)
            guard child.alphaValue >= 0.01 else { return }
            let active = child.layer?.animationKeys()?.isEmpty == false
            #else
            guard child.alpha >= 0.01 else { return }
            let active = child.layer.animationKeys()?.isEmpty == false
            #endif
            let box = Self.convert(child.convert(child.bounds, to: root), at: root, toNative: false)
            if options.skip?(child) == true {
                if box.intersects(visible) { masks.append(box) }
                return
            }
            if options.isPinned?(child) == true {
                found.pinned.append(ObjectIdentifier(child))
                let keep = box.intersection(pinnedRegion)
                if !keep.isEmpty { found.touched = true }
                if !box.intersects(visible) { return }
                if keep.isEmpty {
                    masks.append(box)
                    return
                }
                if keep != box {
                    masks.append(contentsOf: Self.outside(keep, inside: box))
                }
            }
            if active && box.intersects(visible) { found.loose = true }
            for subview in child.subviews { inspect(subview) }
        }
        for child in root.subviews { inspect(child) }
        if masks.isEmpty, visible == region { return picture }
        let width = Int((region.width * scale).rounded())
        let height = Int((region.height * scale).rounded())
        guard
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8,
                bytesPerRow: 0, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        context.scaleBy(x: Double(width) / region.width, y: Double(height) / region.height)
        func destination(_ area: CGRect) -> CGRect {
            .init(x: area.minX - region.minX, y: region.maxY - area.maxY, width: area.width, height: area.height)
        }
        context.setBlendMode(.copy)
        context.draw(picture, in: destination(visible))
        if !masks.isEmpty {
            for mask in masks { context.addRect(destination(mask)) }
            context.clip()
            if let clean = options.replacement {
                context.draw(clean, in: destination(bounds))
            } else {
                context.clear(CGRect(origin: .zero, size: region.size))
            }
        }
        return context.makeImage()
    }

    /// Paint in a Core Graphics context whose y axis points down.
    @discardableResult public func draw(
        in context: CGContext, region: CGRect? = nil, origin: CGPoint? = nil, scale: Double = 2
    ) -> Bool {
        guard let root = view else { return false }
        let area = region ?? options.region ?? CGRect(origin: .zero, size: root.bounds.size)
        guard let snapshot = image(in: area, scale: scale) else { return false }
        let target = origin ?? options.origin
        context.saveGState()
        context.translateBy(x: area.minX - target.x, y: area.maxY - target.y)
        context.scaleBy(x: 1, y: -1)
        context.draw(snapshot, in: CGRect(origin: .zero, size: area.size))
        context.restoreGState()
        return true
    }

    /// Include extra source pixels for refraction and bezel reflections.
    @discardableResult public func drawAround(
        _ box: CGRect, reach: Double, in context: CGContext, scale: Double = 2
    ) -> Bool {
        guard reach.isFinite, reach >= 0 else { return false }
        return draw(in: context, region: box.insetBy(dx: -reach, dy: -reach), origin: box.origin, scale: scale)
    }

    private static func outside(_ keep: CGRect, inside box: CGRect) -> [CGRect] {
        [
            CGRect(x: box.minX, y: box.minY, width: box.width, height: keep.minY - box.minY),
            CGRect(x: box.minX, y: keep.maxY, width: box.width, height: box.maxY - keep.maxY),
            CGRect(x: box.minX, y: keep.minY, width: keep.minX - box.minX, height: keep.height),
            CGRect(x: keep.maxX, y: keep.minY, width: box.maxX - keep.maxX, height: keep.height),
        ].filter { !$0.isEmpty }
    }

    // Convert between the source view's local coordinates and top-left
    // points within its visible bounds, including nonzero scroll origins.
    private static func convert(_ rect: CGRect, at root: GlassPlatformView, toNative: Bool) -> CGRect {
        let bounds = root.bounds
        var local = toNative ? rect : rect.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        #if os(macOS)
        if !root.isFlipped { local.origin.y = bounds.height - local.maxY }
        #endif
        return toNative ? local.offsetBy(dx: bounds.minX, dy: bounds.minY) : local
    }

    func sample(from anchor: GlassPlatformView, reach: Double, scale: Double) -> CGImage? {
        guard let root = view, let window = anchor.window, root.window === window,
            root !== anchor, !anchor.isDescendant(of: root), !root.isDescendant(of: anchor),
            !anchor.bounds.isEmpty
        else { return nil }
        let extended = anchor.bounds.insetBy(dx: -reach, dy: -reach)
        let native = anchor.convert(extended, to: root)
        let local = Self.convert(native, at: root, toNative: false)
        return image(in: local, scale: scale)
    }
}

public extension View {
    /// Refract a sibling view that is already mounted in the same window.
    /// The source is weakly held and must not contain this foreground.
    /// Set the capture rate to zero to sample only on layout or invalidation.
    @MainActor func glassBackdrop(
        from source: GlassBackdropSource, surface: Color? = nil, framesPerSecond: Double = 30,
        scale: Double = 1, reach: Double = 0
    ) -> some View {
        modifier(
            SiblingBackdrop(
                source: source, surface: surface, rate: framesPerSecond,
                scale: scale, reach: reach.isFinite ? max(0, reach) : 0))
    }
}

@MainActor private struct SiblingBackdrop: ViewModifier {
    let source: GlassBackdropSource
    let surface: Color?
    let rate, scale, reach: Double
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassViewport) private var viewport
    @Environment(\.glassSurfaceColor) private var inherited
    @State private var bounds = CGRect.zero
    @State private var reader = MountedReader()
    func body(content: Content) -> some View {
        let color = surface ?? inherited ?? (scheme == .dark ? Color(glassHex: 0x17181c) : .white)
        let expanded = bounds.isEmpty ? bounds : bounds.insetBy(dx: -reach, dy: -reach)
        SampledForeground(
            content: content, reader: reader, bounds: expanded, color: color,
            rate: rate, requestedScale: scale, external: source
        )
        .glassViewport(viewport ?? bounds.size)
        .background {
            GeometryReader { proxy in
                SampleAnchor(source: source, reader: reader, reach: reach)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .onChange(of: proxy.frame(in: .global), initial: true) { _, rect in bounds = rect }
            }
        }
    }
}

@MainActor private struct SampleAnchor {
    let source: GlassBackdropSource
    let reader: MountedReader
    let reach: Double
    func install(_ view: GlassPlatformView) {
        reader.capture = { [weak view, weak source, reach] scale in
            guard let view else { return nil }
            return source?.sample(from: view, reach: reach, scale: scale)
        }
    }
}

#if os(macOS)
extension SampleAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        install(view)
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { install(view) }
}
#else
extension SampleAnchor: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isOpaque = false
        install(view)
        return view
    }
    func updateUIView(_ view: UIView, context: Context) { install(view) }
}
#endif
