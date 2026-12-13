import XCTest
import SwiftUI
import Metal
import ImageIO
import UniformTypeIdentifiers
@testable import LiquidGlass

/// Opt-in outputs for Verification/compare.cjs. No browser code is linked into the package.
final class ParityTests: XCTestCase {
    private func recordTuner(_ dir: URL) throws {
        struct Step: Encodable {
            let held: Bool
            let amount, diameter, zoom, shine: Double
        }
        struct Trace: Encodable {
            let presets: [GlassPanelStyle]
            let lens: GlassMagnifierOptions
            let steps: [Step]
        }
        let lens = GlassMagnifierOptions()
        var lift = 0.0, steps = [Step]()
        for i in 0..<120 {
            let held = (0..<32).contains(i) || (46..<52).contains(i) || (58..<72).contains(i)
            lift = GlassMagnifierOptions.nextLift(lift, held: held)
            let o = lens.optics(lift: lift, held: held)
            steps.append(
                .init(
                    held: held, amount: lift, diameter: lens.diameter(lift: lift), zoom: o.zoom ?? 0,
                    shine: o.rimShine ?? 0))
        }
        let result = Trace(
            presets: [.card, .cardBefore221, .glisseRegular, .glisseDefault, .dialog], lens: lens, steps: steps)
        try JSONEncoder().encode(result).write(to: dir.appendingPathComponent("tunerTrace.json"))
    }
    @MainActor func testExportFrames() async throws {
        guard ProcessInfo.processInfo.environment["GLASS_PARITY"] != nil else {
            throw XCTSkip("Run GLASS_PARITY=1 swift test for image comparison")
        }
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Verification/Output")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try recordTimeline(dir)
        try recordTuner(dir)
        func export(
            _ name: String, _ image: CGImage, _ texture: MTLTexture, _ u: Any, dots: GlassWaveDots? = nil,
            front: Bool = false
        ) throws {
            try save(image, dir.appendingPathComponent(name + ".png"))
            let w = texture.width, h = texture.height
            var bg = Data(count: w * h * 4)
            bg.withUnsafeMutableBytes { bytes in
                texture.getBytes(
                    bytes.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
            }
            try bg.write(to: dir.appendingPathComponent(name + ".bgra"))
            // Keep the exact premultiplied bytes as well. PNG would clip
            // emission brighter than alpha and quantize translucent edges.
            let output = try XCTUnwrap(image.dataProvider?.data) as Data
            try output.write(to: dir.appendingPathComponent(name + ".metal-bgra"))
            var fields = [String: [Float]]()
            func flatten(_ value: Any) -> [Float] {
                if let v = value as? V4 { return [v.x, v.y, v.z, v.w] }
                return Mirror(reflecting: value).children.flatMap { flatten($0.value) }
            }
            for (key, val) in Mirror(reflecting: u).children {
                if let key { fields[key] = flatten(val) }
            }
            if let dots {
                fields["dotGeometry"] = flatten(dots.geometry)
                fields["dotData"] = dots.values.flatMap { [$0.x, $0.y, $0.z] }
            }
            if front { fields["foreground"] = [1] }
            fields["screen"] = [Float(image.width), Float(image.height), Float(image.bytesPerRow)]
            fields["texture"] = [Float(w), Float(h)]
            try JSONEncoder().encode(fields).write(to: dir.appendingPathComponent(name + ".json"))
        }
        let renderer = try XCTUnwrap(GlassRenderer.shared)
        for (name, kind, unit) in [
            (
                "slider",
                ControlFrame.Kind.slider(
                    width: 320, restFrost: 1, lensScale: 1, refraction: 37, dispersion: 0.12, rim: 0.55,
                    magnification: 0), 0.375
            ),
            ("switch", .toggle(lensScale: 1.55, refraction: 26), 28.0 / 60),
            ("box", .check(circle: false, swell: 1.18), 0.22), ("circle", .check(circle: true, swell: 1.18), 0.22),
        ] {
            for i in 0...3 {
                let dark = i == 3
                let f = ControlFrame(
                    kind: kind, unit: unit, scale: 2, dark: dark, tokens: dark ? .dark : .light,
                    position: [0.4, 0.15, 0.65, 1][i], press: [0, 0.45, 1.05, 0][i], stretch: i == 2 ? 0.03 : 0)
                let bg = try XCTUnwrap(f.backgroundTexture())
                let image = try XCTUnwrap(
                    renderer.render(.control, size: f.pixelSize, uniforms: f.uniforms, textures: [bg, nil]))
                try export("control-\(name)-\(i)", image, bg, f.uniforms)
            }
        }
        for name in [
            "clear", "tinted", "dark", "pressed", "bezel", "radial", "frost", "multi", "merge", "stretch", "corners",
            "cohesion", "panel", "panel-edge", "split", "neck",
        ] {
            let dark = name == "dark"
            var f = GlassFrame(
                box: CGRect(x: 0, y: 0, width: 192, height: 64), scale: 2, dark: dark,
                surface: Color(glassHex: dark ? 0x17181c : 0xececee), tint: 0.32)
            if name == "tinted" { f.material = .tinted(.glassBlue) }
            if name == "pressed" {
                f.press = 0.87
                f.expansion = CGSize(width: 5, height: 6)
                f.pointer = CGPoint(x: 8, y: 3)
                f.light = 0.6
                f.flash = 1.2
            }
            if name == "bezel" {
                f.optics = .init(bendMode: .bezel, bendDepth: 0.45, dispersion: 0.7, zoom: 1.4, rimShine: 0.8)
            }
            if name == "radial" {
                f.optics = .card
                f.blur = 3
                f.corners = .init(20)
            }
            if name == "frost" {
                f.blur = 5
                f.optics = .init(
                    borderColor: .red, borderAlpha: 0.45, borderWidth: 1, outlineAlpha: 0.45, frostEdge: 0.4,
                    saturation: 1.5)
            }
            if name == "multi" {
                f.shrink = 105
                f.drops = [
                    GlassDrop(x: 8, radius: 12, softness: 10), GlassDrop(x: 45, y: 4, radius: 18),
                    GlassDrop(x: 84, radius: 15),
                ]
            }
            if name == "merge" { f.droplet = 0.85 }
            if name == "stretch" {
                f.blob = GlassBlob(bounds: CGRect(x: -90, y: 49, width: 180, height: 110), radius: 22, softness: 48)
            }
            if ["panel", "panel-edge", "split", "neck"].contains(name) {
                let isSplit = name == "split", neck = name == "neck"
                let bounds =
                    isSplit
                    ? CGRect(x: 82, y: -40, width: 112, height: 82)
                    : CGRect(x: -76, y: 41, width: 182, height: 102)
                f.blob = GlassBlob(
                    bounds: bounds, radius: 18, softness: neck ? 62 : 43,
                    neck: neck ? CGPoint(x: 32, y: 38) : nil, fade: neck ? 0.8 : 0, tint: isSplit ? 0.18 : 0.49,
                    blur: name == "panel-edge" ? 1.5 : 3, color: isSplit ? .orange : .glassBlue,
                    bendCurve: 2.3, bendDepth: 0.7, borderAlpha: 0.72, borderWidth: 2.5,
                    borderShade: name == "panel-edge" ? 0 : 0.85, saturation: isSplit ? 1.8 : 0.55)
                f.flash = 0.55
                f.glowOnPanel = true
                f.showHalo = true
                f.glowPoint = CGPoint(x: bounds.midX, y: bounds.minY + 10)
                f.glowBlob = 0.75
            }
            if name == "corners" { f.corners = .init(topLeft: 12, topRight: 31, bottomRight: 8, bottomLeft: 22) }
            let w = Int(f.pixels.width), h = Int(f.pixels.height)
            let ctx = try XCTUnwrap(
                CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: GlassRenderer.space,
                    bitmapInfo: GlassRenderer.format))
            for i in stride(from: 0, to: w, by: 16) {
                for j in stride(from: 0, to: h, by: 16) {
                    ctx.setFillColor(
                        red: CGFloat(i) / CGFloat(w), green: CGFloat(j) / CGFloat(h),
                        blue: (i + j) % 32 == 0 ? 1 : 0.15, alpha: 1)
                    ctx.fill(CGRect(x: i, y: j, width: 16, height: 16))
                }
            }
            let bg = try XCTUnwrap(renderer.texture(ctx))
            var u = f.uniforms(backdrop: nil)
            if name == "cohesion" {
                var n = f
                n.box.origin.x = 188
                n.material = .tinted(.orange)
                f.addNeighbors([(n, false)], to: &u)
            }
            let image = try XCTUnwrap(
                renderer.render(.surface, size: f.pixels, uniforms: u, textures: [bg, nil, bg, nil]))
            try export("surface-" + name, image, bg, u)
        }

        let size = CGSize(width: 260, height: 204), px = CGSize(width: 520, height: 408)
        let point = CGPoint(x: 103, y: 88), box = CGRect(x: 61, y: 70, width: 84, height: 36)
        let w = Int(px.width), h = Int(px.height)
        func texture(_ dark: Bool) throws -> MTLTexture {
            let ctx = try XCTUnwrap(
                CGContext(
                    data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
            for i in stride(from: 0, to: w, by: 33) {
                for j in stride(from: 0, to: h, by: 25) {
                    let x = Double(i) / Double(w), y = Double(j) / Double(h)
                    ctx.setFillColor(
                        red: dark ? 0.1 : x, green: dark ? 1 - x : y, blue: (i + j) % 3 == 0 ? 1 : 0.35, alpha: 1)
                    ctx.fill(CGRect(x: i, y: j, width: 33, height: 25))
                }
            }
            return try XCTUnwrap(renderer.texture(ctx))
        }
        let bg = try texture(false), next = try texture(true)
        let n = next.width * next.height * 4
        var second = Data(count: n)
        second.withUnsafeMutableBytes { b in
            next.getBytes(b.baseAddress!, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        }
        try second.write(to: dir.appendingPathComponent("revealed.bgra"))
        // Render independently through the native screen and particle API.
        // The browser rebuilds its own uniforms, timing, filters and dots for
        // each case using the corresponding model and WaveRenderer.
        let transitions = try exportWaveDriverCases(dir: dir, before: bg, after: next)
        for (name, image) in transitions {
            try export(name, image, bg, WaveUniforms())
        }
        for i in 0..<3 {
            let lens = GlassLensState.pressed(
                0.95, center: CGPoint(x: 130, y: 102),
                rest: CGSize(width: 110, height: 74), lens: CGSize(width: 195, height: 120))
            let u = lens.uniforms(
                pixels: px, unit: 1, scale: 2, dark: false, tokens: .light,
                fgUnderLens: Double(i) / 2, pointer: CGPoint(x: 76, y: 25))
            let image = try XCTUnwrap(renderer.render(.control, size: px, uniforms: u, textures: [bg, next]))
            try export("control-foreground-\(i)", image, bg, u, front: true)
        }
        for from in [SweepFrom.center, .bottom, .left] {
            for flight in [false, true] {
                var style = SweepWave.lab(from: from)
                style.gatherDots = 1
                style.rendering.round = from != .left
                style.rendering.gain = flight ? 0.63 : 1
                style.rendering.release = 0
                style.rendering.floor = flight ? 0.38 : 0
                style.particleCount = from == .bottom ? 490 : 112
                style.palette = from == .center ? .ocean : from == .left ? .sunset : .colorful
                let opts = SweepOptions(from: from, wave: style)
                let time = flight ? style.anticipation + 0.18 : style.anticipation * 0.58
                let wave = GlassWaveFrame(size: size, at: box, options: opts, time: time, source: box)
                let u = wave.uniforms(pixels: px, dark: false, texture: true, same: false)
                let dots = try XCTUnwrap(wave.dots(pixels: px))
                let image = try XCTUnwrap(
                    renderer.render(.wave, size: px, uniforms: u, textures: [bg, bg, bg, next, next, next], dots: dots))
                let state = flight ? "flight" : "gather"
                try export("wave-dots-\(from.rawValue)-\(state)", image, bg, u, dots: dots)
            }
        }
        struct Mix { var uMix: V4 }
        for (i, amount) in [0.0, 0.18, 0.5, 0.86, 1.0].enumerated() {
            let blend = Mix(uMix: vec(i == 3 ? 0.013 : 0, i == 3 ? -0.073 : 0, amount))
            let image = try XCTUnwrap(renderer.render(.mirror, size: px, uniforms: blend, textures: [bg, next]))
            try export("mirror-\(i)", image, bg, blend)
        }
        for from in SweepFrom.allCases {
            for i in 0...1 {
                let colors: [Color]? = i == 1 ? [.blue, .indigo, .mint, .yellow] : nil
                var opts = SweepOptions(from: from, colors: colors)
                opts.under = box
                let label = from.rawValue + "-\(i)"
                let wave = GlassWaveFrame(
                    size: size, at: box, options: opts, time: opts.wave.anticipation + (i == 0 ? 0.074 : 0.29),
                    focus: point)
                let u = wave.uniforms(pixels: px, dark: i == 1, texture: true, same: false)
                let image = try XCTUnwrap(
                    renderer.render(.wave, size: px, uniforms: u, textures: [bg, bg, bg, next, next, next]))
                try export("wave-" + label, image, bg, u)
                opts.look = .band
                opts.wake = i == 0 ? 0 : 112
                opts.dusk = 0.32
                let band = GlassBand(
                    size: size, scale: 2, point: point, options: opts, time: i == 0 ? 0.51 : 0.82, dark: i == 1)
                let light = try XCTUnwrap(renderer.render(.band, size: px, uniforms: band.uniforms, textures: []))
                try export("band-" + label, light, bg, band.uniforms)
            }
        }
        for i in 0...3 {
            var field = GlassField(size: size, scale: 2, point: point, keep: i > 1 ? box : nil)
            field.options.span = 272
            let u = field.uniforms(
                gather: i == 0 ? 0.4 : 1.33, haze: 0.76, progress: 0.11 * Double(i), ring: i == 0 ? 0 : 0.88)
            let img = try XCTUnwrap(renderer.render(.gather, size: px, uniforms: u, textures: [bg]))
            try export("gather-\(i)", img, bg, u)
        }
        for vertical in [false, true] {
            let column = vertical ? 204.0 : 260.0
            var u = BendUniforms()
            u.window = vec(column, vertical ? 260 : 204, 2, vertical ? 1 : 0)
            u.atlas = vec(px.width, px.height, 244, 188)
            u.optics = vec(36, 60, 11.43, 11.43)
            u.lens = vec(0.095, 5.086, 0.31, 1.255)
            u.count = vec(2, 3)
            for i in 0..<3 {
                let along = column / 2 + (Double(i) - 1) * column * 0.56
                u.box.set(i, vertical ? vec(130, along, 107, 50) : vec(along, 102, 67, 87))
                u.look.set(i, vec(i == 1 ? 1 : 0.65, Double(i)))
            }
            let img = try XCTUnwrap(renderer.render(.bend, size: px, uniforms: u, textures: [bg]))
            try export(vertical ? "bend-vertical" : "bend-horizontal", img, bg, u)
        }
    }
}

func save(_ image: CGImage, _ path: URL) throws {
    let dest = try XCTUnwrap(CGImageDestinationCreateWithURL(path as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(dest, image, nil)
    XCTAssertTrue(CGImageDestinationFinalize(dest))
}
