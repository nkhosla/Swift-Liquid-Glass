import SwiftUI
import XCTest
import LiquidGlass

final class FormTests: XCTestCase {
    func testRepeatedNamesAndEscaping() {
        let fields = GlassFormValues([
            .init(name: "tag", value: "First & last"), .init(name: "tag", value: "Two"),
            .init(name: "empty", value: ""),
        ])
        XCTAssertEqual(fields["tag"], "First & last")
        XCTAssertEqual(fields.values(for: "tag"), ["First & last", "Two"])
        XCTAssertNil(fields["missing"])
        XCTAssertEqual(fields["empty"], "")
        var components = URLComponents()
        components.queryItems = fields.queryItems
        XCTAssertEqual(components.percentEncodedQuery, "tag=First%20%26%20last&tag=Two&empty=")
    }

    #if os(macOS)
    @MainActor func testMountedControlsCollectOnlySuccessfulNamedFields() async throws {
        _ = NSApplication.shared
        final class Store { var values = GlassFormValues() }
        let store = Store()
        let output = Binding(get: { store.values }, set: { store.values = $0 })
        let entries = VStack {
            Group {
                GlassInput("Email", text: .constant("cat@example.com"), name: "email")
                RangeSlider(value: .constant(35), name: "volume")
                GlassTabs(
                    options: [.init("inbox", "Inbox"), .init("sent", "Sent")], value: Binding<String>.constant("sent"),
                    label: "Filter", name: "filter")
                GlassSelect("Team", options: [.init("design", "Design")], defaultValue: "design", name: "team")
                GlassDateReel(mode: .date, isoValue: .constant("2026-12-12"), intro: false, name: "date")
                Checkbox(checked: .constant(true), name: "newsletter")
                Checkbox(checked: .constant(false), name: "unselected")
                Switch(checked: .constant(true), name: "alerts", disabled: true)
                Switch(checked: .constant(true), name: "background", form: "other")
            }.glassForm("settings")
            Text("Outside").glassFormField("repeat", value: "One", form: "settings")
            Text("Outside").glassFormField("repeat", value: "Two", form: "settings")
            Text("Private").glassFormField("hidden", value: "Not sent", form: "settings").disabled(true)
        }.glassFormValues(output, for: "settings")
        let scene = entries.frame(width: 510, height: 804).glassReduceMotion(true)
        let view = NSHostingView(rootView: scene)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 510, height: 804), styleMask: .borderless, backing: .buffered,
            defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        for _ in 0..<80 {
            if store.values.fields.count >= 8 { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let v = store.values
        XCTAssertEqual(v["date"], "2026-12-12")
        XCTAssertEqual(v["filter"], "sent")
        XCTAssertEqual(v["team"], "design")
        XCTAssertEqual(v["email"], "cat@example.com")
        XCTAssertEqual(v["volume"], "35")
        XCTAssertEqual(v["newsletter"], "on")
        XCTAssertNil(v["unselected"])
        XCTAssertNil(v["alerts"])
        XCTAssertNil(v["hidden"])
        XCTAssertNil(v["background"])
        XCTAssertEqual(v.values(for: "repeat"), ["One", "Two"])
        XCTAssertEqual(v.fields.count, 8)
    }
    #endif
}
