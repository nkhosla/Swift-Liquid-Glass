import XCTest
import SwiftUI
@testable import LiquidGlass

final class CursorTests: XCTestCase {
    #if os(macOS)
    @MainActor func testScopedWindowMovesRelightOnlyTheOwningScene() async throws {
        final class Store {
            var cursor: GlassCursor?
        }
        struct Probe: View {
            let record: Store
            @Environment(\.glassCursor) private var cursor
            var body: some View {
                Color.clear.onAppear { record.cursor = cursor }
            }
        }

        _ = NSApplication.shared
        let a = Store(), b = Store()
        let view = HStack(spacing: 0) {
            Probe(record: a).frame(width: 200, height: 100).glassPointerScope().glassPointerScope()
            Probe(record: b).frame(width: 200, height: 100).glassPointerScope()
        }.environment(\.scenePhase, .active)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 400, height: 100),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(150))
        let first = try XCTUnwrap(a.cursor), second = try XCTUnwrap(b.cursor)
        XCTAssertFalse(first === second)
        func move(_ x: Double) async throws {
            let event = try XCTUnwrap(
                NSEvent.mouseEvent(
                    with: .mouseMoved, location: .init(x: x, y: 65),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 0, pressure: 0))
            NSApplication.shared.sendEvent(event)
            try await Task.sleep(for: .milliseconds(120))
        }
        try await move(75)
        XCTAssertEqual(first.point, .init(x: 75, y: 35))
        XCTAssertGreaterThan(first.amount, 0)
        XCTAssertFalse(second.active)
        try await move(310)
        XCTAssertFalse(first.active)
        XCTAssertEqual(second.point, .init(x: 310, y: 35))
        XCTAssertGreaterThan(second.amount, 0)
    }
    #endif

    @MainActor func testOneCursorIlluminatesTwoDistantRimsWithoutPress() async throws {
        let cursor = GlassCursor()
        cursor.move(.init(x: 270, y: 100))
        XCTAssertTrue(cursor.step(1 / 60))
        XCTAssertEqual(cursor.amount, 0.1, accuracy: 1e-12)
        let frame = GlassFrame(box: .init(x: 0, y: 0, width: 100, height: 40), scale: 2, dark: false, surface: .white)
        let a = frame.lit(by: cursor, origin: .init(x: 20, y: 80), reduced: false)
        let b = frame.lit(by: cursor, origin: .init(x: 420, y: 80), reduced: false)
        let first = a.uniforms(backdrop: nil), second = b.uniforms(backdrop: nil)
        XCTAssertEqual(first.uLightDir.x, 1, accuracy: 1e-6)
        XCTAssertEqual(second.uLightDir.x, -1, accuracy: 1e-6)
        XCTAssertEqual(first.uLightMix.x, 0.1, accuracy: 1e-6)
        XCTAssertEqual(second.uLightMix.x, first.uLightMix.x)
        XCTAssertEqual(first.uLight.w, 0)
        XCTAssertEqual(second.uLight.w, 0)
        cursor.move(.init(x: 270, y: 100.1))
        XCTAssertEqual(a, frame.lit(by: cursor, origin: .init(x: 20, y: 80), reduced: false))
        cursor.move(.init(x: 270, y: 101))
        XCTAssertNotEqual(a, frame.lit(by: cursor, origin: .init(x: 20, y: 80), reduced: false))
    }

    @MainActor func testExitKeepsAimUntilTheLightHasFaded() async throws {
        let cursor = GlassCursor()
        cursor.move(.init(x: 100, y: 100))
        for _ in 0..<80 { cursor.step(1 / 60) }
        XCTAssertEqual(cursor.amount, 1)
        let aim = try XCTUnwrap(cursor.aim(at: .zero))
        XCTAssertEqual(aim.radians, Double.pi / 4, accuracy: 1e-12)
        cursor.move(nil)
        XCTAssertTrue(cursor.step(1 / 60))
        XCTAssertEqual(cursor.amount, 0.9, accuracy: 1e-12)
        XCTAssertEqual(cursor.aim(at: .zero)?.radians, aim.radians)
        for _ in 0..<80 { cursor.step(1 / 60) }
        XCTAssertNil(cursor.aim(at: .zero))
        XCTAssertFalse(cursor.step(1 / 60))
    }

    @MainActor func testControlAndSurfaceOptOutAndReducedMotion() async throws {
        let cursor = GlassCursor()
        cursor.move(.init(x: 120, y: 100))
        cursor.step(1 / 60)
        var frame = GlassFrame(box: .init(x: 0, y: 0, width: 100, height: 40), scale: 2, dark: false, surface: .white)
        frame.pointer = .init(x: 12, y: 2)
        XCTAssertEqual(frame.lit(by: cursor, reduced: true).uniforms(backdrop: nil).uLightMix.x, 0)
        frame.optics.cursorLight = false
        XCTAssertEqual(frame.lit(by: cursor, reduced: false).uniforms(backdrop: nil).uLightMix.x, 0)
        var control = ControlFrame(
            kind: .check(circle: false, swell: 1.2), unit: 0.25, scale: 2, dark: false, tokens: .light, position: 1,
            press: 0)
        control.cursorAim = cursor.aim(at: .init(x: 20, y: 100), control: true, reduced: true)
        XCTAssertEqual(control.uniforms.uLightMix.x, 1)
        XCTAssertEqual(control.uniforms.uLightDir.x, 1)
        cursor.move(nil)
        XCTAssertNil(cursor.aim(at: .zero, control: true, reduced: true))
    }
}
