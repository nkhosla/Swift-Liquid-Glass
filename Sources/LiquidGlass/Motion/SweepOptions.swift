import SwiftUI

public enum SweepFrom: String, CaseIterable, Sendable { case top, bottom, left, right, center }
public enum SweepLook: Sendable { case wave, band }

/// Wave durations in seconds and geometry in the reference phone's point space.
public struct SweepWave: Sendable {
    /// Nil uses SweepOptions.colors or its continuous cosine palette.
    public var palette: GlassWavePalette?
    public var rendering = GlassWaveRendering()
    public var anticipation: Double = 0
    public var travel: Double = 2.28
    public var launchGap: Double = 0
    public var linger: Double = -0.35
    public var rimFade: Double = 3.03
    public var returnSpeed: Double = 1.45
    public var easeX1: Double = 0.22
    public var easeY1: Double = 1
    public var easeX2: Double = 0.36
    public var easeY2: Double = 1
    public var pull: Double = 0
    public var inhale: Double = 0
    public var gatherGlow: Double = 0
    public var gatherDots: Double = 0
    public var amplitude: Double = 34
    public var lensWidth: Double = 150
    public var aberration: Double = 0.78
    public var swell: Double = 22
    public var blur: Double = 18
    public var blurAhead: Double = 90
    public var blurBehind: Double = 240
    public var lead: Double = 130
    public var tail: Double = 300
    public var strength: Double = 0.92
    public var rimWidth: Double = 14
    public var rimUnevenness: Double = 1
    public var rimStrength: Double = 0.82
    public var rimSoftness: Double = 343
    /// Radius of the viewport edge. The web page sweep uses square corners.
    public var cornerRadius: Double = 0
    public var rimPulse: Double = 0.6
    public var hairlineWidth: Double = 1.5
    public var hairlineOpacity: Double = 0.9
    public var hairlineWhite: Double = 0.95
    public var hairlineLinger: Double = 0.47
    public var hairlineFade: Double = 3
    public var orientation: Double = 0.5
    public var particleCount: Double = 64
    public var particleSize: Double = 1.8
    public var particleReach: Double = 150
    public var particleFlight: Double = 30
    public var particleGap: Double = 24
    public var particleLife: Double = 2.19
    public var particleSpread: Double = 1

    public init(center: Bool = false) {
        if center {
            travel = 3.43
            rimFade = 2.51
            hairlineLinger = 0.96
            strength = 0.6
            rimStrength = 0.6
            aberration = 0
            particleCount = 89
            particleLife = 3.93
            particleSpread = 0.64
            amplitude = 20.4
            lensWidth = 90
            swell = 13.2
            blur = 10.8
            blurAhead = 54
            blurBehind = 144
            lead = 78
            tail = 180
            rimSoftness = 205.8
            particleReach = 90
            particleFlight = 18
            particleGap = 11
        }
    }
    public var duration: Double {
        max(
            0.01,
            anticipation + max(travel * 0.6, linger + rimFade, linger + hairlineLinger + hairlineFade, particleLife))
    }
}

public struct SweepPalette: Sendable {
    public var a = SIMD3<Double>(0.3868, 0.4775, 0.9051)
    public var b = SIMD3<Double>(0.3987, 0.2431, 0.0931)
    public var c = SIMD3<Double>(0.5, 0.5, 0.5)
    public var d = SIMD3<Double>(0.4333, 0.0268, 0.7671)
    public init() {}
    func sample(_ t: Double) -> V4 {
        var v = V4.zero
        for i in 0...2 { v[i] = Float(clamp(a[i] + b[i] * cos(2 * .pi * (c[i] * t + d[i])))) }
        return v
    }
}

/// As in the web engine, band and gather timing fields are milliseconds.
/// Change these before passing the value to sweepPage or GlassActionSweep.
public struct SweepOptions: Sendable {
    /// Rate of the visual timeline. Work performed by the action runs at
    /// normal speed and the strike still waits for it.
    public var rate = 1.0
    public var from: SweepFrom
    public var look: SweepLook
    public var colors: [Color]?
    public var wave: SweepWave
    public var palette = SweepPalette()
    /// Global rectangles to leave out of the captured page.
    public var skip: [CGRect] = []
    public var keep: CGRect?
    public var keepRadius: Double?
    /// Extra room for press expansion and the soft shadow of the initiating control.
    public var keepPadding: Double = 14
    public var keepSoftness: Double = 10
    public var underRadius: Double?
    /// The page displacement and wave that accompany a band.
    public var rippleSettings = GlassGatherOptions()
    /// Focus in global points for directional waves. Nil launches normally from the edge.
    public var focus: CGPoint?
    public var under: CGRect?
    /// Let the wave cross the initiating control as well as the page.
    public var coverSource = false
    public var span: Double?
    public var above: Double = 0
    public var letGo: Double = 240
    public var edge: Double = 0
    public var tones: Double = 1
    public var soft: Double = 0
    public var dusk: Double = 0
    public var wake: Double = 600
    public var line: Double = 30
    public var dots: Double = 0.5
    public var linger: Double = 0.5
    public var drag: Double = 0.2
    public var dragCurve: Double = 3
    public var dragHaze: Double = 1
    public var warm: Double = 3000
    public var gather: Double = 1500
    public var hold: Double = 1.35
    public var strike: Double = 1.8
    public var sink: Double = 0
    public var beat: Double = 0
    /// Milliseconds to show the completed slide before a change without a page texture.
    public var fallbackBeat: Double = 0
    public var snap: Double = 700
    public var ripple: Double = 1
    public var rippleRun: Double = 900
    public var release: Double = 1200
    public var run: Double = 1700
    public var ramp: Double = 140
    public var peek: Double = 0.08
    public var tight: Double = 15
    public var curve: Double = 0.4
    public var alpha: Double = 1.1
    public var brightness: Double = 1.8
    public var dim: Double = 1.8
    public var swell: Double = 0.3
    public init(from: SweepFrom = .top, look: SweepLook = .wave, colors: [Color]? = nil, wave: SweepWave? = nil) {
        self.from = from
        self.look = look
        self.colors = colors
        self.wave = wave ?? SweepWave(center: from == .center)
    }
}

public let SWEEP = SweepOptions()
public struct GlassActionSweep {
    public var options: SweepOptions
    public var change: @MainActor () -> Void
    public init(
        from: SweepFrom? = nil, colors: [Color]? = nil, tune: SweepOptions? = nil,
        change: @escaping @MainActor () -> Void = {}
    ) {
        self.options = tune ?? SweepOptions(from: from ?? .top, colors: colors)
        self.change = change
        if let from { self.options.from = from }
        if let colors { self.options.colors = colors }
    }
    public init(options: SweepOptions, change: @escaping @MainActor () -> Void = {}) {
        self.options = options
        self.change = change
    }
}

public struct GlassGatherOptions: Sendable, Equatable {
    public var rate = 1.0
    /// Global rectangles remain live, including when the ripple crosses them.
    public var skip: [CGRect] = []
    public var keep: CGRect?
    public var keepRadius: Double?
    public var soft = 0.0, above = 0.0
    public var span = 420.0, reach = 1.15, attack = 360.0, release = 220.0, run = 1100.0, ramp = 140.0, ringIn = 120.0
    public var peek = 0.08, tight = 28.0, pull = 0.16, falloff = 0.45, haze = 16.0, crest = 22.0, trough = 8.0,
        wake = 14.0, split = 2.0
    public init() {}
}
public let GATHER = GlassGatherOptions()

func cubicTiming(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
    if x <= 0 || x >= 1 { return clamp(x) }
    func f(_ s: Double, _ a: Double, _ b: Double) -> Double {
        let r = 1 - s
        return 3 * r * r * s * a + 3 * r * s * s * b + s * s * s
    }
    var lo = 0.0, hi = 1.0
    for _ in 0..<24 {
        let t = (lo + hi) / 2
        if f(t, clamp(x1), clamp(x2)) < x { lo = t } else { hi = t }
    }
    return f((lo + hi) / 2, y1, y2)
}

func okLab(_ srgb: V4) -> V4 {
    func lin(_ v: Float) -> Double {
        let x = Double(v)
        return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
    }
    let r = lin(srgb.x), g = lin(srgb.y), b = lin(srgb.z)
    let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return vec(
        0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
        1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
        0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s)
}
