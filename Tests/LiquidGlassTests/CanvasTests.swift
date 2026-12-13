import SwiftUI
import XCTest
@testable import LiquidGlass

final class CanvasTests: XCTestCase {
    func testControlLensMorphAndOpticsScaling() {
        let full = GlassControlOptics()
        let half = full.scaled(by: 0.5)
        XCTAssertEqual(half.refraction, 18.5)
        XCTAssertEqual(half.bevelWidth, 31)
        XCTAssertEqual(half.restRefraction, 3)
        XCTAssertEqual(half.shadowSoftness, 17)
        XCTAssertEqual(half.shadowOffset, 11)
        XCTAssertEqual(half.rimIntensity, full.rimIntensity)
        XCTAssertEqual(half.blurEdge, full.blurEdge)
        func lens(_ press: Double) -> GlassLensState {
            .pressed(
                press, center: CGPoint(x: 130, y: 76), rest: .init(width: 132, height: 68),
                lens: .init(width: 245, height: 120))
        }
        let rest = lens(0), fullPress = lens(1)
        XCTAssertEqual(rest.hx, 66)
        XCTAssertEqual(rest.hy, 34)
        XCTAssertEqual(rest.frost, 1)
        XCTAssertEqual(rest.shadowOpacity, 0)
        XCTAssertEqual(rest.refract, 0.36, accuracy: 1e-10)
        XCTAssertEqual(fullPress.frost, 0)
        XCTAssertEqual(fullPress.radius, 59)
        XCTAssertEqual(fullPress.blurCenter, 0.35)
        XCTAssertEqual(fullPress.rim, 0.55)
        XCTAssertEqual(fullPress.shadowOffset, 22)
        XCTAssertEqual(lens(2), lens(1.15))
        XCTAssertEqual(lens(-4), lens(-0.12))
        XCTAssertEqual(lens(0.5).blurCenter, 2.175, accuracy: 0.000001)
    }

    @MainActor func testForegroundCanHideInsideLensAndReturnAtRest() async throws {
        let handle = GlassCanvasController()
        let rect = CGRect(x: 0, y: 0, width: 180, height: 100)
        var lens = GlassLensState(center: .init(x: 90, y: 50), size: .init(width: 90, height: 62))
        var paintFront = true
        var spec = GlassCanvasSpec(width: 180, height: 100, fgUnderLens: 1, cursorLight: true) {
            back, front, tokens, theme in
            XCTAssertEqual(theme, .dark)
            XCTAssertEqual(tokens.surface, .purple)
            back.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            back.fill(rect)
            guard paintFront else { return lens }
            front.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            front.fill(rect)
            front.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
            front.fill(.init(x: 0, y: 0, width: 30, height: 20))
            return lens
        }
        func image() throws -> CGImage {
            try XCTUnwrap(handle.render(spec, theme: .dark, surface: .purple, pointer: .zero))
        }
        func pixel(_ frame: CGImage, _ x: Int, _ y: Int) throws -> [UInt8] {
            let bytes = try XCTUnwrap(frame.dataProvider?.data)
            let p = try XCTUnwrap(CFDataGetBytePtr(bytes)) + y * frame.bytesPerRow + x * 4
            return [p[2], p[1], p[0]]
        }
        // The rim and the studio reflection shade even a solid background.
        // Compare with the lens alone to isolate foreground coverage.
        paintFront = false
        let control = try image()
        paintFront = true
        let clear = try image()
        XCTAssertEqual(clear.width, 360)
        XCTAssertEqual(clear.height, 200)
        XCTAssertEqual(try pixel(clear, 10, 6), [0, 255, 0])
        XCTAssertEqual(try pixel(clear, 8, 120), [255, 0, 0])
        XCTAssertEqual(try pixel(clear, 180, 100), try pixel(control, 180, 100))
        XCTAssertLessThan(try pixel(clear, 180, 100)[0], 10)
        spec.fgUnderLens = 0
        XCTAssertEqual(try pixel(image(), 180, 100), [255, 0, 0])
        spec.fgUnderLens = 1
        lens.frost = 1
        XCTAssertEqual(try pixel(image(), 180, 100), [255, 0, 0])
        lens.frost = 0
        lens.visible = false
        XCTAssertEqual(try pixel(image(), 180, 100), [255, 0, 0])
        XCTAssertEqual(handle.stats().renders, 5)
        XCTAssertGreaterThan(handle.stats().ms, 0)
        // A caller can keep an older frame even as new frames reuse the render target.
        XCTAssertEqual(try pixel(clear, 180, 100), try pixel(control, 180, 100))
        handle.resetStats()
        XCTAssertEqual(handle.stats(), .init())
        spec.unit = 0
        XCTAssertNil(handle.render(spec))
        spec.unit = 1
        spec.width = .infinity
        XCTAssertNil(handle.render(spec))
        spec.width = 180
        handle.dispose()
        handle.invalidate()
        XCTAssertNil(handle.render(spec))
    }

    #if os(macOS)
    @MainActor func testMountedDrawingParksAndResumesOnInvalidation() async throws {
        _ = NSApplication.shared
        let handle = GlassCanvasController()
        final class State { var steps = 0, draws = 0 }
        let log = State()
        let spec = GlassCanvasSpec(
            width: 180, height: 100, unit: 0.5,
            step: { dt, still in
                XCTAssertTrue(still)
                XCTAssertGreaterThan(dt, 0)
                log.steps += 1
                return log.steps < 4
            }
        ) { back, front, _, _ in
            log.draws += 1
            back.setFillColor(gray: 0.5, alpha: 1)
            back.fill(CGRect(x: 30, y: 40, width: 120, height: 20))
            return .init(center: .init(x: 180, y: 100), size: .init(width: 140, height: 88))
        }
        let scene = GlassCanvas(spec, controller: handle).environment(\.scenePhase, .active).glassReduceMotion()
        let host = NSHostingView(rootView: scene)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 180, height: 100), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        for _ in 0..<100 where log.steps < 4 { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(log.steps, 4)
        try await Task.sleep(for: .milliseconds(90))
        let stopped = log.draws
        XCTAssertGreaterThan(stopped, 1)
        XCTAssertGreaterThan(handle.stats().renders, 1)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(stopped, log.draws)
        handle.invalidate()
        for _ in 0..<100 where log.steps == 4 { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(log.steps, 5)
        XCTAssertGreaterThan(log.draws, stopped)
        handle.dispose()
        try await Task.sleep(for: .milliseconds(100))
        let final = handle.stats()
        handle.invalidate()
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(final, handle.stats())
        XCTAssertEqual(log.steps, 5)
    }
    #endif
}
