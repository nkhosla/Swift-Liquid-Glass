import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum GlassShape: String, CaseIterable, Sendable {
    case rounded, rectangle, circle, ellipse
}

/// A displacement texture for clients implementing their own lens. Red
/// and green encode x/y offsets relative to 0.5, in top-left pixel space.
/// Multiply the signed pair by scale to recover the sampling displacement.
public struct GlassRefractionMap: Sendable {
    public let image: CGImage
    public let scale: Double
    public func pngData() -> Data? {
        let data = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { return nil }
        return data as Data
    }
}

/// Port of controls/glass/refractionMap.ts. The basis is the size of the
/// picture to bend, independent of the size of the displacement map.
public func createRefractionMap(
    shape: GlassShape, width: Double, height: Double, radius: Double = 0,
    strength: Double, basis: CGSize
) -> GlassRefractionMap? {
    guard width > 0, height > 0, width <= 16384, height <= 16384, radius.isFinite, strength.isFinite,
        basis.width.isFinite, basis.height.isFinite
    else { return nil }
    let w = max(1, Int(width.rounded())), h = max(1, Int(height.rounded()))
    guard w * h <= 16_000_000 else { return nil }
    let hx = width / 2, hy = height / 2, half = min(hx, hy)
    let r = shape == .rounded ? clamp(radius, 0, half) : 0
    var offsets = [SIMD2<Float>](repeating: .zero, count: w * h)
    var largest = 0.0
    for y in 0..<h {
        for x in 0..<w {
            let px = Double(x) + 0.5 - hx, py = Double(y) + 0.5 - hy
            let len = hypot(px, py)
            let d: Double, ratio: Double
            switch shape {
            case .circle:
                d = len - hx
                ratio = len / hx
            case .ellipse:
                let k = hypot(px / (hx * hx), py / (hy * hy))
                ratio = hypot(px / hx, py / hy)
                d = k == 0 ? -half : ratio * (ratio - 1) / k
            case .rounded, .rectangle:
                let dx = abs(px) - (hx - r), dy = abs(py) - (hy - r)
                d = hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - r
                ratio = clamp(1 - abs(d) / half)
            }
            let power = strength * pow(min(ratio, 1), 8) * smooth(1.5, -0.5, d)
            let ox = (-px / max(len, 0.0001)) * power * basis.width
            let oy = (-py / max(len, 0.0001)) * power * basis.height
            let sample = SIMD2(Float(ox), Float(oy))
            guard sample.x.isFinite, sample.y.isFinite else { return nil }
            offsets[y * w + x] = sample
            largest = max(largest, abs(ox), abs(oy))
        }
    }
    let scale = max(1, 2 * largest)
    var pixels = Data(count: 4 * w * h)
    func encode(_ offset: Float) -> UInt8 {
        UInt8(clamping: Int(((Double(offset) / scale + 0.5) * 255).rounded()))
    }
    pixels.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
        for j in offsets.indices {
            raw[4 * j] = encode(offsets[j].x)
            raw[4 * j + 1] = encode(offsets[j].y)
            raw[4 * j + 2] = 128
            raw[4 * j + 3] = 255
        }
    }
    guard let provider = CGDataProvider(data: pixels as CFData),
        let space = CGColorSpace(name: CGColorSpace.sRGB),
        let image = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 4 * w,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    else { return nil }
    return GlassRefractionMap(image: image, scale: scale)
}
