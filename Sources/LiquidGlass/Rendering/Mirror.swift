import SwiftUI
import Metal

/// The rim has its own clock. The view through the lens remains current
/// even while the surroundings reflected in the rim are changing.
@MainActor final class GlassMirror {
    private var previous: MTLTexture?
    private var current: MTLTexture?
    private var glance: [UInt8]?
    private var origin = CGPoint.zero
    private var offset = CGPoint.zero
    private var started = -Double.infinity
    private var checked = -Double.infinity
    private var span = 0.0
    private var even = false
    private static let cadence = 0.4

    // Snapshot the rim separately at half a pixel per point. Using the full
    // backdrop directly clamps out-of-bounds rays to the artwork's edge
    // and selects a different set of mip levels for the soft reflection.
    private var surroundings: GlassSource?
    private var owner: UUID?
    private var sampledAt = -Double.infinity

    func region(
        source: GlassSource, canvas: CGRect, reach: Double, live: Bool, at now: Double
    ) -> GlassSource? {
        let width = max(2, ceil((canvas.width + reach * 2) * 0.5))
        let height = max(2, ceil((canvas.height + reach * 2) * 0.5))
        guard width.isFinite, height.isFinite, width <= 16384, height <= 16384, width * height <= 16_000_000,
            !source.bounds.isEmpty
        else { return nil }
        let rect = CGRect(x: canvas.minX - reach, y: canvas.minY - reach, width: width * 2, height: height * 2)
        if let surroundings, surroundings.bounds == rect,
            live ? now - sampledAt < Self.cadence : owner == source.id
        {
            return surroundings
        }
        guard let picture = source.image(live: live),
            let ctx = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        let area = source.bounds
        let rectInImage = CGRect(
            x: (rect.minX - area.minX) * Double(picture.width) / area.width,
            y: (rect.minY - area.minY) * Double(picture.height) / area.height,
            width: rect.width * Double(picture.width) / area.width,
            height: rect.height * Double(picture.height) / area.height)
        let part = rectInImage.integral.intersection(
            CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
        if !part.isEmpty, let cropped = picture.cropping(to: part) {
            ctx.interpolationQuality = .high
            ctx.draw(
                cropped,
                in: CGRect(
                    x: (part.minX - rectInImage.minX) * width / rectInImage.width,
                    y: (rectInImage.maxY - part.maxY) * height / rectInImage.height,
                    width: part.width * width / rectInImage.width,
                    height: part.height * height / rectInImage.height))
        }
        guard let image = ctx.makeImage() else { return nil }
        // Moving a lens over unchanged artwork changes the crop, not the
        // artwork. Keep its reflection attached to the page while dragging.
        if let surroundings, surroundings.bounds != rect {
            clearTransition()
        }
        sampledAt = now
        owner = source.id
        let region = GlassSource(bounds: rect, color: source.color) { image }
        surroundings = region
        return region
    }

    var isFading: Bool { previous != nil }
    func share(at now: Double) -> Double {
        guard span > 0, previous != nil else { return 1 }
        let t = clamp((now - started) / span)
        return even ? t : 0.5 - 0.5 * cos(.pi * t)
    }
    private func picture(at now: Double) -> MTLTexture? {
        guard let previous, let current else { return current }
        let share = share(at: now)
        guard share < 1 else {
            self.previous = nil
            return current
        }
        if share <= 0 && offset == .zero { return previous }
        return GlassRenderer.shared?.mix(previous, current, offset: offset, share: share) ?? current
    }
    func clearTransition() {
        current = nil
        previous = nil
        glance = nil
        checked = -.infinity
    }
    func reset() {
        clearTransition()
        owner = nil
        surroundings = nil
        sampledAt = -.infinity
    }

    /// The web engine compares the surrounding picture at 1/8 pixel per
    /// point, ignoring changes of at most 2/255. Do not restart a fade on
    /// redraws of the same content or on a change of viewport dimensions.
    func sample(_ texture: MTLTexture, source: GlassSource, fade: Double, live: Bool, at now: Double) -> MTLTexture {
        guard fade > 0 else {
            clearTransition()
            return texture
        }
        if texture === current
            || (live && current != nil && now - checked < Self.cadence && current?.width == texture.width
                && current?.height == texture.height)
        {
            return picture(at: now) ?? texture
        }
        checked = now
        let next = source.glance()
        if let current, current.width == texture.width, current.height == texture.height,
            let a = glance, let b = next, fade > 0
        {
            if Self.unlike(a, b) {
                previous = picture(at: now)
                started = now
                span = live ? min(Self.cadence, fade / 1000) : fade / 1000
                even = live
                let box = source.bounds
                offset = CGPoint(
                    x: (box.minX - origin.x) / max(1, box.width), y: (box.minY - origin.y) / max(1, box.height))
            }
        } else {
            previous = nil
        }
        current = texture
        origin = source.bounds.origin
        glance = next
        return picture(at: now) ?? texture
    }
    static func unlike(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count else { return true }
        for i in a.indices where abs(Int(a[i]) - Int(b[i])) > 2 { return true }
        return false
    }
}

extension GlassRenderer {
    /// Keep the mixed picture on the GPU. A change halfway through a fade
    /// starts at exactly the picture being shown, including its mip levels.
    func mix(_ previous: MTLTexture, _ current: MTLTexture, offset: CGPoint, share: Double) -> MTLTexture? {
        guard let pipeline = pipeline(.mirror), let cmd = queue.makeCommandBuffer() else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: current.width, height: current.height, mipmapped: true)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        guard let result = device.makeTexture(descriptor: d) else { return nil }
        let settings = vec(offset.x, offset.y, clamp(share))
        guard encode(cmd, to: result, pipeline: pipeline, uniforms: settings, textures: [previous, current]) else {
            return nil
        }
        if result.mipmapLevelCount > 1, let blit = cmd.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: result)
            blit.endEncoding()
        }
        cmd.commit()
        return result
    }
}
