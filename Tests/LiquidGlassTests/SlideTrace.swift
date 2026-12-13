import XCTest
import SwiftUI
@testable import LiquidGlass

extension ParityTests {
    /// Hold the input path constant so a missed screen capture cannot hide a
    /// difference in the pressure, viscous tail, retreating track or marks.
    func recordSlideMotion(_ dir: URL) throws {
        struct Frame: Encodable {
            let drag: Double?
            let status: String
            let hint, home: Bool
            let springs, geometry: [Double]
        }
        struct Run: Encodable {
            var width, height: Double
            var hz: Int
            var still, custom: Bool
            var frames: [Frame] = []
        }
        var runs: [Run] = []
        for (height, width, custom, still) in [
            (40.0, 180.0, false, false), (48, 292, true, false), (56, 352, true, true), (96, 256, false, false),
        ] {
            let travel = width - height, diameter = height - 8
            for hz in [30, 60, 90, 120] {
                var run = Run(width: width, height: height, hz: hz, still: still, custom: custom)
                var s = SlideSpringState()
                if !still { s.x.velocity = 8 * diameter }
                for i in 0..<(6 * hz) {
                    let t = Double(i) / Double(hz)
                    let hint = t < 0.9
                    let drag: Double?
                    let status: GlassActionState
                    if (0.9..<1.6).contains(t) {
                        drag = travel * (t - 1.12)
                    } else if (2.3..<3).contains(t) {
                        drag = travel * (t - 2.3) / 0.66
                    } else {
                        drag = nil
                    }
                    if (3..<3.8).contains(t) {
                        status = .pending
                    } else if (3.8..<4.7).contains(t) {
                        status = .success
                    } else {
                        status = .idle
                    }
                    let home = t >= 4.7
                    let goal =
                        drag.map { SlideSpringState.dragGoal($0, diameter: diameter, travel: travel) }
                        ?? (status != .idle ? travel : 0)
                    _ = s.update(
                        goal: goal, diameter: diameter, dragging: drag != nil, homing: home, state: status,
                        dt: 1 / Double(hz), still: still, customIcon: custom, lensOn: !hint)
                    let springs = [
                        s.x, s.tail, s.press, s.swell, s.collapse, s.spin,
                        s.dissolve, s.morph, s.swap, s.popX, s.popY,
                    ].flatMap { [$0.x, $0.velocity] }
                    let layout = SlideGeometry(width: width, height: height, state: s, dragging: drag != nil)
                    let geometry = [
                        layout.progress, layout.offset, layout.squash, layout.head, layout.tail, layout.shift,
                        layout.speed, layout.lead, layout.stretch, layout.scaleX * (1 + 0.12 * s.popX.x),
                        layout.scaleY * (1 + 0.12 * s.popY.x), layout.amplitude, layout.fillOpacity,
                        layout.labelOpacity,
                    ]
                    run.frames.append(
                        Frame(
                            drag: drag, status: status.rawValue, hint: hint, home: home,
                            springs: springs, geometry: geometry))
                }
                runs.append(run)
            }
        }
        try JSONEncoder().encode(runs).write(to: dir.appendingPathComponent("slideTrace.json"))
    }
}
