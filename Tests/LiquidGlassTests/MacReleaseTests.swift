#if os(macOS)
import AppKit
import SwiftUI
import XCTest
@testable import LiquidGlass

final class MacReleaseTests: XCTestCase {
    @MainActor private final class Stage {
        let window: NSWindow
        let bounds = CGRect(x: 0, y: 0, width: 680, height: 600)
        var serial = 0
        init<Content: View>(_ scene: Content) {
            _ = NSApplication.shared
            window = NSWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.acceptsMouseMovedEvents = true
            window.setFrameOrigin(.init(x: -4600, y: -4600))
            let host = NSHostingView(
                rootView: scene.frame(width: bounds.width, height: bounds.height)
                    .glassPresentationHost().glassTempo(.quick).glassReduceMotion())
            host.frame = bounds
            window.contentView = host
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
        }
        func close() {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        func send(_ type: NSEvent.EventType, x: Double = 340, y: Double = 300, wait: Int = 100) async throws {
            serial += 1
            let e = try XCTUnwrap(
                NSEvent.mouseEvent(
                    with: type, location: CGPoint(x: x, y: bounds.height - y), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: serial, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApplication.shared.sendEvent(e)
            try await Task.sleep(for: .milliseconds(wait))
        }
    }

    @MainActor func testDragOutsideAndReturnOpensOnlyOnInsideRelease() async throws {
        for dropdown in [false, true] {
            let controller = createMenuController()
            let items: [GlassMenuItem] = [.action("Archive") {}]
            let scene = Group {
                if dropdown {
                    GlassDropdownMenu("More", items: items, isPresented: controller.binding)
                } else {
                    GlassMenu("More", items: items, isPresented: controller.binding)
                }
            }
            let stage = Stage(scene)
            defer { stage.close() }
            try await Task.sleep(for: .milliseconds(300))
            for returns in [false, true] {
                try await stage.send(.mouseMoved)
                try await stage.send(.leftMouseDown, wait: 300)
                XCTAssertFalse(controller.isPresented)
                try await stage.send(.leftMouseDragged, y: 355)
                if returns { try await stage.send(.leftMouseDragged) }
                XCTAssertFalse(controller.isPresented)
                try await stage.send(.leftMouseUp, y: returns ? 300 : 355, wait: 260)
                XCTAssertEqual(controller.isPresented, returns)
            }
        }
    }

    @MainActor func testRetryAtBottomOfCapsuleOnAStackedToast() async throws {
        let center = GlassToastCenter(duration: 30)
        center.success(.init("Photos uploaded", description: "12 photos added to Summer trip"))
        var retries = 0
        center.error(
            .init(
                "Upload failed", description: "Check your connection and try again.",
                action: .init("Retry") { retries += 1 }))
        let stage = Stage(GlassToaster(toaster: center, gather: false, side: .bottom))
        defer { stage.close() }
        try await Task.sleep(for: .milliseconds(520))
        try await stage.send(.mouseMoved, x: 620, y: 541)
        try await stage.send(.leftMouseDown, x: 620, y: 541)
        try await stage.send(.leftMouseUp, x: 620, y: 541, wait: 320)
        XCTAssertEqual(retries, 1)
        XCTAssertEqual(center.toasts.map(\.title), ["Photos uploaded"])
    }
}
#endif
