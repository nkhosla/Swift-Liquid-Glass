import SwiftUI
import XCTest
@testable import LiquidGlass

final class BadgeTests: XCTestCase {
    func testFlowPausesAndResumesWithoutResettingPhase() {
        var flow = GlassBadgeFlow()
        let motion = GlassBadgeMotion()
        XCTAssertTrue(flow.step(1 / 60, motion: motion, hovered: true, visible: true, reduced: false))
        XCTAssertEqual(flow.rate, 1 + 2.5 * 1.6 / 60, accuracy: 1e-12)
        let afterHover = flow
        XCTAssertFalse(flow.step(1, motion: motion, hovered: false, visible: false, reduced: false))
        XCTAssertFalse(flow.step(1, motion: motion, hovered: false, visible: true, reduced: true))
        XCTAssertEqual(flow, afterHover)
        XCTAssertTrue(flow.step(1 / 60, motion: motion, hovered: false, visible: true, reduced: false))
        XCTAssertLessThan(flow.rate, afterHover.rate)
        XCTAssertGreaterThan(flow.offset, afterHover.offset)
    }

    func testReversedMarqueeKeepsPartialLoopsAndCustomBoost() {
        var flow = GlassBadgeFlow()
        var motion = GlassBadgeMotion()
        motion.speed = -0.75
        motion.hoverSpeed = 3
        motion.hoverAcceleration = 60
        for _ in 0..<60 { flow.step(1 / 60, motion: motion, hovered: true, visible: true, reduced: false) }
        XCTAssertEqual(flow.rate, 3)
        XCTAssertEqual(flow.offset, -2.25, accuracy: 1e-12)
        XCTAssertEqual(flow.phase, -0.25, accuracy: 1e-12)
    }

    @MainActor func testFlatBadgeRetainsMarqueeAndStopsForReducedMotion() throws {
        func pixels(_ phase: Double, still: Bool) throws -> Data {
            let badge = FlatBadgeLabel(
                text: "New", font: .system(size: 12, weight: .semibold), fontSize: 12,
                ink: .white, dotColor: .orange, phase: phase, motion: .init(), still: still
            )
            .frame(width: 78, height: 22).background(.blue)
            let renderer = ImageRenderer(content: badge)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.cgImage)
            return try XCTUnwrap(image.dataProvider?.data) as Data
        }
        XCTAssertNotEqual(try pixels(0, still: false), try pixels(-0.33, still: false))
        XCTAssertEqual(try pixels(0, still: true), try pixels(0.75, still: true))
    }

    #if os(macOS)
    @MainActor func testMountedBadgeScrollsOnlyInAnActiveScene() async throws {
        _ = NSApplication.shared
        guard GlassRenderer.shared != nil else { throw XCTSkip("The glass marquee needs a Metal device.") }
        let rect = CGRect(x: 0, y: 0, width: 140, height: 60)
        func badge(_ phase: ScenePhase, reduced: Bool = false) -> some View {
            GlassBadge("New", speed: 0.8, width: 84, height: 26)
                .frame(width: rect.width, height: rect.height)
                .environment(\.scenePhase, phase)
                .glassReduceMotion(reduced)
                .background(.white)
        }
        let host = NSHostingView(rootView: badge(.background))
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(CGPoint(x: -4000, y: -4000))
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        func frame() throws -> Data {
            host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
            host.cacheDisplay(in: rect, to: bitmap)
            return try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        }
        try await Task.sleep(for: .milliseconds(165))
        let paused = try frame()
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(try frame(), paused)
        host.rootView = badge(.active)
        try await Task.sleep(for: .milliseconds(180))
        let moving = try frame()
        try await Task.sleep(for: .milliseconds(240))
        XCTAssertNotEqual(try frame(), moving)
        host.rootView = badge(.active, reduced: true)
        try await Task.sleep(for: .milliseconds(150))
        let centered = try frame()
        try await Task.sleep(for: .milliseconds(185))
        XCTAssertEqual(try frame(), centered)
    }
    #endif
}
