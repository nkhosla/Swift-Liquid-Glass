import SwiftUI
import XCTest
@testable import LiquidGlass

final class MenuInteractionTests: XCTestCase {
    func testTouchAndKeyboardTargets() {
        let enabled = [1, 3, 4]
        XCTAssertNil(MenuEntry.touch.index(in: enabled, selected: 3, select: true))
        XCTAssertEqual(MenuEntry.touch.index(in: enabled, selected: 3, select: true, highlightTouch: true), 3)
        XCTAssertEqual(MenuEntry.automatic.index(in: enabled, selected: 3, select: true), 3)
        XCTAssertEqual(MenuEntry.automatic.index(in: enabled, selected: 2, select: true), 1)
        XCTAssertNil(MenuEntry.automatic.index(in: enabled, selected: nil, select: false))
        XCTAssertEqual(MenuEntry.first.index(in: enabled, selected: 3, select: true), 1)
        XCTAssertEqual(MenuEntry.last.index(in: enabled, selected: 3, select: false), 4)
    }

    func testTypeaheadSkipsDisabledAndCycles() {
        let labels = ["Éclair", "Espresso", "English tea", "Green tea", "Gooseberry"]
        let enabled = [0, 2, 3, 4]
        var match = MenuTypeahead()
        func key(_ text: String, _ item: Int?, _ time: Double) -> Int? {
            match.find(text, labels: labels, enabled: enabled, current: item, now: time)
        }
        XCTAssertEqual(key("E", nil, 0), 0)
        XCTAssertEqual(key("e", 0, 0.1), 2)
        XCTAssertEqual(key("é", 2, 0.2), 0)
        XCTAssertEqual(key("g", 0, 1), 3)
        XCTAssertEqual(key("o", 3, 1.1), 4)
        XCTAssertNil(key(" ", nil, 3))
        XCTAssertEqual(key("e", 0, 4), 2)
        XCTAssertEqual(key("n", 2, 4.1), 2)
        XCTAssertNil(key("s", 2, 4.2))
        match.reset()
        XCTAssertEqual(key("e", 2, 4.3), 0)
    }

    #if os(macOS)
    @MainActor func testMouseReleaseGateAndOptInDrag() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 460, height: 440)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.acceptsMouseMovedEvents = true
        window.setFrameOrigin(.init(x: -4500, y: -4500))
        defer {
            window.orderOut(nil)
            window.contentView = nil
        }
        var number = 0
        func send(_ type: NSEvent.EventType, y: Double) throws {
            number += 1
            let event = try XCTUnwrap(
                NSEvent.mouseEvent(
                    with: type, location: .init(x: 230, y: 440 - y), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: number, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            NSApplication.shared.sendEvent(event)
        }
        for pressDrag in [false, true] {
            let controller = createMenuController()
            var changes = [String]()
            let scene = GlassSelect(
                "", options: [.init("slow", "Standard"), .init("fast", "Express")],
                isPresented: controller.binding, onValueChange: { if let new = $0 { changes.append(new) } }
            )
            .glassMenuOptions(.init(pressDrag: pressDrag))
            .frame(width: rect.width, height: rect.height)
            .glassPresentationHost()
            .glassTempo(.quick)
            let host = NSHostingView(rootView: scene)
            host.frame = rect
            window.contentView = host
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(250))
            try send(.mouseMoved, y: 220)
            try send(.leftMouseDown, y: 220)
            try await Task.sleep(for: .milliseconds(640))
            XCTAssertEqual(controller.isPresented, pressDrag)
            try send(.leftMouseDragged, y: 322)
            try await Task.sleep(for: .milliseconds(110))
            try send(.leftMouseUp, y: 322)
            try await Task.sleep(for: .milliseconds(360))
            XCTAssertFalse(controller.isPresented)
            XCTAssertEqual(changes, pressDrag ? ["fast"] : [])
            window.contentView = nil
        }
    }

    @MainActor func testHeldPressTargetsFrontmostPanelAndCancelsOutside() async {
        let tracker = MenuInteraction()
        let menu = UUID(), child = UUID()
        let anchor = CGRect(x: 8, y: 6, width: 80, height: 32)
        let point = CGPoint(x: 20, y: 14)
        let row = CGPoint(x: 68, y: 80)
        tracker.locate(menu, at: CGRect(x: 0, y: 40, width: 140, height: 190))
        tracker.locate(child, at: CGRect(x: 55, y: 65, width: 160, height: 84))
        func close(_ target: CGPoint, _ duration: Double, select: Bool = false) -> Bool {
            tracker.begin()
            return tracker.end(at: target, start: point, anchor: anchor, held: duration, select: select)
        }
        XCTAssertFalse(close(row, 0.15))
        XCTAssertNil(tracker.released)
        XCTAssertFalse(close(row, 0.15, select: true))
        XCTAssertEqual(tracker.released?.menu, child)
        tracker.locate(child, at: nil)
        XCTAssertFalse(close(row, 0.25))
        XCTAssertEqual(tracker.released?.menu, menu)
        XCTAssertFalse(close(point, 1))
        XCTAssertNil(tracker.released)
        XCTAssertTrue(close(CGPoint(x: 300, y: 450), 1))
        XCTAssertFalse(close(CGPoint(x: 300, y: 450), 1, select: true))
        XCTAssertNil(tracker.released)
    }
    #endif
}
