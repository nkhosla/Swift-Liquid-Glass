import CryptoKit
import SwiftUI
import XCTest
@testable import LiquidGlass

final class RefractionTests: XCTestCase {
    func testAllDisplacementMapsMatchReferenceBytes() throws {
        // Uncompressed RGBA from createRefractionMap in upstream revision
        // 7780238. A fractional, non-square size exercises rounding and all
        // four different distance fields.
        let expected: [GlassShape: (Double, String)] = [
            .rounded: (98.74085627272454, "29351345f47b1db24af096b94d28a823bbb4c70bab1af53529f17bea23a0ec9d"),
            .rectangle: (98.74085627272454, "09f851c453c57463e556af46bb15ffa95f4269af1269e653b989633c3e913e5b"),
            .circle: (71.42569413602526, "3f45d7e3e6fa16345577adcfb6e13cc96546bf3c00fcb89d26527618cf138ff8"),
            .ellipse: (100.26823672878976, "613c533cfd5dd4d5f8c25775e5a862c57e0e880605af4726334daccecf8fda92"),
        ]
        for shape in GlassShape.allCases {
            let map = try XCTUnwrap(
                createRefractionMap(
                    shape: shape, width: 83.2, height: 57.5, radius: 16, strength: 0.065,
                    basis: .init(width: 402, height: 874)))
            let data = try XCTUnwrap(map.image.dataProvider?.data) as Data
            let sha = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            let original = try XCTUnwrap(expected[shape])
            XCTAssertEqual(map.scale, original.0, accuracy: 1e-8)
            XCTAssertEqual(sha, original.1, shape.rawValue)
            let png = try XCTUnwrap(map.pngData())
            XCTAssertEqual(Array(png.prefix(8)), [137, 80, 78, 71, 13, 10, 26, 10])
        }
        XCTAssertNil(createRefractionMap(shape: .rounded, width: .infinity, height: 1, strength: 0, basis: .zero))
    }

    func testSharedControlOpticsReachMetal() {
        var frame = ControlFrame(
            kind: .check(circle: false, swell: 1.2), unit: 0.22, scale: 2, dark: false,
            tokens: .light, position: 0, press: 1)
        frame.optics.bevelWidth = 120
        frame.optics.innerShading = 0.7
        frame.optics.shadowOpacity = 0.8
        frame.optics.shadowOffset = 7.5
        frame.optics.dispersion = 0.4
        frame.optics.blurEdge = 2
        let u = frame.uniforms
        XCTAssertEqual(u.uBevel.x, 144, accuracy: 0.001)
        XCTAssertEqual(u.uInner.x, 0.7, accuracy: 0.001)
        XCTAssertEqual(u.uShOp.x, 0.8, accuracy: 0.001)
        XCTAssertEqual(u.uShOff.x, 9, accuracy: 0.001)
        XCTAssertEqual(u.uDisp.x, 0.4, accuracy: 0.001)
        XCTAssertEqual(u.uBlurE.x, 2, accuracy: 0.001)
    }
}
