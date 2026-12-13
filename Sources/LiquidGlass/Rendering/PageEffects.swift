import SwiftUI
import Metal

@MainActor struct GlassPicture {
    let image: CGImage
    let sharp, lean: MTLTexture
    let near, far: MTLTexture
    init?(_ image: CGImage, sigma: Double, scale: Double, withoutControl: CGImage? = nil) {
        guard let renderer = GlassRenderer.shared, let plain = renderer.texture(withoutControl ?? image) else {
            return nil
        }
        let sharp = sigma == 0 || withoutControl == nil ? plain : renderer.texture(image) ?? plain
        self.lean = plain
        self.image = image
        self.sharp = sharp
        near = sigma > 0 ? renderer.waveBlur(sharp, radius: 7, scale: scale) ?? sharp : sharp
        far = sigma > 7 ? renderer.waveBlur(sharp, radius: sigma, scale: scale) ?? near : near
    }
    var textures: [MTLTexture?] { [sharp, near, far] }
}

struct GlassField {
    var size: CGSize
    var scale: Double
    var point: CGPoint
    var keep: CGRect?
    var options = GlassGatherOptions()
    var keepRadius: Double?
    var keepSoftness = 0.0
    var pixels: CGSize { CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded()) }
    func uniforms(gather: Double, haze: Double, progress: Double, ring: Double) -> GatherUniforms {
        let o = options
        var u = GatherUniforms()
        let span = max(1, o.span), reach = max(0.1, span * o.reach)
        u.uRes = vec(size.width, size.height)
        u.uDpr = vec(scale)
        u.uO = vec(point.x, point.y)
        u.uScale = vec(clamp(span / 600, 0.25, 1))
        u.uSpan = vec(span)
        u.uReach = vec(reach)
        u.uGather = vec(gather)
        u.uHaze = vec(haze)
        u.uFront = vec(reach * progress)
        u.uRing = vec(ring)
        u.uWidth = vec(0.5 * reach / sqrt(max(o.tight, 0.01)))
        u.uLean = vec(o.pull, max(0.001, o.falloff))
        u.uWave = vec(o.haze, o.crest, o.trough, o.wake)
        u.uSplit = vec(o.split)
        if let keep {
            u.uKeep = vec(keep.midX, keep.midY, keep.width / 2, keep.height / 2)
            u.uKeepR = vec(clamp(keepRadius ?? .infinity, 0, min(keep.width, keep.height) / 2))
            u.uKeepSoft = vec(max(0, keepSoftness))
        }
        return u
    }
    @MainActor func draw(
        _ picture: MTLTexture?, gather: Double, haze: Double, progress: Double = 0, ring: Double = 0
    ) -> CGImage? {
        guard let picture else { return nil }
        return GlassRenderer.shared?.render(
            .gather, size: pixels,
            uniforms: uniforms(gather: gather, haze: haze, progress: progress, ring: ring), textures: [picture])
    }
}

struct GlassBand {
    var size: CGSize
    var scale: Double
    var point: CGPoint
    var options: SweepOptions
    var time: Double
    var dark: Bool
    var phase: SweepSample?
    var released = true
    var pixels: CGSize { CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded()) }
    var sample: SweepSample { phase ?? SweepTimeline(settings: options).running(ms: max(0, time * 1000)) }
    var progress: Double { sample.progress }
    var softness: Double {
        let span = sideways ? size.width : size.height
        return options.from == .center ? 0 : max(0, options.soft) * 0.5 * span / sqrt(max(0.01, options.tight))
    }
    var keepOpacity: Double {
        guard released, let rect = options.under, options.from == .center else { return 1 }
        let reach = hypot(
            max(abs(rect.minX - point.x), abs(rect.maxX - point.x)),
            max(abs(rect.minY - point.y), abs(rect.maxY - point.y)))
        let passed = clamp((reach + 24) / max(0.01, travel.1 * size.height), 0, 0.98)
        return 1 - smooth(passed, min(0.98, passed + 0.3 / max(0.01, travel.1)), progress)
    }
    var sideways: Bool { options.from == .left || options.from == .right }
    var travel: (Double, Double) {
        let o = options
        let wake = o.wake > 0 && o.colors?.isEmpty == false
        let tail = wake ? max(0.2, o.linger) : max(0.2, sqrt(4.6 / max(o.tight, 0.01)))
        let reach = hypot(max(point.x, size.width - point.x), max(point.y, size.height - point.y)) / max(1, size.height)
        return o.from == .center ? (0, reach + tail) : (-0.2, 1 + tail + o.curve)
    }
    var center: Double { clamp(sideways ? point.y / max(1, size.height) : point.x / max(1, size.width)) }
    var uniforms: BandUniforms {
        var u = BandUniforms()
        let o = options
        u.uRes = vec(pixels.width, pixels.height)
        u.uTime = vec(time)
        u.uTight = vec(o.tight)
        u.uTravel = vec(travel.0, travel.1)
        u.uBrightness = vec(dark ? o.dim : o.brightness)
        u.uSwell = vec(o.swell)
        u.uCurve = vec(o.curve)
        u.uCenter = vec(center)
        u.uFrom = vec(Double(SweepFrom.allCases.firstIndex(of: o.from) ?? 0))
        u.uOrigin = vec(point.x * scale, point.y * scale)
        u.uEdge = vec(o.edge * scale)
        u.uTones = vec(o.tones)
        u.uWake = vec(o.wake * scale)
        u.uLine = vec(max(0.5, o.line) * scale)
        u.uDots = vec(o.dots)
        u.uDpr = vec(scale)
        u.uLinger = vec(max(0.2, o.linger))
        if let b = o.under, o.from == .center {
            u.uUnder = vec(b.midX * scale, b.midY * scale, b.width / 2 * scale, b.height / 2 * scale)
            u.uUnderR = vec(clamp(o.underRadius ?? .infinity, 0, min(b.width, b.height) / 2) * scale)
            u.uUnderA = vec(keepOpacity)
        }
        if let colors = o.colors, !colors.isEmpty {
            let c = (0..<4).map { colors[$0 % colors.count].rgba(dark) }
            u.uC0 = c[0]
            u.uC1 = c[1]
            u.uC2 = c[2]
            u.uC3 = c[3]
            u.uStops = vec(1)
        }
        func v(_ c: SIMD3<Double>) -> V4 { vec(c.x, c.y, c.z) }
        u.uPalA = v(o.palette.a)
        u.uPalB = v(o.palette.b)
        u.uPalC = v(o.palette.c)
        u.uPalD = v(o.palette.d)
        u.uProgress = vec(progress)
        u.uDusk = vec(clamp(o.dusk) * clamp(sample.gather))
        u.uAlpha = vec(clamp(o.alpha * sample.strength, 0, 1.5))
        return u
    }
    func mask() -> Path {
        var p = Path()
        p.addRect(CGRect(origin: .zero, size: size))
        let pos = mix(travel.0, travel.1, progress)
        if options.from == .center {
            let r = size.height * pos
            p.addEllipse(in: CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2))
        } else {
            func at(_ cross: Double, _ along: Double) -> CGPoint {
                let a = (options.from == .bottom || options.from == .right) ? 1 - along : along
                return sideways
                    ? CGPoint(x: a * size.width, y: cross * size.height)
                    : CGPoint(x: cross * size.width, y: a * size.height)
            }
            p.move(to: at(0, 0))
            for i in 0...80 {
                let t = Double(i) / 80, c = clamp((t - center) / 0.5, -1, 1)
                p.addLine(to: at(t, max(0, pos - options.curve * c * c)))
            }
            p.addLine(to: at(1, 0))
            p.closeSubpath()
        }
        return p
    }
}
