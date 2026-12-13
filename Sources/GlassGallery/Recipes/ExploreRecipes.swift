import SwiftUI
import LiquidGlass

// MARK: - glass-lab-basic

/// Use a negative bend for the reversed lens.
struct MagnifierExample: View {
    @State private var point = CGPoint.zero

    var body: some View {
        GlassScene {
            VStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { row in
                    Text("Refraction \(row)").font(.largeTitle.bold())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.mint)
        } content: {
            GlassMagnifier(
                options: .init(size: 156, depth: 0.55, bend: 1.7, dispersion: 1.4, zoom: 1.29, blur: 0),
                position: $point, label: "Text magnifier"
            )
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

// MARK: - glass-wave-lab-basic

struct ScrubbableWaveExample: View {
    @State private var pictures = [CGImage]()
    @State private var player = GlassWavePlayer()
    @Environment(\.glassReducedMotion) private var still
    private let style = SweepWave.lab(from: .center)

    var body: some View {
        VStack(spacing: 18) {
            if let before = pictures.first, let after = pictures.last, pictures.count == 2 {
                GlassWave(
                    before: before, after: after, progress: player.progress,
                    source: CGRect(x: 50, y: 218, width: 180, height: 46),
                    style: style, cornerRadius: 28
                )
                .frame(width: 280, height: 280)
                Slider(value: Binding(get: { player.progress }, set: { player.scrub($0) }))
                Button(player.isPlaying ? "Pause" : "Play") {
                    if player.isPlaying {
                        player.pause()
                    } else {
                        player.play(
                            style: style, startingAt: player.progress >= 1 ? 0 : player.progress,
                            reducedMotion: still
                        )
                    }
                }
            }
        }
        .frame(width: 280)
        .onAppear {
            pictures = [Color.indigo, Color.mint].enumerated().compactMap { index, color in
                let card = color.overlay {
                    Text(index == 0 ? "Ready" : "Done").font(.largeTitle.bold())
                }.frame(width: 280, height: 280)
                let renderer = ImageRenderer(content: card)
                renderer.scale = 2
                return renderer.cgImage
            }
        }
        .onDisappear { player.reset() }
    }
}

// MARK: - glass-canvas-basic

struct DraggableLensExample: View {
    @Environment(\.glassTuning.control) private var optics
    @State private var handle = GlassCanvasController()
    @State private var centerX = 140.0

    var body: some View {
        let spec = GlassCanvasSpec(width: 280, height: 144, fgUnderLens: 1, cursorLight: true) {
            back, front, _, _ in
            for i in 0..<14 {
                let rect = CGRect(x: 5 + 20 * i, y: 20, width: 12, height: 104)
                back.setFillColor(red: 0.1, green: CGFloat(i) / 14, blue: 1, alpha: 1)
                back.fill(rect)
                front.setFillColor(gray: 0.55, alpha: 1)
                front.fill(rect)
            }
            return GlassLensState(
                center: CGPoint(x: centerX, y: 72), size: CGSize(width: 128, height: 96),
                cornerRadius: 32, optics: optics
            )
        }
        GlassCanvas(spec, controller: handle)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { event in
                    centerX = min(216, max(64, event.location.x))
                    handle.invalidate()
                }
            )
            .accessibilityLabel("Color lens")
            .accessibilityAdjustableAction { direction in
                centerX = min(216, max(64, centerX + (direction == .increment ? 12 : -12)))
                handle.invalidate()
            }
    }
}

// MARK: - glass-surface-basic

struct JoinedPanesExample: View {
    @State private var handle = GlassCanvasController()
    @State private var offset = 64.0
    private static func stripes(_ context: CGContext) {
        for i in 0..<3 {
            context.setFillColor(red: 0.1, green: 0.28 * CGFloat(i + 1), blue: 1, alpha: 1)
            context.fill(CGRect(x: 100 * i, y: 0, width: 100, height: 160))
        }
    }

    var body: some View {
        let spec = GlassSurfaceSpec(width: 300, height: 160) { refresh, _ in
            var lens = GlassSurfaceLens(
                rect: CGRect(x: 42, y: 34, width: 112, height: 92),
                corners: .init(24), optics: .init(rim: 1.35),
                refraction: .init(refract: 34, magnify: 0.08) { back, _ in
                    Self.stripes(back)
                    return refresh
                }
            )
            lens.blob = GlassBlob(
                bounds: CGRect(x: offset, y: -46, width: 92, height: 92),
                radius: 46, softness: 40, tint: 0.28, blur: 4,
                color: .white, borderAlpha: 0.4, borderWidth: 1
            )
            return lens
        }
        VStack {
            Canvas { context, _ in context.withCGContext { Self.stripes($0) } }
                .frame(width: 300, height: 160)
                .overlay { GlassSurfaceCanvas(spec, controller: handle) }
                .clipShape(RoundedRectangle(cornerRadius: 22))
            Slider(value: $offset, in: 0...100) { Text("Distance") }
                .onChange(of: offset) { _, _ in handle.invalidate() }
        }
        .frame(width: 300)
    }
}

// MARK: - glass-mirror-basic

struct RimReflectionExample: View {
    @State private var distance = 14.0
    @State private var color = Color.orange

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: distance) {
                Color.clear.frame(height: 56)
                GlassSlideToConfirm(
                    "Slide to confirm", resetAfter: 1.2, size: .xl, fill: false, mirror: true
                ) {
                    try await Task.sleep(for: .milliseconds(350))
                }
            }
            .glassBackdrop {
                VStack(spacing: 0) {
                    Capsule().fill(color).frame(height: 56)
                    Spacer(minLength: 0)
                }
            }
            ColorPicker("Reflection color", selection: $color)
            Slider(value: $distance, in: 0...60) { Text("Distance") }
        }
        .frame(width: 276)
    }
}

// MARK: - glass-backdrop-basic

/// Mounted sampling follows the live scroll position inside this scene.
struct ScrollingBackdropExample: View {
    var body: some View {
        GlassScene(surface: .white, sampling: .mounted(framesPerSecond: 30, scale: 1.5)) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<24) { row in
                        Text("Swatch \(row + 1)")
                            .font(.largeTitle.bold())
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .background(Color(hue: Double(row) / 24, saturation: 0.6, brightness: 0.9))
                    }
                }
            }
        } content: {
            GlassLayer(tint: 0.04, swell: false, optics: .init(magnify: 0.7))
                .frame(width: 160, height: 160)
        }
        .clipped()
    }
}
