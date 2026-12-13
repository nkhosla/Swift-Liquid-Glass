import XCTest
import SwiftUI
@testable import LiquidGlass

private enum ExampleFailure: Error { case failed }

@MainActor private final class Gate {
    private var continuation: CheckedContinuation<Void, Never>?
    var waiting: Bool { continuation != nil }
    func hold() async { await withCheckedContinuation { continuation = $0 } }
    func finish() {
        let resume = continuation
        continuation = nil
        resume?.resume()
    }
}

final class ControllerTests: XCTestCase {
    func testFocusFollowsRevealAndDismissal() {
        var options = GlassPresentationOptions()
        XCTAssertTrue(options.requestsFocus(active: true, revealed: false))
        XCTAssertFalse(options.requestsFocus(active: false, revealed: true))
        options.focusAfterReveal = true
        XCTAssertFalse(options.requestsFocus(active: true, revealed: false))
        XCTAssertTrue(options.allows(.escape))
        XCTAssertTrue(options.requestsFocus(active: true, revealed: true))
        XCTAssertFalse(options.requestsFocus(active: false, revealed: true))
        options.initialFocus = false
        XCTAssertFalse(options.requestsFocus(active: true, revealed: true))
    }

    @MainActor private func eventually(
        _ condition: () -> Bool, file: StaticString = #filePath, line: UInt = #line
    ) async {
        let until = ContinuousClock.now.advanced(by: .seconds(2))
        while !condition(), ContinuousClock.now < until {
            try? await Task.sleep(for: .milliseconds(2))
        }
        XCTAssertTrue(condition(), file: file, line: line)
    }
    @MainActor func testAsyncMenuStateAndLateCompletion() async throws {
        let activity = GlassMenuActivity(), gate = Gate()
        var calls = 0, closes = 0, errors = [String](), actions = [String]()
        let options = GlassMenuOptions(
            onAction: { actions.append($0) }, onActionError: { key, _ in errors.append(key) })
        let job = GlassMenuItem.asyncAction("Duplicate", value: "copy") {
            calls += 1
            if calls == 1 { throw ExampleFailure.failed }
            await gate.hold()
        }
        activity.run(job, options: options) { closes += 1 }
        activity.run(job, options: options) { closes += 1 }
        XCTAssertEqual(activity.pending, ["copy"])
        await eventually { activity.pending.isEmpty }
        XCTAssertEqual(calls, 1)
        XCTAssertNotNil(activity.errors["copy"])
        XCTAssertEqual(errors, ["copy"])
        XCTAssertEqual(closes, 0)
        activity.run(job, options: options) { closes += 1 }
        XCTAssertTrue(activity.errors.isEmpty)
        await eventually { gate.waiting }
        activity.transitioned()
        gate.finish()
        await eventually { activity.pending.isEmpty }
        XCTAssertEqual(closes, 0)
        XCTAssertEqual(actions, ["copy"])
        activity.run(.action("Duplicate", value: "copy"), options: options) { closes += 1 }
        await eventually { closes == 1 }
        XCTAssertEqual(actions, ["copy", "copy"])
        activity.run(job, options: options) { closes += 1 }
        await eventually { gate.waiting }
        activity.cancel()
        gate.finish()
        await Task.yield()
        XCTAssertEqual(closes, 1)
        XCTAssertTrue(activity.pending.isEmpty)
    }

    func testSubmenuDiagonalCrossingInBothDirections() {
        for scale in [-1.0, 1.0] {
            let child = CGRect(x: scale > 0 ? 120 : -260, y: -12, width: 140, height: 160)
            var path = MenuCorridor(from: .init(x: scale * 20, y: 0))
            XCTAssertTrue(path.contains(.init(x: scale * 40, y: 16), toward: child))
            XCTAssertTrue(path.contains(.init(x: scale * 88, y: 88), toward: child))
            XCTAssertTrue(path.contains(.init(x: scale * 87.5, y: 87), toward: child))
            XCTAssertFalse(path.contains(.init(x: scale * 69, y: 40), toward: child))
            XCTAssertFalse(path.contains(.init(x: scale * 72, y: 144), toward: child))
            XCTAssertFalse(path.contains(.init(x: scale * 140, y: 50), toward: child))
            XCTAssertFalse(path.contains(.zero, toward: .zero))
        }
    }
    @MainActor func testMenuOptionsAndKeyboardShortcuts() async {
        let state = GlassMenuActivity()
        var flag = false, choice = "", closed = 0, changes = [String]()
        let options = GlassMenuOptions(
            loop: false,
            onCheckedChange: { changes.append($0 + " " + String($1)) }, onValueChange: { changes.append($0 + " " + $1) }
        )
        let rows: [GlassMenuItem] = [
            .checkbox("Show", checked: Binding(get: { flag }, set: { flag = $0 }), value: "preview"),
            .radio("Small", value: "s", selection: Binding(get: { choice }, set: { choice = $0 }), group: "size"),
            .action("Keep", shortcut: "Mod+K", closeOnSelect: false) { changes.append("done") },
            .action("Disabled", shortcut: "Mod+H", disabled: true) { XCTFail("Disabled action ran") },
            .action("Dismiss", shortcut: "Ctrl+Shift+T") {},
        ]
        for entry in rows { state.run(entry, options: options) { closed += 1 } }
        XCTAssertTrue(flag)
        XCTAssertEqual(choice, "s")
        XCTAssertEqual(changes, ["preview true", "size s", "done"])
        XCTAssertEqual(closed, 1)
        let root = GlassMenuItem.submenu("Tools", items: [.group("Favorites", items: rows)])
        XCTAssertEqual(root.shortcutTargets.map(\.name), ["Keep", "Dismiss"])
        XCTAssertEqual(MenuKey("Mod+K")?.legend, "⌘K")
        XCTAssertEqual(MenuKey("⌘R")?.key.character, "r")
        XCTAssertEqual(MenuKey("Ctrl+Shift+T")?.legend, "⌃⇧T")
        XCTAssertNil(MenuKey("unrecognized"))
        XCTAssertEqual(options.next(1, current: 4, indices: [1, 2, 4]), 4)
        XCTAssertEqual(GlassMenuOptions().next(1, current: 4, indices: [1, 2, 4]), 1)
        XCTAssertEqual(options.next(-1, current: nil, indices: [2, 3, 5]), 5)
        XCTAssertNil(options.next(1, current: nil, indices: []))
    }

    @MainActor func testPresentationPolicyAndOverlayExclusions() async {
        let controller = GlassPopupController<Int>()
        controller.present(52)
        XCTAssertEqual(controller.payload, 52)
        XCTAssertTrue(controller.binding.wrappedValue)
        var attempts = [GlassDismissReason]()
        var options = GlassPresentationOptions(dismissible: false, onDismissAttempt: { attempts.append($0) })
        options.attempt(.outsidePress, close: controller.close)
        options.attempt(.escape, close: controller.close)
        XCTAssertTrue(controller.isPresented)
        options.dismissible = true
        options.attempt(.outsidePress, alert: true, close: controller.close)
        XCTAssertTrue(controller.isPresented)
        options.attempt(.escape, close: controller.close)
        XCTAssertFalse(controller.isPresented)
        XCTAssertEqual(attempts, [.outsidePress, .escape, .outsidePress])
        let area = DismissRegion(excluded: [
            .init(x: 12, y: 15, width: 40, height: 20), .init(x: 22, y: 30, width: 30, height: 28),
        ])
        let path = area.path(in: .init(x: 0, y: 0, width: 80, height: 80))
        XCTAssertTrue(path.contains(.init(x: 5, y: 5)))
        XCTAssertFalse(path.contains(.init(x: 15, y: 18)))
        XCTAssertFalse(path.contains(.init(x: 29, y: 32)))
        XCTAssertFalse(path.contains(.init(x: 27, y: 48)))
        let dialog = GlassDialogController()
        dialog.present(payload: "preview")
        XCTAssertEqual(dialog.payload as? String, "preview")
        dialog.close()
    }

    func testAdaptivePresentationAndSheetContentPolicy() {
        XCTAssertTrue(GlassPresentationStyle.automatic.usesSheet(compact: true))
        XCTAssertFalse(GlassPresentationStyle.automatic.usesSheet(compact: false))
        XCTAssertTrue(GlassPresentationStyle.sheet.usesSheet(compact: false))
        XCTAssertFalse(GlassPresentationStyle.glass.usesSheet(compact: true))
        var calls = 0
        let options = GlassPresentationOptions(
            style: .sheet, closeOnEscape: false, initialFocus: false,
            openOnHover: true, onOpenChangeComplete: { _ in calls += 1 })
        let nested = options.insideSheet
        XCTAssertEqual(nested.style, .glass)
        XCTAssertFalse(nested.allows(.escape))
        XCTAssertFalse(nested.initialFocus)
        XCTAssertFalse(nested.openOnHover)
        nested.onOpenChangeComplete(true)
        XCTAssertEqual(calls, 0)
    }

    func testHoverCanTransferFromAnchorToPanelWithoutReopeningAfterDismiss() {
        var hover = PopupHoverState()
        hover.active(true)
        XCTAssertNil(hover.request(isPresented: false, enabled: false))
        XCTAssertEqual(hover.request(isPresented: false, enabled: true), true)
        hover.opened = true
        hover.active(false)
        XCTAssertEqual(hover.request(isPresented: true, enabled: true), false)
        hover.panel = true
        XCTAssertNil(hover.request(isPresented: true, enabled: true))
        hover.active(true)
        hover.didClose()
        XCTAssertNil(hover.request(isPresented: false, enabled: true))
        hover.active(false)
        hover.active(true)
        XCTAssertEqual(hover.request(isPresented: false, enabled: true), true)
    }

    @MainActor func testActionIsSingleFlightAndIgnoresReplacedWork() async {
        let state = GlassActionController(), gate = Gate()
        var count = 0, canceled = 0, landed = 0
        state.run(onCancel: { canceled += 1 }, onSuccess: { landed += 1 }) {
            count += 1
            await gate.hold()
        }
        state.run { count += 1 }
        XCTAssertEqual(state.state, .pending)
        await eventually { gate.waiting }
        XCTAssertEqual(count, 1)
        state.reset()
        XCTAssertEqual(canceled, 1)
        state.run(onSuccess: { landed += 1 }) { count += 1 }
        await eventually { state.state == .success }
        gate.finish()
        await Task.yield()
        XCTAssertEqual(state.landed, 1)
        XCTAssertEqual(landed, 1)
        XCTAssertEqual(count, 2)
        state.reset()
        XCTAssertEqual(canceled, 1)
    }
    @MainActor func testActionFailureRetryAndTimedReset() async {
        let state = GlassActionController()
        var failures = 0
        state.run(onError: { _ in failures += 1 }) { throw ExampleFailure.failed }
        await eventually { state.failed }
        XCTAssertEqual(state.state, .idle)
        XCTAssertEqual(failures, 1)
        state.run(resetAfter: 0.015) {}
        XCTAssertFalse(state.failed)
        await eventually { state.landed == 1 && state.state == .idle }
    }
    @MainActor func testAlertAnswersOnlyTheCurrentConfirmation() async {
        let dialog = createConfirm()
        let first = Task { @MainActor in await dialog.confirm() }
        await eventually { dialog.isPresented }
        let next = Task { @MainActor in await dialog.confirm() }
        let old = await first.value
        XCTAssertFalse(old)
        XCTAssertTrue(dialog.isPresented)
        dialog.close(true)
        let yes = await next.value
        XCTAssertTrue(yes)
        XCTAssertFalse(dialog.isPresented)
        let third = Task { @MainActor in await dialog.confirm() }
        await eventually { dialog.isPresented }
        third.cancel()
        let answer = await third.value
        XCTAssertFalse(answer)
        XCTAssertFalse(dialog.isPresented)
        let last = Task { @MainActor in await dialog.confirm() }
        await eventually { dialog.isPresented }
        dialog.binding.wrappedValue = false
        let outside = await last.value
        XCTAssertFalse(outside)
    }

    @MainActor func testToastOrderVisibilityPauseAndVeto() async {
        let center = createToaster(duration: 2)
        var notifications = 0, reasons: [GlassToastDismissReason] = []
        let unsubscribe = center.subscribe { notifications += 1 }
        center("One", id: "1")
        center("Two", id: "2")
        center(.init("Updated", id: "1", shouldDismiss: { $0 != .swipe }, onDismiss: { reasons.append($0) }))
        XCTAssertEqual(center.toasts.map(\.title), ["Two", "Updated"])
        XCTAssertEqual(notifications, 3)
        unsubscribe()
        center.pause()
        center.advance(9, visible: ["2", "1"])
        center.resume()
        center.advance(2.01, visible: ["2"])
        XCTAssertEqual(center.toasts.map(\.id), ["1"])
        XCTAssertFalse(center.close("1", reason: .swipe))
        center.advance(2.01, visible: ["1"])
        XCTAssertEqual(reasons, [.timeout])
        XCTAssertTrue(center.toasts.isEmpty)
        XCTAssertEqual(notifications, 3)
        XCTAssertFalse(center.update("missing", "Never shown"))
        center(.init("Locked", id: "fixed", dismissible: false))
        XCTAssertFalse(center.close("fixed", reason: .closePress))
        XCTAssertFalse(center.close("fixed", reason: .escapeKey))
        center.dismiss()
        XCTAssertTrue(center.toasts.isEmpty)
    }
    @MainActor func testPendingToastActionCannotRemoveUpdatedToast() async {
        let center = createToaster(duration: 1), gate = Gate()
        var count = 0
        let action = GlassToastAction("Undo") {
            count += 1
            await gate.hold()
        }
        center("Saved", id: "item", action: action)
        center.perform(action, for: "item")
        center.perform(action, for: "item")
        await eventually { gate.waiting }
        center.advance(100, visible: ["item"])
        XCTAssertEqual(center.toasts.count, 1)
        XCTAssertEqual(count, 1)
        center.update("item", "Changed")
        gate.finish()
        await eventually { center.pending.isEmpty }
        XCTAssertEqual(center.toasts.first?.title, "Changed")
        center.perform(.init("Retry") { throw ExampleFailure.failed }, for: "item")
        await eventually { center.pending.isEmpty }
        XCTAssertEqual(center.toasts.count, 1)
        center.perform(.init("Undo"), for: "item")
        await eventually { center.toasts.isEmpty }
    }
    @MainActor func testToastPromiseSuccessErrorAndSupersession() async {
        let center = GlassToastCenter()
        let id = center.promise(loading: "Uploading", success: { n in .init("Saved \(n)") }) { 42 }
        center.advance(100, visible: [id])
        XCTAssertEqual(center.toasts.first?.type, .loading)
        await eventually { center.toasts.first?.type == .success }
        XCTAssertEqual(center.toasts.first?.id, id)
        XCTAssertEqual(center.toasts.first?.title, "Saved 42")
        let failure = center.promise(loading: "Publishing", error: { _ in "Try later" }) { () throws -> Void in
            throw ExampleFailure.failed
        }
        await eventually { center.toasts.first?.type == .error }
        XCTAssertEqual(center.toasts.first?.id, failure)
        XCTAssertEqual(center.toasts.first?.announcementPriority, .assertive)
        let gate = Gate()
        let late = center.promise(loading: "Running", success: { _ in "Old result" }) { await gate.hold() }
        await eventually { gate.waiting }
        center.dismiss(late)
        center("New", id: late)
        gate.finish()
        await Task.yield()
        XCTAssertEqual(center.toasts.first?.title, "New")
        XCTAssertEqual(center.toasts.count, 3)
    }
}
