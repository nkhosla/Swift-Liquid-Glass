import Foundation
import XCTest
@testable import LiquidGlass

extension ParityTests {
    /// Replay the same touch history in the native reel and in the original
    /// pointer handlers. Times in the input are milliseconds from contact.
    func recordReelMotion(_ dir: URL) throws {
        struct Input: Encodable {
            let start: Int
            let cyclic: Bool
            let moves: [[Double]]
            let up: Double
            init(_ start: Int, _ cyclic: Bool, _ moves: [[Double]], _ up: Double) {
                self.start = start
                self.cyclic = cyclic
                self.moves = moves
                self.up = up
            }
        }
        struct Step: Encodable {
            var position, velocity, target: Double
            var motion: String
            init(_ reel: ReelMotion) {
                position = reel.position
                velocity = reel.state.velocity
                target = reel.target
                motion = String(describing: reel.kind)
            }
        }
        struct Trace: Encodable {
            var input: Input
            var hz: Int
            var positions: [Double]
            var samples: [Step]
        }
        let inputs = [
            Input(8, true, [[259, -6.67], [368, -61.33], [418, -94.33], [463, -98]], 465),
            Input(8, true, [[259, -6.67], [368, -61.33], [418, -94.33], [463, -98]], 481),
            Input(2, true, [[250, 4], [265, 29], [280, 58], [295, 88], [310, 116]], 316),
            Input(
                0, true,
                [
                    [5, -25], [9, -29], [23, -27], [36, -35], [54, -44], [68, -64], [83, -86], [99, -92], [106, -93],
                ], 111),
            Input(2, true, [[245, 40], [261, 28], [278, 5], [298, 0]], 409),
            Input(4, false, [[20, -40], [45, -112], [72, -160]], 183),
            Input(10, false, [[128, -70], [148, -145], [166, -175]], 170),
            Input(0, false, [[112, 45], [122, 59], [168, 115]], 203),
            Input(7, false, [[150, 39], [193, 110], [210, 136]], 213),
            Input(10, true, [[80, 42], [110, 58], [165, 66], [167, 68]], 168),
        ]
        var runs = [Trace]()
        let options = DATE_REEL
        for input in inputs {
            let spec = ReelSpec(id: .hour, minimum: 0, count: 12, cyclic: input.cyclic)
            for hz in [30, 60, 90, 120] {
                var reel = ReelMotion()
                reel.start(at: input.start, spec: spec, order: 0, options: options, intro: false)
                var drag = ReelDrag(origin: reel.position, y: 0, time: 0)
                var positions = [Double]()
                for point in input.moves {
                    drag.sample(y: point[1], time: point[0] / 1000)
                    reel.drag(drag.origin - point[1] / options.drag, spec: spec, options: options)
                    positions.append(reel.position)
                }
                XCTAssertFalse(drag.isTap)
                let v = drag.velocity(at: input.up / 1000, row: options.drag)
                reel.release(velocity: v, spec: spec, options: options)
                var samples = [Step(reel)]
                for _ in 0..<(hz * 5) {
                    _ = reel.step(dt: 1 / Double(hz), spec: spec, still: false)
                    samples.append(Step(reel))
                }
                XCTAssertEqual(reel.kind, .rest)
                runs.append(Trace(input: input, hz: hz, positions: positions, samples: samples))
            }
        }
        try JSONEncoder().encode(runs).write(to: dir.appendingPathComponent("reelTrace.json"))
    }
}
