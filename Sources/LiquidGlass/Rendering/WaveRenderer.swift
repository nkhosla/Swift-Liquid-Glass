// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.
import Metal
import SwiftUI

/// A point-space Metal renderer for custom transitions or offscreen frames.
/// Use GlassWave for normal SwiftUI playback. Here you control screen uploads,
/// incremental patches, blur updates, the optical front and individual dots.
/// Call on the main actor. The most recent result is available as `image`.
@MainActor @Observable public final class GlassWaveRenderer {
    public enum Screen: Sendable, Hashable { case content, revealed }
    private struct Picture {
        var sharp, near, far: MTLTexture
        var layers: [MTLTexture?] { [sharp, near, far] }
    }
    @ObservationIgnored private var screens: [Screen: Picture] = [:]
    public private(set) var size = CGSize(width: 1, height: 1)
    public private(set) var scale = 2.0
    public private(set) var blur = 7.0
    public private(set) var image: CGImage?
    public private(set) var isDisposed = false
    public var options: GlassWaveRendering
    public var isAvailable: Bool { !isDisposed && GlassRendering.isMetalAvailable }
    public var maxTextureSize: Int { isAvailable ? 16384 : 0 }

    /// Size and blur are specified in design points. Scale is the number
    /// of output pixels per point and can differ from either input's scale.
    public init(
        size: CGSize, scale: Double = 2,
        options: GlassWaveRendering = .init(alpha: false, round: false)
    ) {
        self.options = options
        setSize(size, scale: scale)
    }

    /// Resize the output independently of the uploaded pictures.
    @discardableResult public func setSize(_ size: CGSize, scale: Double? = nil) -> Bool {
        let next = scale ?? self.scale
        let width = (size.width * next).rounded(), height = (size.height * next).rounded()
        guard !isDisposed, size.width.isFinite, size.height.isFinite,
            size.width > 0, size.height > 0, next.isFinite, next > 0,
            width >= 1, height >= 1, max(width, height) <= 16384, width * height <= 16_000_000
        else { return false }
        self.size = size
        self.scale = next
        return true
    }

    public func has(_ screen: Screen) -> Bool { screens[screen] != nil }

    /// Upload one of the two screens. A missing revealed picture makes the
    /// wave show the content on both sides. A transparent renderer can also
    /// draw the wave colors and particles without any screen.
    @discardableResult public func setScreen(
        _ source: CGImage, for screen: Screen = .content, blur radius: Double? = nil
    ) -> Bool {
        let amount = radius ?? blur
        guard isAvailable, amount.isFinite, amount >= 0, let renderer = GlassRenderer.shared,
            let sharp = renderer.texture(source),
            let updated = filtered(sharp, radius: amount, by: renderer, replacing: screens[screen])
        else { return false }
        screens[screen] = updated
        blur = amount
        return true
    }

    private func filtered(
        _ sharp: MTLTexture, radius: Double, by renderer: GlassRenderer, replacing old: Picture?
    ) -> Picture? {
        let density = Double(sharp.width) / size.width
        guard let near = renderer.waveBlur(sharp, radius: 7, scale: density, reusing: old?.near) else { return nil }
        let far: MTLTexture
        if radius > 7 {
            let prior = old.flatMap { $0.far === near ? nil : $0.far }
            guard let distant = renderer.waveBlur(sharp, radius: radius, scale: density, reusing: prior)
            else { return nil }
            far = distant
        } else {
            far = near
        }
        return Picture(sharp: sharp, near: near, far: far)
    }

    public func clearScreen(_ screen: Screen) { screens[screen] = nil }

    /// Update a rectangle of the sharp picture at a top-left pixel origin.
    /// Apply any number of patches, then call reblur(_:) once per screen.
    @discardableResult public func patchScreen(
        _ screen: Screen, source: CGImage, x: Int, y: Int
    ) -> Bool {
        guard let target = screens[screen]?.sharp, x >= 0, y >= 0,
            x <= target.width - source.width, y <= target.height - source.height,
            let renderer = GlassRenderer.shared,
            let patch = renderer.texture(source, mipmapped: false),
            let command = renderer.queue.makeCommandBuffer(), let encoder = command.makeBlitCommandEncoder()
        else { return false }
        // A GPU blit stays ordered with earlier readers of the sharp texture.
        encoder.copy(
            from: patch, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: source.width, height: source.height, depth: 1),
            to: target, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin(x: x, y: y, z: 0))
        if target.mipmapLevelCount > 1 { encoder.generateMipmaps(for: target) }
        encoder.endEncoding()
        command.commit()
        return true
    }

    @discardableResult public func reblur(_ screen: Screen) -> Bool {
        guard let renderer = GlassRenderer.shared, let previous = screens[screen],
            let next = filtered(previous.sharp, radius: blur, by: renderer, replacing: previous)
        else { return false }
        screens[screen] = next
        return true
    }

    /// Change the far blur of both screens without uploading them again.
    @discardableResult public func setBlur(_ radius: Double) -> Bool {
        guard !isDisposed, radius.isFinite, radius >= 0, let renderer = GlassRenderer.shared else { return false }
        guard radius != blur else { return true }
        var updated = screens
        for (key, picture) in screens {
            let far: MTLTexture
            if radius > 7 {
                let density = Double(picture.sharp.width) / size.width
                let prior = picture.near === picture.far ? nil : picture.far
                guard let distant = renderer.waveBlur(picture.sharp, radius: radius, scale: density, reusing: prior)
                else { return false }
                far = distant
            } else {
                far = picture.near
            }
            updated[key]?.far = far
        }
        screens = updated
        blur = radius
        return true
    }

    /// Clear only the last presented image. Uploaded screens remain available.
    public func clear() { image = nil }

    /// Release both screens and end this renderer's lifetime. Metal programs
    /// shared with other effects remain available to them.
    public func dispose() {
        clear()
        screens.removeAll()
        isDisposed = true
    }

    /// Compile the filters and exercise the complete draw, leaving image nil.
    @discardableResult public func prime(
        front: GlassWaveFront, style: SweepWave, lumps: [SIMD3<Float>]? = nil,
        dots: [SIMD3<Float>] = [], options: GlassWaveRendering? = nil, theme: ColorScheme = .light
    ) -> Bool {
        defer { clear() }
        guard GlassRenderer.shared?.pipeline(.waveFilter) != nil else { return false }
        return draw(front: front, style: style, lumps: lumps, dots: dots, frame: options ?? self.options, theme: theme)
            != nil
    }

    /// Draw an optical front. Pass seven custom rim samples or omit them to
    /// derive them from the front's time. Each dot is a packed (x,y,size + alpha)
    /// triple from SweepWave.dots or GlassWaveSpot.packed. Passing nil for the
    /// front clears a transparent overlay or shows the unmodified content.
    @discardableResult public func render(
        front: GlassWaveFront?, style: SweepWave, lumps: [SIMD3<Float>]? = nil,
        dots: [SIMD3<Float>] = [], options: GlassWaveRendering? = nil, theme: ColorScheme = .light
    ) -> CGImage? {
        image = draw(front: front, style: style, lumps: lumps, dots: dots, frame: options ?? self.options, theme: theme)
        return image
    }

    private func draw(
        front: GlassWaveFront?, style: SweepWave, lumps: [SIMD3<Float>]?,
        dots: [SIMD3<Float>], frame: GlassWaveRendering, theme: ColorScheme
    ) -> CGImage? {
        let content = screens[.content]
        guard isAvailable, frame.alpha ? front != nil : content != nil, lumps == nil || lumps?.count == 7
        else { return nil }
        let revealed = frame.same ? content : (screens[.revealed] ?? content)
        let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        var style = style
        style.rendering = frame
        style.rendering.release = frame.release ?? 0
        let wave = GlassWaveFrame(
            size: size, at: .zero, options: .init(from: .center, wave: style),
            time: front?.time ?? 0, designScale: 1)
        var uniforms = wave.uniforms(
            pixels: pixels, dark: theme == .dark, texture: content != nil,
            same: frame.same || screens[.revealed] == nil, front: front, lumps: lumps)
        if front == nil {
            uniforms.uLive = .zero
            uniforms.uRevealed = .zero
        }
        let black: [MTLTexture?] = [nil, nil, nil]
        let layers = (content?.layers ?? black) + (revealed?.layers ?? black)
        let particleData: GlassWaveDots?
        if front != nil, !dots.isEmpty {
            let density = pixels.width / size.width
            let pointSize = ceil((style.particleSize + 1) * density) + 2
            guard pointSize.isFinite, pointSize > 0 else { return nil }
            particleData = .init(
                geometry: vec(size.width, size.height, density, pointSize),
                values: dots.map { V4($0, 0) })
        } else {
            particleData = nil
        }
        return GlassRenderer.shared?.render(
            .wave, size: pixels, uniforms: uniforms, textures: layers, dots: particleData, deferReadback: false)
    }
}
