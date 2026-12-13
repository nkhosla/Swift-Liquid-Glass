import SwiftUI
import Metal

struct SurfaceLightState: Equatable {
    var point: CGPoint = .zero
    var amount: Double = 0
    var glow: GlassHighlight?
}

extension GlassSurfaceLens {
    func frame(
        _ spec: GlassSurfaceSpec, scale: Double, theme: ColorScheme,
        surface background: Color?, tuning: GlassTuning, light: SurfaceLightState
    ) -> GlassFrame {
        let clear = refraction != nil
        let dark = theme == .dark
        var look = optics
        look.tintColor = color
        if look.borderColor != nil && look.borderAlpha == nil { look.borderAlpha = 1 }
        if look.outlineColor != nil && look.outlineAlpha == nil { look.outlineAlpha = 1 }
        if reflection == nil { look.mirror = 0 }
        look.bendMode = .edge
        look.frostMix = refraction?.blurMix ?? 1
        var f = GlassFrame(
            box: rect, scale: scale, dark: dark,
            surface: surface ?? background ?? (dark ? Color(glassHex: 0x17181c) : .white),
            material: clear ? .clear : .tinted(color), corners: corners, tint: refraction?.frost ?? 0,
            blur: refraction?.blur ?? 0, optics: look)
        f.pad = EdgeInsets(
            top: rect.minY, leading: rect.minX, bottom: spec.height - rect.maxY, trailing: spec.width - rect.maxX)
        f.designHeight = f.sh / spec.unit
        f.overrides = .init(
            bevel: bevel, refraction: refraction?.refract ?? 0, strength: strength, shadow: shadow * strength,
            shadowSoftness: shadowSoftness, shadowOffset: shadowOffset, edgeClear: edgeClear)
        f.bodyOffset = bodyX
        f.drops = droplets
        f.blob = blob
        f.tuning = tuning
        let m = tuning.mirror
        let reach = reflection.map { clamp($0.height * m.reach, m.reachMin, max(m.reachMin, m.reachMax)) } ?? 0
        f.tuning.mirror.reachMin = reach
        f.tuning.mirror.reachMax = reach
        if pointerLight {
            f.lightPoint = light.point
            f.light = light.amount
        }
        if let g = glow ?? light.glow {
            f.glowPoint = g.point
            f.glowRadius = g.radius / max(0.001, rect.height)
            f.flash = g.amount
            f.glowBlob = g.spill
            f.showHalo = g.halo
            f.glowOnPanel = g.panel && blob != nil
            f.haloAmount = g.haloAmount
        }
        return f
    }

    func uniforms(_ f: GlassFrame, backdrop: CGRect, viewport: CGSize) -> SurfaceUniforms {
        var u = f.uniforms(backdrop: backdrop)
        let unit = f.unit
        u.uHalf = vec(max(0.5, rect.width / 2 / unit), max(0.5, rect.height / 2 / unit))
        if let d = droplet { u.uDrop = vec(d.x / unit, d.radius / unit, d.softness / unit) }
        let clear = refraction != nil
        let bezel = refraction?.bezel.flatMap { $0.depth > 0 ? $0 : nil }
        let band = clear ? (bezel.map { $0.depth / unit } ?? self.band) : 0
        u.uBand = vec(band)
        let limit = max(0, (min(rect.width, rect.height) / 2 - 0.5) / unit)
        for (i, radius) in corners.radii.enumerated() {
            let r = clamp(radius / unit, 0, limit)
            u.uCorners[i] = Float(r)
            u.uFieldCorners[i] = Float(min(limit, max(band, r)))
        }
        u.uRadius.x = u.uCorners.x
        u.uFieldRadius.x = u.uFieldCorners.x
        u.uMag = vec(refraction?.magnify ?? 0)
        u.uDisp = vec(refraction?.dispersion ?? 0)
        u.uBlurCenter = vec(refraction?.blurCenter ?? 0)
        u.uBlurEdge = vec(refraction?.blurEdge ?? 0)
        let radial = max(0, refraction?.radial ?? 0) / unit
        u.uRadial = vec(radial * viewport.width, radial * viewport.height)
        if let b = bezel {
            u.uBezel = vec(b.depth / unit, b.bend / unit, clamp(b.zoom, 0.25, 8), max(0, b.split))
            u.uBezelShine = vec(clamp(b.shine))
        } else {
            u.uBezel = vec(0, 0, 1, 0)
        }
        if optics.borderColor == nil && (!f.dark || optics.dark?.borderColor == nil) {
            u.uBorderWidth = .zero
            u.uBorderAlpha = .zero
        }
        return u
    }
}

/// Owns only the textures for one canvas. The controller keeps these between
/// synchronous renders as well as when SwiftUI presents successive frames.
@MainActor final class SurfaceStorage {
    struct Layout: Equatable {
        var size: CGSize
        var scale, unit: Double
        var theme: ColorScheme
        var origin: CGPoint
        var revision: UInt64
    }
    private var layout: Layout?
    private(set) var back, front: MTLTexture?
    private(set) var region = CGRect.zero
    private var around: GlassSource?
    private let mirror = GlassMirror()
    private var paintedAt = -Double.infinity
    var fading: Bool { mirror.isFading }
    var submission: UUID?
    var reflectionRevision: UInt64 = 0
    var reflectionsPaused = false
    private var mirroredRevision: UInt64?

    func refresh(_ next: Layout) -> Bool {
        let changed = layout != next
        if layout?.size != next.size || layout?.scale != next.scale || layout?.unit != next.unit
            || layout?.theme != next.theme
        {
            back = nil
            front = nil
            around = nil
            mirror.reset()
        }
        layout = next
        return changed
    }

    static func context(_ pixels: CGRect, scale: Double) -> CGContext? {
        let w = pixels.width, h = pixels.height
        guard w >= 1, h >= 1, w <= 16384, h <= 16384, w * h <= 16_000_000,
            let ctx = CGContext(
                data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format)
        else { return nil }
        ctx.translateBy(x: -pixels.minX, y: h + pixels.minY)
        ctx.scaleBy(x: scale, y: -scale)
        return ctx
    }

    func paint(_ lens: GlassSurfaceLens, frame f: GlassFrame, joined: Bool, scale: Double) -> Bool {
        guard let painter = lens.refraction else {
            back = nil
            front = nil
            region = CGRect(origin: .zero, size: f.pixels)
            return true
        }
        guard let renderer = GlassRenderer.shared else { return false }
        let part = lens.sourceRect(pixels: f.pixels, scale: scale, unit: f.unit, joined: joined)
        guard let background = Self.context(part, scale: scale) else { return false }
        let foreground = painter.hasForeground ? Self.context(CGRect(origin: .zero, size: f.pixels), scale: scale) : nil
        if painter.hasForeground && foreground == nil { return false }
        let changed = painter.paint(background, foreground)
        if !changed, back != nil, region.contains(part), painter.hasForeground == (front != nil) { return true }
        guard let tex = renderer.texture(background) else { return false }
        let top = foreground.flatMap { renderer.texture($0, mipmapped: false) }
        if painter.hasForeground && top == nil { return false }
        back = tex
        front = top
        region = part
        return true
    }

    func reflections(
        _ painting: GlassSurfaceReflection?, frame: GlassFrame, origin: CGPoint, refresh: Bool, reduced: Bool,
        at now: Double
    ) -> MTLTexture? {
        guard let painting, (frame.optics.mirror ?? 1) > 0, frame.material == .clear else {
            around = nil
            mirror.reset()
            return nil
        }
        let reach = frame.tuning.mirror.reachMin
        let dimensions = frame.canvas.size
        // The reference reads one pixel per two points in the surrounding image.
        let pixels = CGRect(
            x: 0, y: 0, width: max(2, ceil((dimensions.width + 2 * reach) * 0.5)),
            height: max(2, ceil((dimensions.height + 2 * reach) * 0.5)))
        let bounds = CGRect(
            x: origin.x - reach, y: origin.y - reach, width: pixels.width * 2, height: pixels.height * 2)
        if refresh || around?.bounds != bounds { mirroredRevision = nil }
        if !reflectionsPaused && (mirroredRevision != reflectionRevision || (painting.live && now - paintedAt >= 0.4)) {
            guard let c = Self.context(pixels, scale: 0.5) else { return nil }
            c.translateBy(x: reach, y: reach)
            painting.paint(c, reach)
            guard let image = c.makeImage() else { return nil }
            around = GlassSource(bounds: bounds, color: frame.surface) { image }
            paintedAt = now
            mirroredRevision = reflectionRevision
        }
        guard let source = around, let picture = source.texture(live: false) else { return nil }
        let fade = frame.tuning.mirror.fade
        guard !reduced, fade > 0 else {
            mirror.reset()
            return picture
        }
        return mirror.sample(picture, source: source, fade: fade, live: painting.live, at: now)
    }

    func render(
        _ lens: GlassSurfaceLens, _ frame: GlassFrame, viewport: CGSize, origin: CGPoint,
        near: [(GlassFrame, Bool)], refresh: Bool, reduced: Bool, now: Double, lightingOnly: Bool,
        deferReadback: Bool? = nil
    ) -> CGImage? {
        guard let renderer = GlassRenderer.shared else { return nil }
        let needsFullImage = !near.isEmpty && region != CGRect(origin: .zero, size: frame.pixels)
        if !lightingOnly || back == nil || refresh || needsFullImage {
            guard paint(lens, frame: frame, joined: !near.isEmpty, scale: frame.scale) else { return nil }
        }
        let backdrop = region.applying(.init(scaleX: 1 / frame.scale, y: 1 / frame.scale))
        var u = lens.uniforms(frame, backdrop: backdrop, viewport: viewport)
        let rim = reflections(
            lens.reflection, frame: frame, origin: origin, refresh: refresh, reduced: reduced, at: now)
        if let rim {
            let reach = frame.tuning.mirror.reachMin, s = frame.unit
            u.uAroundBox = vec(-reach / s, -reach / s, Double(rim.width) * 2 / s, Double(rim.height) * 2 / s)
            u.uAroundScale = vec(0.5 * s)
        } else {
            u.uMirror = .zero
            u.uReach = .zero
        }
        frame.addNeighbors(near, to: &u)
        return renderer.render(
            .surface, size: frame.pixels, uniforms: u, textures: [back, front, rim, nil], deferReadback: deferReadback)
    }
}
