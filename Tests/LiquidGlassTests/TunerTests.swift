import XCTest
import SwiftUI
@testable import LiquidGlass

final class TunerTests: XCTestCase {
    func testCompleteTunerColorRecordAndWebJSON() throws {
        let styles: [GlassPanelStyle] = [.card, .cardBefore221, .glisseRegular, .glisseDefault, .dialog]
        for style in styles {
            let data = try JSONEncoder().encode(style)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let light = try XCTUnwrap(object["light"] as? [String: Any])
            XCTAssertEqual(light["tint"] as? String, "#ffffff")
            XCTAssertEqual(light["borderAlpha"] as? Double, style.light.borderAlpha)
            object["blur"] = style.blur
            object["dim"] = 0.25
            let web = try JSONSerialization.data(withJSONObject: object)
            XCTAssertEqual(try JSONDecoder().decode(GlassPanelStyle.self, from: web), style)
        }
        XCTAssertEqual(styles.map(\.blur), [3, 5, 16, 3, 10.25])
        XCTAssertEqual(GlassPanelStyle.glisseRegular.optics(for: .light).rimShine, 0.3)
        XCTAssertEqual(GlassPanelStyle.glisseRegular.optics(for: .dark).rimShine, 0.13)
        XCTAssertEqual(GlassPanelStyle.cardBefore221.optics(for: .dark).borderAlpha, 0.25)
        XCTAssertEqual(GlassPanelStyle.dialog.optics(for: .dark).frostMix, 0.89)
        XCTAssertEqual(GlassPanelStyle.card.optics(for: .light).borderWidth, 0.5)
        XCTAssertEqual(GlassOptics.card.borderWidth, 0.95)
    }

    @MainActor func testLiftAndNegativeMagnifierBendReachTheShader() async throws {
        let options = GlassMagnifierOptions(bend: -1)
        var lift = 0.0
        lift = GlassMagnifierOptions.nextLift(lift, held: true)
        XCTAssertEqual(lift, 0.18, accuracy: 1e-12)
        for _ in 0..<30 { lift = GlassMagnifierOptions.nextLift(lift, held: true) }
        XCTAssertEqual(lift, 1)
        XCTAssertEqual(options.diameter(lift: lift), 159)
        let frame = GlassFrame(
            box: CGRect(x: 0, y: 0, width: 159, height: 159), scale: 2, dark: false, surface: .white,
            tint: 0.03, optics: options.optics(lift: lift, held: true))
        let u = frame.uniforms(backdrop: nil)
        XCTAssertEqual(u.uBezel.z, 1.45, accuracy: 1e-6)
        XCTAssertEqual(u.uBezel.y, -u.uBezel.x / 2, accuracy: 1e-6)
        XCTAssertEqual(u.uBezelShine.x, 1)
        XCTAssertEqual(u.uBezel.w, 0.28, accuracy: 1e-6)
        for _ in 0..<30 { lift = GlassMagnifierOptions.nextLift(lift, held: false) }
        XCTAssertEqual(lift, 0)
        XCTAssertEqual(options.optics().rimShine, 0.8)
    }

    func testLensStopsAtPaddedPictureEdges() {
        let options = GlassMagnifierOptions()
        let bounds = CGSize(width: 460, height: 300)
        XCTAssertEqual(options.constrained(.init(x: 400, y: -500), in: bounds), .init(x: 147, y: -67))
        XCTAssertEqual(options.constrained(.init(x: 33, y: 18), in: bounds), .init(x: 33, y: 18))
        XCTAssertEqual(options.constrained(.init(x: 10, y: 24), in: .init(width: 166, height: 166)), .zero)
    }
}
