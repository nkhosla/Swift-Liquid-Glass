import SwiftUI

/// Own the sweep in a separate transparent native overlay. The two snapshots
/// read the *mounted* view tree, so controls, bindings, scroll offsets and
/// platform-backed text participate. Only the host rectangle is sampled.
@MainActor struct PageCapture {
    var controller: GlassSweepController
    var frame: CGRect
    var scale: Double
    var reduced: Bool
    var source: GlassSource?
    var overlay: AnyView

    /// The gathering ripple moves a picture of the page without its live initiator.
    /// Otherwise a translated copy of the label appears beside the button as it sinks.
    static func excluding(_ control: CGRect, from image: CGImage, region: CGRect, background: GlassSource) -> CGImage? {
        guard !control.isEmpty, !region.isEmpty, let backdrop = background.image(),
            background.bounds.contains(control.offsetBy(dx: region.minX, dy: region.minY)),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        context.scaleBy(x: Double(image.width) / region.width, y: Double(image.height) / region.height)
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(origin: .zero, size: region.size))
        let clip = CGRect(
            x: control.minX, y: region.height - control.maxY, width: control.width, height: control.height)
        // The visible glass can swell, shed a small droplet or cast a shadow
        // outside the unscaled SwiftUI frame on the initial press.
        let margin = clamp(control.height * 0.32, 12, 32)
        context.clip(to: clip.insetBy(dx: -margin, dy: -margin))
        context.draw(
            backdrop,
            in: CGRect(
                x: background.bounds.minX - region.minX, y: region.maxY - background.bounds.maxY,
                width: background.bounds.width, height: background.bounds.height))
        return context.makeImage()
    }
    /// Resolve all exclusions in one copy, so many excluded subviews do not
    /// allocate one full-resolution page per rectangle.
    static func removing(_ rects: [CGRect], from image: CGImage, region: CGRect, background: GlassSource) -> CGImage? {
        guard !rects.isEmpty, !region.isEmpty, let backdrop = background.image(),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        context.scaleBy(x: Double(image.width) / region.width, y: Double(image.height) / region.height)
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(origin: .zero, size: region.size))
        for r in rects {
            context.addRect(.init(x: r.minX, y: region.height - r.maxY, width: r.width, height: r.height))
        }
        context.clip()
        context.draw(
            backdrop,
            in: CGRect(
                x: background.bounds.minX - region.minX, y: region.maxY - background.bounds.maxY,
                width: background.bounds.width, height: background.bounds.height))
        return context.makeImage()
    }
    func install(_ capture: @escaping @MainActor () -> CGImage?) {
        let size = frame.size
        let dpr = scale
        let region = frame
        controller.bounds = frame
        controller.reduced = reduced
        controller.capture = { [weak controller] options in
            guard let controller, size.width > 0, size.height > 0 else { return nil }
            let picture: CGImage?
            if let provided = controller.snapshot {
                picture = provided(size, dpr)
            } else {
                picture = capture()
            }
            guard var image = picture else { return nil }
            if controller.snapshot == nil, let source, !options.skip.isEmpty {
                image = PageCapture.removing(options.skip, from: image, region: region, background: source) ?? image
            }
            let factor = clamp(sqrt(size.width * size.height / (393 * 852)), 0.6, 2.2)
            let plain: CGImage?
            if controller.snapshot == nil, let keep = options.keep, let source {
                plain = PageCapture.excluding(keep, from: image, region: region, background: source)
            } else {
                plain = nil
            }
            return GlassPicture(
                image, sigma: options.look == .wave ? max(7, options.wave.blur) : 0, scale: dpr * factor,
                withoutControl: plain)
        }
    }
}

#if os(macOS)
extension PageCapture: NSViewRepresentable {
    final class Overlay: NSHostingView<AnyView> {
        override var isOpaque: Bool { false }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
    func makeNSView(context: Context) -> Overlay {
        let layer = Overlay(rootView: overlay)
        layer.sizingOptions = []
        return layer
    }
    func updateNSView(_ view: Overlay, context: Context) {
        view.rootView = overlay
        install { [weak view, scale] in
            guard let view, let root = view.window?.contentView else { return nil }
            let rect = view.convert(view.bounds, to: root)
            guard rect.width > 0, rect.height > 0, rect.intersects(root.bounds) else { return nil }
            let hidden = view.isHidden
            view.isHidden = true
            defer { view.isHidden = hidden }
            return GlassViewSnapshot.image(in: root, rect: rect, scale: scale)
        }
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Overlay, context: Context) -> CGSize? { frame.size }
}
#else
extension PageCapture: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let layer = UIHostingController(rootView: overlay)
        layer.safeAreaRegions = []
        layer.view.backgroundColor = .clear
        layer.view.isOpaque = false
        layer.view.isUserInteractionEnabled = false
        layer.view.accessibilityElementsHidden = true
        return layer
    }
    func updateUIViewController(_ layer: UIHostingController<AnyView>, context: Context) {
        layer.rootView = overlay
        install { [weak view = layer.view, scale] in
            guard let view, let root = view.window?.rootViewController?.view else { return nil }
            let rect = view.convert(view.bounds, to: root)
            guard rect.width > 0, rect.height > 0, rect.intersects(root.bounds) else { return nil }
            let hidden = view.isHidden
            view.isHidden = true
            defer { view.isHidden = hidden }
            return GlassViewSnapshot.image(in: root, rect: rect, scale: scale)
        }
    }
    func sizeThatFits(
        _ proposal: ProposedViewSize, uiViewController: UIHostingController<AnyView>, context: Context
    ) -> CGSize? { frame.size }
}
#endif
