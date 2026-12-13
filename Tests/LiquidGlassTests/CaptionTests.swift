import CoreText
import SwiftUI
import XCTest
@testable import LiquidGlass

final class CaptionTests: XCTestCase {
    @MainActor func testCalSansUsesCSSGeometryAndPointSizedOpticalAxis() async throws {
        let typography = GlassTypography.reference
        for scale in [1.0, 2, 3] {
            let font = typography.coreFont(size: 24, weight: .regular, role: .display, pixelScale: scale)
            let axes = try XCTUnwrap(CTFontCopyVariation(font) as? [NSNumber: NSNumber])
            XCTAssertEqual(axes[NSNumber(value: 0x47454f4d)]?.intValue ?? 0, 0)
            XCTAssertEqual(axes[NSNumber(value: 0x6f70737a)]?.intValue, 24)
            let text = NSAttributedString(
                string: "Aralık", attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            let line = CTLineCreateWithAttributedString(text)
            XCTAssertEqual(CTLineGetTypographicBounds(line, nil, nil, nil) / scale, 62.3024, accuracy: 0.01)
        }
    }

    @MainActor func testMaskCacheIncludesScaleLayoutAndTracking() async throws {
        func mask(_ scale: Double = 2, _ tracking: Double = 0, _ tabular: Bool = false) throws -> GlassGlyphMask {
            try XCTUnwrap(
                GlassGlyphMask.render(
                    "1:12", typography: .reference, size: 11, weight: .medium, role: .sans,
                    height: 16.5, scale: scale, limit: nil, alignment: .center, tracking: tracking, tabular: tabular))
        }
        let first = try mask()
        XCTAssertTrue(try first === mask())
        XCTAssertFalse(try first === mask(3))
        XCTAssertGreaterThan(try mask(3).image.width, first.image.width)
        XCTAssertEqual(try mask(3).width, first.width, accuracy: 0.01)
        XCTAssertLessThan(try mask(2, -0.15).width, first.width)
        XCTAssertEqual(try mask(2, 0, true).width, 23.5156, accuracy: 0.05)
        XCTAssertEqual(first.lines, 1)
        XCTAssertEqual(first.firstBaseline, first.lastBaseline)
    }

    @MainActor func testWrappingAndNativeTextFallback() async throws {
        func mask(_ text: String, _ limit: Double? = nil, _ typography: GlassTypography = .reference) -> GlassGlyphMask?
        {
            GlassGlyphMask.render(
                text, typography: typography, size: 14, weight: .regular, role: .sans, height: 22.75,
                scale: 2, limit: limit, alignment: .leading)
        }
        let paragraph = try XCTUnwrap(mask("Sliders, switches and checkboxes, now in liquid glass.", 270))
        XCTAssertEqual(paragraph.lines, 2)
        XCTAssertEqual(paragraph.width, 270)
        XCTAssertEqual(paragraph.height, 45.5)
        XCTAssertEqual(paragraph.lastBaseline - paragraph.firstBaseline, 22.75)
        XCTAssertNil(mask("Hello", nil, .system))
        XCTAssertNil(mask("Hello", nil, .init(matchesWebWeight: false)))
        XCTAssertNil(mask("Hello", 1))
        XCTAssertNil(mask("Hello", .infinity))
        XCTAssertNil(mask("🌈"))
        XCTAssertNil(mask("مرحبا"))
        XCTAssertNil(mask("雨"))
        XCTAssertNil(mask("a\nb"))
        XCTAssertNil(mask(String(repeating: "a", count: 1025)))
    }
}
