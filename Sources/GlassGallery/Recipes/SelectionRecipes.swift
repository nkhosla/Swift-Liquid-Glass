import SwiftUI
import LiquidGlass

// MARK: - glass-input-basic

struct EmailFieldExample: View {
    @State private var address = ""
    @State private var attempts = 0

    var body: some View {
        VStack(spacing: 16) {
            GlassInput(
                "Email", text: $address, name: "email", clearable: true,
                invalid: attempts > 0 && address.isEmpty, attempt: attempts
            )
            GlassInputError(
                "Enter your email", match: attempts > 0 && address.isEmpty,
                attempt: attempts
            )
            GlassButton("Continue", material: .tinted(.blue)) { attempts += 1 }
                .foregroundStyle(.white)
        }
        .frame(maxWidth: 320)
    }
}

// MARK: - glass-input-validation

struct ValidatedEmailExample: View {
    @State private var email = GlassInputController(
        "", rules: .init(required: true, format: .email))
    @State private var accepted = false

    var body: some View {
        VStack(spacing: 16) {
            GlassInput(
                "name@example.com", controller: email, accessibilityLabel: "Address",
                start: AnyView(GlassIcon("envelope", size: 18)), clearLabel: "Clear address",
                onValueChange: { value, change in
                    if value.contains(where: \.isWhitespace) { change.cancel() }
                }
            )
            .onChange(of: email.value) { _, _ in accepted = false }
            GlassInputError("Enter an address", controller: email, match: .valueMissing)
            GlassInputError("Check the address", controller: email, match: .typeMismatch)
            HStack {
                GlassButton("Reset") { email.reset() }
                GlassButton("Focus") { email.focus() }
                GlassButton("Check") { accepted = email.validate() }
            }
            if accepted { Label("Valid address", systemImage: "checkmark") }
        }
        .frame(maxWidth: 340)
    }
}

// MARK: - glass-search-basic

/// Choose a layer while the query is empty, then type “studio”.
struct LayeredSearchExample: View {
    @State private var query = ""
    @State private var chosen = ""
    private let layers: [GlassSearchLayer] = [
        .init(
            "library", label: "Library", systemImage: "books.vertical",
            items: [
                .init("song", label: "Summer session", keywords: ["music"]),
                .init("clip", label: "Studio tour", keywords: ["video"]),
            ]),
        .init(
            "recent", label: "Recent", systemImage: "clock",
            items: [
                .init("take", label: "Studio take"),
                .init("cover", label: "Summer artwork"),
            ]),
    ]

    var body: some View {
        VStack(spacing: 24) {
            GlassSearch(
                layers: layers, label: "Search", placeholder: "Find music or video",
                query: $query, defaultLayer: "library", arrive: false,
                onAction: { item, layer in chosen = "\(layer.label) / \(item.label)" }
            )
            Text(chosen).font(.headline)
        }
        .frame(maxWidth: 420, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-search-arrival

/// The field enters when mounted. Give the view a new identity to replay it.
struct ArrivingSearchExample: View {
    @State private var query = ""
    @State private var chosen = ""
    private let layers: [GlassSearchLayer] = [
        .init(
            "library", label: "Library", systemImage: "books.vertical",
            items: [
                .init("song", label: "Summer session", keywords: ["music"]),
                .init("clip", label: "Studio tour", keywords: ["video"]),
            ]),
        .init(
            "recent", label: "Recent", systemImage: "clock",
            items: [
                .init("take", label: "Studio take"),
                .init("cover", label: "Summer artwork"),
            ]),
    ]

    var body: some View {
        VStack(spacing: 24) {
            GlassSearch(
                layers: layers, label: "Search", placeholder: "Find music or video",
                query: $query, defaultLayer: "library", arrive: true,
                onAction: { item, layer in chosen = "\(layer.label) / \(item.label)" }
            )
            Text(chosen).font(.headline)
        }
        .frame(maxWidth: 420, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-select-basic

struct DeliveryChoiceExample: View {
    @State private var choice: String?

    var body: some View {
        GlassSelect(
            "Delivery",
            options: [
                .init("standard", "Standard"),
                .init("express", "Express"),
                .init("same-day", "Same day"),
                .init("pickup", "Pickup (closed today)", disabled: true),
            ],
            value: $choice, placeholder: "Choose a speed"
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}

// MARK: - glass-tabs-basic

struct PeriodTabsExample: View {
    @State private var selected = 0
    private let visits = [86.0, 538, 2340, 27610]

    var body: some View {
        VStack(spacing: 24) {
            GlassCounter(value: visits[selected], follow: true, fontSize: 40, weight: .semibold)
            GlassTabs(
                options: [.init(0, "Day"), .init(1, "Week"), .init(2, "Month"), .init(3, "Year")],
                value: $selected, label: "Time period"
            )
        }
    }
}

// MARK: - glass-tabs-icons

struct LayoutTabsExample: View {
    @State private var layout = 0

    var body: some View {
        GlassTabs(
            options: [
                .init(0, "List", systemImage: "list.bullet"),
                .init(1, "Grid", systemImage: "square.grid.2x2"),
                .init(2, "Rows", systemImage: "rectangle.split.1x2"),
            ],
            value: $layout, label: "Layout", size: .lg
        )
    }
}

// MARK: - glass-tabs-vertical

struct VerticalTabsExample: View {
    @State private var tool = 0

    var body: some View {
        HStack(spacing: 28) {
            GlassTabs(
                options: [
                    .init(0, "Select", systemImage: "cursorarrow"),
                    .init(1, "Crop", systemImage: "crop"),
                    .init(2, "Type", systemImage: "textformat"),
                    .init(3, "Layers", systemImage: "square.3.layers.3d"),
                ],
                value: $tool, label: "Tools", orientation: .vertical, size: .lg
            )
            GlassSwap(["Select", "Crop", "Type", "Layers"][tool])
        }
    }
}

// MARK: - glass-date-reel-basic

struct SendAtExample: View {
    @State private var date = Date()

    var body: some View {
        VStack(spacing: 20) {
            GlassDateReel(date: $date, minuteStep: 5, label: "Send at", name: "send")
            Text(date, format: .dateTime.month().day().hour().minute())
                .monospacedDigit()
            GlassButton("Tomorrow") {
                date = Calendar.current.date(byAdding: .day, value: 1, to: date) ?? date
            }
        }
    }
}

// MARK: - range-slider

struct BrightnessExample: View {
    @State private var brightness = 60.0

    var body: some View {
        GlassRangeSlider(
            value: $brightness, in: 0...100, step: 1,
            label: "Brightness", startIcon: "moon", endIcon: "sun"
        )
        .frame(maxWidth: 384)
    }
}

// MARK: - switch

struct AlertsExample: View {
    @State private var alerts = true

    var body: some View {
        GlassSwitch(checked: $alerts, label: "Notifications", description: "Banners and sounds")
    }
}

// MARK: - checkbox

struct CheckboxesExample: View {
    @State private var wifi = true
    @State private var sync = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GlassCheckbox(checked: $wifi, label: "Wi-Fi")
            GlassCheckbox(checked: $sync, label: "Sync photos", shape: .circle)
        }
    }
}

// MARK: - range-slider-colors

struct RangeSliderColorsExample: View {
    @State private var values = [20.0, 45, 65, 85]
    private let colors: [Color] = [.glassBlue, .green, .orange, .pink]
    private let labels = ["Blue", "Green", "Orange", "Pink"]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(colors.indices, id: \.self) { i in
                GlassRangeSlider(value: $values[i], label: labels[i], color: colors[i])
            }
        }
        .frame(maxWidth: 384)
    }
}

// MARK: - switch-colors

struct SwitchColorsExample: View {
    @State private var values = [true, false, true, true]
    private let colors: [Color] = [.glassBlue, .green, .orange, .pink]
    private let labels = ["Blue", "Green", "Orange", "Pink"]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(colors.indices, id: \.self) { i in
                GlassSwitch(checked: $values[i], label: labels[i], color: colors[i])
            }
        }
        .frame(maxWidth: 384)
    }
}

// MARK: - checkbox-colors

struct CheckboxColorsExample: View {
    @State private var values = [true, false, true, true]
    private let colors: [Color] = [.glassBlue, .green, .orange, .pink]
    private let labels = ["Blue", "Green", "Orange", "Pink"]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(colors.indices, id: \.self) { i in
                GlassCheckbox(checked: $values[i], label: labels[i], color: colors[i])
            }
        }
        .frame(maxWidth: 384)
    }
}

// MARK: - glass-counter-basic

/// Change direction before the digits stop to retarget the active drums.
struct RollingNumberExample: View {
    @State private var count = 421.0

    var body: some View {
        VStack(spacing: 30) {
            GlassCounter(
                value: count, follow: true, fontSize: 60, weight: .semibold
            )
            HStack(spacing: 20) {
                GlassButton("Subtract") { count -= 78 }
                GlassButton("Add") { count += 125 }
            }
        }
    }
}

// MARK: - glass-lens-basic

struct CustomLensExample: View {
    @State private var selected: Int? = 0
    private let icons = ["house", "magnifyingglass", "heart", "person"]

    var body: some View {
        GlassLens(value: $selected) {
            HStack(spacing: 4) {
                ForEach(icons.indices, id: \.self) { i in
                    Button {
                        selected = i
                    } label: {
                        Image(systemName: icons[i])
                            .font(.title3)
                            .foregroundStyle(selected == i ? Color.blue : Color.secondary)
                            .frame(width: 64, height: 48)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .glassLensItem(i)
                }
            }
        }
        .padding(5)
        .background(.primary.opacity(0.06), in: Capsule())
    }
}
