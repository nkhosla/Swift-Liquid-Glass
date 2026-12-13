import MetalPerformanceShaders

/// Successive blur ramps share one command buffer with the lens. There is
/// no intermediate CPU readback and the live middle slide stays interactive.
@MainActor struct GlassEdgeBlur {
    let edge, radius, scale: Double
    let layers: Int
    let vertical: Bool

    func apply(_ command: MTLCommandBuffer, _ source: MTLTexture) -> MTLTexture? {
        guard radius > 0, edge > 0, let renderer = GlassRenderer.shared,
            let pipeline = renderer.pipeline(.edgeBlend)
        else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: source.width, height: source.height, mipmapped: false)
        d.usage = [.shaderRead, .shaderWrite, .renderTarget]
        d.storageMode = .private
        guard let soft = renderer.device.makeTexture(descriptor: d),
            let blended = renderer.device.makeTexture(descriptor: d)
        else { return nil }
        let axes = Double(vertical ? source.height : source.width)
        let n = max(1, min(8, layers)), step = edge * scale / Double(n)
        var current = source, other = blended
        for i in 0..<n {
            let sigma = clamp(radius * scale / pow(2, Double(n - 1 - i)), 0.1, 256)
            let blur = MPSImageGaussianBlur(device: renderer.device, sigma: Float(sigma))
            blur.edgeMode = .clamp
            blur.encode(commandBuffer: command, sourceTexture: current, destinationTexture: soft)
            let settings = vec(axes, Double(n - i) * step, step, vertical ? 1 : 0)
            guard
                renderer.encode(command, to: other, pipeline: pipeline, uniforms: settings, textures: [current, soft])
            else { return nil }
            swap(&current, &other)
        }
        return current
    }
}
