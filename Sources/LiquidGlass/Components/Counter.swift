import SwiftUI

public struct GlassReelStyle: Sendable, Equatable {
    /// Cubic Bézier control points. The x coordinates are clamped to 0...1.
    public var easeX1 = 0.35, easeY1 = -0.02, easeX2 = 0.43, easeY2 = 1.0
    public var stepDuration = 0.13, stagger = 0.09, sideScale = 0.7, sideOffset = 0.52, sideOpacity = 0.17
    public var centerScale = 0.9, centerBlur = 0.042, anticDuration = 0.1, anticScale = 0.94, anticLift = 0.125
    public var landDuration = 0.74, landPeak = 1.03
    public var enterDuration = 0.12, clearDuration = 0.2, stepAngle = 50.0
    public var fadeEnd = 1.8, landAt = 0.6, arriveAt = 0.29
    public init() {}
}
public let REEL = GlassReelStyle()
private enum DrumStyleKey: EnvironmentKey { static let defaultValue = REEL }
public extension EnvironmentValues {
    var glassReelStyle: GlassReelStyle {
        get { self[DrumStyleKey.self] }
        set { self[DrumStyleKey.self] = newValue }
    }
}
public extension View {
    func glassReelStyle(_ style: GlassReelStyle) -> some View { environment(\.glassReelStyle, style) }
}

public struct GlassCounter: View {
    let value: Double
    let follow: Bool
    let format: (Double) -> String
    @Environment(\.glassReelStyle) private var inherited
    private let override: GlassReelStyle?
    private var style: GlassReelStyle { override ?? inherited }
    let em: Double
    private var lineHeight: Double?
    private var tracking = 0.0
    let weight: Font.Weight
    @Environment(\.glassReducedMotion) private var still
    @State private var previous: (number: Double, text: String)?
    @State private var drums = [Int: CounterDrum]()
    public init(
        value: Double, follow: Bool = false, locale: Locale = .current,
        format: FloatingPointFormatStyle<Double> = .number,
        fontSize: Double = 16, weight: Font.Weight = .regular, style: GlassReelStyle? = nil
    ) {
        self.value = value
        self.follow = follow
        self.format = { $0.formatted(format.locale(locale)) }
        self.override = style
        self.em = fontSize
        self.weight = weight
    }
    public init(
        value: Double, follow: Bool = false, fontSize: Double = 16, weight: Font.Weight = .regular,
        style: GlassReelStyle? = nil, formatter: @escaping (Double) -> String
    ) {
        self.value = value
        self.follow = follow
        self.em = fontSize
        self.weight = weight
        self.override = style
        self.format = formatter
    }
    /// Align spinning columns with the fixed line metrics used by GlassText.
    /// Without this modifier the counter inherits the usual SwiftUI text metrics.
    public func glassCounterMetrics(lineHeight: Double, tracking: Double = 0) -> Self {
        var result = self
        result.lineHeight = max(1, lineHeight)
        result.tracking = tracking
        return result
    }
    @ViewBuilder private func character(_ text: String) -> some View {
        if let lineHeight {
            GlassText(text, size: em, weight: weight, lineHeight: lineHeight, tabular: true)
        } else {
            Text(text)
        }
    }
    public var body: some View {
        let text = format(value)
        let letters = Array(text)
        HStack(spacing: tracking) {
            ForEach(letters.indices, id: \.self) { i in
                let letter = letters[i]
                let index = letters[(i + 1)...].filter { CounterDrum.digit($0) != nil }.count
                if let digit = CounterDrum.digit(letter) {
                    // Anchor the column width to the local number system. A
                    // carried drum retains its own place including separators.
                    let zero = Unicode.Scalar((letter.unicodeScalars.first?.value ?? 48) - UInt32(digit)) ?? "0"
                    character(String(zero)).hidden().overlay {
                        if let drum = drums[index], !drum.done, !still {
                            reel(drum, zero: zero)
                        } else {
                            character(String(letter)).fixedSize()
                        }
                    }
                } else {
                    character(String(letter))
                }
            }
        }
        .glassFont(size: em, weight: weight).monospacedDigit().frame(height: lineHeight ?? em * 1.2).fixedSize()
        .accessibilityElement(children: .ignore).accessibilityLabel(text)
        .onChange(of: value) { _, v in
            if previous?.text == text { previous?.number = v }
        }
        .task(id: text) {
            let old = previous
            previous = (value, text)
            guard let old, old.text != text, !still else {
                drums = [:]
                return
            }
            var columns = CounterDrum.columns(
                from: old.text, to: text, reversing: follow && value < old.number, previous: drums,
                at: CACurrentMediaTime(), style: style)
            guard !columns.isEmpty else {
                drums = [:]
                return
            }
            await animateFrames { _, _ in
                let time = CACurrentMediaTime()
                var moving = false
                for i in columns.keys {
                    if columns[i]?.step(at: time, style: style) == true { moving = true }
                }
                drums = moving ? columns : [:]
                return moving
            }
        }
    }
    private func reel(_ d: CounterDrum, zero: Unicode.Scalar) -> some View {
        let bleed = em * (0.6 + abs(style.sideOffset) + abs(style.anticLift))
        return ZStack {
            ForEach(0..<10, id: \.self) { i in
                let look = d.appearance(i, em: em, style: style)
                if look.opacity > 0 {
                    character(String(Unicode.Scalar(zero.value + UInt32(i)) ?? zero))
                        .fixedSize().blur(radius: look.blur).scaleEffect(look.scale)
                        .offset(y: look.y).opacity(look.opacity).zIndex(look.z)
                }
            }
        }
        // Composite the filtered glyphs together, with room for the two
        // neighbors to move outside the line box. Keep the idle text live.
        .padding(bleed).drawingGroup().padding(-bleed)
    }
}

/// The same clock and geometry feed the animated view and the numerical
/// comparison. All times use seconds, including a retargeted column's start.
struct CounterDrum {
    private(set) var from, goal, start, direction, total, position: Double
    private(set) var carried = false
    private var land: Double?
    private var landScale = 1.0, landOpacity = 1.0
    private var age = 0.0
    private(set) var done = false

    static func digit(_ letter: Character) -> Int? {
        guard letter.unicodeScalars.count == 1, let scalar = letter.unicodeScalars.first,
            scalar.properties.numericType == .decimal
        else { return nil }
        return letter.wholeNumberValue
    }
    private static func wrap(_ n: Double) -> Double {
        (n.truncatingRemainder(dividingBy: 10) + 10).truncatingRemainder(dividingBy: 10)
    }

    static func columns(
        from old: String, to text: String, reversing: Bool, previous: [Int: Self],
        at time: Double, style: GlassReelStyle = REEL
    ) -> [Int: Self] {
        let digits = text.compactMap(digit)
        let before = Array(old.compactMap(digit).reversed())
        let direction = reversing ? -1.0 : 1.0
        var columns = [Int: Self]()
        for (i, digit) in digits.enumerated() {
            let n = digits.count - i - 1, goal = Double(digit)
            let prior = previous[n]
            let carried = prior?.done == false
            if var prior, carried, prior.goal == goal, prior.start <= time {
                prior.step(at: time, style: style)
                columns[n] = prior
                continue
            }
            let from = carried ? wrap(prior?.position ?? 0) : (n < before.count ? Double(before[n]) : 0)
            var total = wrap((goal - from) * direction)
            var dir = direction
            if carried && total > 9.5 {
                dir = -dir
                total = 10 - total
            }
            if total > 0 || carried {
                var d = Self(
                    from: from, goal: goal, start: time + (carried ? 0 : style.stagger * Double(i)),
                    direction: dir, total: total, position: from, carried: carried)
                if carried { d.step(at: time + 0.00001, style: style) }
                columns[n] = d
            }
        }
        return columns
    }

    @discardableResult mutating func step(at time: Double, style: GlassReelStyle = REEL) -> Bool {
        guard !done else { return false }
        guard time > start else { return true }
        age = time - start
        let share = total > 0 ? clamp(age / (total * max(0.00001, style.stepDuration))) : 1
        let remaining = total * (1 - (carried ? share : reelEase(share, style: style)))
        position = from + direction * (total - remaining)
        if land == nil, remaining < max(0.00001, style.landAt) {
            let enter = carried ? 1 : clamp(age / max(0.00001, style.enterDuration))
            let look = shape(distance: remaining, enter: enter, style: style)
            land = age
            landScale = look.scale
            landOpacity = look.opacity
        }
        if let land, age - land + 1e-10 >= style.anticDuration + style.landDuration {
            position = goal
            done = true
        }
        return !done
    }
    struct Appearance {
        var y = 0.0, scale = 1.0, blur = 0.0, opacity = 0.0, z = 0.0
    }
    private func shape(
        distance: Double, enter: Double, style: GlassReelStyle
    ) -> (angle: Double, scale: Double, opacity: Double) {
        let step = clamp(style.stepAngle, 1, 90) * Double.pi / 180
        let angle = min(distance * step, .pi / 2)
        let face = (cos(angle) - cos(step)) / (1 - cos(step))
        let middle = mix(1, style.centerScale, enter)
        let opacity =
            distance <= 1
            ? mix(1, style.sideOpacity, distance)
            : style.sideOpacity * (1 - (distance - 1) / max(0.01, style.fadeEnd - 1))
        return (angle, mix(style.sideScale, middle, face), opacity)
    }

    func appearance(_ number: Int, em: Double, style: GlassReelStyle = REEL) -> Appearance {
        let digit = Double(number)
        if done || age <= 0 { return .init(opacity: digit == position ? 1 : 0) }
        var p = Self.wrap(digit - position)
        if p > 5 { p -= 10 }
        let dist = abs(p)
        guard dist < max(1.01, style.fadeEnd) else { return .init() }
        let step = clamp(style.stepAngle, 1, 90) * Double.pi / 180
        let enter = carried ? 1 : clamp(age / max(0.00001, style.enterDuration))
        let look = shape(distance: dist, enter: enter, style: style)
        var y = (p < 0 ? 1.0 : -1.0) * style.sideOffset * em * sin(look.angle) / sin(step)
        var scale = look.scale, alpha = look.opacity
        var spread = enter
        let landing = land != nil && goal == digit
        if let land {
            let since = age - land
            if since >= style.anticDuration {
                spread = 1 - clamp((since - style.anticDuration) / max(0.00001, style.clearDuration))
            }
            if landing {
                y *= 1 - smooth(0, style.anticDuration + style.landDuration * style.arriveAt, since)
                if since < style.anticDuration {
                    let a = smooth(0, style.anticDuration, since)
                    y -= style.anticLift * em * a
                    scale = mix(landScale, style.anticScale, a)
                    alpha = mix(landOpacity, 1, a)
                } else {
                    let sn = clamp((since - style.anticDuration) / max(style.landDuration, 0.00001))
                    let wave = exp(-3 * sn) * cos(3 * .pi * sn) * (1 - sn)
                    y -= style.anticLift * em * wave
                    scale = 1 + (sn < 1 / 6 ? style.anticScale - 1 : -(style.landPeak - 1) / Self.trough) * wave
                    alpha = 1
                }
            }
        }
        if !landing { alpha *= 1 - (1 - spread) * clamp((dist - 0.3) / 0.5) }
        let blur = mix(style.centerBlur * em, max(0.067 * em, 0.171 * em - 2.1), min(dist, 1)) * spread
        return Appearance(
            y: y, scale: scale, blur: blur > 0.01 ? blur : 0, opacity: clamp(alpha),
            z: landing ? 200 : 100 - (dist * 10).rounded())
    }
    private static let trough: Double = (1..<400).reduce(0.0) { high, i in
        let s = Double(i) / 400
        return max(high, -exp(-3 * s) * cos(3 * Double.pi * s) * (1 - s))
    }
}

func reelEase(_ t: Double, style: GlassReelStyle = REEL) -> Double {
    if t <= 0 || t >= 1 { return clamp(t) }
    var a = 0.0, b = 1.0, x = t
    for _ in 0..<20 {
        let v = 1 - x
        if 3 * clamp(style.easeX1) * x * v * v + 3 * clamp(style.easeX2) * x * x * v + x * x * x < t {
            a = x
        } else {
            b = x
        }
        x = (a + b) / 2
    }
    let v = 1 - x
    return 3 * style.easeY1 * x * v * v + 3 * style.easeY2 * x * x * v + x * x * x
}
