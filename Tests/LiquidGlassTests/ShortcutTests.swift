#if os(macOS)
import AppKit
import SwiftUI
import XCTest
import LiquidGlass

final class ShortcutTests: XCTestCase {
    @MainActor func testDialogCancelWhileTriggerKeepsFocus() async throws {
        _ = NSApplication.shared
        let dialog = GlassDialogController()
        final class Attempts {
            var values = [GlassDismissReason]()
        }
        let attempts = Attempts()
        func content(_ canCancel: Bool) -> some View {
            GlassDialog(controller: dialog, inline: true) {
                Button("Trigger") { dialog.present() }
                    .frame(width: 400, height: 400)
            } content: {
                GlassDialogTitle("Save changes?")
            }
            .glassPresentationOptions(
                .init(
                    closeOnEscape: canCancel, initialFocus: false,
                    onDismissAttempt: { attempts.values.append($0) })
            )
            .glassReduceMotion()
        }
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 400, height: 400), styleMask: .titled, backing: .buffered,
            defer: false)
        let host = NSHostingView(rootView: content(false))
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        func cancel(_ period: Bool = false) throws -> Bool {
            let key = period ? "." : "\u{1b}"
            let e = try XCTUnwrap(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: period ? .command : [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false,
                    keyCode: period ? 47 : 53))
            return window.performKeyEquivalent(with: e)
        }
        dialog.present()
        try await Task.sleep(for: .milliseconds(330))
        XCTAssertTrue(try cancel())
        XCTAssertTrue(dialog.isPresented)
        XCTAssertEqual(attempts.values, [.escape])
        host.rootView = content(true)
        try await Task.sleep(for: .milliseconds(220))
        XCTAssertTrue(try cancel())
        XCTAssertFalse(dialog.isPresented)
        try await Task.sleep(for: .milliseconds(330))
        XCTAssertFalse(try cancel(), "No shortcut should remain when the pane unmounts")
        dialog.present()
        try await Task.sleep(for: .milliseconds(330))
        XCTAssertTrue(try cancel(true))
        XCTAssertFalse(dialog.isPresented)
        XCTAssertEqual(attempts.values, [.escape])
    }

    @MainActor func testRetainedDialogAndPopupKeepContentButRetireInput() async throws {
        _ = NSApplication.shared
        final class Log {
            var identities = [String: Set<UUID>]()
            var activations = [String]()
        }
        struct Probe: View {
            let name: String
            let log: Log
            @State var token = UUID()
            var body: some View {
                Button(name) { log.activations.append(name) }
                    .keyboardShortcut("m")
                    .onAppear { log.identities[name, default: []].insert(token) }
            }
        }
        let log = Log()
        let dialog = GlassDialogController()
        let popup = createPopoverController()
        let scene = VStack {
            GlassDialog(controller: dialog) {
                Text("Dialog")
            } content: {
                Probe(name: "Inside", log: log)
            }
            GlassPopover(isPresented: popup.binding) {
                Text("Popover")
            } content: {
                Probe(name: "Details", log: log)
            }
        }
        .glassPresentationOptions(.init(initialFocus: false, keepMounted: true))
        .frame(width: 540, height: 500)
        .glassPresentationHost()
        .glassReduceMotion()
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 540, height: 500), styleMask: .titled, backing: .buffered,
            defer: false)
        let host = NSHostingView(rootView: scene)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        @discardableResult func press(_ escape: Bool = false) throws -> Bool {
            let text = escape ? "\u{1b}" : "m"
            let e = try XCTUnwrap(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: escape ? [] : .command,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false,
                    keyCode: escape ? 53 : 46))
            return window.performKeyEquivalent(with: e)
        }
        try await Task.sleep(for: .milliseconds(320))
        try press()
        XCTAssertTrue(log.activations.isEmpty)
        for name in ["Inside", "Details", "Inside", "Details"] {
            if name == "Inside" { dialog.present() } else { popup.present() }
            try await Task.sleep(for: .milliseconds(370))
            XCTAssertTrue(try press())
            XCTAssertEqual(log.activations.last, name)
            XCTAssertTrue(try press(true))
            XCTAssertFalse(dialog.isPresented)
            XCTAssertFalse(popup.isPresented)
            try await Task.sleep(for: .milliseconds(400))
            try press()
        }
        XCTAssertEqual(log.activations, ["Inside", "Details", "Inside", "Details"])
        XCTAssertEqual(log.identities["Inside"]?.count, 1)
        XCTAssertEqual(log.identities["Details"]?.count, 1)
    }

    @MainActor func testClosedMenuKeyEquivalents() async throws {
        _ = NSApplication.shared
        final class Commands {
            var received = [String]()
        }
        let commands = Commands()
        let items: [GlassMenuItem] = [
            .action("Activate", shortcut: "⌘K") { commands.received.append("K") },
            .action("Disabled", shortcut: "⌘L", disabled: true) { commands.received.append("L") },
            .submenu(
                "Options",
                items: [
                    .group(
                        "Actions",
                        items: [
                            .action("More", shortcut: "Ctrl+M") { commands.received.append("M") }
                        ])
                ]),
        ]
        func content(_ shortcuts: Bool, disabled: Bool = false) -> some View {
            GlassMenu("Actions", items: items)
                .glassMenuOptions(.init(itemShortcuts: shortcuts))
                .disabled(disabled)
                .frame(width: 400, height: 400).glassPresentationHost().glassReduceMotion()
        }
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 400, height: 400), styleMask: .titled, backing: .buffered,
            defer: false)
        let host = NSHostingView(rootView: content(true))
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        func press(_ character: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = .command) throws {
            let e = try XCTUnwrap(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false,
                    keyCode: code))
            _ = window.performKeyEquivalent(with: e)
        }
        try await Task.sleep(for: .milliseconds(210))
        try press("k", 40)
        try press("l", 37)
        try press("k", 40, .control)
        try press("m", 46, .control)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(commands.received, ["K", "M"])
        host.rootView = content(false)
        try await Task.sleep(for: .milliseconds(160))
        try press("k", 40)
        host.rootView = content(true, disabled: true)
        try await Task.sleep(for: .milliseconds(160))
        try press("m", 46, .control)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertEqual(commands.received, ["K", "M"])
    }
}
#endif
