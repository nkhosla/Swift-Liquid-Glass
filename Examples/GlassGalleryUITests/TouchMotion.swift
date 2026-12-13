#if targetEnvironment(simulator)
import XCTest

/// Opt-in motion run, separate from the state and accessibility assertions.
/// Keep XCTest in charge of input injection. The sample observes delivered
/// coordinates so the browser can replay the same touch path and timing.
@MainActor final class TouchMotion: XCTestCase {
    private struct Script: Decodable {
        let name, demo: String
        let duration, hold: Double
        let down: [Double]
        var drag: [Double]?
        var settle: Double?
        var releaseHold: Double?
        var dark: Bool?
        var quick: Bool?
    }
    func testRecordTouches() throws {
        guard let names = ProcessInfo.processInfo.environment["GLASS_TOUCH"] else {
            throw XCTSkip("Use Verification/verify.sh touch for motion capture")
        }
        continueAfterFailure = false
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "touch", withExtension: "json"))
        let cases = try JSONDecoder().decode([Script].self, from: Data(contentsOf: file))
        let requested = Set(names.split(separator: ",").map(String.init))
        let scripts = cases.filter { requested.contains("all") || requested.contains($0.name) }
        XCTAssertFalse(scripts.isEmpty)
        if !requested.contains("all") { XCTAssertEqual(scripts.count, requested.count) }
        for s in scripts {
            let app = XCUIApplication()
            app.launchArguments = [
                "--fixture", s.demo, "--touch-record", s.name, "--touch-duration", String(s.duration),
            ]
            if s.dark == true { app.launchArguments.append("--dark") }
            if s.quick == true { app.launchArguments.append("--quick") }
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 12))
            XCTAssertEqual(
                app.frame.size, CGSize(width: 402, height: 874), "Choose a portrait 402 × 874 iPhone simulator")
            let origin = app.coordinate(withNormalizedOffset: .zero)
            func point(_ p: [Double]) -> XCUICoordinate { origin.withOffset(.init(dx: p[0], dy: p[1])) }
            // Wait for the date intro or carousel positioning to finish.
            if let ms = s.settle { Thread.sleep(forTimeInterval: ms / 1000) }
            if let drag = s.drag, let delay = s.releaseHold {
                point(s.down).press(
                    forDuration: s.hold / 1000, thenDragTo: point(drag), withVelocity: delay < 60 ? .default : .slow,
                    thenHoldForDuration: delay / 1000)
            } else if let drag = s.drag {
                point(s.down).press(forDuration: s.hold / 1000, thenDragTo: point(drag))
            } else {
                point(s.down).press(forDuration: s.hold / 1000)
            }
            let done = app.staticTexts["recording.done"]
            XCTAssertTrue(done.waitForExistence(timeout: 12), s.name)
            XCTAssertEqual(done.label, "Recorded " + s.name)
            app.terminate()
        }
    }
}
#endif
