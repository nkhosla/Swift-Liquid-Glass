// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.
import SwiftUI

/// Point-space result of the distortion wave timeline. The time input is
/// normalized. All distances here, including source and focus, use the same
/// design coordinates. A page or card applies its scale and orientation later.
public struct GlassWaveFront: Sendable, Equatable, Codable {
    public var ox, oy, tilt, spine, radius, moved, squash, time, energy, swell: Double
    public var width, height, gravity, glow, clearRadius, hairClearRadius, rim, sparkle, flying: Double
    public var launched, hasCleared, ring, sideways: Bool
    public var hold: Double
}

public extension GlassWaveFront {
    /// A neutral, editable front for a custom wave driver.
    init() {
        self.init(
            ox: 0, oy: 0, tilt: 0, spine: 0, radius: 0, moved: 0, squash: 1, time: 0, energy: 0, swell: 0,
            width: 0, height: 0, gravity: 0, glow: 0, clearRadius: 0, hairClearRadius: 0, rim: 0, sparkle: 0, flying: 0,
            launched: false, hasCleared: false, ring: false, sideways: false, hold: 0)
    }
    init(
        progress: Double, source: CGRect, size: CGSize, from: SweepFrom = .center, style: SweepWave? = nil,
        focus: CGPoint? = nil
    ) {
        let options = SweepOptions(from: from, wave: style ?? .lab(from: from))
        let frame = GlassWaveFrame(
            size: size, at: source, options: options, time: clamp(progress) * options.wave.duration,
            focus: focus, designScale: 1, source: source)
        self = frame.front
    }
}

public struct GlassWaveSpot: Equatable, Sendable, Codable {
    public var x, y, a: Double
    public init(x: Double, y: Double, a: Double) {
        self.x = x
        self.y = y
        self.a = a
    }
}

public extension GlassWaveSpot {
    /// The integer part encodes diameter in tenths of a point. The
    /// fractional part encodes premultiplied opacity.
    func packed(size: Double) -> SIMD3<Float> {
        .init(Float(x), Float(y), Float(floor(max(0, size) * 10) + clamp(a, 0, 0.999)))
    }
}

/// A deterministic dot. A one-based index gives the same timing and positions
/// as the corresponding particle of the reference model.
public struct GlassWaveParticle: Equatable, Sendable, Codable {
    public var index: Int
    public var column, heading, pace, drift, sway, swayRate, twinkleRate: Double
    public var phase, life, size, brightness, hop, hopOffset: Double
    public init(index: Int, style: SweepWave) {
        self.index = index
        let i = Double(index)
        func scatter(_ step: Double) -> Double { (i * step).truncatingRemainder(dividingBy: 1) }
        let small = scatter(0.5497004779)
        column = (scatter(0.7548776662) * 2 - 1) * 0.92
        heading = scatter(0.7548776662) * 2 * .pi
        pace = 0.35 + 0.72 * sqrt(scatter(0.8191725134))
        drift = 15 + 50 * scatter(0.6710436067)
        sway = 3 + 11 * scatter(0.4142135624)
        swayRate = 2.5 + 3.5 * scatter(0.7320508076)
        twinkleRate = 8 + 12 * scatter(0.2360679775)
        phase = scatter(0.6180339887) * 2 * .pi
        life = style.particleLife * (0.4 + 0.6 * scatter(0.6457513111))
        size = style.particleSize * (0.55 + 0.45 * small * small)
        brightness = 0.3 + 0.7 * scatter(0.6055512755)
        hop = 0.16 + 0.14 * scatter(0.1231056256)
        hopOffset = scatter(0.472135955)
    }

    public func spot(at front: GlassWaveFront, source r: CGRect, style s: SweepWave) -> GlassWaveSpot {
        let twinkle = 0.5 + 0.5 * sin(front.time * twinkleRate + phase)
        let glint = brightness * (0.7 + 0.3 * twinkle)
        let spread = clamp(s.particleSpread)
        let start = min(r.width, r.height) / 2
        let half = (front.sideways ? r.height : r.width) / 2
        if !front.launched {
            let hops = front.time / max(0.0001, hop) + hopOffset
            let n = floor(hops), t = hops - n
            let hopping = smooth(0, 0.25, t) * (1 - smooth(0.55, 1, t))
            let ending = 1 - smooth(s.anticipation * 0.75, s.anticipation, front.time)
            let alpha = front.sparkle * hopping * ending * glint * s.gatherDots
            func hash(_ salt: Double) -> Double {
                let v = sin(Double(index) * 12.9898 + n * 78.233 + salt * 37.719) * 43758.5453
                return v - floor(v)
            }
            let nearest = s.particleGap + s.particleFlight + (front.ring ? start : 0)
            let away = nearest + max(s.particleReach - nearest, 0) * hash(2)
            let travel = s.particleFlight * t * t
            if front.ring {
                let angle = hash(1) * 2 * .pi
                return .init(
                    x: r.midX + cos(angle) * (away - travel), y: r.midY + sin(angle) * (away - travel), a: alpha)
            }
            // The destination follows the flat face. Dots at a rounded end
            // travel diagonally to the nearest point on that face.
            let x = (hash(1) * 2 - 1) * (half + 24)
            let face = (front.sideways ? r.width : r.height) / 2
            let far = face + away, landing = clamp(x, -half + start, half - start)
            let startX = r.midX + (front.sideways ? far : x), startY = r.midY + (front.sideways ? x : -far)
            let dx = r.midX + (front.sideways ? face : landing) - startX
            let dy = r.midY + (front.sideways ? landing : -face) - startY
            let len = max(hypot(dx, dy), 1)
            return .init(x: startX + dx / len * travel, y: startY + dy / len * travel, a: alpha)
        }
        let flight = front.flying
        let a = (1 - smooth(life * 0.55, life, flight)) * glint
        let swaying = sway * sin(swayRate * flight + phase) * min(flight / 0.25, 1)
        if front.ring {
            let d = start + ((front.radius - start) * pace + drift * flight) * spread
            return .init(
                x: front.ox + cos(heading) * d - sin(heading) * swaying,
                y: front.oy + sin(heading) * d + cos(heading) * swaying, a: a)
        }
        let across = column * half * (1 + 0.22 * front.moved * pace * spread) + swaying
        let up =
            (start + (front.radius - start) * pace * spread) * (1 - 0.3 * column * column) + drift * flight * spread
        let c = cos(front.tilt), sn = sin(front.tilt)
        return .init(x: front.ox + c * across + sn * up, y: front.oy + sn * across - c * up, a: a)
    }
}

public extension SweepWave {
    /// Seven (center, length, strength) samples in perimeter coordinates.
    func rimLumps(time: Double, size: CGSize) -> [SIMD3<Float>] {
        let corner = clamp(cornerRadius, 0, min(size.width, size.height) / 2)
        let circumference = 2 * (size.width + size.height) - 2 * (4 - Double.pi) * corner
        let pulse = rimPulse
        return (0..<7).map { index in
            let i = Double(index)
            func hash(_ a: Double, _ b: Double) -> Double {
                let v = sin(i * a + b) * 43758.5453
                return v - floor(v)
            }
            let a = hash(12.9898, 1.3), b = hash(78.233, 4.1), c = hash(39.425, 2.7)
            let center = circumference * (i + 0.35 * a) / 7 + time * (-22 + 44 * b) * (1 + 2 * pulse)
            let length = circumference / 7 * (0.2 + 0.25 * c)
            let breath = (0.25 + 0.3 * pulse) * sin(time * (1.1 + 1.2 * a) * (1 + pulse) + i * 2.4)
            return SIMD3(Float(center), Float(length), Float((0.2 + 2.6 * b) * (1 + breath)))
        }
    }

    /// Pack the same triples used by the point-sprite shader. A point with
    /// zero opacity is omitted. The style controls dot count and dispersion.
    func dots(at front: GlassWaveFront, source: CGRect) -> [SIMD3<Float>] {
        makeParticles().compactMap { particle in
            let spot = particle.spot(at: front, source: source, style: self)
            return spot.a > 0.002 ? spot.packed(size: particle.size) : nil
        }
    }

    func makeParticles() -> [GlassWaveParticle] {
        guard particleCount.isFinite, particleCount > 0 else { return [] }
        return (0..<Int(clamp(particleCount.rounded(), 0, 8192))).map { .init(index: $0 + 1, style: self) }
    }
}

/// Low-level compositing options. An unset floor or release follows the
/// host's handover. Page sweeps let go behind the front. Local waves hold
/// the entire revealed picture until the front clears the card.
public struct GlassWaveRendering: Equatable, Sendable {
    public var alpha: Bool
    public var floor: Double?
    public var gain: Double
    public var round: Bool
    public var same: Bool
    public var release: Double?
    public init(
        alpha: Bool = true, floor: Double? = nil, gain: Double = 1, round: Bool = true,
        same: Bool = false, release: Double? = nil
    ) {
        self.alpha = alpha
        self.floor = floor
        self.gain = gain
        self.round = round
        self.same = same
        self.release = release
    }
}

struct GlassWaveDots {
    var geometry: V4
    var values: [V4]
}
