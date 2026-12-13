import SwiftUI
import LiquidGlass

// MARK: - glass-button-clear

/// Place the artwork inside the backdrop so the clear rim can bend it.
struct ClearButtonExample: View {
    @State private var playing = false

    var body: some View {
        GlassButton("Play", systemImage: "play", iconPosition: .start, size: .xl, tint: 0) {
            playing = true
        }
        .disabled(playing)
        .frame(width: 300, height: 160)
        .glassBackdrop {
            LinearGradient(colors: [.mint, .cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }
}

// MARK: - glass-button-tinted

struct TintedButtonsExample: View {
    @State private var confirmed = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                GlassButton("Continue", material: .tinted(.blue), size: .lg) { confirmed = true }
                GlassButton("Delete", material: .tinted(.red), size: .lg) { confirmed = false }
            }
            .foregroundStyle(.white)
            Text(confirmed ? "Saved" : "Draft")
        }
    }
}

// MARK: - glass-button-pull

struct PullButtonExample: View {
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            GlassButton("Hold and drag", size: .lg, tint: 0.2, pull: true) {
                count += 1
            }
            .frame(width: 300, height: 120)
            .glassBackdrop {
                HStack(spacing: 8) {
                    ForEach(0..<30, id: \.self) { _ in
                        Rectangle().fill(.secondary).frame(width: 1, height: 40)
                    }
                }
            }
            Text("Released inside \(count) times")
        }
    }
}

// MARK: - glass-button-corners

struct ButtonCornersExample: View {
    @State private var projects = 0

    var body: some View {
        VStack(spacing: 16) {
            GlassButton(
                "New project", systemImage: "plus", iconPosition: .start,
                size: .xl, tint: 0.3, corners: .init(16)
            ) {
                projects += 1
            }
            Text("Projects \(projects)")
        }
    }
}

// MARK: - glass-button-props

struct ButtonOptionsExample: View {
    @State private var tint = 0.35
    @State private var pull = true
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            GlassButton(
                "Add", systemImage: "plus", iconPosition: .start,
                size: .lg, tint: tint, pull: pull,
                optics: .init(refraction: 1.1, dispersion: 0.14)
            ) { count += 1 }
            Text("Added \(count)")
            Slider(value: $tint, in: 0...1) { Text("Tint") }
            Toggle("Pull on drag", isOn: $pull)
        }
        .frame(maxWidth: 320)
    }
}

// MARK: - glass-button-scrim

struct ButtonOnArtworkExample: View {
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Chase the northern lights").font(.largeTitle.bold())
            GlassButton(
                saved ? "Saved" : "Plan the trip", systemImage: saved ? "checkmark" : "arrow.right",
                size: .lg, tint: 0.35
            ) { saved.toggle() }
        }
        .padding(32).foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .glassBackdrop(surface: .black) {
            LinearGradient(colors: [.teal, .indigo, .black], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }
}

// MARK: - glass-button-link

/// A native Link keeps its usual navigation behavior.
struct ButtonLinkExample: View {
    var body: some View {
        Link(destination: URL(string: "https://liquidglass.onemorethink.dev/docs")!) {
            HStack {
                Text("Read the docs")
                GlassIcon("arrow.right", size: 18)
            }
        }
        .buttonStyle(GlassButtonStyle(material: .tinted(.purple), size: .lg))
        .foregroundStyle(.white)
    }
}

// MARK: - glass-button-swap

struct ButtonSwapExample: View {
    @State private var playing = false

    var body: some View {
        GlassButton(
            playing ? "Pause" : "Play",
            systemImage: playing ? "pause" : "play",
            iconPosition: .start, size: .xl, tint: 0
        ) {
            playing.toggle()
        }
    }
}

// MARK: - glass-action-button-basic

/// Replace the delay with your async deployment operation.
struct DeployExample: View {
    @State private var revision = 0

    var body: some View {
        VStack(spacing: 24) {
            GlassActionButton(
                "Deploy to production", pendingLabel: "Deploying", successLabel: "Deployed",
                resetKey: revision, sweep: .init(options: .init(from: .center)),
                material: .tinted(.glassBlue), size: .lg
            ) {
                try await Task.sleep(for: .milliseconds(1400))
            }
            .foregroundStyle(.white)
            Button("Start over") { revision += 1 }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
    }
}

// MARK: - glass-action-button-reset

/// The first attempt fails locally. Retry to see the success and reset states.
struct AddToCartExample: View {
    @State private var failOnce = true

    var body: some View {
        GlassActionButton(
            "Add to cart", pendingLabel: "Adding", successLabel: "Added",
            errorLabel: "Retry", resetAfter: 2.4,
            icon: AnyView(GlassIcon("plus", size: 18)),
            material: .tinted(.blue), size: .lg
        ) {
            try await Task.sleep(for: .milliseconds(900))
            if failOnce {
                failOnce = false
                throw URLError(.notConnectedToInternet)
            }
        }
        .foregroundStyle(.white)
    }
}

// MARK: - glass-button-group-basic

struct MessageActionsExample: View {
    @State private var status = "Inbox"

    var body: some View {
        VStack(spacing: 16) {
            GlassButtonGroup(size: .lg) {
                GlassButtonGroupItem(reveal: "Archive", action: { status = "Archived" }) {
                    GlassIcon("archivebox", size: 18)
                }
                GlassButtonGroupSeparator()
                GlassButtonGroupItem("Reply") { status = "Replying" }
                GlassButtonGroupItem("Forward") { status = "Forwarding" }
            }
            Text(status)
        }
    }
}

// MARK: - glass-button-group-split

struct SplitActionsExample: View {
    @State private var status = "Draft"

    var body: some View {
        VStack(spacing: 16) {
            GlassButtonGroup(size: .lg, material: .tinted(.indigo)) {
                GlassButtonGroupItem("Send") { status = "Sent" }
                GlassButtonGroupSeparator()
                GlassButtonGroupItem("Schedule") { status = "Scheduled" }
            }
            .foregroundStyle(.white)
            Text(status)
        }
    }
}

// MARK: - glass-button-group-vertical

struct VerticalZoomExample: View {
    @State private var zoom = 3.0

    var body: some View {
        HStack(spacing: 24) {
            GlassCounter(value: zoom, follow: true, fontSize: 36, weight: .semibold)
            GlassButtonGroup(orientation: .vertical, size: .lg) {
                GlassButtonGroupItem(action: { zoom += 1 }) {
                    GlassIcon("plus", size: 18)
                }.disabled(zoom >= 5).accessibilityLabel("Zoom in")
                GlassButtonGroupSeparator()
                GlassButtonGroupItem(action: { zoom -= 1 }) {
                    GlassIcon("minus", size: 18)
                }.disabled(zoom <= 1).accessibilityLabel("Zoom out")
            }
        }
    }
}

// MARK: - glass-slide-to-confirm-compact

struct ConfirmSendExample: View {
    var body: some View {
        GlassSlideToConfirm(
            "Send", pendingLabel: "Sending", successLabel: "Sent",
            resetAfter: 2.6, size: .xl
        ) {
            try await Task.sleep(for: .milliseconds(1400))
        }
        .frame(width: 256)
    }
}

// MARK: - glass-slide-to-confirm-mirror

/// The orange surface supplies a local reflection to the moving thumb.
struct MirroredAlarmExample: View {
    var body: some View {
        VStack(spacing: 12) {
            Text("Snooze").font(.title2.bold()).foregroundStyle(.white)
                .frame(width: 288, height: 96)
                .background(Color.orange, in: Capsule())
                .glassReflector()
            GlassSlideToConfirm(
                "Slide to stop", successLabel: "Stopped", resetAfter: 2.6,
                icon: AnyView(RoundedRectangle(cornerRadius: 6).frame(width: 28, height: 28)),
                size: .xl, fill: false, mirror: true
            ) {
                try await Task.sleep(for: .milliseconds(300))
            }
        }
        .frame(width: 288)
        .glassBackdrop { Color.gray.opacity(0.12) }
    }
}

// MARK: - glass-slide-to-confirm-sweep

struct ConfirmPublishExample: View {
    @State private var published = false

    var body: some View {
        VStack(spacing: 24) {
            GlassSwap(published ? "Published" : "Draft")
            GlassSlideToConfirm(
                "Slide to publish", pendingLabel: "Publishing", successLabel: "Published",
                size: .lg, sweep: .init(options: .init(from: .center), change: { published = true })
            ) {
                try await Task.sleep(for: .milliseconds(500))
            }
            .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassSweeps()
    }
}
