import SwiftUI
import LiquidGlass

/// An optional clock for reproducible screenshots. The app uses the local date.
private enum GalleryDate: EnvironmentKey { static let defaultValue: Date? = nil }
extension EnvironmentValues {
    var galleryDate: Date? {
        get { self[GalleryDate.self] }
        set { self[GalleryDate.self] = newValue }
    }
    static var fixtureDate: Date? {
        Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 9, minute: 41))
    }
}

struct Demo: Identifiable, Hashable {
    let id: String, name: String, family: String
    static func find(_ name: String) -> Self? { Family.all.flatMap(\.demos).first { $0.id == name } }
    var variant: String {
        if id.hasPrefix("glass-" + family + "-") { return String(id.dropFirst(7 + family.count)) }
        return id.hasSuffix("-colors") ? "colors" : "basic"
    }
    var gridRows: Int {
        switch family {
        case "button": return ["clear", "swap"].contains(variant) ? 7 : 0
        case "button-group": return variant == "basic" ? 7 : 0
        case "accordion": return variant == "basic" ? 13 : 11
        case "dialog": return variant == "inline" ? 0 : 7
        case "menu": return variant == "basic" ? 9 : 11
        case "sweep": return variant == "ripple" ? 0 : variant == "options" ? 9 : 7
        case "slide-to-confirm": return variant == "sweep" ? 9 : 0
        case "input", "popover", "dropdown-menu", "search", "select", "toast": return 7
        default: return 0
        }
    }
}

struct Family: Identifiable {
    let id: String, title: String, symbol: String, section: String, demos: [Demo]
    init(_ key: String, _ title: String, _ symbol: String, _ section: String, _ variants: [String] = ["basic"]) {
        self.id = key
        self.title = title
        self.symbol = symbol
        self.section = section
        demos = variants.map { variant in
            let plain = ["switch", "checkbox", "range-slider"].contains(key)
            let id = plain ? key + (variant == "basic" ? "" : "-" + variant) : "glass-" + key + "-" + variant
            return Demo(id: id, name: variant == "basic" ? "Default" : variant.capitalized, family: key)
        }
    }
    static let sections = ["Explore", "Actions", "Selection", "Content", "Presentation", "Effects"]
    static let all: [Family] = [
        .init("lab", "Optics Lab", "slider.horizontal.3", "Explore"),
        .init("wave-lab", "Wave Lab", "waveform.path", "Explore"),
        .init("canvas", "Custom Control", "waveform", "Explore"),
        .init("surface", "Joined Glass", "circle.grid.2x2", "Explore"),
        .init("mirror", "Reflection Lab", "circle.lefthalf.filled", "Explore"),
        .init("backdrop", "Live Backdrop", "square.stack.3d.up", "Explore"),
        .init(
            "button", "Button", "capsule", "Actions",
            ["clear", "tinted", "pull", "corners", "props", "scrim", "link", "swap"]),
        .init("action-button", "Action Button", "arrow.forward.circle", "Actions", ["basic", "reset"]),
        .init("button-group", "Button Group", "rectangle.split.3x1", "Actions", ["basic", "split", "vertical"]),
        .init(
            "slide-to-confirm", "Slide to Confirm", "arrow.right.to.line", "Actions", ["compact", "mirror", "sweep"]),
        .init("input", "Input", "character.cursor.ibeam", "Selection", ["basic", "validation"]),
        .init("search", "Search", "magnifyingglass", "Selection", ["basic", "arrival"]),
        .init("select", "Select", "chevron.up.chevron.down", "Selection"),
        .init("tabs", "Tabs", "rectangle.3.group", "Selection", ["basic", "icons", "vertical"]),
        .init("date-reel", "Date Reel", "calendar", "Selection"),
        .init("range-slider", "Range Slider", "slider.horizontal.below.rectangle", "Selection", ["basic", "colors"]),
        .init("switch", "Switch", "switch.2", "Selection", ["basic", "colors"]),
        .init("checkbox", "Checkbox", "checkmark.square", "Selection", ["basic", "colors"]),
        .init(
            "badge", "Badge", "seal", "Content", ["basic", "colors", "dock", "inline", "palette", "product", "tint"]),
        .init("card", "Card", "rectangle.roundedtop", "Content", ["basic", "widgets"]),
        .init("accordion", "Accordion", "rectangle.expand.vertical", "Content", ["basic", "tiles"]),
        .init("carousel", "Carousel", "rectangle.stack", "Content", ["basic", "vertical"]),
        .init("counter", "Counter", "number", "Content"),
        .init(
            "dialog", "Dialog", "rectangle.center.inset.filled", "Presentation",
            ["basic", "alert", "stack", "inline", "async"]),
        .init(
            "dropdown-menu", "Dropdown Menu", "menubar.arrow.up.rectangle", "Presentation",
            ["basic", "group", "stretch"]),
        .init("menu", "Menu", "ellipsis.circle", "Presentation", ["basic", "options", "sides", "commands"]),
        .init("popover", "Popover", "bubble.left", "Presentation"),
        .init("toast", "Toast", "bell", "Presentation", ["basic", "types", "custom"]),
        .init("sweep", "Page Sweep", "water.waves", "Effects", ["basic", "options", "wave", "ripple"]),
        .init("lens", "Lens", "circle.dotted", "Effects"),
    ]
}

enum Palette {
    static let blue = Color(glassHex: 0x0088ff), green = Color(glassHex: 0x30d158), orange = Color(glassHex: 0xff6b35)
    static let pink = Color(glassHex: 0xff375f), yellow = Color(glassHex: 0xffd60a), violet = Color(glassHex: 0xbf5af2)
    static let indigo = Color(glassHex: 0x5e5ce6), carbon = Color(glassHex: 0x171717), gray = Color(glassHex: 0xececee)
    static let cobalt = Color(glassHex: 0x155dfc), emerald = Color(glassHex: 0x009966), red = Color(glassHex: 0xe7000b)
    static let swatches: [Color] = [
        .glassBlue, Color(glassHex: 0x34c759), Color(glassHex: 0xff9500), Color(glassHex: 0xff2d55),
    ]
    static let names = ["Blue", "Green", "Orange", "Pink"]
    static let rainbow = [
        Color(glassHex: 0x0a84ff), Color(glassHex: 0xff6b3d), yellow, green, violet, pink,
        Color(glassHex: 0x64d2ff), Color(glassHex: 0xff9f0a),
    ]
}

struct SampleGrid: View {
    let rows: Int
    var columns = 13
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let ink: Color = scheme == .dark ? .white : .black
        Canvas { context, size in
            let w = size.width / 2, h = size.height / 2
            for row in 0..<rows {
                for column in 0..<columns {
                    let d = hypot(
                        (Double(column) - Double(columns - 1) / 2) / (Double(columns) / 2),
                        (Double(row) - Double(rows - 1) / 2) / (Double(rows) / 2))
                    let alpha = min(1, max(0, (1 - d) / 0.45))
                    let x = (w - Double(columns) * 20).rounded() + Double(column) * 40
                    let y = (h - Double(rows) * 20).rounded() + Double(row) * 40
                    let paint = GraphicsContext.Shading.color(ink.opacity(alpha * 0.1))
                    context.fill(Path(CGRect(x: x, y: y, width: 40, height: 1)), with: paint)
                    context.fill(Path(CGRect(x: x, y: y, width: 1, height: 40)), with: paint)
                }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct DemoStage: View {
    let demo: Demo
    @Environment(\.colorScheme) private var scheme
    @State private var center = GlassToastCenter()
    @State private var sweep = GlassSweepController()
    var body: some View {
        let color = scheme == .dark ? Color(glassHex: 0x121315) : Palette.gray
        GlassScene(surface: color) {
            if demo.gridRows > 0 {
                GeometryReader { g in
                    let form = demo.id == "glass-input-basic", compact = g.size.width < 640
                    SampleGrid(rows: demo.gridRows, columns: demo.id == "glass-accordion-basic" ? 15 : 13)
                        .offset(
                            x: form && !compact ? -64 : 0, y: form && compact ? -28 : demo.family == "select" ? 14 : 0)
                }
            } else {
                color
            }
        } content: {
            GeometryReader { g in
                sample(g.size)
                    .frame(width: g.size.width, height: g.size.height)
                    .foregroundStyle(scheme == .dark ? Color.white : Palette.carbon)
                    .glassFont(size: 15)
                    .accessibilityIdentifier("example." + demo.id)
            }
            .glassPresentationHost()
            .glassSweeps(sweep)
            .overlay {
                if demo.family == "toast" {
                    ToastRegion(variant: demo.variant, center: center)
                } else {
                    GlassToaster(toaster: center, gather: false, side: .bottom, align: .center)
                }
            }
            .environment(\.glassSweepController, sweep)
        }
        .glassIconSet(DemoGlyphs.paths)
        .clipped()
    }
    #if os(iOS)
    private var panelOptions: GlassPresentationOptions {
        if demo.family == "dialog", !["inline", "alert", "stack"].contains(demo.variant) { return .init() }
        return .init(focusAfterReveal: true, keepMounted: true)
    }
    #endif
    @ViewBuilder private func sample(_ size: CGSize) -> some View {
        let key = demo.family, variant = demo.variant
        switch key {
        case "button", "button-group", "action-button", "slide-to-confirm":
            ActionExamples(family: key, variant: variant, size: size, center: center)
        case "input", "search", "date-reel", "range-slider", "checkbox", "switch", "tabs", "counter", "lens":
            FieldExamples(family: key, variant: variant, size: size, center: center)
        case "badge", "card", "carousel", "accordion":
            ContentExamples(family: key, variant: variant, size: size)
        case "menu", "dropdown-menu", "select", "popover", "dialog":
            PopupExamples(family: key, variant: variant, size: size, center: center)
                #if os(iOS)
            // Prepare touch panels when their example appears. Forms that
            // request text focus on appear must mount only when presented.
            .glassPresentationOptions(panelOptions)
                #endif
        case "wave-lab": WaveLab(size: size)
        case "canvas": ControlLab(size: size)
        case "surface": SurfaceLab(size: size)
        case "mirror": MirrorLab(size: size)
        case "backdrop": LiveBackdropDemo()
        case "toast", "sweep": EffectExamples(family: key, variant: variant, size: size, center: center, sweep: sweep)
        default: OpticsLab()
        }
    }
}
