// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.
import SwiftUI

/// A wave front in the original 393 × 852 design space. The same equations
/// drive the colour field and the particles, including the launch delay.
struct GlassWaveFrame {
    let options: SweepOptions
    let time: Double
    let size: CGSize
    let focus: CGPoint?
    let source: CGRect
    let factor: Double
    var style: SweepWave { options.wave }
    var ring: Bool { options.from == .center }
    var sideways: Bool { options.from == .left || options.from == .right }
    var width: Double { size.width / factor }
    var height: Double { size.height / factor }
    var since: Double { time - style.anticipation }
    var x: Double { clamp(since / max(0.001, style.travel)) }
    var moved: Double { cubicTiming(x, style.easeX1, style.easeY1, style.easeX2, style.easeY2) }
    var gathered: Double { smooth(0, max(0.001, style.anticipation), time) }
    var start: Double { min(source.width, source.height) / 2 }
    var length: Double { sideways ? source.height : source.width }
    var shift: Double { lean * length / 2 }
    var lean: Double {
        guard let focus, !ring else { return 0 }
        let off = sideways ? focus.y - source.midY : focus.x - source.midX
        return clamp(off / max(1, length / 2), -1, 1) * style.orientation
    }
    var turned: Double { sideways ? .pi / 2 : 0 }
    var tilt: Double { turned + lean * 0.45 * smooth(0, 0.1, moved) }
    var ox: Double { source.midX + shift * smooth(0, 0.1, moved) * cos(turned) }
    var oy: Double { source.midY + shift * smooth(0, 0.1, moved) * sin(turned) }
    var squash: Double { ring ? 1 : 1.4 }
    var reach: Double {
        var distance = 0.0
        let c = cos(turned + lean * 0.45), s = sin(turned + lean * 0.45)
        for i in 0..<4 {
            let dx = (i & 1 > 0 ? width : 0) - source.midX - shift * cos(turned)
            let dy = (i & 2 > 0 ? height : 0) - source.midY - shift * sin(turned)
            distance = max(distance, hypot((c * dx + s * dy) * squash, -s * dx + c * dy))
        }
        return distance
    }
    var keepOpacity: Double {
        guard ring, let rect = options.under else { return 0 }
        let x = source.midX * factor, y = source.midY * factor
        let far = hypot(max(abs(rect.minX - x), abs(rect.maxX - x)), max(abs(rect.minY - y), abs(rect.maxY - y)))
        return 1 - smooth(0, 0.3 * size.height, radius * factor - far - 24)
    }
    var crossed: Double { reach + (style.swell + 60) * squash }
    var radius: Double {
        let launch = start + max(style.launchGap, 0)
        return since < 0 ? launch + style.inhale * (1 - gathered) : mix(launch, crossed + 100, moved)
    }
    init(
        size: CGSize, at: CGRect, options: SweepOptions, time: Double, focus: CGPoint? = nil,
        designScale: Double? = nil, source explicitSource: CGRect? = nil
    ) {
        self.options = options
        self.time = time
        self.size = size
        let k = designScale ?? Self.scale(for: size)
        factor = k
        self.focus = focus ?? options.focus.map { p in CGPoint(x: p.x / k, y: p.y / k) }
        if let rect = explicitSource {
            source = CGRect(x: rect.minX / k, y: rect.minY / k, width: rect.width / k, height: rect.height / k)
            return
        }
        let w = size.width / k, h = size.height / k
        let px = at.midX / k, py = at.midY / k
        switch options.from {
        case .center:
            let bounds = options.under ?? at
            source =
                bounds.width > 0
                ? CGRect(x: bounds.minX / k, y: bounds.minY / k, width: bounds.width / k, height: bounds.height / k)
                : CGRect(x: px - 29, y: py - 29, width: 58, height: 58)
        case .left, .right:
            let length = min(h * 0.5, 240)
            source = CGRect(x: -20, y: py - length / 2, width: 40, height: length)
        case .top, .bottom:
            let length = max(1, min(w - 48, 345))
            source = CGRect(x: px - length / 2, y: h - 20, width: length, height: 40)
        }
    }
    static func scale(for size: CGSize) -> Double {
        clamp(sqrt(size.width * size.height / (393 * 852)), 0.6, 2.2)
    }
    /// The lab keeps the whole revealed picture until the front clears the card.
    /// Match the 120 ms handover from the wave driver, independent of frame rate.
    var handover: Double {
        guard since > 0, radius > crossed else { return 0 }
        let end = crossed
        let launch = start + max(style.launchGap, 0)
        var lo = style.anticipation, hi = style.duration
        for _ in 0..<22 {
            let t = (lo + hi) / 2
            let u = clamp((t - style.anticipation) / max(0.001, style.travel))
            let r = mix(launch, end + 100, cubicTiming(u, style.easeX1, style.easeY1, style.easeX2, style.easeY2))
            if r > end { hi = t } else { lo = t }
        }
        return 1 - smooth(hi, hi + 0.12, time)
    }
    private func cleared(_ offset: Double, _ duration: Double) -> Double {
        let t = cubicTiming((since - offset) / max(0.01, duration), 0.42, 0, 0.58, 1)
        return mix(start - style.rimSoftness, reach + (style.rimSoftness + style.swell) * squash, t)
    }
    var front: GlassWaveFront {
        let s = style, settling = 1 - smooth(0.2, 0.55, x)
        let g = min(0.5 * max(0, s.gatherGlow), 1)
        let glow = since < 0 ? g * gathered : (g + (1 - g) * smooth(0, 0.07, x)) * settling
        let energy = smooth(0, 0.05, x) * settling
        let gravity = s.pull * gathered * (1 - smooth(0, 0.22, since))
        let spine = (ring ? 0 : max(0, length / 2 - start)) * (1 - smooth(0, 0.45, moved))
        let rim = s.rimStrength * smooth(0, 0.1, x) * (1 - smooth(0.9, 1, time / s.duration))
        let clear = cleared(s.linger, s.rimFade), hair = cleared(s.linger + s.hairlineLinger, s.hairlineFade)
        return .init(
            ox: ox, oy: oy, tilt: tilt, spine: spine, radius: radius, moved: moved,
            squash: mix(1, squash, smooth(0, 0.5, moved)), time: time, energy: energy,
            swell: s.swell * smooth(0, 0.3, moved),
            width: width, height: height, gravity: gravity, glow: glow, clearRadius: clear, hairClearRadius: hair,
            rim: rim, sparkle: smooth(0, max(s.anticipation, 0.001) * 0.35, time), flying: max(0, since),
            launched: since > 0, hasCleared: radius > crossed, ring: ring, sideways: sideways, hold: ring ? start : 0)
    }
    func uniforms(
        pixels: CGSize, dark: Bool, texture: Bool, same: Bool,
        front supplied: GlassWaveFront? = nil, lumps custom: [SIMD3<Float>]? = nil
    ) -> WaveUniforms {
        let s = style, r = s.rendering, f = supplied ?? front
        let gain = texture ? clamp(r.gain) : 0
        let energy = f.energy * gain, gravity = f.gravity * gain
        var u = WaveUniforms()
        u.uFlip = vec(options.from == .right ? 1 : 0, options.from == .top ? 1 : 0)
        u.uSize = vec(width, height)
        u.uPx = vec(pixels.width, pixels.height)
        u.uF = (
            vec(f.ox), vec(f.oy), vec(f.spine), vec(f.radius), vec(f.squash), vec(f.time),
            vec(energy), vec(f.swell), vec(f.width), vec(f.height), vec(gravity), vec(f.glow), vec(f.clearRadius),
            vec(f.rim), vec(f.tilt), vec(f.ring ? 1 : 0), vec(f.hold), vec(f.launched ? 1 : 0), vec(f.hairClearRadius)
        )
        u.uContent = vec(f.hasCleared ? 0 : 1)
        u.uRevealed = vec(f.launched ? 1 : 0)
        u.uLens = vec(energy > 0 || gravity > 0 ? 1 : 0)
        u.uCorner = vec(clamp(s.cornerRadius, 0, min(width, height) / 2))
        u.uLive = vec(1)
        u.uSame = vec(same || r.same ? 1 : 0)
        u.uRound = vec(r.round ? 1 : 0)
        u.uFloor = vec(clamp(r.floor ?? (r.alpha ? 0 : 1)))
        u.uRelease = vec(max(0, r.release ?? (same || r.same ? 0 : 72 + s.swell)))
        u.uAmplitude = vec(s.amplitude)
        u.uLensWidth = vec(max(0.01, s.lensWidth))
        u.uAberration = vec(s.aberration)
        u.uBlur = vec(energy > 0 ? max(7, s.blur) : 0)
        u.uBlurAhead = vec(max(0.01, s.blurAhead))
        u.uBlurBehind = vec(max(0.01, s.blurBehind))
        u.uNear = vec(7)
        u.uLead = vec(max(0.01, s.lead))
        u.uTail = vec(max(0.01, s.tail))
        u.uStrength = vec(s.strength)
        u.uRimWidth = vec(max(0.001, s.rimWidth))
        u.uRimSoftness = vec(max(0.001, s.rimSoftness))
        u.uUneven = vec(s.rimUnevenness)
        u.uPulse = vec(s.rimPulse)
        u.uHairW = vec(s.hairlineWidth / sqrt(factor))
        u.uHairO = vec(s.hairlineOpacity)
        u.uHairWhite = vec(s.hairlineWhite)
        let shape: [SIMD3<Float>]
        if let custom, custom.count == 7 {
            shape = custom
        } else {
            shape = s.rimLumps(time: time, size: .init(width: width, height: height))
        }
        let lumps = shape.map { V4($0, 0) }
        u.uLumps = (lumps[0], lumps[1], lumps[2], lumps[3], lumps[4], lumps[5], lumps[6])
        let colors: [V4]
        if let palette = s.palette, !palette.colors.isEmpty {
            colors = palette.colors.prefix(9).map { $0.rgba(dark) }
            u.uAhead = okLab(palette.ahead.rgba(dark))
            u.uBehind = okLab(palette.behind.rgba(dark))
        } else if let stops = options.colors, !stops.isEmpty {
            let p = (0..<4).map { stops[$0 % stops.count].rgba(dark) }
            colors = [p[1], p[2], p[0], p[3], p[1], (p[2] + p[3]) * 0.5, (p[1] + p[0]) * 0.5]
            u.uAhead = okLab(p[3])
            u.uBehind = okLab(p[0])
        } else {
            let pal = options.palette
            colors = (0..<7).map { pal.sample(Double($0) / 7) }
            u.uAhead = okLab(pal.sample(0.2) * 0.55 + V4(repeating: 0.45))
            u.uBehind = okLab(pal.sample(0.7) * 0.7)
        }
        let c = colors.map(okLab) + Array(repeating: V4.zero, count: 9 - colors.count)
        u.uPal = (c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
        u.uPalCount = vec(Double(colors.count))
        return u
    }
    /// Region of the old page still in front of the optical crest.
    func mask() -> Path {
        var path = Path()
        path.addRect(CGRect(origin: .zero, size: size))
        let reach = radius - 60
        guard reach > 0 else { return path }
        let spine = (ring ? 0 : max(0, length / 2 - start)) * (1 - smooth(0, 0.45, moved))
        let scale = mix(1, squash, smooth(0, 0.5, moved))
        let cs = cos(tilt), sn = sin(tilt), cx = ox, cy = oy
        for i in 0...56 {
            let angle = Double(i) / 56 * 2 * Double.pi
            let qx = ((cos(angle) >= 0 ? spine : -spine) + reach * cos(angle)) / scale, qy = reach * sin(angle)
            let x = (cx + cs * qx - sn * qy) * factor, y = (cy + sn * qx + cs * qy) * factor
            let point = CGPoint(
                x: options.from == .right ? size.width - x : x, y: options.from == .top ? size.height - y : y)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
    func dots(pixels: CGSize) -> GlassWaveDots? {
        let s = style
        guard time > 0, s.particleCount > 0, s.particleCount.isFinite, s.particleSize > 0,
            since < s.particleLife, (since > 0 || s.gatherDots > 0)
        else { return nil }
        let scale = pixels.width / width
        let f = front
        var scaled = s
        scaled.particleSize /= sqrt(factor)
        let pixelSize = ceil((scaled.particleSize + 1) * scale) + 2
        let count = Int(clamp(s.particleCount.rounded(), 0, 8192))
        var values = [V4]()
        values.reserveCapacity(count)
        for i in 0..<count {
            let p = GlassWaveParticle(index: i + 1, style: scaled)
            let spot = p.spot(at: f, source: source, style: s)
            guard spot.a > 0.002 else { continue }
            let x = options.from == .right ? width - spot.x : spot.x
            let y = options.from == .top ? height - spot.y : spot.y
            // The browser stores tenths of a point in the integer part
            // and the opacity in the fractional part of the same float.
            values.append(vec(x, y, floor(p.size * 10) + min(spot.a, 0.999)))
        }
        guard !values.isEmpty else { return nil }
        return .init(geometry: vec(width, height, scale, pixelSize), values: values)
    }
}
