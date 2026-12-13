import SwiftUI
import LiquidGlass

/// The shared mirror scene from the original developer lab. Each object
/// lives in the same coordinate space as the glass that reflects it.
struct MirrorLab: View {
    let size: CGSize
    @Environment(\.colorScheme) private var scheme
    @AppStorage("gallery.mirror.color") private var color = 0xff9330
    @AppStorage("gallery.mirror.gap") private var gap = 14.0
    @AppStorage("gallery.mirror.height") private var height = 56.0
    @AppStorage("gallery.mirror.below") private var below = false
    @AppStorage("gallery.mirror.hidden") private var hidden = false
    @State private var tab = "week"
    @State private var delivery: String?
    private let swatches = [0xff9330, 0xff3b5c, 0x2f6bff, 0x22c55e, 0xffd60a, 0xffffff, 0x000000]

    private var rgb: Binding<UInt32> {
        .init(get: { UInt32(truncatingIfNeeded: color) }, set: { color = Int($0) })
    }

    private func reset() {
        color = swatches[0]
        gap = 14
        height = 56
        below = false
        hidden = false
    }

    var body: some View {
        if size.width < 622 || size.height < 438 {
            ScrollView {
                VStack(spacing: 30) {
                    controls
                    samples
                }
                .padding(.horizontal, 16).padding(.vertical, 18)
                .frame(maxWidth: .infinity)
            }
        } else {
            HStack(spacing: 32) {
                controls.frame(width: 282)
                ScrollView {
                    samples.frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                }
                .frame(maxWidth: 400)
                .scrollClipDisabled()
            }
            .padding(.horizontal, 18)
        }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Reflections").font(.headline)
                Spacer()
                Button("Reset", action: reset).buttonStyle(.plain).foregroundStyle(.tint)
            }
            RGBRow(title: "Object color", rgb: rgb, initial: UInt32(swatches[0]))
            HStack(spacing: 8) {
                ForEach(swatches, id: \.self) { swatch in
                    Button {
                        color = swatch
                    } label: {
                        Circle().fill(Color(glassHex: UInt32(swatch)))
                            .overlay(Circle().stroke(.primary.opacity(0.15), lineWidth: 0.75))
                            .overlay {
                                if swatch == color {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(
                                            [0xffffff, 0xffd60a, 0xff9330].contains(color) ? .black : .white)
                                }
                            }
                            .frame(maxWidth: 29).aspectRatio(1, contentMode: .fit)
                            .frame(minHeight: 30).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(format: "Color #%06X", swatch))
                    .accessibilityAddTraits(color == swatch ? .isSelected : [])
                }
            }
            LabSlider(title: "Distance", value: $gap, initial: 14, range: LabScale.gap.range, step: LabScale.gap.step)
            LabSlider(
                title: "Object height", value: $height, initial: 56, range: LabScale.height.range,
                step: LabScale.height.step)
            Picker("Position", selection: $below) {
                Text("Above").tag(false)
                Text("Below").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented)
            Toggle("Hide objects", isOn: $hidden).toggleStyle(.switch)
            Text("Hold the slider or press a tab to see the color in the clear rim.")
                .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: 340)
        .background(.background, in: RoundedRectangle(cornerRadius: 20))
    }

    private func specimen<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: gap) {
            if !below { Color.clear.frame(height: height) }
            content()
            if below { Color.clear.frame(height: height) }
        }
        .frame(width: 256)
        .glassBackdrop {
            VStack(spacing: 0) {
                if below { Spacer(minLength: 0) }
                Capsule().fill(Color(glassHex: rgb.wrappedValue)).frame(height: height)
                    .opacity(hidden ? 0 : 1)
                if !below { Spacer(minLength: 0) }
            }
        }
    }

    private var samples: some View {
        VStack(spacing: 56) {
            specimen {
                GlassSlideToConfirm(
                    "Slide to confirm", resetAfter: 1.2, size: .xl,
                    fillColor: Color(glassHex: scheme == .dark ? 0x404040 : 0xd4d4d4),
                    fillInk: scheme == .dark ? .white : Palette.carbon
                ) {}
            }
            specimen {
                GlassButton("Play", systemImage: "play", iconPosition: .start, size: .xl, tint: 0) {}
            }
            specimen {
                HStack(spacing: 12) {
                    GlassButton("Publish", material: .tinted(Palette.carbon), size: .lg) {}
                        .foregroundStyle(.white)
                    GlassButton(
                        "Cancel", material: .tinted(.white), size: .lg,
                        optics: .init(borderColor: .black, borderAlpha: 0.15, borderWidth: 1)
                    ) {}
                    .foregroundStyle(Palette.carbon)
                }
            }
            specimen {
                GlassTabs(
                    options: [.init("day", "Day"), .init("week", "Week"), .init("month", "Month")],
                    value: $tab, label: "Period", size: .lg)
            }
            specimen {
                GlassSelect(
                    "Delivery",
                    options: [
                        .init("standard", "Standard"), .init("express", "Express"), .init("same-day", "Same day"),
                    ], value: $delivery, placeholder: "Choose a speed", name: "speed")
            }
        }
        .frame(width: 256)
    }
}
