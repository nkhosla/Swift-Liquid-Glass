import SwiftUI

/// All coordinates describe the track at rest. The stroke along each cap is
/// elliptical so the moving edge and the bulge share the same tangent.
struct SlideGeometry {
    let width, height, diameter, travel, shift, squash, speed: Double
    let head, tail, offset, lead, stretch, fillOrigin, amplitude: Double
    let progress, labelOpacity, fillOpacity: Double
    var center: Double { head + height / 2 }
    var trackStart: Double { offset - lead }
    var scaleX: Double { (1 + 0.2 * speed) * (1 - squash) }
    var scaleY: Double { (1 - 0.12 * speed) * (1 + 0.6 * squash) }

    init(width: Double, height: Double, state: SlideSpringState, dragging: Bool) {
        self.width = width
        self.height = height
        diameter = max(1, height - 8)
        travel = max(1, width - height)
        progress = clamp(state.x.x / travel)
        shift = 12 * progress
        let c = clamp(state.collapse.x)
        offset = c * travel
        squash = dragging ? 0 : min(0.2, 1.15 * max(0, -state.x.x) / diameter)
        speed = clamp(abs(state.x.velocity) / (22 * diameter))
        head = max(state.x.x, -(4 + diameter / 2 * squash))
        lead = min(16, 0.75 * min(4, max(0, -head)))
        stretch = min(16, 0.78 * max(0, head - travel))
        amplitude = max(0, state.swell.x) * 0.043 * height * (1 + 0.8 * speed)
        let back = min(0, head + diameter / 2 * squash)
        fillOrigin = 4 + offset + back
        tail = max(0, state.tail.x - offset - back)
        let out = max(tail, head - offset - back) - 0.5
        fillOpacity = mix(clamp(state.press.x), 1, clamp(out / 6))
        labelOpacity = (1 - 0.7 * progress) * (1 - smooth(0, 1 / 3, c))
    }

    func outline(fill: Bool) -> Path {
        let radius = (fill ? diameter : height) / 2
        let left = fill ? fillOrigin : trackStart
        let x = left + radius
        let xHead = fill ? max(x, center) : center
        let xTail = fill ? x + tail : max(x, width + stretch - radius)
        let right = fill ? max(xTail, xHead) : xTail
        let gap = fill ? xHead - xTail : 0
        let reach = 1.35 * diameter / 2
        let y = height / 2
        let peak = amplitude * (fill ? 0.8 : 1)
        func rise(_ position: Double) -> Double {
            let f = (position - xHead) / reach
            return peak * exp(-f * f)
        }
        if (peak <= 0.02 || (!fill && xTail - x < 1)) && gap <= 0.5 {
            return Path(
                roundedRect: .init(x: left, y: y - radius, width: right - x + 2 * radius, height: 2 * radius),
                cornerRadius: radius, style: .circular)
        }
        let n = max(fill ? 1 : 2, Int(((xTail - x) / 6).rounded()))
        func edge(_ i: Int, _ sign: Double) -> CGPoint {
            let px = mix(x, xTail, Double(i) / Double(n))
            return .init(x: px, y: y + sign * (radius + rise(px)))
        }
        let waist = min(0.20 * gap, 0.74 * radius)
        let mid = (xTail + xHead) / 2
        let end = gap > 0.5 ? xHead : xTail
        var p = Path()
        p.move(to: edge(0, -1))
        for i in 1...n { p.addLine(to: edge(i, -1)) }
        if gap > 0.5 {
            let c = CGPoint(x: mid, y: y - radius + waist)
            p.addCurve(to: .init(x: end, y: y - radius - rise(end)), control1: c, control2: c)
        }
        func cap(_ x: Double, side: Double) {
            let h = radius + rise(x)
            let transform = CGAffineTransform(translationX: x, y: y).scaledBy(x: radius, y: h)
            p.addArc(
                center: .zero, radius: 1, startAngle: .degrees(-90 * side), endAngle: .degrees(180 - 90 * side),
                clockwise: false, transform: transform)
        }
        cap(end, side: 1)
        if gap > 0.5 {
            let c = CGPoint(x: mid, y: y + radius - waist)
            p.addCurve(to: edge(n, 1), control1: c, control2: c)
        }
        for i in (0..<n).reversed() { p.addLine(to: edge(i, 1)) }
        cap(x, side: -1)
        p.closeSubpath()
        return p
    }
}
