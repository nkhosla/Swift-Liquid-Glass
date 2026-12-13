import SwiftUI

/// Choose a source for all the lenses in one scene. A mounted background is
/// hosted separately so the glass can never capture itself or another window.
public enum GlassBackdropSampling {
    /// Rasterize the supplied SwiftUI background on demand, up to 2×.
    case rendered
    /// Sample the mounted background including scrolling and native views.
    /// The maximum display scale and capture rate are independent of lens
    /// resolution. A zero rate captures once after layout or a resize.
    case mounted(framesPerSecond: Double = 30, scale: Double = 1)
    /// Use an app-supplied image covering the bounds of the background.
    /// Supply a new image as your content changes.
    case image(CGImage)
}

@MainActor final class MountedReader {
    var capture: ((Double) -> CGImage?)?
}

/// Keep the state driving the foreground separate from the hosted view.
/// Feeding the snapshot back into the host could restart its animations.
@MainActor struct MountedBackdrop<Background: View, Content: View>: View {
    let picture: Background
    let foreground: Content
    let bounds: CGRect
    let color: Color
    let interactive: Bool
    let rate, scale: Double
    @State private var reader = MountedReader()

    var body: some View {
        SampledForeground(
            content: foreground, reader: reader, bounds: bounds, color: color, rate: rate, requestedScale: scale
        )
        .background {
            BackdropHost(picture: picture, reader: reader)
                .allowsHitTesting(interactive)
        }
    }
}

struct CaptureSchedule: Equatable {
    let size: CGSize
    let scale, rate: Double
    let active: Bool
    let scheme: ColorScheme
    init(size: CGSize, requestedScale: Double, displayScale: Double, rate: Double, active: Bool, scheme: ColorScheme) {
        self.size = size
        self.scheme = scheme
        self.active = active
        let desired = requestedScale.isFinite ? requestedScale : 1
        // Limit temporary captures for very large windows while preserving aspect ratio.
        let budget = sqrt(4_194_304 / max(1, size.width * size.height))
        self.scale = min(clamp(desired, 0.25, max(1, displayScale)), budget)
        self.rate = rate.isFinite && rate > 0 ? clamp(rate, 1, 120) : 0
    }

    // The requested rate is an upper bound. Capturing the hierarchy is a
    // main-thread operation. When it costs more than half a frame, reserve
    // equal time for input and layout before sampling again.
    func delay(after elapsed: Double, captured: Bool) -> TimeInterval {
        let interval = captured ? 1 / max(1, rate) : 0.1
        let cost = elapsed.isFinite ? max(0, elapsed) : 0
        return max(interval - cost, min(cost, 0.5))
    }
}

@MainActor struct SampledForeground<Content: View>: View {
    private struct Request: Equatable {
        var schedule: CaptureSchedule
        var origin: CGPoint
        var identity: ObjectIdentifier?
        var revision: UInt64
    }
    let content: Content
    let reader: MountedReader
    let bounds: CGRect
    let color: Color
    let rate, requestedScale: Double
    var external: GlassBackdropSource? = nil
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.displayScale) private var displayScale
    @Environment(\.colorScheme) private var scheme
    @State private var last: CGImage?

    var body: some View {
        let schedule = CaptureSchedule(
            size: bounds.size, requestedScale: requestedScale, displayScale: displayScale,
            rate: rate, active: phase == .active && !opaque, scheme: scheme)
        let source = GlassSource(bounds: bounds, color: color, pushed: true) { [last] in last }
        content.environment(\.glassSource, source).glassSurface(color)
            .modifier(ReflectionHost(source: source))
            .task(
                id: Request(
                    schedule: schedule, origin: external == nil ? .zero : bounds.origin,
                    identity: external.map(ObjectIdentifier.init), revision: external?.revision ?? 0)
            ) {
                await record(schedule)
            }
    }

    private func record(_ schedule: CaptureSchedule) async {
        guard schedule.size.width > 0, schedule.size.height > 0, schedule.scale > 0 else { return }
        // Wait for native layout. A platform view can join the window a few
        // turns after SwiftUI creates its representable.
        var previous: CFData?
        var attempts = 0
        do {
            try await Task.sleep(for: .milliseconds(16))
            while !Task.isCancelled {
                let start = CACurrentMediaTime()
                let captured = autoreleasepool { () -> Bool in
                    guard let frame = reader.capture?(schedule.scale) else {
                        if external != nil && last != nil {
                            last = nil
                            previous = nil
                        }
                        return false
                    }
                    let bytes = frame.dataProvider?.data
                    if let previous, let bytes, CFEqual(previous, bytes) { return true }
                    previous = bytes
                    last = frame
                    return true
                }
                attempts += 1
                if !schedule.active || schedule.rate == 0 {
                    if captured || attempts >= 10 { return }
                }
                let pause = schedule.delay(after: CACurrentMediaTime() - start, captured: captured)
                try await Task.sleep(for: .seconds(pause))
            }
        } catch { return }
    }
}

@MainActor private struct BackdropHost<Picture: View> {
    let picture: Picture
    let reader: MountedReader

    func root(_ environment: EnvironmentValues) -> AnyView {
        AnyView(
            picture.frame(maxWidth: .infinity, maxHeight: .infinity)
                .environment(\.glassSource, nil).environment(\.glassReflectionSource, nil)
                .environment(\.self, environment))
    }
}

#if os(macOS)
extension BackdropHost: NSViewRepresentable {
    func makeNSView(context: Context) -> NSHostingView<AnyView> {
        let view = NSHostingView(rootView: root(context.environment))
        view.sizingOptions = []
        reader.capture = { [weak view] scale in
            guard let view, view.window != nil else { return nil }
            return GlassViewSnapshot.image(in: view, rect: view.bounds, scale: scale)
        }
        return view
    }
    func updateNSView(_ view: NSHostingView<AnyView>, context: Context) {
        view.rootView = root(context.environment)
    }
}
#else
extension BackdropHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> UIHostingController<AnyView> {
        let host = UIHostingController(rootView: root(context.environment))
        host.safeAreaRegions = []
        host.view.isOpaque = false
        host.view.backgroundColor = .clear
        reader.capture = { [weak host] scale in
            guard let view = host?.viewIfLoaded, view.window != nil else { return nil }
            return GlassViewSnapshot.image(in: view, rect: view.bounds, scale: scale)
        }
        return host
    }
    func updateUIViewController(_ host: UIHostingController<AnyView>, context: Context) {
        host.rootView = root(context.environment)
    }
}
#endif
