import SwiftUI
import Metal

/// All geometry outside the shader is in top-left-origin points.
struct GlassFrame: Equatable {
    var box: CGRect
    var scale: Double
    var dark: Bool
    var surface: Color
    var material: GlassMaterial = .clear
    var corners: GlassCorners = .capsule
    var tint = 0.6, blur = 0.0
    var optics = GlassOptics()
    var restHeight: Double?
    var viewport: CGSize?
    var press = 0.0
    var expansion = CGSize.zero
    var stretch = CGSize(width: 1, height: 1)
    var droplet = 0.0
    var closing = 0.0
    var drops = [GlassDrop]()
    var shrink = 0.0
    var bodyOffset: Double?
    var blob: GlassBlob?
    var pointer: CGPoint?
    var cursorAim: GlassCursorAim?
    var light = 0.0
    var flash = 0.0
    var glowRadius = 1.65
    var showHalo = false
    var haloAmount: Double?
    var live = false
    var pad: EdgeInsets?
    var tuning = GlassTuning()
    var lightPoint: CGPoint?
    var glowPoint: CGPoint?
    var glowBlob = 1.0
    var glowHeight: Double?
    var glowOnPanel = false
    var designHeight = 120.0
    var overrides: LensOverrides?
    struct LensOverrides: Equatable {
        var bevel: Double = 50.4
        var refraction: Double = 44
        var strength: Double = 1
        var shadow: Double = 0.066
        var shadowSoftness: Double = 20.4
        var shadowOffset: Double = 11
        var edgeClear: Double = 0.2
    }

    var h: Double { box.height }
    var w: Double { box.width }
    var sh: Double { max(1, restHeight ?? h) }
    var unit: Double { sh / designHeight }
    var pressingScale: Double {
        1 + min(tuning.swell.pressScale - 1, 2 * tuning.swell.maxGrow / max(1, w)) * clamp(press, -0.12, 1.15)
    }
    var hp: Double { h / 2 * pressingScale + expansion.height }
    var pull: Double { shrink + h * (1 + tuning.swell.dropletGap) * clamp(droplet, 0, 1.06) }
    var hx: Double { max(0.5, ((w - pull) / 2 * pressingScale + expansion.width) * stretch.width) }
    var hy: Double { max(0.5, hp * stretch.height) }
    var bodyX: Double { bodyOffset ?? (-pull / 2 * stretch.width * pressingScale) }
    var center: CGPoint { CGPoint(x: box.midX + bodyX, y: box.midY) }
    var padding: EdgeInsets {
        if let pad { return pad }
        let cast = (optics.shadow ?? 1) > 0
        let soft = 34 * max(0.05, optics.shadowSoftness ?? 1) * 1.5
        let below = (22 * max(0, optics.shadowOffset ?? 1) * 1.6 + soft) / 120
        let extra = cast && (optics.shadowSoftness ?? 1) > 1 ? ceil(sh * soft / 120) + 8 : 0
        let reach = max(hx + abs(bodyX), w / 2 + abs(expansion.width))
        let out = optics.bendMode == .bezel ? max(0, -(optics.refraction ?? 2) * bezelWidth / 2) + 2 : 0
        let x = max(8, ceil(reach - w / 2 + 2), extra, out)
        let top = max(10, ceil(hy - h / 2 + 2), ceil(extra / 3), out)
        var result = EdgeInsets(
            top: top, leading: x,
            bottom: cast ? max(out, (sh * max(0.8, below + 0.08) + 4).rounded() + (extra > 0 ? 8 : 0)) : top,
            trailing: x)
        let bounds =
            (blob.map { [$0.bounds] } ?? [])
            + drops.map {
                CGRect(x: $0.x - $0.radius, y: $0.y - $0.radius, width: 2 * $0.radius, height: 2 * $0.radius)
            }
        for r in bounds {
            result.leading = max(result.leading, ceil(-r.minX - w / 2 + 10))
            result.trailing = max(result.trailing, ceil(r.maxX - w / 2 + 10))
            result.top = max(result.top, ceil(-r.minY - h / 2 + 10))
            result.bottom = max(result.bottom, ceil(r.maxY - h / 2 + 10))
        }
        return result
    }
    var canvas: CGRect {
        let p = padding
        return CGRect(
            x: box.minX - p.leading, y: box.minY - p.top, width: w + p.leading + p.trailing,
            height: h + p.top + p.bottom)
    }
    var pixels: CGSize { CGSize(width: (canvas.width * scale).rounded(), height: (canvas.height * scale).rounded()) }
    var bezelWidth: Double {
        guard optics.bendMode == .bezel else { return 0 }
        if let depth = optics.bendDepth { return clamp(depth) * min(w, h) / 2 }
        return min(0.3 * min(w, h), 36)
    }

    var mirrorReach: Double {
        let m = tuning.mirror
        return clamp(sh * m.reach, m.reachMin, max(m.reachMin, m.reachMax))
    }

    func uniforms(backdrop: CGRect?, viewport: CGSize? = nil) -> SurfaceUniforms {
        var u = SurfaceUniforms()
        let o = optics, pc = clamp(press), s = unit, p = padding
        let strength = overrides?.strength ?? clamp(o.light ?? 1, 0.0001, 3)
        let clear = material == .clear
        u.uSize = vec(pixels.width, pixels.height)
        u.uUnit = vec(s * scale)
        u.uDevicePx = vec(1 / (s * scale))
        u.uCssPx = vec(1 / s)
        u.uCenter = vec((p.leading + w / 2) / s, (p.top + h / 2) / s)
        u.uHalf = vec(hx / s, hy / s)
        u.uBodyX = vec(bodyX / s)
        let round = corners.radii.allSatisfy { $0 >= min(w, h) / 2 - 0.5 }
        let radius = round ? 999 : corners.topLeft * hp / max(0.5, h / 2)
        let maxR = max(0, min(hx, hy) - 0.5)
        let bevel = mix(50.4, 62, pc)
        let band =
            bezelWidth > 0
            ? bezelWidth / s
            : (!round && droplet == 0 && drops.isEmpty ? bevel * 0.35 * max(0.05, o.bendDepth ?? 1) : 0)
        u.uBand = vec(clear ? band : 0)
        for (i, r) in corners.radii.enumerated() {
            let actual = clamp(r * hp / max(0.5, h / 2), 0, maxR) / s
            u.uCorners[i] = Float(actual)
            u.uFieldCorners[i] = Float(min(max(actual, band), maxR / s))
        }
        u.uRadius.x = u.uCorners.x
        u.uFieldRadius.x = u.uFieldCorners.x
        u.uBevel = vec(
            max(2, overrides?.bevel ?? ((round ? bevel : min(bevel, radius / s * 1.2)) * max(0.05, o.bevel ?? 1))))
        if droplet > 0.001 {
            let bridge = h * 0.34 * stretch.height * smooth(0, 0.15, droplet) * (1 - smooth(0.8, 1, droplet))
            let dip = hypot(hy, bodyX) - hy
            let dropX =
                (w / 2 - h / 2) * pressingScale
                + mix(expansion.width - expansion.height, expansion.width * 0.5, smooth(0, 0.15, droplet))
            u.uDrop = vec(dropX * stretch.width / s, hy / s, mix(bridge, min(bridge, 4 * dip), closing) / s)
        }
        u.uDropCount = vec(Double(min(4, drops.count)))
        for (i, d) in drops.prefix(4).enumerated() {
            place(&u.uDrops, i, vec(d.x / s, d.y / s, d.radius / s, d.softness / s))
        }
        let surfaceRGBA = surface.rgba(dark)
        u.uSurface = surfaceRGBA
        let lightBackground = surfaceRGBA.brightness > 0.5
        let base: V4
        if case let .tinted(color) = material {
            let fill = color.rgba(dark)
            base = surfaceRGBA + (fill - surfaceRGBA) * fill.w
        } else {
            base = (o.tintColor ?? (lightBackground ? .white : o.dark?.tintColor ?? .black)).rgba(dark)
        }
        let line = base.brightness <= 0.5 ? o.dark : nil
        u.uColor = base
        let frost = clear ? clamp(line?.tint ?? tint) : 0
        u.uFrost = vec(frost)
        u.uTextured = vec(clear ? 1 : 0)
        u.uFrostBlur = vec(max(0, blur) / s)
        u.uFrostMix = vec(clamp(o.frostMix ?? 1))
        u.uFrostEdge = vec(max(0.05, o.frostEdge ?? 1))
        u.uSaturation = vec(max(0, o.saturation ?? 1))
        u.uRefract = vec(overrides?.refraction ?? (mix(44, 37, pc) * max(0, o.refraction ?? 1)))
        u.uMag = vec(max(0, o.magnify ?? 0))
        u.uDisp = vec(max(0, o.dispersion ?? 0.12))
        u.uBlurCenter = vec(max(0, o.clearBlur ?? 0.35))
        u.uBlurEdge = vec(max(0, o.clearBlurEdge ?? 2.2))
        u.uBlurShift = vec(log2(max(s * scale / 2.27, 0.001)))
        u.uBendCurve = vec(max(0.05, o.bendCurve ?? 1.6))
        u.uEdgeBand = vec(0.35 * max(0.05, o.bendDepth ?? 1))
        if o.bendMode == .radial {
            let view = viewport ?? self.viewport ?? backdrop?.size ?? box.size
            let k = 0.065 * max(0, o.refraction ?? 1) / s
            u.uRadial = vec(k * view.width, k * view.height)
        }
        u.uBezel = vec(
            bezelWidth / s, (o.refraction ?? 2) * 0.5 * bezelWidth / s, clamp(o.zoom ?? 1, 0.25, 8),
            0.2 * max(0, o.dispersion ?? 0.6))
        u.uBezelShine = vec(bezelWidth > 0 ? clamp(o.rimShine ?? 0) : 0)
        u.uRim = vec(0.55 * strength * (o.rim ?? 1))
        u.uRimWidth = vec(max(0.05, o.rimWidth ?? 1))
        u.uCaustic = vec(0.08 * strength * (o.caustic ?? 1))
        u.uInner = vec(0.1 * strength * (o.inner ?? 1))
        u.uTopRefl = vec(0.3 * strength * (o.reflection ?? 1))
        u.uTopBase = vec(0.02 * strength * (o.reflection ?? 1))
        u.uFresnel = vec(0.02 * (o.fresnel ?? 1))
        u.uShadow = vec(overrides?.shadow ?? (0.12 * mix(0.55, 1, pc) * max(0, o.shadow ?? 1)))
        u.uShadowSoft = vec(overrides?.shadowSoftness ?? (34 * mix(0.6, 1, pc) * max(0.05, o.shadowSoftness ?? 1)))
        u.uShadowOffset = vec(overrides?.shadowOffset ?? (22 * mix(0.5, 1, pc) * max(0, o.shadowOffset ?? 1)))
        u.uShadowFlush = vec(o.shadowFlush == true ? 1 : 0)
        u.uEdgeClear = vec(overrides?.edgeClear ?? 0.2)
        let border = (line?.borderColor ?? o.borderColor ?? .black).rgba(dark)
        let outline = (line?.outlineColor ?? o.outlineColor ?? .black).rgba(dark)
        let alpha = clamp((line?.outlineAlpha ?? o.outlineAlpha ?? 0) * Double(outline.w))
        let ow = alpha > 0 ? max(0, o.outlineWidth ?? 1) : 0
        u.uOutline = outline.withAlpha(alpha)
        u.uOutlineWidth = vec(ow / s)
        u.uBorder = border
        u.uBorderAlpha = vec(clamp((line?.borderAlpha ?? o.borderAlpha ?? 0) * Double(border.w)))
        u.uBorderWidth = vec((max(0, o.borderWidth ?? 1) + ow) / s)
        let seen = clear ? clamp((1 - frost) / 0.4) : 0
        let mirror = seen * strength * max(0, o.mirror ?? 1)
        let m = tuning.mirror
        let reach = mirrorReach
        let depth = max(0.01, m.depth) * max(1, min(hx, hy, reach > 0 ? reach : .infinity)) / s
        u.uReach = vec(reach / s)
        u.uSoft = vec(max(0, m.soft) * reach / s)
        u.uMirror = vec(clamp(m.line) * mirror, m.band * mirror, depth, clamp(m.dim))
        let total = max(m.near + m.mid + m.far, 0.001)
        u.uSeen = vec(m.near / total, m.mid / total, m.far / total, max(0, m.gain))
        u.uBounce = vec(max(0, m.bounce), clamp(m.tint) * seen)
        u.uFall = vec(max(0.05, m.fall))
        u.uUnder = vec(max(0, m.under), max(m.under + 0.001, m.underFull))
        let pic = backdrop ?? canvas
        let rw = max(pic.width, 1), rh = max(pic.height, 1)
        u.uUV = vec(canvas.width / rw, canvas.height / rh, (canvas.minX - pic.minX) / rw, (pic.maxY - canvas.maxY) / rh)
        u.uAroundBox = vec((pic.minX - canvas.minX) / s, (pic.minY - canvas.minY) / s, rw / s, rh / s)
        u.uAroundScale = vec(scale * s)
        let pt = pointer ?? .zero
        let aim = cursorAim ?? GlassCursorAim(direction: pt, amount: pointer == nil ? 0 : 1)
        u.uLightDir = aim.vector
        u.uLightMix = vec(o.cursorLight != false ? aim.amount : 0)
        let l = tuning.light, spot = lightPoint ?? pt, glow = glowPoint ?? pt
        let radiusOfLight = clamp(max(hx, hy) * 2 * l.size, l.sizeMin, max(l.sizeMin, l.sizeMax))
        let power = clamp(mix(l.strengthDark, l.strength, smooth(0.25, 0.6, Double(surfaceRGBA.brightness))))
        u.uLight = vec(spot.x / s, spot.y / s, radiusOfLight / s, l.on ? clamp(light) * power : 0)
        u.uGlow = vec(glow.x / s, glow.y / s, (glowHeight ?? h) * glowRadius / s, max(0, flash))
        u.uGlowHalo = vec(showHalo ? (glowOnPanel ? 2 : 1) : 0, clamp(haloAmount ?? tuning.glow.wide.halo))
        u.uGlowBlob = vec(clamp(glowBlob))
        if let b = blob {
            let r = b.bounds
            u.uBlob = vec(r.midX / s, r.midY / s, r.width / 2 / s, r.height / 2 / s)
            u.uBlobShape = vec(b.radius / s, b.softness / s, b.excludesBody ? 1 : 0)
            u.uBlobNeck = vec((b.neck?.x ?? 0) / s, (b.neck?.y ?? 0) / s)
            u.uBlobFade = vec(b.fade, b.fadeReach)
            u.uBlobMat = vec(
                clamp(b.tint ?? 0), max(0, b.blur) / s, max(0.05, b.bendCurve), 0.35 * max(0.05, b.bendDepth))
            u.uBlobLine = vec(
                max(0, b.borderWidth) / s, clamp(b.borderAlpha), b.tint == nil ? 0 : 1, clamp(b.borderShade))
            u.uBlobLook = (b.color?.rgba(dark) ?? base).withAlpha(max(0, b.saturation ?? o.saturation ?? 1))
        }
        return u
    }

    @MainActor func render(
        source: GlassSource?, custom: MTLTexture? = nil, front: MTLTexture? = nil, customOrigin: CGPoint? = nil,
        near: [(GlassFrame, Bool)] = [], mirror: GlassMirror? = nil, reflection: GlassSource? = nil, at now: Double = 0
    ) -> CGImage? {
        guard let renderer = GlassRenderer.shared, w > 0, h > 0 else { return nil }
        let texture = custom ?? (material == .clear ? source?.texture(live: live) : nil)
        var u = uniforms(backdrop: custom == nil ? source?.bounds : nil)
        var around: MTLTexture?
        if let source = reflection ?? source, material == .clear, (optics.mirror ?? 1) > 0,
            custom == nil || customOrigin != nil, u.uMirror.x + u.uMirror.y > 0
        {
            let live = live || source.pushed
            let origin = customOrigin ?? .zero
            let area = canvas.offsetBy(dx: origin.x, dy: origin.y)
            let cache = mirror ?? GlassMirror()
            if let region = cache.region(
                source: source, canvas: area, reach: mirrorReach, live: live, at: now),
                let image = region.texture(live: false)
            {
                let rect = region.bounds
                u.uAroundBox = vec(
                    (rect.minX - area.minX) / unit, (rect.minY - area.minY) / unit, rect.width / unit,
                    rect.height / unit)
                u.uAroundScale = vec(0.5 * unit)
                if let mirror {
                    around = mirror.sample(
                        image, source: region, fade: tuning.mirror.fade, live: live, at: now)
                } else {
                    around = image
                }
            }
        }
        if around == nil {
            u.uMirror.x = 0
            u.uMirror.y = 0
            u.uReach = .zero
            mirror?.reset()
        }
        addNeighbors(near, to: &u)
        return renderer.render(.surface, size: pixels, uniforms: u, textures: [texture, front, around, nil])
    }
}

func place(_ slots: inout (V4, V4, V4, V4), _ index: Int, _ value: V4) {
    switch index {
    case 0: slots.0 = value
    case 1: slots.1 = value
    case 2: slots.2 = value
    case 3: slots.3 = value
    default: break
    }
}
