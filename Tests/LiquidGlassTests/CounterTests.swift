import Foundation
import XCTest
@testable import LiquidGlass

final class CounterTests: XCTestCase {
    func testInterruptedColumnUsesItsCurrentPosition() throws {
        var columns = CounterDrum.columns(from: "1,099", to: "2,498", reversing: false, previous: [:], at: 0)
        XCTAssertEqual(columns.keys.sorted(), [0, 2, 3])
        XCTAssertEqual(columns[0]?.start ?? 0, 0.27, accuracy: 1e-10)
        XCTAssertEqual(columns[0]?.total, 9)
        for i in columns.keys { columns[i]?.step(at: 0.51) }
        let position = try XCTUnwrap(columns[0]).position
        let next = CounterDrum.columns(from: "2,498", to: "2,485", reversing: true, previous: columns, at: 0.51)
        XCTAssertEqual(try XCTUnwrap(next[0]).from, position.truncatingRemainder(dividingBy: 10), accuracy: 1e-10)
        XCTAssertEqual(next[0]?.start, 0.51)
        XCTAssertEqual(next[0]?.carried, true)
        XCTAssertEqual(next[2]?.start, columns[2]?.start)
        XCTAssertEqual(next[2]?.direction, columns[2]?.direction)
        XCTAssertEqual(next[1]?.direction, -1)
    }
    func testFollowReversesAndKeepsLocalizedDigits() throws {
        let columns = CounterDrum.columns(from: "٤٬٣٢١", to: "٤٬٣٢٠", reversing: true, previous: [:], at: 12)
        XCTAssertEqual(columns.count, 1)
        var units = try XCTUnwrap(columns[0])
        XCTAssertEqual(units.direction, -1)
        XCTAssertEqual(units.total, 1)
        XCTAssertTrue(units.step(at: 12.1))
        XCTAssertEqual(units.appearance(1, em: 14).opacity, 1)
        XCTAssertTrue(units.step(at: 12.4))
        XCTAssertFalse(units.step(at: 13.4))
        XCTAssertEqual(units.appearance(0, em: 14).opacity, 1)
        XCTAssertEqual(units.appearance(1, em: 14).opacity, 0)
    }
    func testPureFormatChangeKeepsTheNumericPositions() {
        let columns = CounterDrum.columns(from: "12,369.22", to: "12 369,22", reversing: true, previous: [:], at: 2)
        XCTAssertTrue(columns.isEmpty)
        XCTAssertNil(CounterDrum.digit("Ⅲ"))
        XCTAssertNil(CounterDrum.digit("½"))
    }
}

extension ParityTests {
    /// The trace keeps geometry before CSS string rounding. The comparator
    /// checks visible cells and the original script's inactive digits.
    func recordCounterMotion(_ dir: URL) throws {
        struct Run: Encodable {
            var hz, em: Int
            var follow: Bool
            var changes: [[Int]]
            var frames: [Frame] = []
        }
        struct Frame: Encodable {
            var ms: Double
            var columns: [[[Double]]]
        }
        let cases: [([[Int]], Int, Bool)] = [
            ([[0, 9], [100, 10], [2000, 99], [3410, 100]], 12, false),
            ([[0, 1399], [140, 1259], [811, 1801], [2009, 1870], [2380, 1871]], 53, false),
            ([[0, 0], [262, 97], [454, 43], [609, 18], [628, 17], [809, -18], [2485, 1000]], 16, true),
            ([[0, 421], [105, 420], [215, 422], [218, 423], [559, 430], [910, 404], [2822, 98]], 60, true),
        ]
        var runs: [Run] = []
        for (changes, em, follow) in cases {
            for hz in [30, 60, 90, 120] {
                var run = Run(hz: hz, em: em, follow: follow, changes: changes)
                var drums: [Int: CounterDrum] = [:]
                var index = 0
                var current = changes[0][1]
                for frame in 0..<(6 * hz) {
                    let ms = Double(frame * 1000) / Double(hz)
                    while index + 1 < changes.count, Double(changes[index + 1][0]) <= ms {
                        index += 1
                        let value = changes[index][1]
                        drums = CounterDrum.columns(
                            from: String(current), to: String(value), reversing: follow && value < current,
                            previous: drums, at: Double(changes[index][0]) / 1000)
                        current = value
                    }
                    let digits = Array(String(current).compactMap(CounterDrum.digit).reversed())
                    var columns: [[[Double]]] = []
                    for i in digits.indices {
                        guard var drum = drums[i] else {
                            columns.append([[Double(digits[i]), 0, 1], [Double(digits[i]), 0, 1, 0, 1, 0]])
                            continue
                        }
                        drum.step(at: ms / 1000)
                        drums[i] = drum
                        var column = [[drum.position, drum.total, drum.done ? 1.0 : 0.0]]
                        for n in 0..<10 {
                            let cell = drum.appearance(n, em: Double(em))
                            if cell.opacity >= 0.0005 {
                                column.append([Double(n), cell.y, cell.scale, cell.blur, cell.opacity, cell.z])
                            }
                        }
                        columns.append(column)
                    }
                    run.frames.append(Frame(ms: ms, columns: columns))
                }
                XCTAssertTrue(drums.values.allSatisfy(\.done))
                runs.append(run)
            }
        }
        try JSONEncoder().encode(runs).write(to: dir.appendingPathComponent("counterTrace.json"))
    }
}
