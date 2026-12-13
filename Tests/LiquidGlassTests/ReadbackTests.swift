import SwiftUI
import QuartzCore
import XCTest
@testable import LiquidGlass

final class ReadbackTests: XCTestCase {
    @MainActor func testBackgroundPreparationAndReuse() async throws {
        XCTAssertTrue(GlassRendering.isMetalAvailable)
        async let full = GlassRendering.prepare()
        async let partial = GlassRendering.prepare([.surface, .wave])
        let prepared = await (full, partial)
        XCTAssertTrue(prepared.0)
        XCTAssertTrue(prepared.1)
        let renderer = try XCTUnwrap(GlassRenderer.shared)
        let before = try XCTUnwrap(renderer.pipeline(.wave))
        let again = await GlassRendering.prepare([.wave])
        XCTAssertTrue(again)
        XCTAssertTrue(before === renderer.pipeline(.wave))
    }

    @MainActor private func batch(count: Int, deferred: Bool) throws -> [CGImage] {
        let renderer = try XCTUnwrap(GlassRenderer.shared)
        var frames = [CGImage]()
        for i in 0..<count {
            let color = Color(hue: Double(i) / Double(count), saturation: 0.84, brightness: 0.94)
            let f = GlassFrame(
                box: CGRect(x: 0, y: 0, width: 144, height: 64),
                scale: 2, dark: false, surface: .white, material: .tinted(color))
            let image = try XCTUnwrap(
                renderer.render(
                    .surface, size: f.pixels, uniforms: f.uniforms(backdrop: nil),
                    textures: [nil, nil, nil, nil], deferReadback: deferred))
            frames.append(image)
        }
        return frames
    }

    private static func pixels(_ image: CGImage) throws -> Data {
        let data = try XCTUnwrap(image.dataProvider?.data)
        let p = try XCTUnwrap(CFDataGetBytePtr(data))
        var out = Data(capacity: image.width * image.height * 4)
        for y in 0..<image.height { out.append(p + y * image.bytesPerRow, count: image.width * 4) }
        return out
    }

    @MainActor func testConcurrentOutOfOrderReadsMatchSynchronousRendering() async throws {
        let count = 28
        let expected = try batch(count: count, deferred: false).map(Self.pixels)
        XCTAssertEqual(Set(expected).count, count)
        let images = try batch(count: count, deferred: true)
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<3 {
                for i in images.indices.reversed() {
                    group.addTask { try Self.pixels(images[i]) == expected[i] }
                }
            }
            for try await same in group { XCTAssertTrue(same) }
        }
        // Dropping unused images must also leave later draws intact.
        _ = try batch(count: 11, deferred: true)
        XCTAssertEqual(try batch(count: count, deferred: true).map(Self.pixels), expected)
    }

    @MainActor func testFrameSubmissionTiming() async throws {
        guard ProcessInfo.processInfo.environment["GLASS_TIMING"] == "1" else {
            throw XCTSkip("Set GLASS_TIMING=1 for the GPU submission benchmark")
        }
        let count = 16
        _ = try batch(count: 2, deferred: false)
        var submit = [[Double](), [Double]()], complete = submit
        for i in 0..<30 {
            for j in [i % 2, 1 - i % 2] {
                try autoreleasepool {
                    let start = CACurrentMediaTime()
                    let images = try batch(count: count, deferred: j == 1)
                    submit[j].append((CACurrentMediaTime() - start) * 1000)
                    // Consume the first and last image to include the entire
                    // queue in wall time, with the same CPU work in both paths.
                    let first = try Self.pixels(images[0]), last = try Self.pixels(images[count - 1])
                    complete[j].append((CACurrentMediaTime() - start) * 1000)
                    XCTAssertNotEqual(first, last)
                }
            }
        }
        func ms(_ values: [Double]) -> String {
            String(format: "%.3f", values.sorted()[values.count / 2])
        }
        for k in [0, 1] {
            print(
                "Metal batch of \(count) surfaces, deferred \(k==1), median submit \(ms(submit[k])) ms, complete \(ms(complete[k])) ms"
            )
        }
    }
}
