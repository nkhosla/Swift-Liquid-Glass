import SwiftUI
import XCTest
import LiquidGlass

final class InputTests: XCTestCase {
    func testRules() {
        var rules = GlassInputRules(required: true, format: .email)
        XCTAssertEqual(rules.issue(for: ""), .valueMissing)
        for bad in ["hello", "@", "a@", "a@@b.com", "a@-x.com", "a@x-.com", "a@x..com", "a b@example.com"] {
            XCTAssertEqual(rules.issue(for: bad), .typeMismatch, bad)
        }
        XCTAssertNil(rules.issue(for: "one.two+three@example.co.uk"))
        rules = GlassInputRules(format: .url)
        XCTAssertNil(rules.issue(for: "https://example.com/a?b=1"))
        XCTAssertEqual(rules.issue(for: "not a URL"), .typeMismatch)
        rules = GlassInputRules(minLength: 3, maxLength: 6, pattern: "[A-Z]+")
        XCTAssertNil(rules.issue(for: ""))
        XCTAssertEqual(rules.issue(for: "AB"), .tooShort)
        XCTAssertEqual(rules.issue(for: "ABCDEFG"), .tooLong)
        XCTAssertEqual(rules.issue(for: "aBCD"), .patternMismatch)
        XCTAssertNil(rules.issue(for: "ABCD"))
        rules.validate = { $0 == "ABC" ? "Taken" : nil }
        XCTAssertEqual(rules.issue(for: "ABC"), .custom("Taken"))
    }

    @MainActor func testCancellableInputReasonsAndRepeatedValidation() async {
        let model = GlassInputController("First", rules: .init(required: true))
        var reasons = [GlassInputChangeReason]()
        model.onValueChange = { next, details in
            XCTAssertEqual(details.previousValue, model.getValue())
            if next == "cancel" || details.reason == .clearPress { details.cancel() }
            reasons.append(details.reason)
        }
        model.binding.wrappedValue = "cancel"
        XCTAssertEqual(model.value, "First")
        XCTAssertFalse(model.setValue("", reason: .clearPress))
        XCTAssertEqual(model.value, "First")
        XCTAssertTrue(model.clear())
        XCTAssertFalse(model.filled)
        XCTAssertFalse(model.validate())
        XCTAssertFalse(model.validate())
        XCTAssertEqual(model.attempt, 2)
        XCTAssertEqual(model.issue, .valueMissing)
        XCTAssertTrue(model.reset())
        XCTAssertEqual(model.value, "First")
        XCTAssertEqual(reasons, [.inputChange, .clearPress, .imperative, .reset])
        XCTAssertFalse(model.isInvalid)
        XCTAssertTrue(model.validate())
        XCTAssertFalse(model.setValue("First"))
        model.onValueChange = nil
    }

    #if os(macOS)
    @MainActor func testMountedControllerWritesOwnerAndDetaches() async throws {
        _ = NSApplication.shared
        let controller = createInputController("seed")
        final class Holder {
            var text = "current"
            var reasons = [GlassInputChangeReason]()
            var error = false
        }
        let owner = Holder()
        let binding = Binding(get: { owner.text }, set: { owner.text = $0 })
        let field = VStack(spacing: 0) {
            GlassInput(
                "Code", text: binding, defaultValue: "reset", controller: controller, rules: .init(required: true),
                onValueChange: { next, change in
                    owner.reasons.append(change.reason)
                    if next.contains("!") { change.cancel() }
                })
            GlassInputError(
                "Empty", controller: controller, match: .valueMissing, hideAfter: nil,
                onShownChange: { owner.error = $0 })
        }.frame(width: 300, height: 160).glassReduceMotion()
        let host = NSHostingView(rootView: field)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 300, height: 160), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(190))
        XCTAssertEqual(controller.getValue(), "current")
        XCTAssertFalse(controller.setValue("cancel!"))
        XCTAssertEqual(owner.text, "current")
        XCTAssertTrue(controller.clear())
        XCTAssertFalse(controller.validate())
        XCTAssertEqual(owner.text, "")
        try await Task.sleep(for: .milliseconds(200))
        XCTAssertTrue(owner.error)
        XCTAssertTrue(controller.reset())
        XCTAssertEqual(owner.text, "reset")
        XCTAssertEqual(owner.reasons, [.imperative, .imperative, .reset])
        try await Task.sleep(for: .milliseconds(130))
        XCTAssertFalse(owner.error)
        window.contentView = nil
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertTrue(controller.setValue("local"))
        XCTAssertEqual(owner.text, "reset")
        XCTAssertEqual(owner.reasons.count, 3)
    }
    #endif
}
