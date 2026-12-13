import CoreGraphics
import Metal
import XCTest
@testable import LiquidGlass

// The browser receives case inputs only, never the Swift-computed front.
private struct DriverCase: Encodable {
    var type = "vertical"
    var progress = 0.18
    var blur = 18.0
    var alpha = false
    var rest = false
    var single = false
    var bare = false
    var patch = false
    var same = false
    var round = false
    var gain = 1.0
    var release = 0.0
    var floor: Double?
    var dots = false
    var lensOnly = false
    let w = 260.0, h = 204.0
    let source = ["x": 61, "y": 70, "w": 84, "h": 36]
    var from: SweepFrom { type == "center" ? .center : type == "horizontal" ? .left : .bottom }
}

@MainActor func exportWaveDriverCases(
    dir: URL, before: MTLTexture, after: MTLTexture
) throws -> [String: CGImage] {
    func image(_ source: MTLTexture) throws -> CGImage {
        let w = source.width, h = source.height
        let context = try XCTUnwrap(
            CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
        source.getBytes(
            try XCTUnwrap(context.data), bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return try XCTUnwrap(context.makeImage())
    }

    let a = try image(before), b = try image(after)
    let cases: [String: DriverCase] = [
        "rest": .init(rest: true),
        "two-screens": .init(progress: 0.16, round: true),
        "one-screen": .init(type: "horizontal", progress: 0.19, single: true, gain: 0.83),
        "center": .init(type: "center", progress: 0.101, dots: true),
        "same": .init(progress: 0.159, alpha: true, same: true, dots: true),
        "gather": .init(progress: 0.103, alpha: true, dots: true),
        "patch": .init(type: "horizontal", progress: 0.17, patch: true, same: true, round: true, lensOnly: true),
        "overlay": .init(progress: 0.204, alpha: true, release: 94, floor: 0.3, dots: true),
        "color": .init(type: "center", progress: 0.127, alpha: true, bare: true, dots: true),
        "wide-blur": .init(progress: 0.167, blur: 46, alpha: true, round: true, floor: 0.67, lensOnly: true),
        "near-only": .init(progress: 0.19, blur: 2, lensOnly: true),
        "release": .init(type: "center", progress: 0.325, alpha: true, round: true, release: 29),
    ]
    var metadata = [String: DriverCase](), output = [String: CGImage]()
    for (key, c) in cases {
        let name = "wave-driver-" + key
        metadata[name] = c
        let size = CGSize(width: c.w, height: c.h)
        let player = GlassWaveRenderer(
            size: size,
            options: .init(
                alpha: c.alpha, floor: c.floor, gain: c.gain, round: c.round, same: c.same, release: c.release))
        if !c.bare {
            XCTAssertTrue(player.setScreen(a, blur: 7))
            if !c.single { XCTAssertTrue(player.setScreen(b, for: .revealed, blur: 7)) }
        }
        XCTAssertTrue(player.setBlur(c.blur))
        if c.patch {
            let ctx = try XCTUnwrap(
                CGContext(
                    data: nil, width: 80, height: 61, bitsPerComponent: 8, bytesPerRow: 0,
                    space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
            ctx.setFillColor(red: 1, green: 0.2, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: 80, height: 61))
            XCTAssertTrue(player.patchScreen(.content, source: try XCTUnwrap(ctx.makeImage()), x: 170, y: 132))
            XCTAssertTrue(player.reblur(.content))
        }
        var style = SweepWave.lab(from: c.from)
        style.blur = c.blur
        if c.lensOnly {
            style.strength = 0
            style.rimStrength = 0
        }
        let box = CGRect(x: c.source["x"]!, y: c.source["y"]!, width: c.source["w"]!, height: c.source["h"]!)
        let front = GlassWaveFront(progress: c.progress, source: box, size: size, from: c.from, style: style)
        let dots = c.dots ? style.dots(at: front, source: box) : []
        let lumps = style.rimLumps(time: front.time, size: size)
        XCTAssertTrue(player.prime(front: front, style: style, lumps: lumps, dots: dots))
        XCTAssertNil(player.image)
        output[name] = try XCTUnwrap(player.render(front: c.rest ? nil : front, style: style, lumps: lumps, dots: dots))
        player.dispose()
    }
    try JSONEncoder().encode(metadata).write(to: dir.appendingPathComponent("waveDriver.json"))
    return output
}
