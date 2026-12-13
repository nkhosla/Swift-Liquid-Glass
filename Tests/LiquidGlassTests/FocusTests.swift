#if os(macOS)
import AppKit
import SwiftUI
import XCTest
import LiquidGlass

@MainActor private final class GroupRecorder {
    var actions = [Int]()
    var focus: Int?
}

private struct KeyboardGroup: View {
    let disabled: Bool
    let keepsFocus: Bool
    let recorder: GroupRecorder
    @FocusState private var current: Int?
    var body: some View {
        // Explicit stops let this test use the same arrow path regardless of
        // the host Mac's Keyboard Navigation setting.
        GlassButtonGroup(loop: false) {
            Text("First").focusable().glassButtonGroupItem().focused($current, equals: 1)
            Button("Middle") { recorder.actions.append(2) }
                .focusable().glassButtonGroupItem()
                .keyboardShortcut("j")
                .glassDisabled(disabled, focusableWhenDisabled: keepsFocus)
                .focused($current, equals: 2)
            Text("Last").focusable().glassButtonGroupItem().focused($current, equals: 3)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(85))
            current = 1
        }
        .onChange(of: current, initial: true) { _, i in recorder.focus = i }
        .frame(width: 460, height: 300)
        .glassReduceMotion()
    }
}

final class FocusTests: XCTestCase {
    @MainActor func testDisabledGroupItem() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: -4400, y: -4400, width: 460, height: 300)
        let window = NSWindow(contentRect: rect, styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        let recorder = GroupRecorder()
        func group(_ disabled: Bool, _ keep: Bool = true) -> KeyboardGroup {
            KeyboardGroup(disabled: disabled, keepsFocus: keep, recorder: recorder)
        }
        let host = NSHostingView(rootView: group(true))
        window.contentView = host
        window.orderBack(nil)
        host.layoutSubtreeIfNeeded()
        func key(_ text: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) async throws {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                let event = try XCTUnwrap(
                    NSEvent.keyEvent(
                        with: type, location: .zero,
                        modifierFlags: code == 123 || code == 124 ? [.function, .numericPad] : flags,
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                        context: nil,
                        characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code))
                if type == .keyDown && window.performKeyEquivalent(with: event) { continue }
                window.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(135))
        }
        func click() async throws {
            for (number, type) in [NSEvent.EventType.leftMouseDown, .leftMouseUp].enumerated() {
                let event = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: .init(x: 230, y: 150),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber, context: nil, eventNumber: number + 1,
                        clickCount: 1, pressure: number == 0 ? 1 : 0))
                NSApplication.shared.sendEvent(event)
            }
            try await Task.sleep(for: .milliseconds(135))
        }
        try await Task.sleep(for: .milliseconds(320))
        XCTAssertEqual(recorder.focus, 1)
        try await key("\u{f703}", 124)
        XCTAssertEqual(recorder.focus, 2)
        try await key("j", 38, .command)
        try await key(" ", 49)
        XCTAssertEqual(recorder.actions, [])
        try await key("\u{f703}", 124)
        XCTAssertEqual(recorder.focus, 3)
        try await key("\u{f702}", 123)
        XCTAssertEqual(recorder.focus, 2)
        host.rootView = group(false)
        try await Task.sleep(for: .milliseconds(235))
        try await key("j", 38, .command)
        XCTAssertEqual(recorder.actions, [2])
        host.rootView = group(true)
        try await Task.sleep(for: .milliseconds(235))
        XCTAssertEqual(recorder.focus, 2)
        try await key("j", 38, .command)
        XCTAssertEqual(recorder.actions, [2])
        try await key("\u{f702}", 123)
        XCTAssertEqual(recorder.focus, 1)
        host.rootView = group(true, false)
        try await Task.sleep(for: .milliseconds(235))
        try await key("\u{f703}", 124)
        XCTAssertEqual(recorder.focus, 3)
        try await click()
        XCTAssertEqual(recorder.actions, [2])
        host.rootView = group(false)
        try await Task.sleep(for: .milliseconds(180))
        try await click()
        XCTAssertEqual(recorder.actions, [2, 2])
        host.rootView = group(true)
        try await Task.sleep(for: .milliseconds(180))
        try await click()
        XCTAssertEqual(recorder.actions, [2, 2])
    }
}
#endif
