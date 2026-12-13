import XCTest
import CoreText
@testable import LiquidGlass
import SwiftUI

final class RendererTests: XCTestCase {
    @MainActor func testBundledTypefaceFamiliesAndWeights() async throws {
        let theme = GlassTypography.reference
        for (role, family) in [(GlassTypeface.sans, "Geist"), (.mono, "Geist Mono"), (.display, "Cal Sans")] {
            let font = theme.coreFont(size: 16, weight: .medium, role: role)
            XCTAssertEqual(CTFontCopyFamilyName(font) as String, family)
            if role != .display {
                let traits = try XCTUnwrap(CTFontCopyVariation(font) as? [NSNumber: NSNumber])
                XCTAssertEqual(traits[NSNumber(value: 0x77676874)]?.intValue, 500)
            }
        }
    }

    @MainActor func testRadialBendUsesTheSceneEvenWhenTheLocalBackdropIsCropped() async {
        var scene = EnvironmentValues()
        scene.glassViewport = .init(width: 402, height: 874)
        var frame = GlassFrame(
            box: .init(x: 20, y: 30, width: 176, height: 176), scale: 2, dark: true, surface: .black, optics: .card)
        frame.viewport = scene.glassViewport
        let crop = CGRect(x: 0, y: 0, width: 402, height: 288)
        let radial = frame.uniforms(backdrop: crop).uRadial
        XCTAssertEqual(Double(radial.x) * frame.unit, 402 * 0.065, accuracy: 0.0001)
        XCTAssertEqual(Double(radial.y) * frame.unit, 874 * 0.065, accuracy: 0.0001)
        let explicit = frame.uniforms(backdrop: crop, viewport: .init(width: 700, height: 500)).uRadial
        XCTAssertEqual(Double(explicit.y) * frame.unit, 500 * 0.065, accuracy: 0.0001)
        scene.glassViewport = .init(width: 0, height: 874)
        XCTAssertNil(scene.glassViewport)
        scene.glassViewport = .init(width: CGFloat.infinity, height: 600)
        XCTAssertNil(scene.glassViewport)
        frame.viewport = nil
        let local = frame.uniforms(backdrop: crop).uRadial
        XCTAssertEqual(Double(local.y) * frame.unit, 288 * 0.065, accuracy: 0.0001)
    }

    @MainActor func testProgressiveBlurPreservesLiveCenterAndOrthogonalEdges() async throws {
        let renderer = try XCTUnwrap(GlassRenderer.shared)
        let context = try XCTUnwrap(
            CGContext(
                data: nil, width: 96, height: 96, bitsPerComponent: 8, bytesPerRow: 384,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt32.self)
        for i in 0..<96 * 96 { bytes[i] = (i / 96 + i % 96).isMultiple(of: 2) ? 0xffffffff : 0xff000000 }
        let pattern = try XCTUnwrap(renderer.texture(context))
        for vertical in [false, true] {
            for layers in [1, 4, 8] {
                let image = try XCTUnwrap(
                    renderer.render(
                        .mirror, size: .init(width: 96, height: 96),
                        uniforms: vec(0, 0, 1), textures: [pattern, pattern],
                        edges: .init(edge: 24, radius: 6, scale: 1, layers: layers, vertical: vertical)))
                let data = try XCTUnwrap(image.dataProvider?.data)
                let p = try XCTUnwrap(CFDataGetBytePtr(data))
                func sample(_ main: Int, _ cross: Int) -> UInt8 {
                    p[vertical ? main * image.bytesPerRow + cross * 4 : cross * image.bytesPerRow + main * 4]
                }
                for cross in [0, 48, 95] {
                    XCTAssertEqual(sample(48, cross), cross.isMultiple(of: 2) ? 255 : 0)
                    XCTAssertEqual(sample(49, cross), cross.isMultiple(of: 2) ? 0 : 255)
                }
                for position in [2, 93] {
                    let level = Int(sample(position, 48))
                    XCTAssertTrue(
                        (60...195).contains(level), "Unexpected edge intensity \(level) with \(layers) layers")
                }
            }
        }
    }

    @MainActor func testGroupsOnlyReuseUnchangedStaticLenses() async throws {
        let cache = GlassRasterCache()
        var frame = GlassFrame(box: .init(x: 10, y: 10, width: 100, height: 40), scale: 2, dark: false, surface: .white)
        let blank = GlassSource(bounds: frame.box, color: .white, capture: { nil })
        let still = try XCTUnwrap(cache.draw(frame, source: nil, at: 0))
        XCTAssertTrue(cache.draw(frame, source: nil, at: 1) === still)
        let changed = try XCTUnwrap(cache.draw(frame, source: blank, at: 2))
        XCTAssertFalse(changed === still)
        XCTAssertTrue(cache.draw(frame, source: blank, at: 3) === changed)
        XCTAssertFalse(cache.draw(frame, source: blank, reflection: blank, at: 4) === changed)
        var neighbor = frame
        neighbor.box.origin.x = 110
        let adjacent = try XCTUnwrap(cache.draw(frame, source: blank, near: [(neighbor, true)], at: 5))
        XCTAssertTrue(cache.draw(frame, source: blank, near: [(neighbor, true)], at: 6) === adjacent)
        XCTAssertFalse(cache.draw(frame, source: blank, near: [(neighbor, false)], at: 7) === adjacent)
        frame.live = true
        let live = try XCTUnwrap(cache.draw(frame, source: blank, at: 8))
        XCTAssertFalse(cache.draw(frame, source: blank, at: 9) === live)
        frame.live = false
        frame.material = .tinted(.green)
        let tinted = try XCTUnwrap(cache.draw(frame, source: blank, at: 10))
        XCTAssertTrue(cache.draw(frame, source: nil, at: 11) === tinted)
        frame.press = 1
        XCTAssertFalse(cache.draw(frame, source: nil, at: 12) === tinted)
    }

    @MainActor func testMetal() async throws {
        let renderer = try XCTUnwrap(GlassRenderer.shared)
        for pass in GlassRenderer.Pass.allCases { XCTAssertNotNil(renderer.pipeline(pass), pass.rawValue) }
        let f = GlassFrame(
            box: CGRect(x: 0, y: 0, width: 144, height: 64), scale: 2, dark: false, surface: Color(glassHex: 0xececee))
        let image = try XCTUnwrap(f.render(source: nil))
        XCTAssertEqual(image.width, 320)
    }
}
