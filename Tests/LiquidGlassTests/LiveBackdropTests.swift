#if os(macOS)
import SwiftUI
import Metal
import XCTest
@testable import LiquidGlass

@MainActor private final class BackdropCheck {
    var last: GlassSource?
    var updates = 0
    weak var swatch: Swatch?
    final class Swatch: NSView {
        var ink = NSColor.red { didSet { needsDisplay = true } }
        override func draw(_ dirtyRect: NSRect) {
            ink.setFill()
            bounds.fill()
        }
    }
    struct Native: NSViewRepresentable {
        let test: BackdropCheck
        func makeNSView(context: Context) -> Swatch {
            let view = Swatch()
            test.swatch = view
            return view
        }
        func updateNSView(_ view: Swatch, context: Context) {}
    }
    struct Foreground: View {
        let test: BackdropCheck
        @Environment(\.glassSource) private var source
        var body: some View {
            Color.green
                .overlay { GlassLayer(tint: 0.1).frame(width: 64, height: 40) }
                .onChange(of: source?.id, initial: true) { _, _ in
                    test.last = source
                    test.updates += 1
                }
        }
    }
}

final class LiveBackdropTests: XCTestCase {

    @MainActor func testMountedCoordinatesAndScale() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 300, height: 200)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        window.ignoresMouseEvents = true
        window.colorSpace = .sRGB
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        for scale in [1.0, 1.5, 2.0] {
            let check = BackdropCheck()
            let scene = GlassScene(sampling: .mounted(framesPerSecond: 20, scale: scale)) {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<6) { y in
                            HStack(spacing: 0) {
                                ForEach(0..<5) { x in
                                    Color(.sRGB, red: Double(x) / 4, green: 0.25, blue: Double(y) / 5).frame(
                                        width: 60, height: 40)
                                }
                            }
                        }
                    }
                }.scrollIndicators(.hidden)
            } content: {
                BackdropCheck.Foreground(test: check)
            }.frame(width: rect.width, height: rect.height)
                .environment(\.scenePhase, .active).environment(\.displayScale, 2)
            window.contentView = NSHostingView(rootView: scene)
            window.orderBack(nil)
            try await Task.sleep(for: .milliseconds(250))
            let image = try XCTUnwrap(check.last?.image())
            XCTAssertEqual(image.width, Int(300 * scale))
            XCTAssertEqual(image.height, Int(200 * scale))
            let texture = try XCTUnwrap(check.last?.texture(live: false))
            for y in 0...4 {
                for x in 0...4 {
                    // Inspect the bytes that reach the shader. NSBitmapImageRep.colorAt
                    // can wrap sRGB components in NSCalibratedRGBColorSpace.
                    let area = MTLRegionMake2D(Int(Double(30 + 60 * x) * scale), Int(Double(20 + 40 * y) * scale), 1, 1)
                    var pixel = [UInt8](repeating: 0, count: 4)
                    pixel.withUnsafeMutableBytes { buffer in
                        texture.getBytes(buffer.baseAddress!, bytesPerRow: 4, from: area, mipmapLevel: 0)
                    }
                    let location = "row \(y) column \(x) at \(scale)×"
                    XCTAssertEqual(Double(pixel[2]), Double(x) / 4 * 255, accuracy: 1.5, location)
                    XCTAssertEqual(Double(pixel[1]), 64, accuracy: 1.5, location)
                    XCTAssertEqual(Double(pixel[0]), Double(y) / 5 * 255, accuracy: 1.5, location)
                    XCTAssertEqual(pixel[3], 255, location)
                }
            }
            window.contentView = nil
        }
    }

    func testSamplingBudget() {
        func config(_ size: CGSize, _ scale: Double, _ rate: Double) -> CaptureSchedule {
            .init(size: size, requestedScale: scale, displayScale: 2, rate: rate, active: true, scheme: .light)
        }
        let small = CGSize(width: 320, height: 480)
        XCTAssertEqual(config(small, 1, 30).scale, 1)
        XCTAssertEqual(config(small, 3, 240).rate, 120)
        XCTAssertEqual(config(small, 3, 240).scale, 2)
        XCTAssertEqual(config(small, .nan, -1).rate, 0)
        XCTAssertEqual(config(small, .nan, .nan).scale, 1)
        XCTAssertEqual(config(.init(width: 4096, height: 4096), 2, 30).scale, 0.5)
    }

    func testExpensiveSnapshotsLeaveRoomForInput() {
        let schedule = CaptureSchedule(
            size: CGSize(width: 402, height: 874), requestedScale: 1.5, displayScale: 3,
            rate: 30, active: true, scheme: .light)
        XCTAssertEqual(schedule.delay(after: 0.002, captured: true), 1 / 30.0 - 0.002, accuracy: 0.00001)
        XCTAssertEqual(schedule.delay(after: 0.031, captured: true), 0.031)
        XCTAssertEqual(schedule.delay(after: 0.140, captured: true), 0.140)
        XCTAssertEqual(schedule.delay(after: 2.6, captured: true), 0.5)
        XCTAssertEqual(schedule.delay(after: 0.001, captured: false), 0.099, accuracy: 0.00001)
    }

    @MainActor func testMountedNativeBackgroundChangesWithoutCapturingForeground() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 128, height: 80)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        window.ignoresMouseEvents = true
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }

        for modifier in [false, true] {
            let check = BackdropCheck()
            let scene = Group {
                if modifier {
                    BackdropCheck.Foreground(test: check)
                        .glassBackdrop(sampling: .mounted(framesPerSecond: 30, scale: 1)) {
                            BackdropCheck.Native(test: check)
                        }
                } else {
                    GlassScene(sampling: .mounted(framesPerSecond: 30, scale: 1)) {
                        BackdropCheck.Native(test: check)
                    } content: {
                        BackdropCheck.Foreground(test: check)
                    }
                }
            }.frame(width: rect.width, height: rect.height).environment(\.scenePhase, .active)
            let host = NSHostingView(rootView: scene)
            window.contentView = host
            window.orderBack(nil)
            try await Task.sleep(for: .milliseconds(270))
            let initial = try XCTUnwrap(check.last)
            let image = try XCTUnwrap(initial.image())
            XCTAssertEqual(image.width, 128)
            XCTAssertEqual(image.height, 80)
            let swatch = try XCTUnwrap(check.swatch)
            let red = try XCTUnwrap(initial.glance())
            XCTAssertGreaterThan(red[2], 235)
            XCTAssertLessThan(red[0], 20)
            XCTAssertLessThan(red[1], 20)
            let first = try XCTUnwrap(initial.texture(live: true))
            try await Task.sleep(for: .milliseconds(60))
            XCTAssertTrue(first === initial.texture(live: true))
            swatch.ink = .blue
            try await Task.sleep(for: .milliseconds(220))
            let blue = try XCTUnwrap(check.last?.glance())
            XCTAssertGreaterThan(blue[0], 235)
            XCTAssertLessThan(blue[2], 20)
            XCTAssertLessThan(blue[1], 20)
            let count = check.updates
            try await Task.sleep(for: .milliseconds(180))
            XCTAssertEqual(check.updates, count, "Identical snapshots should not invalidate the foreground")
            window.contentView = nil
        }
    }
}

extension LiveBackdropTests {
    @MainActor func testSiblingSamplingCoordinatesAndRefresh() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 220, height: 160)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -3800, y: -4000))
        window.ignoresMouseEvents = true
        window.colorSpace = .sRGB
        let holder = NSView(frame: rect)
        window.contentView = holder
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        let page = BackdropCheck.Swatch(frame: rect)
        let swatch = BackdropCheck.Swatch(frame: .init(x: 60, y: 100, width: 80, height: 40))
        swatch.ink = .blue
        page.addSubview(swatch)
        holder.addSubview(page)
        let source = GlassBackdropSource(page)
        let check = BackdropCheck()
        let scene = BackdropCheck.Foreground(test: check)
            .glassBackdrop(from: source, framesPerSecond: 0, scale: 1, reach: 10)
            .frame(width: 80, height: 40).environment(\.scenePhase, .active)
        let host = GlassHostingView(rootView: scene)
        host.sizingOptions = []
        host.frame = swatch.frame
        holder.addSubview(host)
        window.orderBack(nil)
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(350))
        let start = try XCTUnwrap(check.last)
        let image = try XCTUnwrap(start.image())
        XCTAssertEqual(image.width, 100)
        XCTAssertEqual(image.height, 60)
        XCTAssertEqual(start.bounds.size, .init(width: 100, height: 60))
        let data = try XCTUnwrap(start.glance())
        XCTAssertGreaterThan(data[2], 200, "Top left margin stays red")
        XCTAssertGreaterThan(data[4 * (13 * 4 + 6)], 220, "Center comes from the blue child at the top")
        XCTAssertNil(GlassBackdropSource(holder).sample(from: host, reach: 0, scale: 1))
        XCTAssertNil(source.sample(from: swatch, reach: 0, scale: 1))
        XCTAssertNil(source.sample(from: NSView(frame: rect), reach: 0, scale: 1))
        swatch.ink = .red
        try await Task.sleep(for: .milliseconds(150))
        XCTAssertTrue(check.last?.image() === image)
        source.invalidate()
        try await Task.sleep(for: .milliseconds(200))
        let red = try XCTUnwrap(check.last?.glance())
        XCTAssertGreaterThan(red[4 * (13 * 4 + 6) + 2], 215)
        XCTAssertLessThan(red[4 * (13 * 4 + 6)], 30)
        XCTAssertTrue(swatch.superview === page && page.superview === holder)
        var calls = 0
        source.options.onStale = { calls += 1 }
        let first = calls
        source.invalidateAfterSettling(delay: .milliseconds(80))
        source.invalidateAfterSettling(delay: .milliseconds(80))
        try await Task.sleep(for: .milliseconds(160))
        XCTAssertEqual(calls, first + 1)
    }

    @MainActor func testNativeCutoutPinnedRegionAndDrawing() async throws {
        _ = NSApplication.shared
        let rect = CGRect(x: 0, y: 0, width: 100, height: 80)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -3600, y: -3800))
        window.ignoresMouseEvents = true
        window.colorSpace = .sRGB
        let page = BackdropCheck.Swatch(frame: rect)
        let child = BackdropCheck.Swatch(frame: CGRect(x: 20, y: 50, width: 30, height: 20))
        child.ink = .blue
        page.addSubview(child)
        window.contentView = page
        window.orderBack(nil)
        window.displayIfNeeded()
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        let source = GlassBackdropSource(page)
        func sample(_ image: CGImage?, x: Int, y: Int) throws -> [UInt8] {
            let pic = try XCTUnwrap(image)
            let crop = try XCTUnwrap(pic.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
            let test = GlassSource(bounds: .init(x: 0, y: 0, width: 8, height: 8), color: .black) { crop }
            return try XCTUnwrap(test.glance())
        }
        let region = CGRect(x: 20, y: 10, width: 30, height: 20)
        XCTAssertNil(source.image(in: .infinite))
        XCTAssertNil(source.image(in: .zero))
        XCTAssertNil(source.image(scale: .greatestFiniteMagnitude))
        XCTAssertGreaterThan(try sample(source.image(in: region, scale: 1), x: 7, y: 9)[0], 220)
        let padding = source.image(in: .init(x: -10, y: -12, width: 60, height: 45), scale: 1)
        XCTAssertEqual(try sample(padding, x: 2, y: 5)[3], 0)
        XCTAssertGreaterThan(try sample(padding, x: 40, y: 35)[0], 220)
        source.options.isPinned = { $0 === child }
        source.options.pinnedIn = CGRect(x: 0, y: 15, width: 34, height: 24)
        let cropped = source.image(scale: 1)
        XCTAssertEqual(source.found.pinned, [ObjectIdentifier(child)])
        XCTAssertTrue(source.found.touched)
        XCTAssertEqual(try sample(cropped, x: 23, y: 11)[3], 0)
        XCTAssertEqual(try sample(cropped, x: 38, y: 24)[3], 0)
        XCTAssertGreaterThan(try sample(cropped, x: 23, y: 24)[0], 220)
        source.options.skip = { $0 === child }
        let hidden = source.image(scale: 1)
        XCTAssertEqual(try sample(hidden, x: 23, y: 24)[3], 0)
        XCTAssertTrue(source.found.pinned.isEmpty)
        XCTAssertFalse(child.isHidden)
        source.options.replacement = source.image(in: CGRect(x: 1, y: 2, width: 12, height: 9), scale: 1)
        let replaced = source.image(scale: 1)
        XCTAssertGreaterThan(try sample(replaced, x: 23, y: 24)[2], 220)
        source.options = .init()
        let target = try XCTUnwrap(
            CGContext(
                data: nil, width: 50, height: 40, bitsPerComponent: 8, bytesPerRow: 0,
                space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
        target.translateBy(x: 10, y: 30)
        target.scaleBy(x: 1, y: -1)
        XCTAssertTrue(source.drawAround(region, reach: 10, in: target, scale: 1))
        XCTAssertGreaterThan(try sample(target.makeImage(), x: 12, y: 11)[0], 220)
        XCTAssertGreaterThan(try sample(target.makeImage(), x: 7, y: 16)[2], 220)
    }
}
#endif
