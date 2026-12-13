#if os(iOS) && DEBUG && targetEnvironment(simulator)
import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

/// Opt-in XCUITest fixture. Records only this gallery's own UIWindow on a
/// simulator. It neither recognizes gestures nor delays the underlying controls.
struct TouchFixture: ViewModifier {
    let name: String?
    let demo: String
    let duration: Double?
    @State private var result: String?

    @ViewBuilder func body(content: Content) -> some View {
        if let name, let duration, (500...10000).contains(duration), name.hasPrefix("touch-"),
            name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" })
        {
            content
                .environment(\.galleryDate, EnvironmentValues.fixtureDate)
                .environment(\.displayScale, 2)
                .environment(\.locale, Locale(identifier: "en_US"))
                .ignoresSafeArea()
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .background { Recorder(name: name, demo: demo, duration: duration) { result = $0 } }
                .overlay {
                    if let result {
                        Text(result).accessibilityIdentifier("recording.done")
                    }
                }
        } else {
            content
        }
    }
}

private struct Recorder: UIViewRepresentable {
    let name: String
    let demo: String
    let duration: Double
    let completion: (String) -> Void

    struct Frame: Encodable {
        var filename: String
        var actual: Double
    }
    struct Input: Encodable {
        var type: String
        var at: Double
        var delivered: Double
        var x, y: Double
    }
    struct Recording: Encodable {
        var name, demo: String
        var viewport: [Int]
        var events: [Input]
        var duration: Double
    }
    final class Observer: UIGestureRecognizer {
        weak var source: Source?
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
        override func touchesBegan(_ t: Set<UITouch>, with event: UIEvent) { source?.observe(t.first, "down") }
        override func touchesMoved(_ t: Set<UITouch>, with event: UIEvent) { source?.observe(t.first, "move") }
        override func touchesEnded(_ t: Set<UITouch>, with event: UIEvent) {
            source?.observe(t.first, "up")
            state = .failed
        }
        override func touchesCancelled(_ t: Set<UITouch>, with event: UIEvent) {
            source?.observe(t.first, "cancel")
            state = .failed
        }
    }
    final class Source: UIView {
        let observer = Observer(target: nil, action: nil)
        let writer = DispatchQueue(label: "dev.liquidglass.test.png")
        var link: CADisplayLink?
        var options: Recorder?
        var renderer: UIGraphicsImageRenderer?
        var folder: URL?
        var recent = [(Double, CGImage)]()
        var start: Double?
        var frames = [Frame]()
        var events = [Input]()
        override func didMoveToWindow() {
            super.didMoveToWindow()
            stop()
            guard let window, let options, start == nil else { return }
            do {
                let destination = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
                )
                .appending(path: "TouchMotion", directoryHint: .isDirectory)
                .appending(path: options.name, directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
                folder = destination
            } catch {
                options.completion(error.localizedDescription)
                return
            }
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            format.opaque = true
            format.preferredRange = .standard
            renderer = UIGraphicsImageRenderer(size: window.bounds.size, format: format)
            observer.source = self
            observer.delaysTouchesBegan = false
            observer.delaysTouchesEnded = false
            observer.cancelsTouchesInView = false
            window.addGestureRecognizer(observer)
            let timer = CADisplayLink(target: self, selector: #selector(sample))
            timer.preferredFramesPerSecond = 30
            timer.add(to: .main, forMode: .common)
            link = timer
        }
        func stop() {
            link?.invalidate()
            link = nil
            observer.view?.removeGestureRecognizer(observer)
            recent.removeAll()
        }
        func observe(_ touch: UITouch?, _ type: String) {
            let now = CACurrentMediaTime()
            guard let touch, let window, link != nil else { return }
            if start == nil, type == "down", let first = recent.first {
                start = first.0
                for (time, image) in recent { enqueue(image, time) }
                recent.removeAll()
            }
            guard let start else { return }
            let p = touch.location(in: window)
            // DragGesture reads the hardware sample time. The main thread
            // may receive several events together after rendering a frame.
            let sampled = (touch.timestamp - start) * 1000
            let delivered = (now - start) * 1000
            let stamp = sampled >= 0 && abs(sampled - delivered) < 1000 ? sampled : delivered
            let time = max(events.last?.at ?? 0, stamp)
            events.append(Input(type: type, at: time, delivered: delivered, x: p.x, y: p.y))
        }
        @objc func sample() {
            guard let options, let window, let renderer else { return }
            let now = CACurrentMediaTime()
            let image = renderer.image { context in
                (window.layer.presentation() ?? window.layer).render(in: context.cgContext)
            }
            guard let cgImage = image.cgImage else { return }
            guard let start, let first = events.first else {
                // Keep real pre-roll frames so playback begins at rest.
                recent.append((now, cgImage))
                recent.removeAll(where: { now - $0.0 > 0.22 })
                return
            }
            enqueue(cgImage, now)
            if (now - start) * 1000 >= first.at + options.duration { finish(window, options) }
        }
        func enqueue(_ image: CGImage, _ now: Double) {
            guard let start, let folder else { return }
            let name = String(format: "%04d.png", frames.count)
            frames.append(Frame(filename: name, actual: (now - start) * 1000))
            let url = folder.appending(path: name)
            writer.async {
                autoreleasepool {
                    guard
                        let out = CGImageDestinationCreateWithURL(
                            url as CFURL, UTType.png.identifier as CFString, 1, nil)
                    else { preconditionFailure("PNG destination unavailable") }
                    CGImageDestinationAddImage(out, image, nil)
                    precondition(CGImageDestinationFinalize(out), "Could not write a frame")
                }
            }
        }
        func finish(_ window: UIWindow, _ options: Recorder) {
            stop()
            guard let folder, let last = frames.last else { return }
            let rect = window.bounds
            let info = Recording(
                name: options.name, demo: options.demo, viewport: [Int(rect.width), Int(rect.height)], events: events,
                duration: last.actual)
            writer.sync {}
            do {
                let encoder = JSONEncoder()
                try encoder.encode(info).write(to: folder.appending(path: "events.json"), options: .atomic)
                try encoder.encode(frames).write(to: folder.appending(path: "frames.json"), options: .atomic)
                options.completion("Recorded " + options.name)
            } catch { options.completion(error.localizedDescription) }
        }
    }
    func makeUIView(context: Context) -> Source {
        let view = Source()
        view.options = self
        view.isUserInteractionEnabled = false
        return view
    }
    func updateUIView(_ view: Source, context: Context) {}
    static func dismantleUIView(_ uiView: Source, coordinator: ()) { uiView.stop() }
}
#endif
