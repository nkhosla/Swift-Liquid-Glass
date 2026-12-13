import SwiftUI

private enum SymbolSet: EnvironmentKey { static let defaultValue: [String: Path] = [:] }
private extension EnvironmentValues {
    var glassSymbolSet: [String: Path] {
        get { self[SymbolSet.self] }
        set { self[SymbolSet.self] = newValue }
    }
}

public extension View {
    /// Override SF Symbol names with 24 × 24 stroked paths. The nearest
    /// definition wins, with built-in icons and SF Symbols as fallbacks.
    func glassIconSet(_ paths: [String: Path]) -> some View {
        transformEnvironment(\.glassSymbolSet) { $0.merge(paths) { _, new in new } }
    }
}

/// The source library's 24-point stroked icons. Other names use SF Symbols.
public struct GlassIcon: View {
    @Environment(\.glassSymbolSet) private var overrides
    public let name: String
    public let size, strokeWidth: Double
    public let filled: Bool
    nonisolated public init(
        _ name: String = "sparkle", size: Double = 15, strokeWidth: Double = 2, filled: Bool = false
    ) {
        self.name = name
        self.size = size
        self.strokeWidth = strokeWidth
        self.filled = filled
    }
    public var body: some View {
        if let path = overrides[name] ?? Self.path(name) {
            let shape = path.applying(CGAffineTransform(scaleX: size / 24, y: size / 24))
            ZStack {
                if filled { shape.fill() }
                shape.stroke(style: StrokeStyle(lineWidth: size * strokeWidth / 24, lineCap: .round, lineJoin: .round))
            }
            .frame(width: size, height: size)
        } else {
            Image(systemName: name).font(.system(size: size))
        }
    }
    static func path(_ name: String) -> Path? {
        var p = Path()
        switch name {
        case "play":
            return Path(
                "18.8906 12.846 m 18.5371 14.189 16.8667 15.138 13.5257 17.0361 c 10.296 18.8709 8.6812 19.7884 7.37983 19.4196 c 6.8418 19.2671 6.35159 18.9776 5.95624 18.5787 c 5 17.6139 5 15.7426 5 12 c 5 8.2574 5 6.3861 5.95624 5.42132 c 6.35159 5.02245 6.8418 4.73288 7.37983 4.58042 c 8.6812 4.21165 10.296 5.12907 13.5257 6.96393 c 16.8667 8.86197 18.5371 9.811 18.8906 11.154 c 19.0365 11.7084 19.0365 12.2916 18.8906 12.846 c h"
            )
        case "pause":
            p.addRoundedRect(in: CGRect(x: 4, y: 4, width: 6, height: 16), cornerSize: CGSize(width: 1.5, height: 1.5))
            p.addRoundedRect(in: CGRect(x: 14, y: 4, width: 6, height: 16), cornerSize: CGSize(width: 1.5, height: 1.5))
        case "sun":
            p.addEllipse(in: CGRect(x: 8, y: 8, width: 8, height: 8))
            p.move(to: CGPoint(x: 12, y: 2.5))
            p.addLine(to: CGPoint(x: 12, y: 4.5))
            p.move(to: CGPoint(x: 12, y: 19.5))
            p.addLine(to: CGPoint(x: 12, y: 21.5))
            p.move(to: CGPoint(x: 4.6, y: 4.6))
            p.addLine(to: CGPoint(x: 6, y: 6))
            p.move(to: CGPoint(x: 18, y: 18))
            p.addLine(to: CGPoint(x: 19.4, y: 19.4))
            p.move(to: CGPoint(x: 2.5, y: 12))
            p.addLine(to: CGPoint(x: 4.5, y: 12))
            p.move(to: CGPoint(x: 19.5, y: 12))
            p.addLine(to: CGPoint(x: 21.5, y: 12))
            p.move(to: CGPoint(x: 4.6, y: 19.4))
            p.addLine(to: CGPoint(x: 6, y: 18))
            p.move(to: CGPoint(x: 18, y: 6))
            p.addLine(to: CGPoint(x: 19.4, y: 4.6))
        case "moon":
            p.move(to: CGPoint(x: 20.5, y: 14.2))
            p.addArc(
                center: CGPoint(x: 17.8891, y: 6.11093), radius: 8.5, startAngle: .radians(1.25858),
                endAngle: .radians(-2.82938), clockwise: false)
            p.addArc(
                center: CGPoint(x: 12.4109, y: 11.5891), radius: 8.5, startAngle: .radians(-1.88301),
                endAngle: .radians(0.312216), clockwise: true)
            p.closeSubpath()
        case "plus-circle":
            p.addEllipse(in: CGRect(x: 2, y: 2, width: 20, height: 20))
            p.move(to: CGPoint(x: 8, y: 12))
            p.addLine(to: CGPoint(x: 16, y: 12))
            p.move(to: CGPoint(x: 12, y: 8))
            p.addLine(to: CGPoint(x: 12, y: 16))
        case "plus":
            p.move(to: CGPoint(x: 12, y: 5))
            p.addLine(to: CGPoint(x: 12, y: 19))
            p.move(to: CGPoint(x: 5, y: 12))
            p.addLine(to: CGPoint(x: 19, y: 12))
        case "minus":
            p.move(to: CGPoint(x: 5, y: 12))
            p.addLine(to: CGPoint(x: 19, y: 12))
        case "check":
            p.move(to: CGPoint(x: 5, y: 12.5))
            p.addLine(to: CGPoint(x: 9.5, y: 17))
            p.addLine(to: CGPoint(x: 19, y: 7.5))
        case "close":
            p.move(to: CGPoint(x: 6, y: 6))
            p.addLine(to: CGPoint(x: 18, y: 18))
            p.move(to: CGPoint(x: 18, y: 6))
            p.addLine(to: CGPoint(x: 6, y: 18))
        case "search":
            p.addEllipse(in: CGRect(x: 4.5, y: 4.5, width: 13, height: 13))
            p.move(to: CGPoint(x: 16, y: 16))
            p.addLine(to: CGPoint(x: 20.5, y: 20.5))
        case "action-arrow":
            p.move(to: CGPoint(x: 4, y: 12))
            p.addLine(to: CGPoint(x: 18, y: 12))
            p.move(to: CGPoint(x: 11, y: 5))
            p.addLine(to: CGPoint(x: 18, y: 12))
            p.addLine(to: CGPoint(x: 11, y: 19))
        case "arrow-right":
            p.move(to: CGPoint(x: 4.5, y: 12))
            p.addLine(to: CGPoint(x: 19.5, y: 12))
            p.move(to: CGPoint(x: 13.5, y: 6))
            p.addLine(to: CGPoint(x: 19.5, y: 12))
            p.addLine(to: CGPoint(x: 13.5, y: 18))
        case "chevron-down":
            p.move(to: CGPoint(x: 6, y: 9))
            p.addLine(to: CGPoint(x: 12, y: 15))
            p.addLine(to: CGPoint(x: 18, y: 9))
        case "settings":
            p.addEllipse(in: CGRect(x: 9, y: 9, width: 6, height: 6))
            p.move(to: CGPoint(x: 19.4, y: 15))
            p.addArc(
                center: CGPoint(x: 20.9095, y: 15.6662), radius: 1.65, startAngle: .radians(-2.72596),
                endAngle: .radians(2.36722), clockwise: true)
            p.addLine(to: CGPoint(x: 19.79, y: 16.88))
            p.addArc(
                center: CGPoint(x: 18.375, y: 18.295), radius: 2, startAngle: .radians(-0.785398),
                endAngle: .radians(2.35619), clockwise: false)
            p.addLine(to: CGPoint(x: 16.9, y: 19.65))
            p.addArc(
                center: CGPoint(x: 15.7462, y: 20.8295), radius: 1.65, startAngle: .radians(-0.796428),
                endAngle: .radians(-1.98643), clockwise: true)
            p.addArc(
                center: CGPoint(x: 15.73, y: 20.8366), radius: 1.65, startAngle: .radians(-1.9757),
                endAngle: .radians(-3.1376), clockwise: true)
            p.addLine(to: CGPoint(x: 14.08, y: 21))
            p.addArc(
                center: CGPoint(x: 12.08, y: 21), radius: 2, startAngle: .radians(0), endAngle: .radians(3.14159),
                clockwise: false)
            p.addLine(to: CGPoint(x: 10.08, y: 20.91))
            p.addArc(
                center: CGPoint(x: 8.43045, y: 20.9486), radius: 1.65, startAngle: .radians(-0.0233867),
                endAngle: .radians(-1.21836), clockwise: true)
            p.addArc(
                center: CGPoint(x: 8.33379, y: 20.9095), radius: 1.65, startAngle: .radians(-1.15517),
                endAngle: .radians(-2.34517), clockwise: true)
            p.addLine(to: CGPoint(x: 7.12, y: 19.79))
            p.addArc(
                center: CGPoint(x: 5.705, y: 18.375), radius: 2, startAngle: .radians(0.785398),
                endAngle: .radians(-2.35619), clockwise: false)
            p.addLine(to: CGPoint(x: 4.35, y: 16.9))
            p.addArc(
                center: CGPoint(x: 3.14321, y: 15.7748), radius: 1.65, startAngle: .radians(0.750441),
                endAngle: .radians(-0.488786), clockwise: true)
            p.addArc(
                center: CGPoint(x: 3.08342, y: 15.65), radius: 1.65, startAngle: .radians(-0.404905),
                endAngle: .radians(-1.56681), clockwise: true)
            p.addLine(to: CGPoint(x: 3, y: 14))
            p.addArc(
                center: CGPoint(x: 3, y: 12), radius: 2, startAngle: .radians(1.5708), endAngle: .radians(-1.5708),
                clockwise: false)
            p.addLine(to: CGPoint(x: 3.09, y: 10))
            p.addArc(
                center: CGPoint(x: 3.08342, y: 8.35001), radius: 1.65, startAngle: .radians(1.56681),
                endAngle: .radians(0.404905), clockwise: true)
            p.addArc(
                center: CGPoint(x: 3.09048, y: 8.33379), radius: 1.65, startAngle: .radians(0.415629),
                endAngle: .radians(-0.774369), clockwise: true)
            p.addLine(to: CGPoint(x: 4.21, y: 7.12))
            p.addArc(
                center: CGPoint(x: 5.625, y: 5.705), radius: 2, startAngle: .radians(2.35619),
                endAngle: .radians(-0.785398), clockwise: false)
            p.addLine(to: CGPoint(x: 7.1, y: 4.35))
            p.addArc(
                center: CGPoint(x: 8.22524, y: 3.14321), radius: 1.65, startAngle: .radians(2.32124),
                endAngle: .radians(1.08201), clockwise: true)
            p.addArc(
                center: CGPoint(x: 8.35001, y: 3.08342), radius: 1.65, startAngle: .radians(1.16589),
                endAngle: .radians(0.00398832), clockwise: true)
            p.addLine(to: CGPoint(x: 10, y: 3))
            p.addArc(
                center: CGPoint(x: 12, y: 3), radius: 2, startAngle: .radians(3.14159), endAngle: .radians(0),
                clockwise: false)
            p.addLine(to: CGPoint(x: 14, y: 3.09))
            p.addArc(
                center: CGPoint(x: 15.65, y: 3.08342), radius: 1.65, startAngle: .radians(3.1376),
                endAngle: .radians(1.9757), clockwise: true)
            p.addArc(
                center: CGPoint(x: 15.6662, y: 3.09048), radius: 1.65, startAngle: .radians(1.98643),
                endAngle: .radians(0.796428), clockwise: true)
            p.addLine(to: CGPoint(x: 16.88, y: 4.21))
            p.addArc(
                center: CGPoint(x: 18.295, y: 5.625), radius: 2, startAngle: .radians(-2.35619),
                endAngle: .radians(0.785398), clockwise: false)
            p.addLine(to: CGPoint(x: 19.65, y: 7.1))
            p.addArc(
                center: CGPoint(x: 20.8568, y: 8.22524), radius: 1.65, startAngle: .radians(-2.39115),
                endAngle: .radians(2.65281), clockwise: true)
            p.addArc(
                center: CGPoint(x: 20.9166, y: 8.35001), radius: 1.65, startAngle: .radians(2.73669),
                endAngle: .radians(1.57478), clockwise: true)
            p.addLine(to: CGPoint(x: 21, y: 10))
            p.addArc(
                center: CGPoint(x: 21, y: 12), radius: 2, startAngle: .radians(-1.5708), endAngle: .radians(1.5708),
                clockwise: false)
            p.addLine(to: CGPoint(x: 20.91, y: 14))
            p.addArc(
                center: CGPoint(x: 20.9166, y: 15.65), radius: 1.65, startAngle: .radians(-1.57478),
                endAngle: .radians(-2.73669), clockwise: true)
            p.closeSubpath()
        case "bell":
            p.move(to: CGPoint(x: 18, y: 8.5))
            p.addArc(
                center: CGPoint(x: 12, y: 8.5), radius: 6, startAngle: .radians(0), endAngle: .radians(3.14159),
                clockwise: true)
            p.addCurve(to: CGPoint(x: 3, y: 17), control1: CGPoint(x: 6, y: 15.5), control2: CGPoint(x: 3, y: 17))
            p.addLine(to: CGPoint(x: 21, y: 17))
            p.addCurve(to: CGPoint(x: 18, y: 8.5), control1: CGPoint(x: 39, y: 17), control2: CGPoint(x: 18, y: 15.5))
            p.closeSubpath()
            p.move(to: CGPoint(x: 13.7, y: 20.5))
            p.addArc(
                center: CGPoint(x: 12, y: 19.4464), radius: 2, startAngle: .radians(0.554811),
                endAngle: .radians(2.58678), clockwise: false)
        case "volume":
            p.move(to: CGPoint(x: 11, y: 5))
            p.addLine(to: CGPoint(x: 6, y: 9))
            p.addLine(to: CGPoint(x: 2.5, y: 9))
            p.addLine(to: CGPoint(x: 2.5, y: 15))
            p.addLine(to: CGPoint(x: 6, y: 15))
            p.addLine(to: CGPoint(x: 11, y: 19))
            p.addLine(to: CGPoint(x: 11, y: 5))
            p.closeSubpath()
            p.move(to: CGPoint(x: 15.5, y: 8.5))
            p.addArc(
                center: CGPoint(x: 11.9293, y: 12), radius: 5, startAngle: .radians(-0.775397),
                endAngle: .radians(0.775397), clockwise: false)
            p.move(to: CGPoint(x: 18.5, y: 5.5))
            p.addArc(
                center: CGPoint(x: 12.2751, y: 12), radius: 9, startAngle: .radians(-0.80701),
                endAngle: .radians(0.80701), clockwise: false)
        case "sparkle":
            p.move(to: CGPoint(x: 12, y: 3))
            p.addCurve(
                to: CGPoint(x: 19, y: 10), control1: CGPoint(x: 12.6, y: 7.6), control2: CGPoint(x: 14.4, y: 9.4))
            p.addCurve(
                to: CGPoint(x: 12, y: 17), control1: CGPoint(x: 14.4, y: 10.6), control2: CGPoint(x: 12.6, y: 12.4))
            p.addCurve(
                to: CGPoint(x: 5, y: 10), control1: CGPoint(x: 11.4, y: 12.4), control2: CGPoint(x: 9.6, y: 10.6))
            p.addCurve(to: CGPoint(x: 12, y: 3), control1: CGPoint(x: 9.6, y: 9.4), control2: CGPoint(x: 11.4, y: 7.6))
            p.closeSubpath()
        default: return nil
        }
        return p
    }
}
