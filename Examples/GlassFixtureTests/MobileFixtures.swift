import SwiftUI
import UIKit
@testable import LiquidGlass
import XCTest
@testable import GlassGalleryIOS

/// Hosted on the simulator, independently of the Mac snapshot suite.
/// Capture the complete UIHostingController so UIKit controls participate.
final class MobileFixtures: XCTestCase {
    @MainActor func testUIKitControlEvents() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.windowLevel = .normal + 1
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        var change: Binding<Bool>?
        var activate: (() -> Void)?
        let toggle = GlassNativeControl(value: false) { binding in
            GlassSwitch(checked: binding, label: "Sound").onAppear { change = binding }
        }
        let button = GlassNativeControl { action in
            GlassButton("Play", action: action).onAppear { activate = action }
        }
        var edits = 0, taps = 0
        toggle.addAction(UIAction { _ in edits += 1 }, for: .valueChanged)
        button.addAction(UIAction { _ in taps += 1 }, for: .primaryActionTriggered)
        toggle.frame = CGRect(x: 40, y: 100, width: 230, height: 65)
        button.frame = CGRect(x: 40, y: 180, width: 140, height: 65)
        root.view.addSubview(toggle)
        root.view.addSubview(button)
        root.view.layoutIfNeeded()
        for _ in 0..<40 where change == nil || activate == nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(root.children.count, 2)
        XCTAssertGreaterThan(button.sizeThatFits(.init(width: 400, height: 80)).width, 30)
        let edit = try XCTUnwrap(change)
        edit.wrappedValue = true
        XCTAssertTrue(toggle.value)
        try XCTUnwrap(activate)()
        XCTAssertEqual(taps, 1)
        XCTAssertEqual(edits, 1)
        toggle.value = false
        toggle.isEnabled = false
        button.isEnabled = false
        edit.wrappedValue = true
        activate?()
        XCTAssertFalse(toggle.value)
        XCTAssertEqual(taps, 1)
        XCTAssertEqual(edits, 1)
        toggle.removeFromSuperview()
        button.removeFromSuperview()
        XCTAssertTrue(root.children.isEmpty)
    }

    @MainActor func testUIKitHosting() async throws {
        let first = UIViewController(), second = UIViewController()
        let button = GlassHostingView(rootView: GlassButton("Play") {})
        first.view.addSubview(button)
        XCTAssertEqual(first.children.count, 1)
        XCTAssertTrue(first.children.first?.view.superview === button)
        let width = button.sizeThatFits(.init(width: 580, height: 100)).width
        XCTAssertGreaterThan(width, 36)
        button.rootView = GlassButton("Play another track") {}
        XCTAssertGreaterThan(button.sizeThatFits(.init(width: 580, height: 100)).width, width)
        second.view.addSubview(button)
        XCTAssertTrue(first.children.isEmpty)
        XCTAssertEqual(second.children.count, 1)
        button.removeFromSuperview()
        XCTAssertTrue(second.children.isEmpty)
        XCTAssertTrue(button.subviews.isEmpty)
    }

    @MainActor func testLight() async throws { try await record(dark: false) }
    @MainActor func testDark() async throws { try await record(dark: true) }

    @MainActor func testLight3x() async throws { try await record(dark: false, scale: 3) }
    @MainActor func testDark3x() async throws { try await record(dark: true, scale: 3) }

    @MainActor private func record(dark: Bool, scale: CGFloat = 2) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let tablet = UIDevice.current.userInterfaceIdiom == .pad
        try XCTSkipIf(tablet && scale > 2, "iPad comparisons use the display's native 2× scale")
        let size = tablet ? CGSize(width: 820, height: 1180) : CGSize(width: 402, height: 874)
        if tablet { XCTAssertEqual(scene.screen.scale, 2) }
        let rect = CGRect(origin: .zero, size: size)
        window.windowLevel = .normal + 1
        window.overrideUserInterfaceStyle = dark ? .dark : .light
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        let fixtures = Family.all.flatMap(\.demos)
        XCTAssertGreaterThanOrEqual(fixtures.count, 56)
        let requested = ProcessInfo.processInfo.environment["GLASS_FIXTURES"] ?? "all"
        let selected = Set(requested.split(separator: ",").map(String.init))
        let cases = selected.contains("all") ? fixtures : fixtures.filter { selected.contains($0.id) }
        guard !cases.isEmpty, selected.contains("all") || cases.count == selected.count else {
            return XCTFail("Unknown fixture selection \(requested)")
        }
        for demo in cases {
            let stage = DemoStage(demo: demo)
                .frame(width: rect.width, height: rect.height)
                .environment(\.colorScheme, dark ? .dark : .light)
                .environment(\.displayScale, scale)
                .environment(\.scenePhase, .active)
                .environment(\.galleryDate, EnvironmentValues.fixtureDate)
                .environment(\.locale, Locale(identifier: "en_US"))
                .ignoresSafeArea()
            let host = UIHostingController(rootView: stage)
            host.safeAreaRegions = []
            root.addChild(host)
            host.view.frame = rect
            root.view.addSubview(host.view)
            host.didMove(toParent: root)
            host.view.layoutIfNeeded()
            let wait =
                demo.family == "date-reel"
                ? 5.0 : ["carousel", "action-button", "sweep"].contains(demo.family) ? 1.75 : 0.71
            try await Task.sleep(for: .seconds(wait))
            try autoreleasepool {
                host.view.layoutIfNeeded()
                let data = renderer.pngData { context in
                    if !host.view.drawHierarchy(in: rect, afterScreenUpdates: true) {
                        host.view.layer.render(in: context.cgContext)
                    }
                }
                let recording = try XCTUnwrap(UIImage(data: data)?.cgImage)
                XCTAssertEqual(recording.width, Int(rect.width * scale))
                XCTAssertEqual(recording.height, Int(rect.height * scale))
                let file = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
                file.name = (tablet ? "ipad-" : scale == 3 ? "3x-" : "") + (dark ? "dark-" : "light-") + demo.id
                file.lifetime = .keepAlways
                add(file)
            }
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
    }
}

@MainActor private final class MobileBackground {
    weak var swatch: UIView?
    var image: CGImage?
    var pixels: [UInt8]?
    var updates = 0
    struct Native: UIViewRepresentable {
        let test: MobileBackground
        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.backgroundColor = .red
            test.swatch = view
            return view
        }
        func updateUIView(_ view: UIView, context: Context) {}
    }
    struct Foreground: View {
        let test: MobileBackground
        @Environment(\.glassSource) private var source
        var body: some View {
            Color.green
                .overlay { GlassLayer(tint: 0.1).frame(width: 64, height: 40) }
                .onChange(of: source?.id, initial: true) { _, _ in
                    test.image = source?.image()
                    test.pixels = source?.glance()
                    test.updates += 1
                }
        }
    }
}

extension MobileFixtures {
    @MainActor func testMountedUIKitBackdrop() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let test = MobileBackground()
        let view = GlassScene(sampling: .mounted(framesPerSecond: 24, scale: 1)) {
            MobileBackground.Native(test: test)
        } content: {
            MobileBackground.Foreground(test: test)
        }.frame(width: 128, height: 80).environment(\.scenePhase, .active)
        let host = UIHostingController(rootView: view)
        window.windowLevel = .normal + 1
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(450))
        let image = try XCTUnwrap(test.image)
        XCTAssertEqual(image.width, 128)
        XCTAssertEqual(image.height, 80)
        let red = try XCTUnwrap(test.pixels)
        XCTAssertGreaterThan(red[2], 225)
        XCTAssertLessThan(red[1], 65)
        XCTAssertLessThan(red[0], 65)
        let swatch = try XCTUnwrap(test.swatch)
        swatch.backgroundColor = .blue
        try await Task.sleep(for: .milliseconds(350))
        let blue = try XCTUnwrap(test.pixels)
        XCTAssertGreaterThan(blue[0], 225)
        XCTAssertLessThan(blue[1], 65)
        XCTAssertLessThan(blue[2], 65)
        let count = test.updates
        try await Task.sleep(for: .milliseconds(160))
        XCTAssertEqual(test.updates, count)
    }
}

extension MobileFixtures {
    @MainActor func testUIKitSiblingBackdrop() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let container = UIViewController()
        window.rootViewController = container
        window.windowLevel = .normal + 1
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        let root = UIView(frame: CGRect(x: 34, y: 108, width: 200, height: 180))
        root.backgroundColor = .red
        let blue = UIView(frame: CGRect(x: 32, y: 22, width: 80, height: 40))
        blue.backgroundColor = .blue
        root.addSubview(blue)
        container.view.addSubview(root)
        let check = MobileBackground()
        let source = GlassBackdropSource(root)
        let view = MobileBackground.Foreground(test: check)
            .glassBackdrop(from: source, framesPerSecond: 0, scale: 1, reach: 10)
            .frame(width: 80, height: 40)
            .environment(\.scenePhase, .active)
        let host = GlassHostingView(rootView: view)
        host.frame = root.convert(blue.frame, to: container.view)
        container.view.addSubview(host)
        container.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(450))
        let initial = try XCTUnwrap(check.image)
        XCTAssertEqual(initial.width, 100)
        XCTAssertEqual(initial.height, 60)
        let data = try XCTUnwrap(check.pixels)
        let center = 4 * (13 * 4 + 6)
        XCTAssertGreaterThan(data[2], 204)
        XCTAssertGreaterThan(data[center], 220)
        XCTAssertLessThan(data[center + 2], 20)
        XCTAssertNil(GlassBackdropSource(container.view).sample(from: host, reach: 0, scale: 1))
        XCTAssertNil(source.sample(from: blue, reach: 0, scale: 1))
        let crop = try XCTUnwrap(source.image(in: blue.frame, scale: 2))
        XCTAssertEqual(crop.width, 160)
        XCTAssertEqual(crop.height, 80)
        blue.backgroundColor = .red
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertTrue(check.image === initial)
        source.options.cacheKey = "new"
        try await Task.sleep(for: .milliseconds(280))
        let refreshed = try XCTUnwrap(check.pixels)
        XCTAssertLessThan(refreshed[center], 30)
        XCTAssertGreaterThan(refreshed[center + 2], 220)
        source.options.skip = { $0 === blue }
        try await Task.sleep(for: .milliseconds(280))
        let masked = try XCTUnwrap(check.pixels)
        XCTAssertEqual(masked[center + 3], 0)
        XCTAssertTrue(blue.superview === root)
        XCTAssertFalse(blue.isHidden)
    }
}
