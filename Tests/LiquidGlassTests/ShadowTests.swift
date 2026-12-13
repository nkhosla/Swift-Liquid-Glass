import XCTest
import CoreGraphics
@testable import LiquidGlass

final class ShadowTests: XCTestCase {
    @MainActor func testCasterDoesNotLeaveBlackPixelsAroundTranslucentCorners() async throws {
        for style in [CardShadow.Style.card, .dialog, .popup, .darkPopup] {
            for scale in [1.0, 2.0] {
                let image = try XCTUnwrap(
                    CardShadow.image(
                        .init(width: 288, height: 249.5),
                        corners: .init(26), scale: scale, style: style))
                let data = try XCTUnwrap(image.dataProvider?.data)
                let bytes = try XCTUnwrap(CFDataGetBytePtr(data))
                let top = Int((112 * scale).rounded())
                let bottom = Int(((112 + 249.5) * scale).rounded())
                let mid = image.width / 2
                func alpha(_ x: Int, _ y: Int) -> Int { Int(bytes[y * image.bytesPerRow + x * 4 + 3]) }
                XCTAssertEqual(alpha(mid, (top + bottom) / 2), 0)
                XCTAssertEqual(alpha(mid, top + 2), 0)
                XCTAssertGreaterThan(alpha(mid, bottom + 3), 10)
                XCTAssertGreaterThan(alpha(mid, bottom + 3), alpha(mid, top - 3))
                let upper = 1 - style.layers.reduce(1.0) { $0 * (1 - $1.alpha) }
                var peak = 0
                for y in top - 2..<(bottom + 3) {
                    for x in (top - 2)..<(image.width - top + 2) { peak = max(peak, alpha(x, y)) }
                }
                XCTAssertLessThanOrEqual(peak, Int(ceil(upper * 255)) + 2, "\(style) @\(scale)x")
                if style == .dialog {
                    XCTAssertEqual(Double(alpha(mid, bottom + Int(3 * scale))), 58, accuracy: 6)
                }
            }
        }
    }
}
