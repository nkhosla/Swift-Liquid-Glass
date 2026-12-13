import Metal
import SwiftUI

/// Playback for one rectangular wave. A player can be shared by several views.
/// Keep the player in State. Reading progress subscribes a view to active frames.
@MainActor @Observable public final class GlassWavePlayer {
    public private(set) var progress = 0.0
    public private(set) var isPlaying = false
    @ObservationIgnored private var task: Task<Void, Never>?

    public init() {}

    /// Starts from the beginning, or resumes with startingAt: player.progress.
    /// A pause, scrub, reset or new run cancels the old completion.
    public func play(
        style: SweepWave, speed: Double = 1, startingAt: Double = 0, reducedMotion: Bool = false,
        onFinish: (@MainActor () -> Void)? = nil
    ) {
        scrub(startingAt)
        let start = progress
        let seconds = (reducedMotion ? 0.3 : style.duration) / (speed.isFinite && speed > 0 ? speed : 1)
        isPlaying = true
        task = Task { [weak self] in
            await animateFrames { age, _ in
                guard let self else { return false }
                self.progress = clamp(start + age / seconds)
                return self.progress < 1
            }
            guard !Task.isCancelled, let self else { return }
            self.task = nil
            self.isPlaying = false
            onFinish?()
        }
    }
    public func pause() {
        task?.cancel()
        task = nil
        isPlaying = false
    }
    public func scrub(_ progress: Double) {
        pause()
        self.progress = progress.isFinite ? clamp(progress) : 0
    }
    public func reset() { scrub(0) }
}

/// A deterministic wave confined to a card or other local view. Give the images
/// the same aspect ratio as the view, with an opaque background and square
/// corners. Put any controls that should remain sharp in an overlay.
/// Progress is normalized to 0...1. Use a GlassWavePlayer or supply your own time.
@MainActor public struct GlassWave: View {
    public var before, after: CGImage
    public var progress: Double
    public var from: SweepFrom
    public var source: CGRect?
    public var focus: CGPoint?
    public var style: SweepWave
    public var scale: Double?
    public var cornerRadius: Double?
    /// The live surface to reveal during the reduced-motion fade.
    /// Nil keeps the first image underneath the second.
    public var fadeBackground: Color?

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.glassReducedMotion) private var reducedMotion
    @State private var cache = Pictures()

    /// Source and focus are in local points. A nil scale adapts the geometry
    /// using the design size 393 × 852. The radius is in local points.
    public init(
        before: CGImage, after: CGImage, progress: Double, from: SweepFrom = .center,
        source: CGRect? = nil, focus: CGPoint? = nil, style: SweepWave? = nil, scale: Double? = nil,
        cornerRadius: Double? = nil,
        fadeBackground: Color? = nil
    ) {
        self.before = before
        self.after = after
        self.progress = progress
        self.from = from
        self.source = source
        self.focus = focus
        self.style = style ?? .lab(from: from)
        self.scale = scale
        self.cornerRadius = cornerRadius
        self.fadeBackground = fadeBackground
    }

    public var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let radius = clamp(cornerRadius ?? style.cornerRadius, 0, min(size.width, size.height) * 0.5)
            let p = progress.isFinite ? clamp(progress) : 0
            if size.width >= 1, size.height >= 1 {
                ZStack {
                    if p <= 0 {
                        image(before)
                    } else if p >= 1 {
                        image(style.rendering.same ? before : after)
                    } else if reducedMotion {
                        fade(p)
                    } else {
                        let wave = frame(size: size, radius: radius, progress: p)
                        let pair = cache.make(before, after, blur: style.blur, width: wave.width)
                        if let (a, b) = pair {
                            image(wave.radius > wave.crossed && !style.rendering.same ? after : before)
                            let resolution = min(
                                displayScale, sqrt(9_000_000 / (size.width * size.height)),
                                16384 / max(size.width, size.height))
                            GlassWaveLayer(
                                wave: wave, picture: a, revealed: b, scale: resolution, dark: scheme == .dark,
                                local: true)
                        } else {
                            fade(p)
                        }
                    }
                }
                .frame(width: size.width, height: size.height)
                .clipShape(
                    RoundedRectangle(cornerRadius: radius, style: style.rendering.round ? .circular : .continuous))
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func image(_ source: CGImage) -> some View {
        Image(decorative: source, scale: displayScale).resizable()
    }
    @ViewBuilder private func fade(_ p: Double) -> some View {
        if let fadeBackground { fadeBackground } else { image(before) }
        image(style.rendering.same ? before : after).opacity(cubicTiming(p, 0.25, 0.1, 0.25, 1))
    }

    func frame(size: CGSize, radius: Double, progress: Double) -> GlassWaveFrame {
        let k = scale.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? GlassWaveFrame.scale(for: size)
        var options = SweepOptions(from: from, wave: style)
        options.wave.cornerRadius = radius / k
        let rect: CGRect
        if var origin = source {
            if from == .right { origin.origin.x = size.width - origin.maxX }
            if from == .top { origin.origin.y = size.height - origin.maxY }
            rect = origin
        } else {
            switch from {
            case .center:
                rect = CGRect(x: size.width / 2 - 29 * k, y: size.height / 2 - 29 * k, width: 58 * k, height: 58 * k)
            case .left, .right:
                let length = min(size.height / 2, 240 * k)
                rect = CGRect(x: -20 * k, y: (size.height - length) / 2, width: 40 * k, height: length)
            case .bottom, .top:
                let length = max(1, min(size.width - 48 * k, 345 * k))
                rect = CGRect(x: (size.width - length) / 2, y: size.height - 82 * k, width: length, height: 58 * k)
            }
        }
        options.focus = focus
        return GlassWaveFrame(
            size: size, at: rect, options: options, time: progress * style.duration, designScale: k, source: rect)
    }

    /// Reuse the same six textures across frames. Rebuild when the user
    /// supplies a new image, changes the blur or resizes the wave.
    @MainActor private final class Pictures {
        var pair: (GlassPicture, GlassPicture)?
        var previousWidth = 0.0, previousBlur = 0.0
        func make(_ a: CGImage, _ b: CGImage, blur: Double, width: Double) -> (GlassPicture, GlassPicture)? {
            if let pair, pair.0.image === a, pair.1.image === b, previousBlur == blur, previousWidth == width {
                return pair
            }
            pair = nil
            guard let left = GlassPicture(a, sigma: max(7, blur), scale: Double(a.width) / width),
                let right = GlassPicture(b, sigma: max(7, blur), scale: Double(b.width) / width)
            else { return nil }
            pair = (left, right)
            previousBlur = blur
            previousWidth = width
            return pair
        }
    }
}

/// Shared optical front and particles for page transitions and local waves.
@MainActor struct GlassWaveLayer: View {
    let wave: GlassWaveFrame
    let picture, revealed: GlassPicture?
    let scale: Double, dark: Bool
    var local = false

    private func render() -> CGImage? {
        let after = revealed ?? picture
        let pixels = CGSize(width: (wave.size.width * scale).rounded(), height: (wave.size.height * scale).rounded())
        var u = wave.uniforms(pixels: pixels, dark: dark, texture: picture != nil, same: revealed == nil)
        if local {
            let render = wave.style.rendering
            if render.alpha && render.floor == nil { u.uFloor = vec(wave.handover) }
            u.uRelease = vec(max(0, render.release ?? 0))
        }
        let empty: [MTLTexture?] = [nil, nil, nil]
        let layers = (picture?.textures ?? empty) + (after?.textures ?? empty)
        return GlassRenderer.shared?.render(
            .wave, size: pixels, uniforms: u, textures: layers, dots: wave.dots(pixels: pixels))
    }
    var body: some View {
        ZStack {
            if let frame = render() {
                Image(decorative: frame, scale: scale).resizable()
            }
        }.frame(width: wave.size.width, height: wave.size.height)
    }
}
