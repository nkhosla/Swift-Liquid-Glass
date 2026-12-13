import SwiftUI
#if os(macOS)
public typealias GlassPlatformView = NSView
#else
public typealias GlassPlatformView = UIView
#endif

/// Snapshot only an app-owned view in its local coordinate system.
@MainActor public enum GlassViewSnapshot {
    static func valid(rect: CGRect, scale: Double) -> Bool {
        let w = (rect.width * scale).rounded(), h = (rect.height * scale).rounded()
        return !rect.isEmpty && rect.minX.isFinite && rect.minY.isFinite && scale.isFinite && scale > 0 && w > 0
            && h > 0 && w <= 16384 && h <= 16384 && w * h <= 16_000_000
    }

    #if os(macOS)
    /// Capture an app-owned rectangle in the view's native coordinate system.
    public static func image(in root: NSView, rect: CGRect, scale: Double) -> CGImage? {
        guard valid(rect: rect, scale: scale) else { return nil }
        root.layoutSubtreeIfNeeded()
        guard
            let buffer = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: max(1, Int((rect.width * scale).rounded())),
                pixelsHigh: max(1, Int((rect.height * scale).rounded())),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 32)
        else { return nil }
        buffer.size = rect.size
        root.cacheDisplay(in: rect, to: buffer)
        return buffer.converting(to: .sRGB, renderingIntent: .relativeColorimetric)?.cgImage ?? buffer.cgImage
    }
    #else
    /// Capture an app-owned rectangle in the view's native coordinate system.
    public static func image(in root: UIView, rect: CGRect, scale: Double) -> CGImage? {
        guard valid(rect: rect, scale: scale) else { return nil }
        root.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        return renderer.image { ctx in
            ctx.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
            if !root.drawHierarchy(in: root.bounds, afterScreenUpdates: true) {
                root.layer.render(in: ctx.cgContext)
            }
        }.cgImage
    }
    #endif
}
