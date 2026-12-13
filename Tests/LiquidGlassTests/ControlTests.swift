import SwiftUI
import XCTest
@testable import LiquidGlass

final class ControlTests: XCTestCase {

    #if os(macOS)
    @MainActor func testUnboundControlsKeepTheirOwnStateAndSubmitValues() async throws {
        _ = NSApplication.shared
        final class Record {
            var fields = GlassFormValues()
            var toggles = [Bool](), checks = [Bool](), levels = [Double](), editing = [Bool]()
        }
        let log = Record()
        let fields = Binding(get: { log.fields }, set: { log.fields = $0 })
        let content = VStack(spacing: 0) {
            GlassSwitch(label: "", name: "toggle", onChange: { log.toggles.append($0) })
                .frame(width: 300, height: 72)
            GlassCheckbox(label: "", name: "check", onChange: { log.checks.append($0) })
                .frame(width: 300, height: 72)
            GlassRangeSlider(
                label: "", name: "level", showValue: false,
                onChange: { log.levels.append($0) }, onEditingChanged: { log.editing.append($0) }
            )
            .frame(width: 300, height: 72)
        }.glassFormValues(fields)
        let host = NSHostingView(rootView: content)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 300, height: 216), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertNil(log.fields["toggle"])
        XCTAssertEqual(log.fields["check"], "on")
        XCTAssertEqual(log.fields["level"], "50")
        var serial = 0
        func click(_ x: Double, _ y: Double) async throws {
            for type: NSEvent.EventType in [.leftMouseDown, .leftMouseUp] {
                serial += 1
                let e = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: .init(x: x, y: 216 - y),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber,
                        context: nil, eventNumber: serial, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                NSApplication.shared.sendEvent(e)
                try await Task.sleep(for: .milliseconds(70))
            }
        }
        try await click(150, 36)
        try await click(150, 108)
        try await click(240, 180)
        XCTAssertEqual(log.toggles, [true])
        XCTAssertEqual(log.checks, [false])
        XCTAssertEqual(log.fields["toggle"], "on")
        XCTAssertNil(log.fields["check"])
        XCTAssertEqual(log.levels.last, 80)
        XCTAssertEqual(log.fields["level"], "80")
        XCTAssertEqual(log.editing, [true, false])
        try await click(150, 36)
        try await click(150, 108)
        XCTAssertEqual(log.toggles, [true, false])
        XCTAssertEqual(log.checks, [false, true])
    }
    #endif
    func testSwitchTapDragReversalFlickAndPause() {
        var move = SwitchDrag(checked: false, location: .init(x: 4, y: 12), time: 0)
        move.move(x: 6, time: 0.08, travel: 26)
        XCTAssertTrue(move.final(x: 6, time: 0.09, current: false))
        move.move(x: 14, time: 0.1, travel: 26)
        XCTAssertTrue(move.moved)
        XCTAssertLessThan(move.position, 0.5)
        XCTAssertTrue(move.final(x: 14, time: 0.12, current: false))
        XCTAssertFalse(move.final(x: 14, time: 0.4, current: false))
        move.move(x: 29, time: 0.48, travel: 26)
        move.move(x: 24, time: 0.5, travel: 26)
        XCTAssertGreaterThan(move.position, 0.5)
        XCTAssertFalse(move.final(x: 22, time: 0.52, current: false))
        XCTAssertTrue(move.final(x: 22, time: 0.7, current: false))
        move.move(x: 4, time: 0.75, travel: 26)
        XCTAssertFalse(move.final(x: 4, time: 0.77, current: false), "A drag out and back is not a tap")
    }

    @MainActor func testSliderStepOriginAndHalfSteps() async {
        XCTAssertEqual(RangeSlider.quantized(16, range: 3...25, step: 5), 15)
        XCTAssertEqual(RangeSlider.quantized(16, range: 3...25, step: 5, origin: .minimum), 18)
        XCTAssertEqual(RangeSlider.quantized(-2.5, range: -10...10, step: 5), 0)
        XCTAssertEqual(RangeSlider.quantized(2.5, range: -10...10, step: 5), 5)
        XCTAssertEqual(RangeSlider.quantized(11.75, range: 3...25, step: 0), 11.75)
        XCTAssertEqual(RangeSlider.quantized(1, range: 3...25, step: 5), 3)
        XCTAssertEqual(RangeSlider.quantized(33, range: 3...25, step: 5), 25)
    }
    func testSliderTapPanAndVerticalCancellation() {
        var fromThumb = SliderDrag(before: 50, fraction: 0.5, x: 102, width: 200, unit: 0.375)
        XCTAssertNil(fromThumb.change(translation: .zero, width: 200))
        XCTAssertEqual(fromThumb.change(translation: .init(width: 60, height: 0), width: 200), 0.8)
        XCTAssertEqual(fromThumb.change(translation: .init(width: 250, height: 45), width: 200), 1)
        var tap = SliderDrag(before: 20, fraction: 0.2, x: 140, width: 200, unit: 0.375)
        XCTAssertEqual(tap.change(translation: .zero, width: 200), 0.7)
        XCTAssertNil(tap.change(translation: .init(width: 1, height: 16), width: 200))
        XCTAssertTrue(tap.vertical)
        XCTAssertFalse(tap.moved)
        XCTAssertEqual(tap.before, 20)
        XCTAssertNil(tap.change(translation: .init(width: 30, height: 50), width: 200))
    }
    @MainActor func testBoundValuePropagatesChangesAndReadsOwner() async {
        var value = 8
        let owner = Binding(get: { value }, set: { value = $0 })
        var observed = [Int]()
        let control = ControlValue(owner, initial: 4, onChange: { observed.append($0) })
        XCTAssertEqual(control.wrappedValue, 8)
        control.wrappedValue = 11
        XCTAssertEqual(value, 11)
        value = 12
        XCTAssertEqual(control.projectedValue.wrappedValue, 12)
        XCTAssertEqual(observed, [11])
    }
}
