#if os(macOS)
import SwiftUI
import AppKit
import XCTest
import LiquidGlass
@testable import GlassGallery

/// Local, synthetic AppKit input is sent only to the offscreen test window.
/// No screen recording or global input permissions are used.
final class MotionCaptureTests: XCTestCase {
    @MainActor private final class CounterInput: ObservableObject {
        @Published var value = 421.0
    }
    private struct CounterSample: View {
        @ObservedObject var input: CounterInput
        let follow: Bool
        var body: some View {
            GlassCounter(
                value: input.value, follow: follow, locale: Locale(identifier: "en_US"), fontSize: 60, weight: .semibold
            )
            .glassCounterMetrics(lineHeight: 72).foregroundStyle(Color(glassHex: 0x171717))
        }
    }
    /// Exercise the landing pull, held check and full page wave without a network or router.
    private struct LandingSample: View {
        @State private var opened = false
        var body: some View {
            let surface = Color(glassHex: opened ? 0x142842 : 0xececee)
            GlassScene(surface: surface) {
                surface
            } content: {
                VStack(spacing: 60) {
                    RoundedRectangle(cornerRadius: 24, style: .circular)
                        .fill(Color(glassHex: opened ? 0xffc15b : 0x2997ff))
                        .frame(width: 348, height: 80)
                    if opened {
                        Circle().fill(Color(glassHex: 0x36ddb1)).frame(width: 96, height: 96)
                    } else {
                        GlassSlideToConfirm(
                            "Open", pendingLabel: "Opening", successLabel: "Opened",
                            size: .xl, fill: false, sweep: .init(options: .landing, change: { opened = true })
                        ) {}
                        .frame(width: 256)
                    }
                    RoundedRectangle(cornerRadius: 24, style: .circular)
                        .fill(Color(glassHex: opened ? 0x2997ff : 0xffc15b))
                        .frame(width: 348, height: 80)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .glassSweeps()
            }
        }
    }
    struct Event: Codable {
        var at: Double
        var type: String
        var x, y: Double
        var key: String?
        var value: Double?
        var delivered: Double?
    }
    struct Playback: Codable {
        var name: String
        var demo: String
        var settle: Double
        var duration: Double
        var events: [Event]
        var lab: Bool?
        var card: String?
        var tuner, counter: String?
        var quick: Bool?
        var entry, arrival, swap, landing: Bool?
        var reduced: Bool?
        var dark: Bool?
    }
    struct Stamp: Codable {
        var target, actual: Double
        var filename: String
    }

    @MainActor func testRecordMotion() async throws {
        guard let requested = ProcessInfo.processInfo.environment["GLASS_MOTION"] else {
            throw XCTSkip("Set GLASS_MOTION to all or a comma-separated list of gesture names")
        }
        let base = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Verification")
        let data = try Data(contentsOf: base.appendingPathComponent("gestures.json"))
        let scripts = try JSONDecoder().decode([Playback].self, from: data)
            .filter { requested == "all" || requested.split(separator: ",").contains(Substring($0.name)) }
        XCTAssertFalse(scripts.isEmpty)
        _ = NSApplication.shared
        // The gallery prepares its Metal passes at startup, before navigation.
        let prepared = await GlassRendering.prepare()
        XCTAssertTrue(prepared)
        let rect = CGRect(x: 0, y: 0, width: 680, height: 600)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.colorSpace = .sRGB
        window.acceptsMouseMovedEvents = true
        window.backgroundColor = NSColor(srgbRed: 236 / 255, green: 236 / 255, blue: 238 / 255, alpha: 1)
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        for script in scripts {
            let chosen =
                script.swap == true
                ? "glass-button-swap" : script.arrival == true ? "glass-search-arrival" : script.demo
            let demo = try XCTUnwrap(Demo.find(chosen))
            let counter = CounterInput()
            let scene = Group {
                if script.landing == true {
                    LandingSample()
                } else if let direction = script.counter {
                    CounterSample(input: counter, follow: direction == "follow")
                } else if let setting = script.tuner {
                    OpticsPlayback(setting: setting).glassIconSet(DemoGlyphs.paths)
                } else if let axis = script.card.flatMap(SweepFrom.init(rawValue:)) {
                    WaveLab(size: rect.size, fixture: axis)
                } else {
                    DemoStage(demo: demo)
                }
            }.frame(width: rect.width, height: rect.height)
                .background(
                    (script.tuner != nil || script.counter != nil)
                        ? Color(glassHex: script.dark == true ? 0x121315 : 0xececee) : Color.clear
                )
                .environment(\.colorScheme, script.dark == true ? .dark : .light)
                .environment(\.displayScale, 2)
                .environment(\.scenePhase, .active)
                .environment(\.locale, Locale(identifier: "en_US"))
                .environment(\.galleryDate, EnvironmentValues.fixtureDate)
                .glassTuning(script.lab == true ? .popupLab : .init())
                .glassTempo(script.quick == true ? .quick : .default)
                .glassReduceMotion(script.reduced == true)
            let blank = Color(glassHex: script.dark == true ? 0x121315 : 0xececee)
                .frame(width: rect.width, height: rect.height)
            let host = NSHostingView(rootView: script.entry == true ? AnyView(blank) : AnyView(scene))
            host.frame = rect
            window.contentView = host
            window.orderBack(nil)
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(script.settle))
            let dir = base.appendingPathComponent("Output/motion-native/" + script.name)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // Retaining every 2× AppKit bitmap would take over a gigabyte
            // for a long clip. Store lossless LZ4 data during capture, then
            // do color conversion and PNG encoding after interaction ends.
            var frames = [(Stamp, NSData)]()
            var delivered = [Event]()
            var eventIndex = 0
            let start = CACurrentMediaTime()
            func send(_ event: Event) throws {
                // Match queued hardware samples. Rendering and readback can
                // make delivery late, but must not change a flick's velocity.
                let stamp = start + event.at / 1000
                var sample = event
                sample.delivered = now()
                delivered.append(sample)
                if event.type == "mount" {
                    host.rootView = AnyView(scene)
                    host.layoutSubtreeIfNeeded()
                    window.displayIfNeeded()
                    eventIndex += 1
                    return
                }
                if let number = event.value, event.type == "number" {
                    counter.value = number
                    eventIndex += 1
                    return
                }
                if let key = event.key {
                    let spec: [String: (UInt16, String)] = [
                        "Space": (49, " "), "Enter": (36, "\r"), "Escape": (53, "\u{1b}"), "Tab": (48, "\t"),
                        "Backspace": (51, "\u{7f}"),
                        "ArrowUp": (126, "\u{f700}"), "ArrowDown": (125, "\u{f701}"), "ArrowLeft": (123, "\u{f702}"),
                        "ArrowRight": (124, "\u{f703}"),
                        "Shift+ArrowRight": (124, "\u{f703}"), "Shift+ArrowUp": (126, "\u{f700}"),
                        "a": (0, "a"), "s": (1, "s"), "d": (2, "d"), "f": (3, "f"), "m": (46, "m"), "i": (34, "i"),
                        "l": (37, "l"),
                    ]
                    let info = try XCTUnwrap(spec[key])
                    let types: [NSEvent.EventType] =
                        event.type == "keyDown" ? [.keyDown] : event.type == "keyUp" ? [.keyUp] : [.keyDown, .keyUp]
                    for type in types {
                        let local = try XCTUnwrap(
                            NSEvent.keyEvent(
                                with: type, location: .zero,
                                modifierFlags: key.hasPrefix("Shift+")
                                    ? [.function, .numericPad, .shift]
                                    : key.hasPrefix("Arrow") ? [.function, .numericPad] : [],
                                timestamp: stamp, windowNumber: window.windowNumber,
                                context: nil, characters: info.1, charactersIgnoringModifiers: info.1, isARepeat: false,
                                keyCode: info.0))
                        // AppKit normally checks the window's key equivalents
                        // before forwarding unmatched keys to the first responder.
                        if type == .keyDown && window.performKeyEquivalent(with: local) { continue }
                        window.sendEvent(local)
                    }
                    eventIndex += 1
                    return
                }
                let types: [String: NSEvent.EventType] = [
                    "down": .leftMouseDown, "up": .leftMouseUp, "drag": .leftMouseDragged, "move": .mouseMoved,
                ]
                let type = try XCTUnwrap(types[event.type])
                let location = CGPoint(x: event.x, y: rect.height - event.y)
                let local = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: type, location: location, modifierFlags: [], timestamp: stamp,
                        windowNumber: window.windowNumber, context: nil, eventNumber: eventIndex + 1, clickCount: 1,
                        pressure: type == .leftMouseUp ? 0 : 1))
                NSApplication.shared.sendEvent(local)
                eventIndex += 1
            }
            func now() -> Double { (CACurrentMediaTime() - start) * 1000 }
            var next = 0.0
            let interval = try XCTUnwrap(Double(ProcessInfo.processInfo.environment["GLASS_INTERVAL"] ?? "41.6667"))
            guard interval.isFinite, interval >= 16 else {
                XCTFail("GLASS_INTERVAL must be at least 16 ms")
                return
            }
            while next <= script.duration || eventIndex < script.events.count {
                let eventTime = eventIndex < script.events.count ? script.events[eventIndex].at : .infinity
                let goal = min(eventTime, next)
                // Under load the synchronous image readback can exceed the
                // sample interval. Always let main-actor animation tasks and
                // AppKit run before sending or recording the next event.
                try await Task.sleep(for: .milliseconds(max(1, goal - now())))
                if eventTime <= next {
                    let event = script.events[eventIndex]
                    try send(event)
                    // A slow readback can leave several mouse samples already
                    // queued. Drain those drags in order before the next draw.
                    // Each retains its sample time and actual delivery time.
                    if event.type == "drag" {
                        let receivedThrough = now()
                        while eventIndex < script.events.count,
                            script.events[eventIndex].type == "drag",
                            script.events[eventIndex].at <= receivedThrough
                        {
                            try send(script.events[eventIndex])
                        }
                    }
                    continue
                }
                let stamp = Stamp(target: next, actual: now(), filename: String(format: "%04d.png", frames.count))
                try autoreleasepool {
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
                    host.cacheDisplay(in: rect, to: rep)
                    let data = try XCTUnwrap(rep.bitmapData)
                    let bytes = NSData(bytesNoCopy: data, length: rep.bytesPerRow * rep.pixelsHigh, freeWhenDone: false)
                    try withExtendedLifetime(rep) {
                        let compressed = try bytes.compressed(using: .lz4)
                        frames.append((stamp, compressed))
                    }
                }
                next += interval
                while next < now() - interval { next += interval }
            }
            for (stamp, compressed) in frames {
                try autoreleasepool {
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: rect))
                    let data = try XCTUnwrap(rep.bitmapData)
                    let bytes = try compressed.decompressed(using: .lz4)
                    guard bytes.length == rep.bytesPerRow * rep.pixelsHigh else {
                        XCTFail("The size of a motion frame changed during capture")
                        return
                    }
                    bytes.getBytes(data, length: bytes.length)
                    let rgb = try XCTUnwrap(rep.converting(to: .sRGB, renderingIntent: .relativeColorimetric))
                    let png = try XCTUnwrap(rgb.representation(using: .png, properties: [:]))
                    try png.write(to: dir.appendingPathComponent(stamp.filename))
                }
            }
            window.contentView = nil
            try JSONEncoder().encode(frames.map { $0.0 }).write(to: dir.appendingPathComponent("frames.json"))
            try JSONEncoder().encode(delivered).write(to: dir.appendingPathComponent("events.json"))
            print("Recorded \(script.name) with \(frames.count) frames")
        }
    }

    @MainActor func testOneSlideCannotSubmitTwiceOnReset() async throws {
        _ = NSApplication.shared
        final class Count { var attempts = 0 }
        let calls = Count()
        let controller = GlassActionController()
        let rect = CGRect(x: 0, y: 0, width: 340, height: 136)
        let scene = GlassSlideToConfirm(
            "Confirm", resetAfter: 0.1, hint: false, shimmer: false, size: .xl, controller: controller
        ) {
            calls.attempts += 1
            try await Task.sleep(for: .milliseconds(30))
        }.frame(width: 256).frame(width: rect.width, height: rect.height)
        let host = NSHostingView(rootView: scene)
        host.frame = rect
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(200))
        for attempt in 1...2 {
            for i in 0...12 {
                let kind: NSEvent.EventType = i == 0 ? .leftMouseDown : i == 12 ? .leftMouseUp : .leftMouseDragged
                let event = try XCTUnwrap(
                    NSEvent.mouseEvent(
                        with: kind, location: .init(x: 90 + Double(i) * 15, y: 68),
                        modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                        windowNumber: window.windowNumber,
                        context: nil, eventNumber: i, clickCount: 1, pressure: i == 12 ? 0 : 1))
                NSApplication.shared.sendEvent(event)
                try await Task.sleep(for: .milliseconds(16))
            }
            try await Task.sleep(for: .seconds(1.55))
            XCTAssertEqual(calls.attempts, attempt)
            XCTAssertEqual(controller.state, .idle)
        }
    }
}
#endif
