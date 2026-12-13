import SwiftUI
import XCTest
@testable import LiquidGlass

final class LabelTests: XCTestCase {
    func testStatusIndicatorUsesTheSameTimingUnderReducedMotion() {
        let quarter = GlassSpinPhase(time: 0.2, still: false)
        XCTAssertEqual(quarter.angle, 90, accuracy: 0.0001)
        XCTAssertEqual(quarter.opacity, 1)
        let first = GlassSpinPhase(time: 0, still: true)
        XCTAssertEqual(first, GlassSpinPhase(time: 1.6, still: true))
        let middle = GlassSpinPhase(time: 0.8, still: true)
        XCTAssertEqual(middle.angle, 0)
        XCTAssertEqual(middle.opacity, 0.35, accuracy: 0.0001)
        XCTAssertEqual(GlassSpinPhase(time: 0.4, still: true).opacity, 0.675, accuracy: 0.0001)
    }

    func testOriginalShakeCurveAndErrorSpring() {
        var style = GlassInputMotion()
        for (index, value) in style.shakeSteps.enumerated() {
            XCTAssertEqual(style.shakeOffset(at: Double(index) * 0.04), value, accuracy: 0.00001)
        }
        XCTAssertEqual(style.shakeOffset(at: 0.02), -0.6307, accuracy: 0.0002)
        XCTAssertEqual(style.errorSpring.omega, 2 * .pi / 0.24, accuracy: 0.00001)
        XCTAssertEqual(style.errorSpring.zeta, 0.8, accuracy: 0.00001)
        style.shakeSteps = [0, 3, 0]
        style.shakeAmount = 2
        style.shakeDuration = 0.4
        XCTAssertEqual(style.shakeOffset(at: 0.2), 6)
        style.shakeSteps = []
        XCTAssertEqual(style.shakeOffset(at: 0.2), 0)
        style.shakeDuration = 0
        XCTAssertEqual(style.shakeOffset(at: 0), 0)
        let reveal = GlassRevealStyle()
        XCTAssertEqual(reveal.ease.value(at: 0.5), 0.5, accuracy: 0.00001)
        XCTAssertEqual(reveal.duration, 0.32)
        let labels = GlassSwapStyle()
        XCTAssertEqual(labels.timeForLetters(5, quick: true), 0.29, accuracy: 0.0001)
        XCTAssertEqual(labels.timeForLetters(5, quick: false), 0.44, accuracy: 0.0001)
    }

    @MainActor func testRevealMeasuresIndependentFacesAndGap() async throws {
        for (shown, keep, width) in [(false, false, 14), (true, false, 63), (false, true, 14), (true, true, 85)] {
            let view = GlassReveal(shown: shown, keep: keep, gap: 8) {
                Color.red.frame(width: 63, height: 19)
            } content: {
                Color.blue.frame(width: 14, height: 14)
            }
            let renderer = ImageRenderer(content: view)
            let image = try XCTUnwrap(renderer.cgImage)
            XCTAssertEqual(image.width, width)
            XCTAssertEqual(image.height, 19)
        }
        let word = ImageRenderer(content: GlassReveal("Label", shown: true))
        XCTAssertGreaterThan(try XCTUnwrap(word.cgImage).width, 10)
    }
}
