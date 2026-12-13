import SwiftUI

/// Colors for the band or the standard page sweep, ordered from the back
/// of the wake to its front. The kit uses its continuous cosine palette.
public enum SweepColorSet: String, CaseIterable, Sendable {
    case kit, green, orange, ocean, sunset, candy, mono
    public var colors: [Color]? {
        guard self != .kit else { return nil }
        return swatches
    }
    public var swatches: [Color] {
        let rgb: [UInt32] =
            switch self {
            case .kit: [0x35d6f2, 0x2f7dff, 0x5a4bff, 0x9a4dff]
            case .green: [0x0d4d1e, 0x3fae2a, 0x86d44a, 0xe4f5dc]
            case .orange: [0x7a2400, 0xff6a00, 0xffa43d, 0xffe6c7]
            case .ocean: [0x18c8ff, 0x2f6bff, 0x5b3dff, 0x19e0c4]
            case .sunset: [0xffc233, 0xff7a2f, 0xff3d6e, 0xb45cff]
            case .candy: [0xff5ac8, 0xffc233, 0x30d5ff, 0x8a5cff]
            case .mono: [0xf0f0f5, 0xb9bcc8, 0xf0f0f5, 0x8f93a3]
            }
        return rgb.map { Color(glassHex: $0) }
    }
}

/// A wave can also use the model's own palette of up to nine colors
/// plus independent leading and trailing colors. Interpolation uses OKLab.
public struct GlassWavePalette: Equatable, Sendable {
    public var colors: [Color]
    public var ahead, behind: Color
    public init(colors: [Color], ahead: Color, behind: Color) {
        self.colors = colors
        self.ahead = ahead
        self.behind = behind
    }
    private static func palette(_ stops: [UInt32], ahead: UInt32, behind: UInt32) -> Self {
        .init(colors: stops.map { Color(glassHex: $0) }, ahead: Color(glassHex: ahead), behind: Color(glassHex: behind))
    }
    public static let colorful = palette(
        [0xffc915, 0x7ec4ff, 0xb428e6, 0xeb64a0, 0xffb07a, 0x9aa0ff, 0x7fd9ee], ahead: 0xff7ab6, behind: 0x5abeff)
    public static let green = palette(
        [0x35ba00, 0x8ceb5a, 0x00c46e, 0xbefa82, 0x28a03c, 0x6ee1a0, 0x5ad228], ahead: 0xc4ff78, behind: 0x009646)
    public static let ocean = palette(
        [0x2878ff, 0x5ac8ff, 0x1450c8, 0x78e6f0, 0x3c96ff, 0x96b4ff, 0x00b4dc], ahead: 0x96e6ff, behind: 0x1e46dc)
    public static let sunset = palette(
        [0xff8c3c, 0xff5a78, 0xffc850, 0xf0465a, 0xffaa78, 0xdc5ac8, 0xff7850], ahead: 0xffdc78, behind: 0xc83ca0)
    public static let mono = palette(
        [0xf0f0f5, 0xc8cdd7, 0xffffff, 0xaaafbe, 0xe1e4eb, 0xbec3cd, 0xf5f5fa], ahead: 0xffffff, behind: 0xa0a5b4)

    /// Resolve a single color into the lighter front and darker wake of
    /// the reference wave model.
    public static func single(_ color: Color, scheme: ColorScheme = .light) -> Self {
        let rgb = color.rgba(scheme == .dark)
        func shifted(_ target: Double, _ amount: Double) -> Color {
            Color(
                .sRGB, red: mix(Double(rgb.x), target, amount), green: mix(Double(rgb.y), target, amount),
                blue: mix(Double(rgb.z), target, amount))
        }
        let base = shifted(0, 0)
        return .init(
            colors: [base, shifted(1, 0.25), base, shifted(0, 0.15)],
            ahead: shifted(1, 0.45), behind: shifted(0, 0.3))
    }
}

public extension SweepWave {
    /// Standalone wave lab defaults, including anticipation and edge rounding.
    /// A page sweep supplies its own gather and uses the ordinary initializer.
    static func lab(from: SweepFrom) -> Self {
        let center = from == .center
        var style = Self(center: center)
        style.anticipation = center ? 0.25 : 0.5
        style.pull = center ? 14.4 : 24
        style.inhale = center ? 33.6 : 56
        style.cornerRadius = center ? 48 : 62
        style.gatherGlow = center ? 0 : 0.33
        style.gatherDots = center ? 0 : 1
        style.palette = center ? .green : .colorful
        return style
    }
}
public extension SweepOptions {
    /// The reference landing page's slide transition.
    static let landing: Self = {
        var style = Self(from: .center)
        style.edge = 30
        style.tones = 0.15
        style.linger = 0.3
        style.sink = 1
        style.beat = 380
        style.coverSource = true
        style.fallbackBeat = 520
        return style
    }()
}
