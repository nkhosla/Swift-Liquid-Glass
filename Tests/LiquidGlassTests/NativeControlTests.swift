#if os(macOS)
import SwiftUI
import AppKit
import XCTest
import LiquidGlass

@MainActor private final class ControlReceiver: NSObject {
    var values: [Bool] = []
    var taps = 0
    @objc func changed(_ sender: NSControl) {
        if let bound = sender as? GlassNativeControl<Bool> { values.append(bound.value) }
        if sender is GlassNativeControl<Void> { taps += 1 }
    }
}

final class NativeControlTests: XCTestCase {
    @MainActor func testTargetActionAndLifetime() async throws {
        _ = NSApplication.shared
        let receiver = ControlReceiver()
        weak var released: GlassNativeControl<Bool>?
        do {
            let control = GlassNativeControl(value: false) { binding in
                GlassCheckbox(checked: binding, label: "Enabled")
            }
            released = control
            let rect = CGRect(x: 0, y: 0, width: 225, height: 72)
            let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.setFrameOrigin(.init(x: -4000, y: -4000))
            defer {
                window.orderOut(nil)
                window.contentView = nil
                window.close()
            }
            control.target = receiver
            control.action = #selector(ControlReceiver.changed(_:))
            control.frame = rect
            window.contentView = control
            window.orderBack(nil)
            control.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(220))
            XCTAssertGreaterThan(control.intrinsicContentSize.height, 10)
            var serial = 0
            func click() async throws {
                let point = CGPoint(x: control.bounds.midX, y: control.bounds.midY)

                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    serial += 1
                    let event = try XCTUnwrap(
                        NSEvent.mouseEvent(
                            with: type, location: control.convert(point, to: nil), modifierFlags: [],
                            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                            context: nil, eventNumber: serial, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
                    NSApplication.shared.sendEvent(event)
                    try await Task.sleep(for: .milliseconds(75))
                }
            }
            try await click()
            try await Task.sleep(for: .milliseconds(130))
            XCTAssertTrue(control.value)
            XCTAssertEqual(receiver.values, [true])
            control.value = false
            control.isEnabled = false
            try await Task.sleep(for: .milliseconds(130))
            try await click()
            try await Task.sleep(for: .milliseconds(130))
            XCTAssertFalse(control.value)
            XCTAssertEqual(receiver.values, [true])
            control.tempo = .quick
            control.tuning.glow.wide.amount = 2.5
            XCTAssertEqual(control.tuning.glow.wide.amount, 2.5)
        }
        for _ in 0..<15 where released != nil { try await Task.sleep(for: .milliseconds(40)) }
        XCTAssertNil(released)
    }

    @MainActor func testAppKitActivation() async throws {
        _ = NSApplication.shared
        let receiver = ControlReceiver()
        let button = GlassNativeControl { activate in
            GlassButton("Save", action: activate)
        }
        button.target = receiver
        button.action = #selector(ControlReceiver.changed(_:))
        button.performClick(nil)
        XCTAssertEqual(receiver.taps, 1)
        button.isEnabled = false
        button.performClick(nil)
        XCTAssertEqual(receiver.taps, 1)
    }
}
#endif
