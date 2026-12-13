import SwiftUI
import LiquidGlass

/// Shared by the preview controls and the automatic comparison with the lab sources.
struct LabScale: Sendable {
    let range: ClosedRange<Double>
    let step: Double
    static let dim = Self(range: 0...1, step: 0.01)
    static let borderWidth = Self(range: 0...4, step: 0.1)
    static let shine = Self(range: 0...1, step: 0.01)
    static let scrub = Self(range: 0...1, step: 0.001)
    static let gap = Self(range: 0...120, step: 1)
    static let height = Self(range: 8...120, step: 1)
}

struct LabField<Record>: Identifiable {
    let id, label: String
    let path: WritableKeyPath<Record, Double>
    let range: ClosedRange<Double>, step: Double
    init(
        _ key: String, _ name: String, _ path: WritableKeyPath<Record, Double>, _ range: ClosedRange<Double>,
        _ step: Double
    ) {
        id = key
        label = name
        self.path = path
        self.range = range
        self.step = step
    }
}

struct OpticsValues: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable { case layer, lens, card, dialog }
    var mode: Mode = .layer
    var card = GlassPanelStyle.card
    var dialog = GlassPanelStyle.dialog
    var dim = 0.3
    var lens = GlassMagnifierOptions()

    var panel: GlassPanelStyle {
        get { mode == .dialog ? dialog : card }
        set { if mode == .dialog { dialog = newValue } else { card = newValue } }
    }
    var baseline: GlassPanelStyle { mode == .dialog ? .dialog : .card }
    mutating func reset() {
        switch mode {
        case .layer: break
        case .lens: lens = .init()
        case .card: card = .card
        case .dialog:
            dialog = .dialog
            dim = 0.3
        }
    }
    var presets: [(String, GlassPanelStyle)] {
        if mode == .dialog {
            return [("Today", .dialog), ("Card", .card), ("Card before 2.2.1", .cardBefore221)]
        }
        return [
            ("Today", .card), ("Before 2.2.1", .cardBefore221),
            ("Glisse · Regular", .glisseRegular), ("Glisse · Default", .glisseDefault),
        ]
    }
    @MainActor static let lensFields: [LabField<GlassMagnifierOptions>] = [
        .init("size", "Size", \.size, 80...240, 2),
        .init("depth", "Depth", \.depth, 0.05...1, 0.01),
        .init("bend", "Bend", \.bend, -1...3, 0.05),
        .init("dispersion", "Dispersion", \.dispersion, 0...3, 0.05),
        .init("zoom", "Zoom", \.zoom, 1...2, 0.01),
        .init("blur", "Frost", \.blur, 0...12, 0.5),
    ]
    @MainActor static let groups: [(String, [LabField<GlassPanelStyle>])] = [
        (
            "Frost",
            [
                .init("frostedRadius", "Frosted radius", \.frostedRadius, 0...40, 0.5),
                .init("frostedOverlay", "Frosted overlay", \.frostedOverlay, 0...1, 0.01),
                .init("frostEdge", "Rim frost", \.frostEdge, 0.1...3, 0.05),
                .init("saturation", "Saturation", \.saturation, 0...2.5, 0.05),
                .init("clearBlur", "Clear blur · middle", \.clearBlur, 0...6, 0.05),
                .init("clearBlurEdge", "Clear blur · rim", \.clearBlurEdge, 0...6, 0.05),
            ]
        ),
        (
            "Refraction",
            [
                .init("refract", "Refract strength", \.refract, 0...3, 0.05),
                .init("bendDepth", "Bend depth", \.bendDepth, 0.05...3, 0.01),
                .init("bendCurve", "Bend curve", \.bendCurve, 0.3...12, 0.05),
                .init("dispersion", "Dispersion", \.dispersion, 0...3, 0.01),
                .init("magnify", "Magnify", \.magnify, 0...1, 0.01),
                .init("zoom", "Zoom", \.zoom, 1...2, 0.01),
            ]
        ),
        (
            "Light",
            [
                .init("lighting", "Glass light", \.lighting, 0...2, 0.05),
                .init("rim", "Rim light", \.rim, 0...3, 0.05),
                .init("rimWidth", "Rim width", \.rimWidth, 0.25...4, 0.05),
                .init("bevel", "Bevel", \.bevel, 0.25...3, 0.05),
                .init("fresnel", "Fresnel", \.fresnel, 0...5, 0.05),
                .init("inner", "Inner shade", \.inner, 0...3, 0.05),
                .init("reflection", "Top reflection", \.reflection, 0...3, 0.05),
                .init("caustic", "Caustic", \.caustic, 0...3, 0.05),
            ]
        ),
        (
            "Shadow",
            [
                .init("shadow", "Shadow", \.shadow, 0...3, 0.05),
                .init("shadowSoftness", "Softness", \.shadowSoftness, 0.2...3, 0.05),
                .init("shadowOffset", "Offset", \.shadowOffset, 0...3, 0.05),
            ]
        ),
    ]

    /// Export the same JSON shape as the development tuner. The extra
    /// computed keys are ignored when decoding into the native options.
    func json() throws -> String {
        struct Export: Encodable {
            let values: OpticsValues
            enum Key: CodingKey { case optics, blur, dim }
            struct LensOptics: Encodable {
                let bendMode = "bezel"
                let bendDepth, refraction, dispersion, zoom: Double
                let rimShine = 0.8, saturation = 1.0
            }
            func encode(to encoder: Encoder) throws {
                var extras = encoder.container(keyedBy: Key.self)
                if values.mode == .lens {
                    let lens = values.lens
                    try lens.encode(to: encoder)
                    try extras.encode(
                        LensOptics(
                            bendDepth: lens.depth, refraction: lens.bend,
                            dispersion: lens.dispersion, zoom: lens.zoom), forKey: .optics)
                } else {
                    try values.panel.encode(to: encoder)
                    try extras.encode(values.panel.blur, forKey: .blur)
                    if values.mode == .dialog { try extras.encode(values.dim, forKey: .dim) }
                }
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return String(decoding: try encoder.encode(Export(values: self)), as: UTF8.self)
    }

    @MainActor func swift() -> String {
        var lines = ["import SwiftUI", "import LiquidGlass", ""]
        if mode == .lens {
            let entries = Self.lensFields.map { "    \($0.id): \(lens[keyPath:$0.path])" }
            lines += [
                "let lens = GlassMagnifierOptions(", entries.joined(separator: ",\n"), ")",
                "let magnifier = GlassMagnifier(options: lens)",
            ]
            return lines.joined(separator: "\n")
        }
        func hex(_ c: UInt32) -> String { String(format: "0x%06x", c) }
        func tone(_ name: String, _ t: GlassPanelStyle.Tone) -> String {
            "style.\(name) = .init(tint: \(hex(t.tint)), tintAlpha: \(t.tintAlpha), border: \(hex(t.border)), borderAlpha: \(t.borderAlpha), shine: \(t.shine))"
        }
        lines.append("var style = GlassPanelStyle." + (mode == .dialog ? "dialog" : "card"))
        if panel.light != baseline.light { lines.append(tone("light", panel.light)) }
        if panel.dark != baseline.dark { lines.append(tone("dark", panel.dark)) }
        if panel.borderWidth != baseline.borderWidth { lines.append("style.borderWidth = \(panel.borderWidth)") }
        if panel.cursorLight != baseline.cursorLight { lines.append("style.cursorLight = \(panel.cursorLight)") }
        if panel.bendMode != baseline.bendMode { lines.append("style.bendMode = .\(panel.bendMode.rawValue)") }
        for field in Self.groups.flatMap(\.1) where panel[keyPath: field.path] != baseline[keyPath: field.path] {
            lines.append("style.\(field.id) = \(panel[keyPath:field.path])")
        }
        let dialog = mode == .dialog
        let name = dialog ? "TunedDialog" : "TunedCard"
        var source = Array(lines.prefix(3))
        source.append("struct \(name): View {")
        if dialog { source.append("    @State private var presented = false\n") }
        source.append("    private var style: GlassPanelStyle {")
        let settings = lines.dropFirst(3)
        if settings.count == 1 {
            source.append(dialog ? "        .dialog" : "        .card")
        } else {
            source.append(contentsOf: settings.map { "        " + $0 })
            source.append("        return style")
        }
        source += ["    }", "", "    var body: some View {"]
        if dialog {
            source += [
                "        GlassDialog(isPresented: $presented, style: style, dim: \(dim)) {",
                "            GlassButton(\"Open the dialog\") { presented = true }",
                "        } content: {",
                "            GlassDialogTitle(\"Publish this article?\")",
                "            GlassDialogFooter {",
                "                GlassDialogClose(\"Not yet\")",
                "                GlassDialogClose(\"Publish\", variant: .solid)",
                "            }",
                "        }",
            ]
        } else {
            source += [
                "        GlassCard(style: style) {", "            Text(\"Liquid Glass\").padding(24)", "        }",
            ]
        }
        source += ["    }", "}"]
        return source.joined(separator: "\n")
    }
}
