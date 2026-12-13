// Adapted from Distortion Waves 0.1.0. Copyright (c) 2026 Jakub Antalik.
// MIT license. See Notices/ThirdPartyNotices.md in the LiquidGlass bundle.
import Foundation
import Metal

struct WaveFilterUniforms {
    var reciprocalSize: SIMD2<Float>
    var step = SIMD2<Float>.zero
    var sigma: Float = 0
    var lod: Float
}

extension GlassRenderer {
    /// Keep the standard deviation near five texels after the first pass.
    /// The picture can live in one of the renderer's two screen slots. The
    /// scratch attachment is shared only within the ordered command queue.
    func waveBlur(
        _ source: MTLTexture, radius: Double, scale: Double, reusing previous: MTLTexture? = nil
    ) -> MTLTexture? {
        let sigma = radius * scale
        guard sigma.isFinite, sigma > 0, let pipeline = pipeline(.waveFilter),
            let command = queue.makeCommandBuffer()
        else { return nil }
        let factor = max(1, (sigma / 5).rounded())
        let w = max(1, Int((Double(source.width) / factor).rounded()))
        let h = max(1, Int((Double(source.height) / factor).rounded()))
        guard let scratch = target(width: w, height: h) else { return nil }
        let picture: MTLTexture
        if let previous, previous !== source, previous !== scratch,
            previous.width == w, previous.height == h, previous.usage.contains(.renderTarget)
        {
            picture = previous
        } else {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            guard let next = device.makeTexture(descriptor: d) else { return nil }
            picture = next
        }
        var u = WaveFilterUniforms(
            reciprocalSize: SIMD2(1 / Float(w), 1 / Float(h)), lod: Float(log2(factor)))
        guard encode(command, to: picture, pipeline: pipeline, uniforms: u, textures: [source]) else { return nil }
        u.sigma = Float(max(0.01, sigma / factor))
        u.step = SIMD2(u.reciprocalSize.x, 0)
        guard encode(command, to: scratch, pipeline: pipeline, uniforms: u, textures: [picture]) else { return nil }
        u.step = SIMD2(0, u.reciprocalSize.y)
        guard encode(command, to: picture, pipeline: pipeline, uniforms: u, textures: [scratch]) else { return nil }
        command.commit()
        return picture
    }
}
