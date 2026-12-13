import SwiftUI
import XCTest
@testable import LiquidGlass

final class WaveRendererTests: XCTestCase {
    private func solid(_ red: CGFloat, _ blue: CGFloat, _ width: Int = 120, _ height: Int = 90) throws -> CGImage {
        let ctx = try XCTUnwrap(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(red: red, green: 0, blue: blue, alpha: 1)
        ctx.fill(.init(x: 0, y: 0, width: width, height: height))
        return try XCTUnwrap(ctx.makeImage())
    }

    private func bytes(_ image: CGImage) throws -> Data {
        let src = try XCTUnwrap(image.dataProvider?.data) as Data
        var pixels = Data()
        for y in 0..<image.height {
            let start = y * image.bytesPerRow
            pixels.append(src[start..<(start + 4 * image.width)])
        }
        return pixels
    }

    @MainActor func testScreenUpdatesAreBoundedAndUseTopLeftPixels() async throws {
        let renderer = GlassWaveRenderer(size: .init(width: 60, height: 45))
        let style = SweepWave.lab(from: .center), red = try solid(1, 0), blue = try solid(0, 1, 11, 6)
        XCTAssertTrue(renderer.isAvailable)
        XCTAssertGreaterThanOrEqual(renderer.maxTextureSize, red.width)
        XCTAssertNil(renderer.render(front: nil, style: style))
        XCTAssertFalse(renderer.patchScreen(.content, source: blue, x: 0, y: 0))
        XCTAssertFalse(renderer.reblur(.content))
        XCTAssertTrue(renderer.setScreen(red, blur: 18))
        XCTAssertTrue(renderer.has(.content))
        XCTAssertFalse(renderer.has(.revealed))
        let original = try XCTUnwrap(renderer.render(front: nil, style: style))
        XCTAssertTrue(renderer.image === original)
        let before = try bytes(original)
        XCTAssertFalse(renderer.patchScreen(.content, source: blue, x: -1, y: 0))
        XCTAssertFalse(renderer.patchScreen(.content, source: blue, x: Int.max, y: 0))
        XCTAssertFalse(renderer.patchScreen(.content, source: blue, x: 110, y: 0))
        XCTAssertFalse(renderer.patchScreen(.content, source: blue, x: 0, y: 85))
        XCTAssertTrue(renderer.patchScreen(.content, source: blue, x: 12, y: 9))
        XCTAssertTrue(renderer.patchScreen(.content, source: blue, x: 109, y: 84))
        XCTAssertTrue(renderer.reblur(.content))
        let patched = try bytes(XCTUnwrap(renderer.render(front: nil, style: style)))
        var changed = 0
        for y in 0..<90 {
            for x in 0..<120 {
                let i = (120 * y + x) * 4
                guard before[i] != patched[i] else { continue }
                changed += 1
                XCTAssertTrue(((12..<23).contains(x) && (9..<15).contains(y)) || (x >= 109 && y >= 84))
                XCTAssertEqual(Array(patched[i..<(i + 4)]), [255, 0, 0, 255])
            }
        }
        XCTAssertEqual(changed, 132)
        XCTAssertEqual(try bytes(original), before)
        renderer.clear()
        XCTAssertNil(renderer.image)
        XCTAssertTrue(renderer.has(.content))
        renderer.clearScreen(.content)
        XCTAssertNil(renderer.render(front: nil, style: style))
        renderer.dispose()
        XCTAssertTrue(renderer.isDisposed)
        XCTAssertFalse(renderer.setScreen(red))
        XCTAssertFalse(renderer.setSize(.init(width: 22, height: 20)))
        XCTAssertEqual(renderer.maxTextureSize, 0)
    }

    @MainActor func testBlurUpdatesAndScreenSelection() async throws {
        let size = CGSize(width: 120, height: 90)
        let renderer = GlassWaveRenderer(size: size, scale: 1)
        let red = try solid(1, 0), blue = try solid(0, 1), patch = try solid(0, 1, 24, 18)
        XCTAssertFalse(renderer.setSize(.zero))
        XCTAssertFalse(renderer.setSize(size, scale: .infinity))
        XCTAssertFalse(renderer.setSize(.init(width: 7000, height: 7000)))
        XCTAssertTrue(renderer.setScreen(red))
        XCTAssertTrue(renderer.setScreen(blue, for: .revealed))
        var style = SweepWave.lab(from: .center)
        style.blur = 32
        style.strength = 0
        style.rimStrength = 0
        style.amplitude = 0
        let source = CGRect(x: 54, y: 38, width: 12, height: 12)
        var f = GlassWaveFront(progress: 0.105, source: source, size: size, style: style)
        f.energy = 1
        let first = try bytes(XCTUnwrap(renderer.render(front: f, style: style)))
        renderer.options.same = true
        let same = try bytes(XCTUnwrap(renderer.render(front: f, style: style)))
        XCTAssertNotEqual(first, same)
        renderer.clearScreen(.revealed)
        renderer.options.same = false
        XCTAssertEqual(try bytes(XCTUnwrap(renderer.render(front: f, style: style))), same)
        XCTAssertTrue(renderer.patchScreen(.content, source: patch, x: 27, y: 29))
        XCTAssertTrue(renderer.reblur(.content))
        let near = try bytes(XCTUnwrap(renderer.render(front: f, style: style)))
        XCTAssertNotEqual(near, same)
        XCTAssertFalse(renderer.setBlur(-1))
        XCTAssertFalse(renderer.setBlur(.nan))
        XCTAssertTrue(renderer.setBlur(32))
        XCTAssertEqual(renderer.blur, 32)
        let far = try bytes(XCTUnwrap(renderer.render(front: f, style: style)))
        XCTAssertNotEqual(near, far)
        XCTAssertTrue(renderer.setBlur(7))
        XCTAssertEqual(try bytes(XCTUnwrap(renderer.render(front: f, style: style))), near)
        XCTAssertTrue(renderer.setSize(size, scale: 2))
        XCTAssertEqual(renderer.render(front: f, style: style)?.width, 240)
    }

    @MainActor func testTransparentOverlayCustomFrontAndParticles() async throws {
        let size = CGSize(width: 190, height: 144)
        let renderer = GlassWaveRenderer(size: size, options: .init(alpha: true))
        let style = SweepWave.lab(from: .bottom)
        let box = CGRect(x: 50, y: 95, width: 80, height: 30)
        var front = GlassWaveFront(progress: 0.18, source: box, size: size, from: .bottom, style: style)
        let dots = style.dots(at: front, source: box)
        XCTAssertFalse(dots.isEmpty)
        let lumps = style.rimLumps(time: front.time, size: size)
        XCTAssertEqual(lumps.count, 7)
        XCTAssertTrue(renderer.prime(front: front, style: style, lumps: lumps, dots: dots))
        XCTAssertNil(renderer.image)
        let plain = try bytes(XCTUnwrap(renderer.render(front: front, style: style)))
        XCTAssertEqual(try bytes(XCTUnwrap(renderer.render(front: front, style: style, lumps: lumps))), plain)
        let dot = GlassWaveSpot(x: 11, y: 19, a: 0.5).packed(size: 1.1)
        XCTAssertEqual(dot, SIMD3(11, 19, 11.5))
        XCTAssertNotEqual(try bytes(XCTUnwrap(renderer.render(front: front, style: style, dots: [dot]))), plain)
        front.radius *= 0.2
        XCTAssertNotEqual(try bytes(XCTUnwrap(renderer.render(front: front, style: style))), plain)
        XCTAssertNil(renderer.render(front: front, style: style, lumps: []))
        XCTAssertNil(renderer.render(front: nil, style: style))
        XCTAssertNil(renderer.image)
    }
}
