import SwiftUI
import XCTest
@testable import LiquidGlass

final class MirrorRegionTests: XCTestCase {
    @MainActor private func target(_ split: Bool = true, pushed: Bool = false) throws -> GlassSource {
        let ctx = try XCTUnwrap(
            CGContext(
                data: nil, width: 240, height: 160, bitsPerComponent: 8, bytesPerRow: 960,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
        ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: 240, height: 160))
        if split {
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 80, width: 120, height: 80))
        }
        let image = try XCTUnwrap(ctx.makeImage())
        return GlassSource(
            bounds: CGRect(x: 200, y: 80, width: 120, height: 80), color: .white, pushed: pushed
        ) { image }
    }

    private func color(_ image: CGImage, _ x: Int, _ y: Int) throws -> [UInt8] {
        let data = try XCTUnwrap(image.dataProvider?.data)
        let bytes = try XCTUnwrap(CFDataGetBytePtr(data)) + y * image.bytesPerRow + 4 * x
        return [bytes[2], bytes[1], bytes[0], bytes[3]]
    }

    @MainActor func testHalfResolutionAndTransparentMargin() async throws {
        let backing = try target()
        let m = GlassMirror()
        let box = CGRect(x: 200, y: 80, width: 99, height: 65)
        let part = try XCTUnwrap(m.region(source: backing, canvas: box, reach: 16, live: false, at: 0))
        XCTAssertEqual(part.bounds, CGRect(x: 184, y: 64, width: 132, height: 98))
        let image = try XCTUnwrap(part.image())
        XCTAssertEqual(image.width, 66)
        XCTAssertEqual(image.height, 49)
        XCTAssertEqual(try color(image, 3, 18), [0, 0, 0, 0])
        XCTAssertEqual(try color(image, 18, 3), [0, 0, 0, 0])
        XCTAssertEqual(try color(image, 24, 20), [255, 0, 0, 255])
        XCTAssertEqual(try color(image, 51, 20), [0, 0, 255, 255])
        XCTAssertEqual(try color(image, 24, 40), [0, 0, 255, 255])
        XCTAssertTrue(m.region(source: backing, canvas: box, reach: 16, live: false, at: 1) === part)
        let beyond = try XCTUnwrap(
            m.region(
                source: backing, canvas: box.offsetBy(dx: -500, dy: 400), reach: 16, live: false, at: 2))
        XCTAssertEqual(try color(XCTUnwrap(beyond.image()), 18, 18), [0, 0, 0, 0])
    }

    @MainActor func testLensMovementUpdatesTheCropWithoutFading() async throws {
        let m = GlassMirror()
        let start = CGRect(x: 210, y: 95, width: 30, height: 14)
        let backing = try target()
        let first = try XCTUnwrap(m.region(source: backing, canvas: start, reach: 4, live: true, at: 0))
        _ = m.sample(try XCTUnwrap(first.texture(live: false)), source: first, fade: 600, live: true, at: 0)
        let slide = start.offsetBy(dx: 64, dy: 0)
        let next = try XCTUnwrap(m.region(source: backing, canvas: slide, reach: 4, live: true, at: 0.01))
        XCTAssertEqual(try color(XCTUnwrap(first.image()), 9, 5), [255, 0, 0, 255])
        XCTAssertEqual(try color(XCTUnwrap(next.image()), 9, 5), [0, 0, 255, 255])
        let pixels = try XCTUnwrap(next.texture(live: false))
        XCTAssertTrue(m.sample(pixels, source: next, fade: 600, live: true, at: 0.01) === pixels)
        XCTAssertFalse(m.isFading)
    }

    @MainActor func testPushedBackdropCadenceAndCancellingAnActiveFade() async throws {
        let m = GlassMirror()
        let start = CGRect(x: 210, y: 95, width: 30, height: 14)
        let a = try target(true, pushed: true), b = try target(false, pushed: true)
        let first = try XCTUnwrap(m.region(source: a, canvas: start, reach: 4, live: true, at: 0))
        let pixels = try XCTUnwrap(first.texture(live: false))
        _ = m.sample(pixels, source: first, fade: 300, live: true, at: 0)
        XCTAssertTrue(m.region(source: b, canvas: start, reach: 4, live: true, at: 0.39) === first)
        let next = try XCTUnwrap(m.region(source: b, canvas: start, reach: 4, live: true, at: 0.41))
        let newPixels = try XCTUnwrap(next.texture(live: false))
        XCTAssertTrue(m.sample(newPixels, source: next, fade: 300, live: true, at: 0.41) === pixels)
        XCTAssertTrue(m.isFading)
        XCTAssertTrue(m.sample(newPixels, source: next, fade: 0, live: true, at: 0.44) === newPixels)
        XCTAssertFalse(m.isFading)
        m.reset()
        XCTAssertFalse(m.region(source: b, canvas: start, reach: 4, live: true, at: 0.45) === next)
    }
}
