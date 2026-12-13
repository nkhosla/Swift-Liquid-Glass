import XCTest
import SwiftUI
@testable import GlassGallery
import LiquidGlass

final class GalleryTests: XCTestCase {
    func testGalleryInventory() throws {
        let all = Family.all.flatMap(\.demos)
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        struct Interaction: Decodable {
            let name: String, demo: String, card: String?, tuner: String?, counter: String?
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Verification/gestures.json"))
        let gestures = try JSONDecoder().decode([Interaction].self, from: data)
        XCTAssertEqual(gestures.count, Set(gestures.map(\.name)).count)
        let cards = gestures.filter { $0.card != nil }
        XCTAssertEqual(Set(cards.compactMap(\.card)), Set(["center", "bottom", "left"]))
        XCTAssertEqual(Set(cards.map(\.demo)), Set(["glass-wave-lab-basic"]))
        let tuner = gestures.filter { $0.tuner != nil }
        XCTAssertEqual(Set(tuner.compactMap(\.tuner)), ["lens", "reverse", "keys", "glisse", "dialog"])
        XCTAssertEqual(Set(tuner.map(\.demo)), ["glass-lab-basic"])
        let counter = gestures.filter { $0.counter != nil }
        XCTAssertEqual(Set(counter.compactMap(\.counter)), ["forward", "follow"])
        XCTAssertEqual(Set(counter.map(\.demo)), ["glass-counter-basic"])
        let examples = Set(gestures.filter { $0.card == nil && $0.tuner == nil && $0.counter == nil }.map(\.demo))
        XCTAssertEqual(examples.count, 56)
        XCTAssertTrue(examples.isSubset(of: Set(all.map(\.id))))
        let extras: Set<String> = [
            "glass-lab-basic", "glass-wave-lab-basic", "glass-canvas-basic", "glass-surface-basic",
            "glass-backdrop-basic", "glass-mirror-basic", "glass-search-arrival",
            "glass-input-validation", "glass-lens-basic", "glass-counter-basic", "glass-sweep-wave",
            "glass-sweep-ripple",
            "glass-button-swap", "glass-slide-to-confirm-sweep", "glass-menu-commands", "glass-dialog-async",
        ]
        XCTAssertEqual(Set(all.map(\.id)).subtracting(examples), extras)
    }
    func testBundledSwiftExamples() throws {
        let expected = Family.all.flatMap(\.demos).map(\.id)
        let sources = ExampleSource.all
        XCTAssertEqual(sources.map(\.id).sorted(), expected.sorted())
        XCTAssertEqual(Set(sources.map(\.type)).count, expected.count)
        for example in sources {
            XCTAssertTrue(example.code.hasPrefix("import SwiftUI\nimport LiquidGlass\n\n"))
            XCTAssertTrue(example.code.contains("struct \(example.type): View {"))
            XCTAssertFalse(example.code.contains("// MARK: - "))
            for dark in [false, true] {
                XCTAssertEqual(String(example.highlighted(dark: dark).characters), example.code, example.id)
            }
        }
        if ProcessInfo.processInfo.environment["GLASS_SNIPPETS"] != nil {
            let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent()
            let output = root.appendingPathComponent("Verification/Output")
            try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
            try sources.map(\.code).joined(separator: "\n")
                .write(to: output.appendingPathComponent("GallerySnippets.swift"), atomically: true, encoding: .utf8)
        }
    }
    @MainActor func testUploadDemoRetriesWithoutRetainingTheToaster() async throws {
        let uploads = ExampleUploads(delay: .milliseconds(30))
        weak var released: GlassToastCenter?
        do {
            let center = GlassToastCenter()
            released = center
            func settled() async throws -> GlassToastData {
                let end = ContinuousClock.now + .seconds(3)
                while center.toasts.first?.type == .loading, ContinuousClock.now < end {
                    try await Task.sleep(for: .milliseconds(15))
                }
                return try XCTUnwrap(center.toasts.first)
            }
            uploads.send(to: center)
            XCTAssertEqual(center.toasts.first?.type, .loading)
            let one = try await settled()
            XCTAssertEqual(one.type, .success)
            uploads.send(to: center)
            let two = try await settled()
            XCTAssertEqual(two.type, .error)
            let retry = try XCTUnwrap(two.action)
            XCTAssertEqual(retry.label, "Retry")
            try await retry.perform()
            XCTAssertEqual(center.toasts.first?.type, .loading)
            let three = try await settled()
            XCTAssertEqual(three.type, .success)
            XCTAssertNotEqual(two.id, three.id)
        }
        XCTAssertNil(released)
    }
    func testTouchPathsAndMotionCrops() throws {
        struct Touch: Decodable {
            let name, demo, title: String
            let down, box: [Int]
            let hold, duration: Int
            let drag: [Int]?
        }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Verification/touch.json"))
        let scripts = try JSONDecoder().decode([Touch].self, from: data)
        XCTAssertEqual(Set(scripts.map(\.name)).count, scripts.count)
        let screen = CGRect(x: 0, y: 0, width: 402, height: 874)
        var families = Set<String>()
        for script in scripts {
            XCTAssertTrue(script.name.hasPrefix("touch-"))
            XCTAssertFalse(script.title.isEmpty)
            let demo = try XCTUnwrap(Demo.find(script.demo))
            families.insert(demo.family)
            let b = script.box
            guard b.count == 4 else { return XCTFail("Invalid crop \(script.name)") }
            let crop = CGRect(x: b[2], y: b[3], width: b[0], height: b[1])
            XCTAssertTrue(screen.contains(crop), script.name)
            for p in [script.down, script.drag].compactMap({ $0 }) {
                guard p.count == 2 else { return XCTFail("Invalid touch \(script.name)") }
                XCTAssertTrue(crop.contains(CGPoint(x: p[0], y: p[1])), script.name)
            }
            XCTAssertGreaterThan(script.duration, script.hold + 400, script.name)
        }
        for family in [
            "button", "range-slider", "switch", "tabs", "menu", "dialog", "date-reel", "carousel", "slide-to-confirm",
            "sweep",
        ] {
            XCTAssertTrue(families.contains(family), "Missing \(family) touch run")
        }
    }

    @MainActor func testDemoIconPaths() async {
        XCTAssertEqual(DemoGlyphs.paths.count, 56)
        for (name, path) in DemoGlyphs.paths { XCTAssertFalse(path.isEmpty, name) }
    }
    #if os(macOS)
    @MainActor func testDesktopFixtures() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let filter = env["GLASS_FIXTURES"] else {
            throw XCTSkip("Set GLASS_FIXTURES to all or comma-separated fixture names")
        }
        let dark = env["GLASS_DARK"] != nil
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let dir = root.appendingPathComponent("Verification/Output/" + (dark ? "dark" : "native"))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fixtures = Family.all.flatMap(\.demos).filter {
            filter == "all" || filter.split(separator: ",").contains(Substring($0.id))
        }
        XCTAssertFalse(fixtures.isEmpty)
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 680, height: 600)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.colorSpace = .sRGB
        window.ignoresMouseEvents = true
        window.backgroundColor = NSColor(srgbRed: 236 / 255, green: 236 / 255, blue: 238 / 255, alpha: 1)
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        for demo in fixtures {
            let scene = DemoStage(demo: demo).frame(width: 680, height: 600)
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.displayScale, 2)
                // A host outside a SwiftUI app can otherwise be classified as
                // background and hold marquees on their very first frame.
                .environment(\.scenePhase, .active)
                .environment(\.galleryDate, EnvironmentValues.fixtureDate)
                .environment(\.locale, Locale(identifier: "en_US"))
            let host = GlassHostingView(rootView: scene)
            host.frame = rect
            window.contentView = host
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            let wait =
                demo.family == "date-reel"
                ? 5.0 : ["carousel", "action-button", "sweep"].contains(demo.family) ? 1.75 : 0.71
            try await Task.sleep(for: .seconds(wait))
            try autoreleasepool {
                host.layoutSubtreeIfNeeded()
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
                host.cacheDisplay(in: rect, to: rep)
                let rgb = try XCTUnwrap(rep.converting(to: .sRGB, renderingIntent: .relativeColorimetric))
                let bytes = try XCTUnwrap(rgb.representation(using: .png, properties: [:]))
                try bytes.write(to: dir.appendingPathComponent(demo.id + ".png"))
                XCTAssertGreaterThan(bytes.count, 2000)
                print("Captured \(demo.id) \(rep.pixelsWide)×\(rep.pixelsHigh)")
            }
            window.contentView = nil
        }
    }
    #endif
}
