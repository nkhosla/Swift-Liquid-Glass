import XCTest
import SwiftUI
@testable import LiquidGlass

/// Separate timeline traces prevent shared shader uniforms from masking
/// errors in the motion model. Every sample uses the front and particles
/// that power the native views, independently of the browser.
extension ParityTests {
    struct WaveTrace: Encodable {
        struct Step: Encodable {
            var progress: Double
            var front: GlassWaveFront
            var spots: [GlassWaveSpot]
        }
        var axis: String
        var width, height: Double
        var x, y, w, h: Double
        var focusX, focusY: Double?
        var overrides: [String: Double]
        var duration: Double
        var particles: [GlassWaveParticle]
        var steps: [Step]
    }
    private func recordBadgeFlow(_ dir: URL) throws {
        struct Step: Encodable {
            let dt: Double
            let hovered, visible, reduced, active: Bool
            let rate, offset, phase: Double
        }
        struct Run: Encodable {
            let hz: Int
            let speed: Double?
            let steps: [Step]
        }
        var result = [Run]()
        for hz in [30, 60, 90, 120] {
            for speed: Double? in [nil, 0.85, -0.7] {
                var motion = GlassBadgeMotion()
                if let speed { motion.speed = speed }
                var flow = GlassBadgeFlow()
                var steps = [Step]()
                for i in 0..<4 * hz {
                    let dt = 1 / Double(hz)
                    let t = Double(i) * dt
                    let hovered = (0.5..<1.75).contains(t) || (2.5..<3.5).contains(t)
                    let visible = t < 1.25 || t >= 1.5
                    let reduced = (2.25..<2.75).contains(t)
                    let active = flow.step(dt, motion: motion, hovered: hovered, visible: visible, reduced: reduced)
                    steps.append(
                        .init(
                            dt: dt, hovered: hovered, visible: visible, reduced: reduced, active: active,
                            rate: flow.rate, offset: flow.offset, phase: flow.phase))
                }
                result.append(.init(hz: hz, speed: speed, steps: steps))
            }
        }
        try JSONEncoder().encode(result).write(to: dir.appendingPathComponent("badgeTrace.json"))
    }
    func recordTimeline(_ dir: URL) throws {
        try recordBadgeFlow(dir)
        try recordReelMotion(dir)
        try recordCounterMotion(dir)
        try recordSlideMotion(dir)
        var result = [WaveTrace]()
        for from in [SweepFrom.center, .left, .bottom] {
            for (i, size) in [
                CGSize(width: 380, height: 386), CGSize(width: 393, height: 852), CGSize(width: 1024, height: 768),
            ].enumerated() {
                var style = SweepWave.lab(from: from)
                let type = from == .center ? "center" : from == .left ? "horizontal" : "vertical"
                let source: CGRect
                if from == .center {
                    source = CGRect(x: 167, y: 31, width: 46, height: 46)
                } else if from == .left && i != 0 {
                    source = CGRect(x: 10, y: 120, width: 40, height: 238)
                } else {
                    source = CGRect(x: 21, y: 317, width: 338, height: 48)
                }
                let focus = i == 2 ? CGPoint(x: source.maxX - 7, y: source.minY + 23) : nil
                var overrides = [String: Double]()
                if i == 2 {
                    style.gatherDots = 1.3
                    style.anticipation = 0.7
                    style.particleGap = 4
                    style.swell = 39
                    style.launchGap = 1.5
                    style.orientation = 0.66
                    style.particleSpread = 0.87
                    style.easeX1 = 0.53
                    style.easeX2 = 0.76
                    style.easeY1 = 0.82
                    style.easeY2 = 1.04
                    overrides = [
                        "gatherDots": 1.3, "anticipation": 0.7, "particleGap": 4, "swell": 39, "launchGap": 1.5,
                        "orientation": 0.66, "particleSpread": 0.87, "easeX1": 0.53, "easeX2": 0.76, "easeY1": 0.82,
                        "easeY2": 1.04,
                    ]
                }
                let all = style.makeParticles()
                let particles = [0, 1, 3, 15, 28, 42, all.count - 1].map { all[$0] }
                var steps = [WaveTrace.Step]()
                for k in 0...240 {
                    let p = Double(k) / 240
                    let front = GlassWaveFront(
                        progress: p, source: source, size: size, from: from, style: style, focus: focus)
                    let spots = particles.map { $0.spot(at: front, source: source, style: style) }
                    steps.append(.init(progress: p, front: front, spots: spots))
                }
                result.append(
                    .init(
                        axis: type, width: size.width, height: size.height, x: source.minX, y: source.minY,
                        w: source.width, h: source.height, focusX: focus.map { Double($0.x) },
                        focusY: focus.map { Double($0.y) },
                        overrides: overrides, duration: style.duration, particles: particles, steps: steps))
            }
        }
        try JSONEncoder().encode(result).write(to: dir.appendingPathComponent("waveTrace.json"))
    }
}
