#if os(macOS)
import SwiftUI
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import LiquidGlass

/// Regenerate the gallery's asset catalog from the library's own Metal lens.
/// For artwork changes only. This never runs as part of normal tests.
final class IconArtworkTests: XCTestCase {
    @MainActor func testExportIcon() async throws {
        guard ProcessInfo.processInfo.environment["GLASS_ICON"] == "1" else {
            throw XCTSkip("Set GLASS_ICON=1 to regenerate the app icon")
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let assets = root.appendingPathComponent("Examples/Assets.xcassets")
        let set = assets.appendingPathComponent("AppIcon.appiconset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        func write(_ image: CGImage, _ name: String) throws {
            let url = set.appendingPathComponent(name + ".png")
            let target = try XCTUnwrap(
                CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(target, image, nil)
            XCTAssertTrue(CGImageDestinationFinalize(target))
        }
        func context(_ side: Int = 1024, opaque: Bool = false) throws -> CGContext {
            let flags = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
            return try XCTUnwrap(
                CGContext(
                    data: nil, width: side, height: side, bitsPerComponent: 8,
                    bytesPerRow: 4 * side, space: GlassRenderer.space, bitmapInfo: flags))
        }
        let art = try context(opaque: true)
        let pixels = try XCTUnwrap(art.data).assumingMemoryBound(to: UInt8.self)
        let palette: [(Double, SIMD3<Double>)] = [
            (-1.1, .init(39, 10, 112)), (-0.51, .init(57, 51, 240)), (-0.25, .init(14, 137, 255)),
            (-0.09, .init(47, 228, 255)), (-0.018, .init(178, 252, 255)), (0, .init(235, 255, 255)),
            (0.022, .init(99, 197, 255)), (0.19, .init(30, 70, 237)), (0.38, .init(42, 21, 164)),
            (0.6, .init(104, 52, 230)), (1.2, .init(241, 131, 255)),
        ]
        for row in 0..<1024 {
            let y = (Double(row) + 0.5) / 1024
            for column in 0..<1024 {
                let x = (Double(column) + 0.5) / 1024
                let v = y - 0.41 + 0.52 * (x - 0.5) - 0.08 * cos(5.2 * x - 3.4)
                var stop = 1
                while v > palette[stop].0 && stop < palette.count - 1 { stop += 1 }
                let a = palette[stop - 1], b = palette[stop]
                let t = clamp((v - a.0) / (b.0 - a.0))
                let value = a.1 + (b.1 - a.1) * t
                let k = (row * 1024 + column) * 4
                for component in 0..<3 {
                    pixels[k + component] = UInt8(clamping: Int(value[component].rounded()))
                }
                pixels[k + 3] = 255
            }
        }
        let field = try XCTUnwrap(art.makeImage())
        let bounds = CGRect(x: 0, y: 0, width: 512, height: 512)
        let source = GlassSource(bounds: bounds, color: .white) { field }
        var lens = GlassFrame(
            box: CGRect(x: 70, y: 144, width: 302, height: 302), scale: 2, dark: false,
            surface: .white, tint: 0.018,
            optics: .init(
                borderColor: .white, borderAlpha: 0.52, borderWidth: 1.4,
                saturation: 1.06, clearBlur: 0.06, clearBlurEdge: 1.7, refraction: 1.15, dispersion: 0.19,
                magnify: 0.22, light: 2.08, rim: 1.15, rimWidth: 1.6, bevel: 0.75, fresnel: 1.25, inner: 0.8,
                reflection: 0.62,
                caustic: 1.5, mirror: 0.24, shadow: 2.85, shadowSoftness: 0.64, shadowOffset: 0.78))
        lens.glowPoint = CGPoint(x: -87, y: -98)
        lens.glowRadius = 0.36
        lens.flash = 0.36
        lens.pointer = CGPoint(x: -80, y: -65)
        lens.drops = [
            GlassDrop(x: 157, y: -145, radius: 72, softness: 70), GlassDrop(x: -60, y: -195, radius: 32, softness: 3),
        ]
        lens.pad = EdgeInsets(top: 144, leading: 70, bottom: 66, trailing: 140)
        let image = try XCTUnwrap(lens.render(source: source))
        art.draw(image, in: CGRect(x: 0, y: 0, width: 1024, height: 1024))
        let complete = try XCTUnwrap(art.makeImage())
        try write(complete, "Gallery-iOS")
        let mac = try context()
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let path = RoundedRectangle(cornerRadius: 184, style: .continuous).path(in: tile).cgPath
        mac.saveGState()
        mac.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: CGColor(gray: 0, alpha: 0.32))
        mac.addPath(path)
        mac.fillPath()
        mac.restoreGState()
        mac.addPath(path)
        mac.clip()
        mac.interpolationQuality = .high
        mac.draw(complete, in: tile)
        mac.addPath(path)
        mac.setLineWidth(5)
        mac.setStrokeColor(CGColor(gray: 1, alpha: 0.22))
        mac.strokePath()
        let desktop = try XCTUnwrap(mac.makeImage())
        var entries = [["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "Gallery-iOS.png"]]
        for side in [16, 32, 128, 256, 512] {
            for factor in [1, 2] {
                let size = side * factor
                let file = factor == 2 && [16, 128, 256].contains(side) ? "Gallery-\(side)@2x" : "Gallery-\(size)"
                let small = try context(size)
                small.interpolationQuality = .high
                small.draw(desktop, in: CGRect(x: 0, y: 0, width: size, height: size))
                try write(try XCTUnwrap(small.makeImage()), file)
                entries.append([
                    "idiom": "mac", "size": "\(side)x\(side)", "scale": "\(factor)x", "filename": file + ".png",
                ])
            }
        }
        let info: [String: Any] = ["author": "xcode", "version": 1]
        try JSONSerialization.data(withJSONObject: ["info": info], options: [.prettyPrinted, .sortedKeys])
            .write(to: assets.appendingPathComponent("Contents.json"))
        try JSONSerialization.data(
            withJSONObject: ["info": info, "images": entries], options: [.prettyPrinted, .sortedKeys]
        )
        .write(to: set.appendingPathComponent("Contents.json"))
    }
}
#endif
