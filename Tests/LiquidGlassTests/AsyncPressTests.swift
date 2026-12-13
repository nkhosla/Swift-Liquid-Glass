import XCTest
import SwiftUI
@testable import LiquidGlass

final class AsyncPressTests: XCTestCase {
    private enum Failure: Error { case rejected }

    @MainActor private func waitFor(
        _ condition: () -> Bool,
        file: StaticString = #filePath, line: UInt = #line
    ) async throws {
        for _ in 0..<160 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition(), file: file, line: line)
    }

    @MainActor func testDuplicatePressFailureRetryAndStaleResults() async throws {
        let state = GlassButtonActivity()
        let button = UUID()
        var starts = 0, failures = 0, completions = 0
        var resume: CheckedContinuation<Void, Never>?
        func press(_ operation: @escaping @MainActor () async throws -> Void) {
            state.run(
                id: button, announcement: "",
                operation: {
                    starts += 1
                    try await operation()
                }, onError: { _ in failures += 1 }, success: { completions += 1 })
        }
        press { throw Failure.rejected }
        XCTAssertTrue(state.isPending)
        press {}
        try await waitFor { !state.isPending }
        XCTAssertNotNil(state.error)
        XCTAssertEqual(state.failedButton, button)
        XCTAssertEqual(starts, 1)
        XCTAssertEqual(failures, 1)
        XCTAssertEqual(completions, 0)
        press { await withCheckedContinuation { resume = $0 } }
        XCTAssertNil(state.error)
        try await waitFor { resume != nil }
        state.cancel()
        XCTAssertFalse(state.isPending)
        press {}
        resume?.resume()
        try await waitFor { !state.isPending }
        try await Task.sleep(for: .milliseconds(15))
        XCTAssertEqual(completions, 1)
        XCTAssertEqual(starts, 3)
        XCTAssertEqual(failures, 1)
    }

    @MainActor func testNamedDialogResponsesReplacementAndCancellation() async throws {
        let dialog = createDialogController()
        let first = Task { await dialog.open(payload: "One") }
        try await waitFor { dialog.isPresented }
        let second = Task { await dialog.open(payload: "Two") }
        let replaced = await first.value
        XCTAssertEqual(replaced.reason, .replaced)
        XCTAssertEqual(dialog.payload as? String, "Two")
        dialog.close(value: "send")
        let sent = await second.value
        XCTAssertEqual(sent, .init(value: "send", reason: .imperative))
        XCTAssertEqual(dialog.lastResult, sent)
        let third = Task { await dialog.confirm() }
        try await waitFor { dialog.isPresented }
        dialog.close(value: "confirm")
        let confirmed = await third.value
        XCTAssertTrue(confirmed)
        let fourth = Task { await dialog.open() }
        try await waitFor { dialog.isPresented }
        fourth.cancel()
        let cancelled = await fourth.value
        XCTAssertEqual(cancelled.reason, .cancelled)
        XCTAssertFalse(dialog.isPresented)
    }

    #if os(macOS)
    @MainActor func testNativeButtonAndDialogActionKeyboardFlow() async throws {
        _ = NSApplication.shared
        final class Store {
            var tries = 0
            var valid = false
            var errors = 0
            var attempts = [GlassDismissReason]()
            var results = [GlassDialogResult]()
            var work = 0
        }
        let state = Store()
        let busy = GlassButtonActivity()
        let dialog = createDialogController()
        let scene = VStack {
            GlassButton(
                "Refresh", activity: busy,
                asyncAction: {
                    state.work += 1
                    try await Task.sleep(for: .milliseconds(170))
                }
            ).keyboardShortcut("r")
            GlassDialog(controller: dialog) {
                GlassButton("Show") { dialog.present() }
            } content: {
                GlassDialogTitle("Publish draft?")
                GlassDialogFooter {
                    GlassDialogClose("Cancel").keyboardShortcut("k")
                    GlassDialogClose(
                        "Publish", variant: .solid, result: true, value: "publish",
                        validate: { state.valid }, onError: { _ in state.errors += 1 },
                        asyncAction: {
                            state.tries += 1
                            try await Task.sleep(for: .milliseconds(240))
                            if state.tries == 1 { throw Failure.rejected }
                        }
                    ).keyboardShortcut("p")
                }
            }
            .glassPresentationOptions(.init(initialFocus: false, onDismissAttempt: { state.attempts.append($0) }))
            .glassDialogOptions(.init(pendingAnnouncement: "", onResult: { state.results.append($0) }))
        }.frame(width: 520, height: 420).glassPresentationHost().glassReduceMotion()
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 520, height: 420),
            styleMask: .titled, backing: .buffered, defer: false)
        let host = NSHostingView(rootView: AnyView(scene))
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        @discardableResult func press(_ key: String, _ code: UInt16) throws -> Bool {
            let event = try XCTUnwrap(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: code == 53 ? [] : .command,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code))
            return window.performKeyEquivalent(with: event)
        }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(try press("r", 15))
        try press("r", 15)
        XCTAssertTrue(busy.isPending)
        try await waitFor { !busy.isPending }
        XCTAssertEqual(state.work, 1)
        let answer = Task { await dialog.open(payload: "Draft") }
        try await waitFor { dialog.isPresented }
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertTrue(try press("p", 35))
        XCTAssertFalse(dialog.isPending)
        XCTAssertEqual(state.tries, 0)
        XCTAssertTrue(dialog.isPresented)
        state.valid = true
        XCTAssertTrue(try press("p", 35))
        XCTAssertTrue(dialog.isPending)
        try press("p", 35)
        try press("k", 40)
        XCTAssertTrue(try press("\u{1b}", 53))
        XCTAssertEqual(state.attempts, [.escape])
        XCTAssertTrue(dialog.isPresented)
        try await waitFor { !dialog.isPending }
        XCTAssertEqual(state.tries, 1)
        XCTAssertEqual(state.errors, 1)
        XCTAssertNotNil(dialog.error)
        XCTAssertTrue(state.results.isEmpty)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertTrue(try press("p", 35))
        try await waitFor { !dialog.isPresented }
        if dialog.isPresented { dialog.close() }
        let result = await answer.value
        XCTAssertEqual(result, .init(accepted: true, value: "publish", reason: .action))
        XCTAssertEqual(state.results, [result])
        XCTAssertEqual(state.tries, 2)
        XCTAssertNil(dialog.error)
        try await Task.sleep(for: .milliseconds(220))
        let last = Task { await dialog.open() }
        try await waitFor { dialog.isPresented }
        try await Task.sleep(for: .milliseconds(250))
        host.rootView = AnyView(EmptyView())
        try await waitFor { !dialog.isPresented }
        if dialog.isPresented { dialog.close() }
        let unmounted = await last.value
        XCTAssertEqual(unmounted.reason, .unmount)
    }
    #endif
}
