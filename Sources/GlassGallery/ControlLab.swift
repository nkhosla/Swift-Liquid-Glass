import SwiftUI
import LiquidGlass

/// A custom, adjustable spectrum. Only the lens reveals the colored
/// artwork painted underneath a separate monochrome foreground.
struct ControlLab: View {
    let size: CGSize
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassTuning) private var tuning
    @State private var handle = GlassCanvasController()
    @State private var position = 0.52
    @State private var held = false
    @State private var pulse = GlassSpringState(0)
    @State private var reveal = 1.0
    @State private var frost = 0.0
    @State private var follow = true
    private var width: Double { max(208, min(510, size.width - 54)) }
    private var frequency: Int { Int((20 * pow(1000, position)).rounded()) }
    private var paper: Color { Color(glassHex: scheme == .dark ? 0x212227 : 0xffffff) }

    private static func paint(_ context: CGContext, canvas: Double, dark: Bool, tinted: Bool) {
        let count = Int((canvas - 28) / 6)
        let spacing = (canvas - 28) / Double(count)
        for index in 0..<count {
            let t = (Double(index) + 0.5) / Double(count)
            let x = 14 + (canvas - 28) * t
            let energy = sin(.pi * t) * (0.5 + 0.21 * sin(t * 28) + 0.2 * cos(t * 92) + 0.09 * sin(t * 187))
            let height = 6 + abs(energy) * 86
            if tinted {
                let color = Color(hue: 0.4 + 0.48 * t, saturation: dark ? 0.59 : 0.86, brightness: dark ? 1 : 0.91)
                let c = color.resolve(in: EnvironmentValues())
                context.setFillColor(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: 1)
            } else {
                context.setFillColor(gray: dark ? 0.65 : 0.5, alpha: 1)
            }
            let bar = CGRect(x: x - spacing * 0.29, y: 82 - height / 2, width: spacing * 0.58, height: height)
            context.addPath(CGPath(roundedRect: bar, cornerWidth: 2, cornerHeight: 2, transform: nil))
            context.fillPath()
        }
    }

    private var spec: GlassCanvasSpec {
        let w = width
        let unit = min(1, w / 385)
        let dark = scheme == .dark
        return GlassCanvasSpec(
            width: w, height: 176, unit: unit, fgUnderLens: reveal, cursorLight: follow,
            step: { dt, still in
                let target = held ? 1.0 : 0.0
                if still {
                    pulse = GlassSpringState(target)
                    return false
                }
                return pulse.step(to: target, spring: tuning.springs.press, dt: dt)
            }
        ) { back, front, _, _ in
            let c = paper.resolve(in: EnvironmentValues())
            for layer in [back, front] {
                layer.setFillColor(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: 1)
                layer.fill(CGRect(x: 0, y: 0, width: w, height: 176))
            }
            Self.paint(back, canvas: w, dark: dark, tinted: true)
            Self.paint(front, canvas: w, dark: dark, tinted: false)
            let inset = 60 * unit
            let center = CGPoint(x: (inset + (w - 2 * inset) * position) / unit, y: 82 / unit)
            var optics = tuning.control
            optics.restRefraction = optics.refraction * 0.6
            let rest = CGSize(width: 108, height: 94), pressed = CGSize(width: 148, height: 126)
            var lens = GlassLensState.pressed(
                pulse.x, center: center, rest: rest, lens: pressed,
                frostAtRest: frost, optics: optics)
            lens.radius = min(30, lens.radius)
            lens.mag = 0.16 + optics.magnification
            return lens
        }
    }
    private func reset() {
        position = 0.52
        reveal = 1
        frost = 0
        follow = true
        handle.invalidate()
    }
    private var drawing: some View {
        GlassCanvas(spec, controller: handle)
            .glassSurface(paper)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    let inset = 60 * min(1, width / 385)
                    position = max(0, min(1, (value.location.x - inset) / (width - 2 * inset)))
                    if !held {
                        held = true
                        handle.invalidate()
                    }
                }.onEnded { _ in
                    held = false
                    handle.invalidate()
                }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Frequency")
            .accessibilityValue("\(frequency) hertz")
            .accessibilityAdjustableAction { direction in
                position = max(0, min(1, position + (direction == .increment ? 0.025 : -0.025)))
            }
    }
    private var panel: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                Text("Frequency").glassFont(size: 13, weight: .medium).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: String(frequency)).glassFont(size: 36, weight: .semibold).monospacedDigit()
                    Text("Hz").glassFont(size: 17, weight: .medium).foregroundStyle(.secondary)
                }
                drawing
                HStack {
                    Text("20 Hz")
                    Spacer()
                    Text("Drag the lens")
                    Spacer()
                    Text("20 kHz")
                }
                .glassFont(size: 12, weight: .medium).foregroundStyle(.secondary)
                .padding(.horizontal, 20)
            }
            .padding(.top, 22).padding(.bottom, 18)
            .background {
                RoundedRectangle(cornerRadius: 26).fill(paper).shadow(color: .black.opacity(0.055), radius: 9, y: 4)
            }
            VStack(spacing: 10) {
                HStack {
                    Text("Color reveal").frame(width: 98, alignment: .leading).accessibilityHidden(true)
                    Slider(value: $reveal, in: 0...1) { Text("Color reveal") }.labelsHidden()
                }
                HStack {
                    Text("Resting frost").frame(width: 98, alignment: .leading).accessibilityHidden(true)
                    Slider(value: $frost, in: 0...1) { Text("Resting frost") }.labelsHidden()
                }
                HStack {
                    Toggle("Cursor light", isOn: $follow).toggleStyle(.switch).fixedSize()
                    Spacer()
                    Button("Reset", action: reset).buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 12)
            .glassFont(size: 14)
        }.frame(width: width).padding(.vertical, 14)
    }
    var body: some View {
        ViewThatFits(in: .vertical) {
            panel.fixedSize()
            ScrollView { panel }
        }.onDisappear { held = false }
    }
}
