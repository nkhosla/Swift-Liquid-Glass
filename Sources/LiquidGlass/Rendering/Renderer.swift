import Metal
import SwiftUI
import os

/// Textures contain premultiplied sRGB bytes. The original shaders operate in
/// display space and explicitly convert their lighting factors to gamma 2.2.
@MainActor final class GlassRenderer {
    static let shared = GlassRenderer()
    typealias Pass = GlassRendering.Effect
    private var pending: [Pass: Task<Program, Error>] = [:]
    private struct Program: Sendable {
        let pipeline: MTLRenderPipelineState
        let dots: MTLRenderPipelineState?
    }
    let device: MTLDevice
    let queue: MTLCommandQueue
    let empty: MTLTexture
    private var pipelines: [Pass: MTLRenderPipelineState] = [:]
    private var failed: Set<Pass> = []
    private var dotsPipeline: MTLRenderPipelineState?
    private let targets = NSCache<NSNumber, AnyObject>()
    private static let log = Logger(subsystem: "LiquidGlass", category: "Metal")
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static let format = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let q = device.makeCommandQueue() else { return nil }
        self.device = device
        queue = q
        let one = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
        one.storageMode = .shared
        guard let blank = device.makeTexture(descriptor: one) else { return nil }
        var zero: UInt32 = 0
        blank.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &zero, bytesPerRow: 4)
        empty = blank
        targets.totalCostLimit = 24 * 1024 * 1024
        targets.countLimit = 24
    }

    /// A background warm-up and a first interactive draw compile from the
    /// same source and descriptors. Only the main actor installs the result.
    private nonisolated static func compile(_ pass: Pass, device: MTLDevice) throws -> Program {
        let source = try ["Common", pass.rawValue].map { name -> String in
            guard
                let url = GlassResources.bundle.url(forResource: name, withExtension: "metal", subdirectory: "Shaders")
            else {
                throw CocoaError(.fileNoSuchFile)
            }
            return try String(contentsOf: url, encoding: .utf8)
        }.joined(separator: "\n")
        let lib = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = lib.makeFunction(name: "glassVertex")
        descriptor.fragmentFunction = lib.makeFunction(name: "glass" + pass.rawValue)
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        var dotsPipeline: MTLRenderPipelineState?
        if pass == .wave {
            let points = MTLRenderPipelineDescriptor()
            points.vertexFunction = lib.makeFunction(name: "glassDotVertex")
            points.fragmentFunction = lib.makeFunction(name: "glassDotFragment")
            let color = points.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .one
            color.sourceAlphaBlendFactor = .one
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            dotsPipeline = try device.makeRenderPipelineState(descriptor: points)
        }
        return Program(pipeline: pipeline, dots: dotsPipeline)
    }

    private func install(_ result: Result<Program, Error>, for pass: Pass) -> MTLRenderPipelineState? {
        if let existing = pipelines[pass] { return existing }
        switch result {
        case .success(let program):
            pipelines[pass] = program.pipeline
            if let dots = program.dots { dotsPipeline = dots }
            failed.remove(pass)
            return program.pipeline
        case .failure(let error):
            Self.log.error("Could not load \(pass.rawValue) shader: \(error.localizedDescription)")
            failed.insert(pass)
            return nil
        }
    }

    func prepare(_ pass: Pass) async -> Bool {
        if pipelines[pass] != nil { return true }
        let device = device
        let task =
            pending[pass]
            ?? Task.detached(priority: .userInitiated) {
                try Self.compile(pass, device: device)
            }
        pending[pass] = task
        let result = await task.result
        pending[pass] = nil
        return install(result, for: pass) != nil
    }

    /// Runtime compilation also works for command-line SwiftPM builds.
    func pipeline(_ pass: Pass) -> MTLRenderPipelineState? {
        if let existing = pipelines[pass] { return existing }
        if failed.contains(pass) { return nil }
        return install(Result { try Self.compile(pass, device: device) }, for: pass)
    }

    func texture(_ image: CGImage, mipmapped: Bool = true) -> MTLTexture? {
        let w = image.width, h = image.height
        guard w <= 16384, h <= 16384, w * h <= 32_000_000,
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                space: Self.space, bitmapInfo: Self.format)
        else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return texture(ctx, mipmapped: mipmapped)
    }

    func texture(_ context: CGContext, mipmapped: Bool = true) -> MTLTexture? {
        let w = context.width, h = context.height
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: mipmapped)
        d.storageMode = .shared
        d.usage = .shaderRead
        guard let pixels = context.data, let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(
            region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: pixels, bytesPerRow: context.bytesPerRow)
        if mipmapped, t.mipmapLevelCount > 1, let cmd = queue.makeCommandBuffer(),
            let blit = cmd.makeBlitCommandEncoder()
        {
            blit.generateMipmaps(for: t)
            blit.endEncoding()
            cmd.commit()
        }
        return t
    }

    func encode<U>(
        _ cmd: MTLCommandBuffer, to output: MTLTexture, pipeline: MTLRenderPipelineState,
        uniforms: U, textures: [MTLTexture?], dots: GlassWaveDots? = nil
    ) -> Bool {
        let desc = MTLRenderPassDescriptor()
        desc.colorAttachments[0].texture = output
        desc.colorAttachments[0].loadAction = .dontCare
        desc.colorAttachments[0].storeAction = .store
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: desc) else { return false }
        enc.setRenderPipelineState(pipeline)
        withUnsafeBytes(of: uniforms) { raw in
            enc.setFragmentBytes(raw.baseAddress!, length: raw.count, index: 0)
        }
        for (index, texture) in textures.enumerated() { enc.setFragmentTexture(texture ?? empty, index: index) }
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        if let dots, !dots.values.isEmpty, let pipeline = dotsPipeline {
            enc.setRenderPipelineState(pipeline)
            var geometry = dots.geometry
            enc.setVertexBytes(&geometry, length: MemoryLayout<V4>.stride, index: 0)
            // Up to 255 dots fit in the inline constant block. Larger
            // particle systems use their own buffer retained by the command.
            let ok = dots.values.withUnsafeBytes { data -> Bool in
                guard let source = data.baseAddress else { return false }
                if data.count < 4096 {
                    enc.setVertexBytes(source, length: data.count, index: 1)
                } else {
                    guard let buffer = device.makeBuffer(bytes: source, length: data.count, options: .storageModeShared)
                    else { return false }
                    enc.setVertexBuffer(buffer, offset: 0, index: 1)
                }
                return true
            }
            if ok { enc.drawPrimitives(type: .point, vertexStart: 0, vertexCount: dots.values.count) }
        }
        enc.endEncoding()
        return true
    }

    /// All draws and blits use one Metal command queue with tracked hazards.
    /// Each image has its own shared buffer. Only the tiled intermediate is reused.
    func target(width: Int, height: Int) -> MTLTexture? {
        let key = NSNumber(value: (height << 16) | width)
        if let texture = targets.object(forKey: key) as? MTLTexture { return texture }
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        // A buffer-backed linear texture cannot be a render target on
        // some GPUs or simulator configurations.
        d.storageMode = .private
        guard let texture = device.makeTexture(descriptor: d) else { return nil }
        if texture.allocatedSize <= targets.totalCostLimit {
            targets.setObject(texture, forKey: key, cost: texture.allocatedSize)
        }
        return texture
    }

    func render<U>(
        _ pass: Pass, size: CGSize, uniforms: U, textures: [MTLTexture?], edges: GlassEdgeBlur? = nil,
        dots: GlassWaveDots? = nil, deferReadback: Bool? = nil
    ) -> CGImage? {
        guard size.width.isFinite, size.height.isFinite, size.width >= 1, size.height >= 1,
            size.width <= 16384, size.height <= 16384, size.width * size.height <= 16_000_000,
            let pipeline = pipeline(pass), let cmd = queue.makeCommandBuffer()
        else { return nil }
        let w = Int(size.width.rounded()), h = Int(size.height.rounded())
        let align = max(256, device.minimumLinearTextureAlignment(for: .bgra8Unorm))
        let row = (w * 4 + align - 1) / align * align
        guard let bytes = device.makeBuffer(length: row * h, options: .storageModeShared),
            let output = target(width: w, height: h)
        else { return nil }
        guard encode(cmd, to: output, pipeline: pipeline, uniforms: uniforms, textures: textures, dots: dots) else {
            return nil
        }
        let final = edges?.apply(cmd, output) ?? output
        guard let copy = cmd.makeBlitCommandEncoder() else { return nil }
        copy.copy(
            from: final, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: w, height: h, depth: 1), to: bytes, destinationOffset: 0,
            destinationBytesPerRow: row, destinationBytesPerImage: row * h)
        copy.endEncoding()
        cmd.commit()
        let provider: CGDataProvider?
        if deferReadback ?? GlassRendering.defersImageReads {
            provider = GlassReadback.provider(buffer: bytes, command: cmd)
        } else {
            cmd.waitUntilCompleted()
            guard cmd.status == .completed else {
                Self.log.error("Frame failed: \(cmd.error?.localizedDescription ?? "Unknown error")")
                return nil
            }
            let retained = Unmanaged.passRetained(bytes as AnyObject).toOpaque()
            provider = CGDataProvider(
                dataInfo: retained, data: bytes.contents(), size: row * h,
                releaseData: { info, _, _ in
                    if let info { Unmanaged<AnyObject>.fromOpaque(info).release() }
                })
            if provider == nil { Unmanaged<AnyObject>.fromOpaque(retained).release() }
        }
        guard let provider else { return nil }
        return CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: Self.space,
            bitmapInfo: CGBitmapInfo(rawValue: Self.format), provider: provider, decode: nil, shouldInterpolate: true,
            intent: .defaultIntent)
    }
}

func vec(_ a: Double, _ b: Double = 0, _ c: Double = 0, _ d: Double = 0) -> V4 {
    V4(Float(a), Float(b), Float(c), Float(d))
}
extension Color {
    public init(glassHex hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255, opacity: opacity)
    }
    public static let glassBlue = Color(glassHex: 0x3291FF)
    func rgba(_ dark: Bool) -> V4 {
        var env = EnvironmentValues()
        env.colorScheme = dark ? .dark : .light
        let c = resolve(in: env)
        return V4(c.red, c.green, c.blue, c.opacity)
    }
}
extension SIMD4 where Scalar == Float {
    var brightness: Float { x * 0.2126 + y * 0.7152 + z * 0.0722 }
    func withAlpha(_ amount: Double) -> Self { Self(x, y, z, Float(amount)) }
}
