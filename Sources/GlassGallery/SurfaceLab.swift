import SwiftUI
import LiquidGlass

/// A single custom surface with a clear lens and a second, frosted pane.
struct SurfaceLab: View {
    let size: CGSize
    @Environment(\.colorScheme) private var scheme
    @State private var handle = GlassCanvasController()
    @State private var position = 0.681
    @State private var softness = 54.0
    @State private var frost = 0.18
    @State private var mirror = true

    private var width: Double { max(208, min(520, size.width - 52)) }
    private var unit: Double { width / 500 }
    private var height: Double { 266 * unit }
    private var center: CGPoint { .init(x: (68 + 364 * position) * unit, y: height / 2) }
    private var dark: Bool { scheme == .dark }
    private var paper: Color { Color(glassHex: dark ? 0x212227 : 0xffffff) }
    private var percent: String { "\(Int((position * 100).rounded()))%" }

    /// Use the same vector artwork for the page and the two textures. The
    /// reflected image extends past the edges and includes two nearby lights.
    nonisolated private static func printArt(_ c: CGContext, unit: Double, dark: Bool, reflection: Bool = false) {
        c.saveGState()
        defer { c.restoreGState() }
        c.scaleBy(x: unit, y: unit)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        func color(_ value: Int, _ a: CGFloat = 1) -> CGColor {
            let components = [
                CGFloat((value >> 16) & 255) / 255, CGFloat((value >> 8) & 255) / 255, CGFloat(value & 255) / 255, a,
            ]
            return CGColor(colorSpace: space, components: components)!
        }
        func blend(_ colors: [Int], _ from: CGPoint, _ to: CGPoint) {
            let gradient = CGGradient(colorsSpace: space, colors: colors.map { color($0) } as CFArray, locations: nil)!
            c.drawLinearGradient(
                gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        blend(
            dark ? [0x242055, 0x5644bc, 0x4b1f76] : [0x4661ec, 0x856ff7, 0xf0abd7], .init(x: 40, y: 240),
            .init(x: 484, y: -15))

        func wave(_ d: Double) {
            c.move(to: .init(x: -120, y: 95 + d))
            c.addCurve(
                to: .init(x: 226, y: 153 + d * 0.86),
                control1: .init(x: 75, y: 15 + d * 0.26), control2: .init(x: 108, y: 211 + d * 1.3))
            c.addCurve(
                to: .init(x: 628, y: 50 + d),
                control1: .init(x: 351, y: 91 + d * 0.35), control2: .init(x: 325, y: -57 + d * 1.46))
        }
        func ribbon(_ offset: Double, _ shades: [Int]) {
            c.saveGState()
            wave(offset)
            c.addLine(to: .init(x: 628, y: 500))
            c.addLine(to: .init(x: -120, y: 500))
            c.closePath()
            c.clip()
            blend(shades, .init(x: 70, y: 120), .init(x: 420, y: 183))
            c.restoreGState()
        }
        ribbon(-48, dark ? [0xf092aa, 0xe85e81, 0x5026ae] : [0xffc698, 0xff72ac, 0x9851e8])
        ribbon(-8, dark ? [0xd44f7f, 0xd73658, 0xff755f] : [0xff4e7e, 0xff5257, 0xffb343])
        ribbon(31, dark ? [0x5523a3, 0x3a347c, 0x2153c2] : [0x6732ce, 0x574ee6, 0x176deb])
        ribbon(97, dark ? [0x251e50, 0x1b317e, 0x008695] : [0x342bb5, 0x245ce0, 0x04d5ce])
        for i in -14...22 {
            let step = Double(i)
            wave(step * 12 + 4)
            c.setStrokeColor(color(0xffffff, i % 4 == 0 ? 0.47 : 0.19))
            c.setLineWidth(i % 4 == 0 ? 1.3 : 0.75)
            c.strokePath()
        }
        if reflection {
            c.setFillColor(color(0xffedcc))
            c.fillEllipse(in: .init(x: 64, y: -51, width: 160, height: 90))
            c.setFillColor(color(0x99ffff))
            c.fillEllipse(in: .init(x: 274, y: 231, width: 148, height: 126))
        }
    }

    private var spec: GlassSurfaceSpec {
        let u = unit, point = center, night = dark
        let pane = CGRect(x: 73 * u, y: 69 * u, width: 180 * u, height: 128 * u)
        let optics = GlassOptics(
            borderColor: .white, borderAlpha: 0.38, borderWidth: 0.9 * u, saturation: 1.08,
            rim: 1.45, rimWidth: 1.3, mirror: mirror ? 2 : 0)
        let refraction = GlassSurfaceRefraction(
            refract: 36, magnify: 0.08, dispersion: 0.14, blurCenter: 0, blurEdge: 1.2
        ) { back, _ in
            Self.printArt(back, unit: u, dark: night)
            return true
        }
        let reflection = GlassSurfaceReflection(height: 120 * u) { around, _ in
            Self.printArt(around, unit: u, dark: night, reflection: true)
        }
        let r = 58.0 * u
        var lens = GlassSurfaceLens(
            rect: CGRect(x: point.x - r, y: point.y - r, width: 2 * r, height: 2 * r), surface: paper,
            optics: optics, refraction: refraction, reflection: reflection)
        lens.blob = GlassBlob(
            bounds: pane.offsetBy(dx: -point.x, dy: -point.y), radius: 32 * u, softness: softness * u,
            tint: frost, blur: frost * 12 * u, color: night ? Color(glassHex: 0x211c4c) : .white,
            bendCurve: 1.45, bendDepth: 1.25, borderAlpha: 0.46, borderWidth: u, borderShade: 1, saturation: 1.2)
        lens.bevel = 38
        lens.shadow = 0.19
        var config = GlassSurfaceSpec(width: width, height: height, unit: u) { _, _ in lens }
        config.button = true
        config.joinsNeighbors = false
        return config
    }

    private func move(by amount: Double) { position = max(0, min(1, position + amount)) }
    private func reset() {
        position = 0.681
        softness = 54
        frost = 0.18
        mirror = true
        handle.invalidate()
    }

    private var drawing: some View {
        let u = unit, night = dark
        return ZStack(alignment: .topLeading) {
            Canvas { context, _ in
                context.withCGContext { Self.printArt($0, unit: u, dark: night) }
            }
            GlassSurfaceCanvas(spec, controller: handle)
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: 22 * u, weight: .medium)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.32), radius: 3, y: 1)
                .position(center)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0).onChanged { value in
                position = max(0, min(1, (value.location.x / u - 68) / 364))
            }
        )
        .focusable()
        .onKeyPress(.leftArrow) {
            move(by: -0.04)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            move(by: 0.04)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Round lens")
        .accessibilityValue(percent)
        .accessibilityAdjustableAction { direction in move(by: direction == .increment ? 0.04 : -0.04) }
    }

    private var panel: some View {
        VStack(spacing: 18) {
            VStack(spacing: 14) {
                drawing
                Text("Drag the round lens to join or separate the glass.")
                    .glassFont(size: 13, weight: .medium).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).padding(.horizontal, 15).padding(.bottom, 15)
            }
            .background {
                RoundedRectangle(cornerRadius: 22).fill(paper).shadow(color: .black.opacity(0.06), radius: 10, y: 4)
            }
            VStack(spacing: 12) {
                HStack {
                    Text("Join softness").frame(width: 102, alignment: .leading).accessibilityHidden(true)
                    Slider(value: $softness, in: 1...100) { Text("Join softness") }.labelsHidden()
                }
                HStack {
                    Text("Pane frost").frame(width: 102, alignment: .leading).accessibilityHidden(true)
                    Slider(value: $frost, in: 0...1) { Text("Pane frost") }.labelsHidden()
                }
                HStack {
                    Toggle("Reflections", isOn: $mirror).toggleStyle(.switch).fixedSize()
                    Spacer()
                    Button("Reset", action: reset).buttonStyle(.bordered)
                }
            }
            .glassFont(size: 14).padding(.horizontal, 12)
        }.frame(width: width).padding(.vertical, 14)
    }
    var body: some View {
        ViewThatFits(in: .vertical) {
            panel.fixedSize()
            ScrollView { panel }
        }
    }
}
