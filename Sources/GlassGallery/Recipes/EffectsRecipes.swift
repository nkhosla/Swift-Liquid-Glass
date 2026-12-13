import SwiftUI
import LiquidGlass

// MARK: - glass-toast-basic

/// Post several notifications, then press the stack to expand it.
struct NotificationStackExample: View {
    @State private var center = GlassToastCenter()
    @State private var count = 0

    var body: some View {
        GlassButton("Notify", systemImage: "bell", iconPosition: .start) {
            count += 1
            center("Event \(count) created", description: "Friday at 10:00")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
        .overlay {
            GlassToaster(toaster: center, title: AnyView(Text("Notifications")), side: .top)
        }
    }
}

// MARK: - glass-toast-types

struct ToastKindsExample: View {
    @State private var center = GlassToastCenter()

    var body: some View {
        VStack(spacing: 18) {
            GlassButton("Success") { center.success("Changes saved") }
            GlassButton("Warning") { center.warning("Storage is almost full") }
            GlassButton("Error") { center.error("Could not connect") }
            GlassButton("Upload") {
                center.promise(
                    loading: "Uploading photos…",
                    success: { _ in .init("Photos uploaded") },
                    error: { _ in .init("Upload failed") }
                ) {
                    try await Task.sleep(for: .seconds(2))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
        .overlay { GlassToaster(toaster: center, side: .bottom) }
    }
}

// MARK: - glass-toast-custom

struct MessageToastExample: View {
    @State private var center = GlassToastCenter()
    @State private var replying = false

    var body: some View {
        VStack(spacing: 12) {
            GlassButton("New message") {
                center(
                    .init(
                        "Hollis Grant", description: "Review the draft before noon?",
                        duration: 8, action: .init("Reply") { replying = true }, data: "HG"
                    ))
            }
            if replying { Text("Replying to Hollis") }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
        .overlay {
            GlassToaster(toaster: center, side: .bottom, align: .center, label: "Messages") { item, _ in
                var message = item
                if let initials = item.data as? String {
                    message.icon = AnyView(
                        Text(initials).foregroundStyle(.white)
                            .frame(width: 36, height: 36).background(.blue, in: Circle()))
                }
                return AnyView(GlassToast(message, toaster: center))
            }
        }
    }
}

// MARK: - glass-sweep-basic

/// The example simulates a payment locally.
struct ReceiptSweepExample: View {
    @State private var paid = false

    var body: some View {
        VStack(spacing: 24) {
            Text(paid ? "Paid" : "$48.00").font(.largeTitle.bold())
            GlassActionButton(
                "Pay now", pendingLabel: "Paying", successLabel: "Paid",
                sweep: .init(
                    from: .center, colors: [.green, .mint, .yellow, .white],
                    change: { paid = true }
                ),
                material: .tinted(.green), size: .lg
            ) {
                try await Task.sleep(for: .milliseconds(600))
            }
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
    }
}

// MARK: - glass-sweep-options

struct BandOrWaveExample: View {
    @State private var direction = SweepFrom.top
    @State private var band = false
    @State private var number = 1

    var body: some View {
        let style = SweepOptions(
            from: direction, look: band ? .band : .wave,
            colors: [.indigo, .blue, .cyan, .mint]
        )
        VStack(spacing: 22) {
            Picker("From", selection: $direction) {
                ForEach(SweepFrom.allCases, id: \.self) { edge in
                    Text(edge.rawValue.capitalized).tag(edge)
                }
            }
            Toggle("Use a band", isOn: $band)
            GlassActionButton(
                "Turn page \(number)", pendingLabel: "Turning", successLabel: "Turned",
                resetAfter: 1.5, sweep: .init(options: style, change: { number += 1 })
            ) { try await Task.sleep(for: .milliseconds(500)) }
        }
        .frame(maxWidth: 280)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
    }
}

// MARK: - glass-sweep-wave

struct CustomWaveExample: View {
    @State private var night = false
    private var options: SweepOptions {
        var wave = SweepWave.lab(from: .bottom)
        wave.palette = .ocean
        wave.particleCount = 80
        wave.rendering.gain = 1.1
        return SweepOptions(from: .bottom, wave: wave)
    }

    var body: some View {
        GlassScene {
            LinearGradient(
                colors: night ? [.indigo, .black] : [.mint, .blue],
                startPoint: .top, endPoint: .bottom
            )
        } content: {
            GlassActionButton(
                "Change scene", pendingLabel: "Preparing", successLabel: "Changed",
                resetAfter: 1.4, sweep: .init(options: options, change: { night.toggle() })
            ) {
                try await Task.sleep(for: .milliseconds(500))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassSweeps()
        }
    }
}

// MARK: - glass-sweep-ripple

/// Use global coordinates for the center of the ripple.
struct RippleExample: View {
    @State private var page = GlassSweepController()

    var body: some View {
        GeometryReader { proxy in
            let bounds = proxy.frame(in: .global)
            LinearGradient(colors: [.purple, .teal], startPoint: .leading, endPoint: .trailing)
                .overlay { Text("Tap anywhere").font(.largeTitle.bold()).foregroundStyle(.white) }
                .contentShape(Rectangle())
                .onTapGesture { point in
                    page.gatherPage(at: CGPoint(x: point.x + bounds.minX, y: point.y + bounds.minY))
                }
        }
        .glassSweeps(page)
    }
}
