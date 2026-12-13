import SwiftUI
import LiquidGlass

struct StudioValues: Sendable {
    var date = GlassDateReelOptions()
    var reel = GlassReelStyle()
    var badge = GlassBadgeMotion()
    var tuning = GlassTuning()
    var search = GlassSearchOptions()
    var searchGlass = GlassSearchAppearance()
    var card = GlassCardAppearance()
    var searchOptions: GlassSearchOptions {
        var result = search
        result.appearance = searchGlass
        return result
    }
    var carousel = GlassCarouselOptions()
    var bend = GlassCarouselBend()
    var toast = GlassToastMotion()
    var toastTint = 0.6, toastBlur = 10.25
    var slideSize = 308.0
    var fade = true
    var sweep = SweepOptions()
    var center = SweepWave(center: true)
    var labCenter = WaveLabSettings.style(.center)
    var labEdge = WaveLabSettings.style(.bottom)

    @MainActor var cardSettings: [String: Double] {
        let changed = StudioGroup.cardControls.filter { $0.changed(self) }
        return Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0.value(in: self)) })
    }

    @MainActor static func gallery(_ saved: [String: Double]? = nil) -> Self {
        let stored =
            saved ?? (UserDefaults.standard.dictionary(forKey: WaveLabSettings.key) as? [String: Double]) ?? [:]
        var values = Self()
        for dial in StudioGroup.cardControls {
            if let v = stored[dial.id] { dial.update(&values, to: v) }
        }
        return values
    }

    mutating func setPreviewRate(_ speed: Double) {
        sweep.rate = speed
        toast.rate = speed
        search.rate = speed
        tuning.dialog.rate = speed
        tuning.popupRate = speed
    }

    func sweepOptions(from: SweepFrom, look: SweepLook = .wave, colors: [Color]? = nil) -> SweepOptions {
        var copy = sweep
        copy.from = from
        copy.look = look
        copy.colors = colors
        if from == .center { copy.wave = center }
        return copy
    }
}
/// User-created presets keep just the differences, so controls added later
/// can use their current defaults. The Swift export uses the same key paths.
struct StudioPreset: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let name: String
    let settings: [String: Double]

    @MainActor init(name: String, values: StudioValues) {
        self.id = UUID()
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let changed = StudioGroup.all.flatMap(\.controls).filter { $0.changed(values) }
        self.settings = Dictionary(uniqueKeysWithValues: changed.map { ($0.id, $0.value(in: values)) })
    }

    @MainActor func restore() -> StudioValues {
        var values = StudioValues()
        for dial in StudioGroup.all.flatMap(\.controls) {
            if let v = settings[dial.id] { dial.update(&values, to: v) }
        }
        return values
    }
}
private enum StudioKey: EnvironmentKey { static let defaultValue = StudioValues() }
extension EnvironmentValues {
    var studio: StudioValues {
        get { self[StudioKey.self] }
        set { self[StudioKey.self] = newValue }
    }
}

/// Keep the Swift export, reset button, numeric field and slider bound to
/// exactly the same property. This is native data, with no embedded web UI.
@MainActor struct StudioControl: Identifiable {
    let id: String
    let title: String
    let range: ClosedRange<Double>
    let step: Double
    var toggle = false
    var color = false
    private let get: (StudioValues) -> Double
    private let set: (inout StudioValues, Double) -> Void
    private static let defaults = StudioValues()
    var baseline: Double { self.get(Self.defaults) }
    init(
        _ id: String, _ title: String, _ path: WritableKeyPath<StudioValues, Double>, _ lower: Double, _ upper: Double,
        _ step: Double
    ) {
        self.id = id
        self.title = title
        range = lower...upper
        self.step = step
        get = { $0[keyPath: path] }
        set = { $0[keyPath: path] = $1 }
    }
    init(_ id: String, _ title: String, _ path: WritableKeyPath<StudioValues, Double?>, _ upper: Double, _ step: Double)
    {
        self.id = id
        self.title = title
        range = (-step)...upper
        self.step = step
        get = { $0[keyPath: path] ?? -step }
        set = { $0[keyPath: path] = $1 < 0 ? nil : $1 }
    }
    init(
        _ id: String, _ title: String, _ path: WritableKeyPath<StudioValues, Int>, _ lower: Double, _ upper: Double,
        _ step: Double
    ) {
        self.id = id
        self.title = title
        range = lower...upper
        self.step = step
        get = { Double($0[keyPath: path]) }
        set = { $0[keyPath: path] = Int($1.rounded()) }
    }
    init(_ id: String, _ title: String, _ path: WritableKeyPath<StudioValues, Bool>) {
        self.id = id
        self.title = title
        range = 0...1
        step = 1
        toggle = true
        get = { $0[keyPath: path] ? 1 : 0 }
        set = { $0[keyPath: path] = $1 >= 0.5 }
    }
    init(_ id: String, _ title: String, _ path: WritableKeyPath<StudioValues, UInt32>) {
        self.id = id
        self.title = title
        range = 0...0xffffff
        step = 1
        color = true
        get = { Double($0[keyPath: path]) }
        set = { $0[keyPath: path] = UInt32($1.rounded()) }
    }
    func value(in values: StudioValues) -> Double { get(values) }
    func changed(_ values: StudioValues) -> Bool { abs(get(values) - baseline) > 0.00000001 }
    func update(_ values: inout StudioValues, to number: Double) {
        guard number.isFinite else { return }
        let bounded = max(range.lowerBound, min(range.upperBound, number))
        set(&values, (bounded * 1e7).rounded() / 1e7)
    }
    func reset(_ values: inout StudioValues) { set(&values, baseline) }
    func code(_ values: StudioValues) -> String {
        let v = get(values)
        if color { return id + " = " + String(format: "0x%06x", UInt32(v)) }
        let number = String(format: "%.9g", locale: Locale(identifier: "en_US_POSIX"), v)
        return id + " = " + (toggle ? String(v >= 0.5) : number)
    }
}

@MainActor struct StudioGroup: Identifiable {
    let id: String
    let title: String
    let hint: String
    let controls: [StudioControl]

    static func suggested(_ family: String) -> String {
        switch family {
        case "wave-lab": return "labCenter"
        case "menu": return "menu"
        case "badge": return "badge"
        case "counter": return "reel"
        case "date-reel": return "date"
        case "select": return "stretch"
        case "dropdown-menu", "popover": return "morph"
        case "dialog", "search", "toast", "sweep": return family
        case "carousel": return "bend"
        case "canvas", "switch", "checkbox", "range-slider": return "control"
        case "button-group": return "reveal"
        case "input": return "input"
        case "card": return "card"
        case "lens", "lab", "backdrop", "surface", "mirror": return "mirror"
        case "slide-to-confirm", "tabs": return "springs"
        case "action-button": return "glow.wide"
        default: return "swell"
        }
    }
    static func code(_ values: StudioValues) -> String {
        let changes = all.flatMap(\.controls).filter { $0.changed(values) }
        var lines = ["import LiquidGlass"]
        for (key, initial) in [
            ("tuning", "GlassTuning()"), ("date", "GlassDateReelOptions()"), ("reel", "GlassReelStyle()"),
            ("badge", "GlassBadgeMotion()"), ("search", "GlassSearchOptions()"),
            ("searchGlass", "GlassSearchAppearance()"), ("card", "GlassCardAppearance()"),
            ("carousel", "GlassCarouselOptions()"), ("bend", "GlassCarouselBend()"), ("toast", "GlassToastMotion()"),
            ("sweep", "SweepOptions()"), ("center", "SweepWave(center: true)"),
            ("labCenter", "SweepWave.lab(from: .center)"), ("labEdge", "SweepWave.lab(from: .bottom)"),
        ] {
            let rows = changes.filter { $0.id.hasPrefix(key + ".") }
            if rows.isEmpty { continue }
            lines += ["", "var \(key) = \(initial)"]
            if key.hasPrefix("lab") && !rows.contains(where: { $0.id == key + ".cornerRadius" }) {
                lines.append(key + ".cornerRadius = 38")
            }
            lines += rows.map { $0.code(values) }
        }
        if let size = changes.first(where: { $0.id == "slideSize" }) {
            lines += ["", "let " + size.code(values), "// Limit the carousel slide width to this many points."]
        }
        if let fade = changes.first(where: { $0.id == "fade" }) {
            lines += ["", "let " + fade.code(values), "// Pass fade to GlassCarousel."]
        }
        for style in changes where ["toastTint", "toastBlur"].contains(style.id) {
            lines += ["", "let " + style.code(values)]
        }
        if changes.contains(where: { $0.id == "toastTint" }) {
            lines.append("// Pass tint: toastTint to GlassToaster.")
        }
        if changes.contains(where: { $0.id == "toastBlur" }) {
            lines.append("// Pass blur: toastBlur to GlassToaster.")
        }
        if changes.contains(where: { $0.id.hasPrefix("date.") }) {
            lines += ["", "// Pass options: date to GlassDateReel."]
        }
        if changes.contains(where: { $0.id.hasPrefix("reel.") }) {
            lines += ["", "// Apply .glassReelStyle(reel) to your view."]
        }
        if changes.contains(where: { $0.id.hasPrefix("badge.") }) {
            lines += ["", "// Apply .glassBadgeMotion(badge) to your view."]
        }
        if changes.contains(where: { $0.id.hasPrefix("tuning.") }) {
            lines += ["", "// Apply .glassTuning(tuning) to your view."]
        }
        let searchOptions = changes.contains { $0.id.hasPrefix("search.") }
        let searchLook = changes.contains { $0.id.hasPrefix("searchGlass.") }
        if searchLook {
            if !searchOptions { lines += ["", "var search = GlassSearchOptions()"] }
            lines.append("search.appearance = searchGlass")
        }
        if searchOptions || searchLook {
            lines += ["// Pass options: search to GlassSearch."]
        }
        if changes.contains(where: { $0.id.hasPrefix("card.") }) {
            lines += ["// Use GlassCard(appearance: card) { ... }."]
        }
        if changes.contains(where: { $0.id.hasPrefix("carousel.") }) {
            lines += ["// Pass options: carousel to GlassCarousel."]
        }
        if changes.contains(where: { $0.id.hasPrefix("bend.") }) { lines += ["// Pass bend: bend to GlassCarousel."] }
        if changes.contains(where: { $0.id.hasPrefix("toast.") }) {
            lines += ["// Pass motion: toast to GlassToaster."]
        }
        if changes.contains(where: { $0.id.hasPrefix("center.") }) {
            lines += ["// Use SweepOptions(from: .center, wave: center)."]
        }
        return lines.joined(separator: "\n")
    }
    static let all: [StudioGroup] = [
        swell, glow, smallGlow, morphGlow, smallMorphGlow, briefGlow, light, control, slide, pull, mirror, cohesion,
        springs, quick, swap, reveal, input, stretch, morph, menu,
        popup, dialog, buds, reel, date, badge, card, search, results, searchGlass, carousel, bend, toast, gather, haze,
        sweep, wave,
        center, labCenter, labEdge,
    ]

    private static let swell = StudioGroup(
        id: "swell", title: "Hover and press", hint: "Hover over a control, press it, or play an action.",
        controls: [
            .init("tuning.swell.pressScale", "Press scale", \.tuning.swell.pressScale, 0.6, 1.5, 0.01),
            .init("tuning.swell.hoverScale", "Hover scale", \.tuning.swell.hoverScale, 0.6, 1.5, 0.01),
            .init("tuning.swell.hoverGrow", "Hover grow", \.tuning.swell.hoverGrow, 0, 0.5, 0.01),
            .init("tuning.swell.maxGrow", "Max grow", \.tuning.swell.maxGrow, 0, 48, 0.5),
            .init("tuning.swell.dropletGap", "Droplet gap", \.tuning.swell.dropletGap, 0, 1, 0.01),
            .init("tuning.swell.pulse", "Pulse", \.tuning.swell.pulse, 0, 1, 0.01),
            .init("tuning.swell.kickX", "Kick x", \.tuning.swell.kickX, 0, 80, 1),
            .init("tuning.swell.kickY", "Kick y", \.tuning.swell.kickY, 0, 80, 1),
        ])

    private static let slide = StudioGroup(
        id: "slide", title: "Slide to confirm", hint: "Watch the idle highlight, then hold the space bar on the thumb.",
        controls: [
            .init("tuning.slide.shimmerSeconds", "Shimmer period", \.tuning.slide.shimmerSeconds, 0.3, 6, 0.05),
            .init("tuning.slide.reach", "Shimmer travel", \.tuning.slide.reach, 0, 1.5, 0.01),
            .init("tuning.slide.spread", "Shimmer width", \.tuning.slide.spread, 0, 6, 0.05),
            .init("tuning.slide.hintEvery", "Nudge interval", \.tuning.slide.hintEvery, 0, 10, 0.1),
            .init("tuning.slide.hintSpeed", "Nudge velocity", \.tuning.slide.hintSpeed, 0, 24, 0.5),
            .init("tuning.slide.holdDuration", "Keyboard hold", \.tuning.slide.holdDuration, 0.1, 4, 0.05),
        ])

    private static let control = StudioGroup(
        id: "control", title: "Control lenses",
        hint: "Drag the slider or press a checkbox or switch. Widths and offsets use the lens’s 120-unit design scale.",
        controls: [
            .init("tuning.control.refraction", "Refraction", \.tuning.control.refraction, 0, 120, 0.5),
            .init("tuning.control.restRefraction", "Rest refraction", \.tuning.control.restRefraction, 0, 80, 0.25),
            .init("tuning.control.bevelWidth", "Bevel width", \.tuning.control.bevelWidth, 2, 160, 0.5),
            .init("tuning.control.cornerRadius", "Slider corner radius", \.tuning.control.cornerRadius, 0, 160, 0.5),
            .init("tuning.control.magnification", "Magnification", \.tuning.control.magnification, 0, 3, 0.01),
            .init("tuning.control.dispersion", "Dispersion", \.tuning.control.dispersion, 0, 2, 0.01),
            .init("tuning.control.blurCenter", "Center blur", \.tuning.control.blurCenter, 0, 20, 0.05),
            .init("tuning.control.blurEdge", "Edge blur", \.tuning.control.blurEdge, 0, 20, 0.05),
            .init("tuning.control.frostBlur", "Frost blur", \.tuning.control.frostBlur, 0, 20, 0.05),
            .init("tuning.control.rimIntensity", "Rim intensity", \.tuning.control.rimIntensity, 0, 3, 0.01),
            .init("tuning.control.topReflection", "Top reflection", \.tuning.control.topReflection, 0, 3, 0.01),
            .init("tuning.control.innerShading", "Inner shading", \.tuning.control.innerShading, 0, 2, 0.01),
            .init("tuning.control.causticStrength", "Caustic strength", \.tuning.control.causticStrength, 0, 2, 0.01),
            .init("tuning.control.shadowOpacity", "Shadow opacity", \.tuning.control.shadowOpacity, 0, 1, 0.01),
            .init("tuning.control.shadowSoftness", "Shadow softness", \.tuning.control.shadowSoftness, 0, 96, 0.5),
            .init("tuning.control.shadowOffset", "Shadow offset", \.tuning.control.shadowOffset, -96, 96, 0.5),
            .init(
                "tuning.control.switchRefraction", "Switch refraction", \.tuning.control.switchRefraction, 0, 120, 0.5),
        ])

    private static func glowGroup(
        _ key: String, _ title: String, _ hint: String, _ profile: WritableKeyPath<StudioValues, GlassGlowProfile>
    ) -> StudioGroup {
        let prefix = "tuning.glow." + key + "."
        return StudioGroup(
            id: "glow." + key, title: title, hint: hint,
            controls: [
                .init(prefix + "amount", "Amount", profile.appending(path: \.amount), 0, 6, 0.02),
                .init(prefix + "stack", "Stack", profile.appending(path: \.stack), 1, 6, 0.5),
                .init(prefix + "select", "Select", profile.appending(path: \.select), 0, 1.5, 0.05),
                .init(prefix + "selectReach", "Select reach", profile.appending(path: \.selectReach), 0.1, 3, 0.05),
                .init(prefix + "selectSpread", "Select spread", profile.appending(path: \.selectSpread), 0, 3, 0.05),
                .init(prefix + "selectLeave", "Select leave", profile.appending(path: \.selectLeave), 0, 0.95, 0.05),
                .init(prefix + "reach", "Reach", profile.appending(path: \.reach), 0, 3, 0.05),
                .init(prefix + "spread", "Spread", profile.appending(path: \.spread), 0, 3, 0.05),
                .init(prefix + "hold", "Hold", profile.appending(path: \.hold), 0, 2, 0.01),
                .init(prefix + "riseSpeed", "Rise speed", profile.appending(path: \.riseSpeed), 1, 90, 0.5),
                .init(prefix + "fadeSpeed", "Fade speed", profile.appending(path: \.fadeSpeed), 1, 30, 0.5),
                .init(prefix + "spreadSpeed", "Spread speed", profile.appending(path: \.spreadSpeed), 1, 30, 0.5),
                .init(prefix + "cover", "Cover", profile.appending(path: \.cover), 0, 2, 0.05),
                .init(prefix + "coverUntil", "Cover until", profile.appending(path: \.coverUntil), 0, 1, 0.01),
                .init(
                    prefix + "coverFadeSpeed", "Cover fade speed", profile.appending(path: \.coverFadeSpeed), 1, 40, 0.5
                ),
                .init(prefix + "halo", "Halo", profile.appending(path: \.halo), 0, 1, 0.05),
            ])
    }
    private static let glow = glowGroup(
        "wide", "Press glow · wide", "Press a wide button or choose a menu item to see the light spread.",
        \.tuning.glow.wide)
    private static let smallGlow = glowGroup(
        "small", "Press glow · small", "Press a round button or hold a thumb. Short controls use this light.",
        \.tuning.glow.small)
    private static let morphGlow = glowGroup(
        "morph", "Popup glow · wide", "Open a popover or a dropdown menu from a wide button.", \.tuning.glow.morph)
    private static let smallMorphGlow = glowGroup(
        "morphSmall", "Popup glow · small", "Open a dropdown menu from the last button of a group.",
        \.tuning.glow.morphSmall)
    private static let briefGlow = StudioGroup(
        id: "glow.brief", title: "Brief glow", hint: "Touch a slider or a control with a short flash.",
        controls: [
            .init("tuning.glow.briefHold", "Brief hold", \.tuning.glow.briefHold, 0, 1, 0.01),
            .init("tuning.glow.briefRise", "Brief rise", \.tuning.glow.briefRise, 2, 120, 1),
            .init("tuning.glow.briefFade", "Brief fade", \.tuning.glow.briefFade, 1, 60, 0.5),
            .init("tuning.glow.briefSpread", "Brief spread", \.tuning.glow.briefSpread, 1, 60, 0.5),
        ])

    private static let light = StudioGroup(
        id: "light", title: "Surface light", hint: "Press and hold on a surface to see light follow the contact point.",
        controls: [
            .init("tuning.light.on", "Enabled", \.tuning.light.on),
            .init("tuning.light.strength", "Strength", \.tuning.light.strength, 0, 1, 0.01),
            .init("tuning.light.strengthDark", "Strength dark", \.tuning.light.strengthDark, 0, 1, 0.01),
            .init("tuning.light.press", "Press", \.tuning.light.press, 0, 1, 0.01),
            .init("tuning.light.size", "Size", \.tuning.light.size, 0.1, 3, 0.05),
            .init("tuning.light.sizeMin", "Size min", \.tuning.light.sizeMin, 0, 200, 1),
            .init("tuning.light.sizeMax", "Size max", \.tuning.light.sizeMax, 20, 600, 5),
            .init("tuning.light.rise", "Rise", \.tuning.light.rise, 0.05, 1, 0.01),
            .init("tuning.light.riseBounce", "Bounce on press", \.tuning.light.riseBounce, 0, 0.9, 0.01),
            .init("tuning.light.fade", "Fade", \.tuning.light.fade, 0.05, 2, 0.01),
        ])

    private static let pull = StudioGroup(
        id: "pull", title: "Pull", hint: "Drag a button beyond its edge, then let go.",
        controls: [
            .init("tuning.pull.on", "Enabled", \.tuning.pull.on),
            .init("tuning.pull.smallUntil", "Small until", \.tuning.pull.smallUntil, 0, 240, 1),
            .init("tuning.pull.smallReach", "Small reach", \.tuning.pull.smallReach, 0, 24, 0.5),
            .init("tuning.pull.smallReachPerPx", "Small reach per px", \.tuning.pull.smallReachPerPx, 0, 0.6, 0.01),
            .init("tuning.pull.reach", "Reach", \.tuning.pull.reach, 0, 24, 0.5),
            .init("tuning.pull.reachPerPx", "Reach per px", \.tuning.pull.reachPerPx, 0, 0.3, 0.005),
            .init("tuning.pull.reachMax", "Reach max", \.tuning.pull.reachMax, 0, 60, 1),
            .init("tuning.pull.resistance", "Resistance", \.tuning.pull.resistance, 0.05, 2, 0.05),
            .init("tuning.pull.follow", "Follow", \.tuning.pull.follow, 0.03, 0.8, 0.01),
            .init("tuning.pull.followPerPx", "Follow per px", \.tuning.pull.followPerPx, 0, 0.003, 0.0001),
            .init("tuning.pull.release", "Release", \.tuning.pull.release, 0.1, 1.5, 0.01),
            .init("tuning.pull.releaseBounce", "Release bounce", \.tuning.pull.releaseBounce, 0, 0.9, 0.01),
            .init("tuning.pull.stretch", "Stretch", \.tuning.pull.stretch, 0, 3, 0.05),
            .init(
                "tuning.pull.stretchPerSpeed", "Stretch per speed", \.tuning.pull.stretchPerSpeed, 0, 0.0006, 0.00001),
            .init(
                "tuning.pull.stretchPerDrift", "Stretch per drift", \.tuning.pull.stretchPerDrift, 0, 0.0006, 0.00001),
            .init("tuning.pull.smallStretchMax", "Small stretch max", \.tuning.pull.smallStretchMax, 0, 0.6, 0.01),
            .init("tuning.pull.stretchMax", "Stretch max", \.tuning.pull.stretchMax, 0, 0.6, 0.01),
            .init("tuning.pull.driftIn", "Drift in", \.tuning.pull.driftIn, 0, 60, 0.5),
            .init("tuning.pull.driftOut", "Drift out", \.tuning.pull.driftOut, 0, 60, 0.5),
        ])

    private static let mirror = StudioGroup(
        id: "mirror", title: "Reflections", hint: "Use a colorful backdrop to see the reflected rim.",
        controls: [
            .init("tuning.mirror.line", "Line", \.tuning.mirror.line, 0, 1, 0.05),
            .init("tuning.mirror.band", "Band", \.tuning.mirror.band, 0, 2, 0.05),
            .init("tuning.mirror.depth", "Depth", \.tuning.mirror.depth, 0.05, 2, 0.01),
            .init("tuning.mirror.fall", "Fall", \.tuning.mirror.fall, 0.2, 6, 0.05),
            .init("tuning.mirror.soft", "Soft", \.tuning.mirror.soft, 0, 1, 0.01),
            .init("tuning.mirror.gain", "Gain", \.tuning.mirror.gain, 0, 4, 0.05),
            .init("tuning.mirror.dim", "Dim", \.tuning.mirror.dim, 0, 1, 0.05),
            .init("tuning.mirror.under", "Under", \.tuning.mirror.under, 0, 1, 0.01),
            .init("tuning.mirror.underFull", "Under full", \.tuning.mirror.underFull, 0, 1, 0.01),
            .init("tuning.mirror.reach", "Reach", \.tuning.mirror.reach, 0.1, 3, 0.05),
            .init("tuning.mirror.reachMin", "Reach min", \.tuning.mirror.reachMin, 0, 96, 1),
            .init("tuning.mirror.reachMax", "Reach max", \.tuning.mirror.reachMax, 16, 240, 1),
            .init("tuning.mirror.near", "Near", \.tuning.mirror.near, 0, 1, 0.05),
            .init("tuning.mirror.mid", "Mid", \.tuning.mirror.mid, 0, 1, 0.05),
            .init("tuning.mirror.far", "Far", \.tuning.mirror.far, 0, 1, 0.05),
            .init("tuning.mirror.bounce", "Bounce", \.tuning.mirror.bounce, 0, 1.5, 0.05),
            .init("tuning.mirror.tint", "Tint", \.tuning.mirror.tint, 0, 1, 0.05),
            .init("tuning.mirror.fade", "Fade (ms)", \.tuning.mirror.fade, 0, 2000, 10),
        ])

    private static let cohesion = StudioGroup(
        id: "cohesion", title: "Cohesion", hint: "Move two glass controls close together to see their edges join.",
        controls: [
            .init("tuning.cohesion.on", "Enabled", \.tuning.cohesion.on),
            .init("tuning.cohesion.reach", "Reach", \.tuning.cohesion.reach, 0, 3, 0.01),
            .init("tuning.cohesion.reachMin", "Reach min", \.tuning.cohesion.reachMin, 0, 40, 1),
            .init("tuning.cohesion.reachMax", "Reach max", \.tuning.cohesion.reachMax, 0, 80, 1),
            .init("tuning.cohesion.light", "Light", \.tuning.cohesion.light, 0, 1, 0.01),
            .init("tuning.cohesion.lightFade", "Light fade", \.tuning.cohesion.lightFade, 0, 4, 0.05),
        ])

    private static let springs = StudioGroup(
        id: "springs", title: "Springs",
        hint: "Speed is in radians per second. A damping ratio of 1 brings the control to rest without overshoot.",
        controls: [
            .init("tuning.springs.press.omega", "Press Omega", \.tuning.springs.press.omega, 2, 80, 0.5),
            .init("tuning.springs.press.zeta", "Press Zeta", \.tuning.springs.press.zeta, 0.05, 1.5, 0.01),
            .init("tuning.springs.hoverX.omega", "Hover x Omega", \.tuning.springs.hoverX.omega, 2, 80, 0.5),
            .init("tuning.springs.hoverX.zeta", "Hover x Zeta", \.tuning.springs.hoverX.zeta, 0.05, 1.5, 0.01),
            .init("tuning.springs.hoverY.omega", "Hover y Omega", \.tuning.springs.hoverY.omega, 2, 80, 0.5),
            .init("tuning.springs.hoverY.zeta", "Hover y Zeta", \.tuning.springs.hoverY.zeta, 0.05, 1.5, 0.01),
            .init(
                "tuning.springs.dropletOut.omega", "Droplet out Omega", \.tuning.springs.dropletOut.omega, 2, 80, 0.5),
            .init(
                "tuning.springs.dropletOut.zeta", "Droplet out Zeta", \.tuning.springs.dropletOut.zeta, 0.05, 1.5, 0.01),
            .init("tuning.springs.dropletIn.omega", "Droplet in Omega", \.tuning.springs.dropletIn.omega, 2, 80, 0.5),
            .init("tuning.springs.dropletIn.zeta", "Droplet in Zeta", \.tuning.springs.dropletIn.zeta, 0.05, 1.5, 0.01),
            .init("tuning.springs.slide.omega", "Slide Omega", \.tuning.springs.slide.omega, 2, 80, 0.5),
            .init("tuning.springs.slide.zeta", "Slide Zeta", \.tuning.springs.slide.zeta, 0.05, 1.5, 0.01),
            .init("tuning.springs.drag.omega", "Drag Omega", \.tuning.springs.drag.omega, 2, 80, 0.5),
            .init("tuning.springs.drag.zeta", "Drag Zeta", \.tuning.springs.drag.zeta, 0.05, 1.5, 0.01),
        ])

    private static let quick = StudioGroup(
        id: "quick", title: "Quick tempo", hint: "Switch to quick tempo in the toolbar and reopen a menu.",
        controls: [
            .init("tuning.quick.stretchOpen", "Stretch open", \.tuning.quick.stretchOpen, 0.1, 6, 0.01),
            .init("tuning.quick.stretchClose", "Stretch close", \.tuning.quick.stretchClose, 0.1, 6, 0.01),
            .init("tuning.quick.morphOpen", "Morph open", \.tuning.quick.morphOpen, 0.1, 6, 0.01),
            .init("tuning.quick.morphClose", "Morph close", \.tuning.quick.morphClose, 0.1, 6, 0.01),
            .init("tuning.quick.menuOpen", "Menu open", \.tuning.quick.menuOpen, 0.05, 2, 0.01),
            .init("tuning.quick.menuClose", "Menu close", \.tuning.quick.menuClose, 0.05, 2, 0.01),
        ])

    private static let input = StudioGroup(
        id: "input", title: "Validation",
        hint: "Leave the address empty and press Subscribe to repeat the shake and error pill.",
        controls: [
            .init("tuning.input.shakeAmount", "Shake amount", \.tuning.input.shakeAmount, 0, 7, 0.05),
            .init("tuning.input.shakeDuration", "Shake time", \.tuning.input.shakeDuration, 0, 1.5, 0.01),
            .init("tuning.input.shakeEase.x1", "Shake x1", \.tuning.input.shakeEase.x1, 0, 1, 0.01),
            .init("tuning.input.shakeEase.y1", "Shake y1", \.tuning.input.shakeEase.y1, -1, 2, 0.01),
            .init("tuning.input.shakeEase.x2", "Shake x2", \.tuning.input.shakeEase.x2, 0, 1, 0.01),
            .init("tuning.input.shakeEase.y2", "Shake y2", \.tuning.input.shakeEase.y2, -1, 2, 0.01),
            .init("tuning.input.fromY", "Entry offset", \.tuning.input.fromY, -100, 100, 1),
            .init("tuning.input.fromScale", "Entry scale", \.tuning.input.fromScale, 0, 3, 0.01),
            .init("tuning.input.fromBlur", "Entry blur", \.tuning.input.fromBlur, 0, 32, 0.1),
            .init("tuning.input.bounce", "Entry bounce", \.tuning.input.bounce, 0, 0.95, 0.01),
            .init("tuning.input.visualDuration", "Entry time", \.tuning.input.visualDuration, 0.05, 2, 0.01),
            .init("tuning.input.hideAfter", "Hide after", \.tuning.input.hideAfter, 0, 12, 0.05),
            .init("tuning.input.leaveY", "Exit offset", \.tuning.input.leaveY, -100, 100, 1),
            .init("tuning.input.leaveScale", "Exit scale", \.tuning.input.leaveScale, 0, 3, 0.01),
            .init("tuning.input.leaveBlur", "Exit blur", \.tuning.input.leaveBlur, 0, 32, 0.1),
            .init("tuning.input.leaveDuration", "Exit time", \.tuning.input.leaveDuration, 0, 1.5, 0.01),
            .init("tuning.input.leaveEase.x1", "Exit x1", \.tuning.input.leaveEase.x1, 0, 1, 0.01),
            .init("tuning.input.leaveEase.y1", "Exit y1", \.tuning.input.leaveEase.y1, -1, 2, 0.01),
            .init("tuning.input.leaveEase.x2", "Exit x2", \.tuning.input.leaveEase.x2, 0, 1, 0.01),
            .init("tuning.input.leaveEase.y2", "Exit y2", \.tuning.input.leaveEase.y2, -1, 2, 0.01),
            .init("tuning.input.clearDuration", "Clear button entry", \.tuning.input.clearDuration, 0, 1.5, 0.01),
            .init("tuning.input.clearDelay", "Clear button delay", \.tuning.input.clearDelay, 0, 1.5, 0.01),
            .init("tuning.input.clearExit", "Clear button exit", \.tuning.input.clearExit, 0, 1.5, 0.01),
            .init("tuning.input.clearScale", "Clear button scale", \.tuning.input.clearScale, 0, 2, 0.01),
            .init("tuning.input.clearBlur", "Clear button blur", \.tuning.input.clearBlur, 0, 32, 0.1),
        ])

    private static let reveal = StudioGroup(
        id: "reveal", title: "Reveal",
        hint: "Open a label next to its icon or hover over the Clear button in the toast list.",
        controls: [
            .init("tuning.reveal.duration", "Reveal time", \.tuning.reveal.duration, 0, 2, 0.01),
            .init("tuning.reveal.ease.x1", "Curve x1", \.tuning.reveal.ease.x1, 0, 1, 0.01),
            .init("tuning.reveal.ease.y1", "Curve y1", \.tuning.reveal.ease.y1, -1, 2, 0.01),
            .init("tuning.reveal.ease.x2", "Curve x2", \.tuning.reveal.ease.x2, 0, 1, 0.01),
            .init("tuning.reveal.ease.y2", "Curve y2", \.tuning.reveal.ease.y2, -1, 2, 0.01),
            .init("tuning.reveal.touchHold", "Touch hold", \.tuning.reveal.touchHold, 0, 5, 0.01),
        ])

    private static let swap = StudioGroup(
        id: "swap", title: "Label changes",
        hint: "Play and pause in the Button example to see the icon and letters enter.",
        controls: [
            .init("tuning.swap.distance", "Vertical offset", \.tuning.swap.distance, -28, 28, 0.5),
            .init("tuning.swap.blur", "Icon blur", \.tuning.swap.blur, 0, 22, 0.1),
            .init("tuning.swap.duration", "Icon time", \.tuning.swap.duration, 0, 1.5, 0.01),
            .init("tuning.swap.ease.x1", "Icon x1", \.tuning.swap.ease.x1, 0, 1, 0.01),
            .init("tuning.swap.ease.y1", "Icon y1", \.tuning.swap.ease.y1, -1, 2, 0.01),
            .init("tuning.swap.ease.x2", "Icon x2", \.tuning.swap.ease.x2, 0, 1, 0.01),
            .init("tuning.swap.ease.y2", "Icon y2", \.tuning.swap.ease.y2, -1, 2, 0.01),
            .init("tuning.swap.letterBlur", "Letter blur", \.tuning.swap.letterBlur, 0, 32, 0.1),
            .init("tuning.swap.letterDarkness", "Letter darkness", \.tuning.swap.letterDarkness, 0, 1, 0.01),
            .init("tuning.swap.letterDuration", "Letter time", \.tuning.swap.letterDuration, 0, 1.5, 0.01),
            .init("tuning.swap.letterEase.x1", "Letter x1", \.tuning.swap.letterEase.x1, 0, 1, 0.01),
            .init("tuning.swap.letterEase.y1", "Letter y1", \.tuning.swap.letterEase.y1, -1, 2, 0.01),
            .init("tuning.swap.letterEase.x2", "Letter x2", \.tuning.swap.letterEase.x2, 0, 1, 0.01),
            .init("tuning.swap.letterEase.y2", "Letter y2", \.tuning.swap.letterEase.y2, -1, 2, 0.01),
            .init("tuning.swap.stagger", "Letter stagger", \.tuning.swap.stagger, 0, 0.15, 0.001),
            .init("tuning.swap.quickDuration", "Quick time", \.tuning.swap.quickDuration, 0, 1.5, 0.01),
            .init("tuning.swap.quickEase.x1", "Quick x1", \.tuning.swap.quickEase.x1, 0, 1, 0.01),
            .init("tuning.swap.quickEase.y1", "Quick y1", \.tuning.swap.quickEase.y1, -1, 2, 0.01),
            .init("tuning.swap.quickEase.x2", "Quick x2", \.tuning.swap.quickEase.x2, 0, 1, 0.01),
            .init("tuning.swap.quickEase.y2", "Quick y2", \.tuning.swap.quickEase.y2, -1, 2, 0.01),
            .init("tuning.swap.reducedDuration", "Reduced motion fade", \.tuning.swap.reducedDuration, 0, 0.8, 0.01),
        ])

    private static let stretch = StudioGroup(
        id: "stretch", title: "Stretch", hint: "Open the Select example to see the connection stretch and split.",
        controls: [
            .init("tuning.stretch.weight", "Weight", \.tuning.stretch.weight, 0.3, 6, 0.1),
            .init("tuning.stretch.openSpeed", "Open speed", \.tuning.stretch.openSpeed, 3, 24, 0.5),
            .init("tuning.stretch.openDamping", "Open damping", \.tuning.stretch.openDamping, 0.3, 1, 0.01),
            .init("tuning.stretch.closeSpeed", "Close speed", \.tuning.stretch.closeSpeed, 4, 30, 0.5),
            .init("tuning.stretch.detachAt", "Detach at", \.tuning.stretch.detachAt, 0.1, 0.95, 0.01),
            .init("tuning.stretch.snapSpeed", "Snap speed", \.tuning.stretch.snapSpeed, 1, 12, 0.1),
            .init("tuning.stretch.neckSoftness", "Neck softness", \.tuning.stretch.neckSoftness, 14, 90, 1),
            .init("tuning.stretch.neckPull", "Neck pull", \.tuning.stretch.neckPull, 0, 11, 0.5),
            .init("tuning.stretch.kick", "Kick", \.tuning.stretch.kick, 0, 80, 1),
            .init("tuning.stretch.recoilSpeed", "Recoil speed", \.tuning.stretch.recoilSpeed, 4, 40, 0.5),
            .init("tuning.stretch.recoilDamping", "Recoil damping", \.tuning.stretch.recoilDamping, 0.05, 1, 0.01),
            .init("tuning.stretch.triggerJolt", "Trigger jolt", \.tuning.stretch.triggerJolt, 0, 12, 0.5),
            .init("tuning.stretch.panelJolt", "Panel jolt", \.tuning.stretch.panelJolt, 0, 16, 0.5),
            .init("tuning.stretch.triggerSag", "Trigger sag", \.tuning.stretch.triggerSag, 0, 6, 0.1),
            .init("tuning.stretch.itemsAt", "Items at", \.tuning.stretch.itemsAt, 0.3, 0.99, 0.01),
            .init("tuning.stretch.itemsGap", "Items gap", \.tuning.stretch.itemsGap, 0, 0.25, 0.005),
            .init("tuning.stretch.itemsFade", "Items fade", \.tuning.stretch.itemsFade, 0.02, 0.6, 0.01),
            .init(
                "tuning.stretch.smallNeckSoftness", "Small neck softness", \.tuning.stretch.smallNeckSoftness, 4, 90, 1),
            .init("tuning.stretch.smallEdgeFade", "Small edge fade", \.tuning.stretch.smallEdgeFade, 0, 1, 0.01),
            .init("tuning.stretch.smallEdgeReach", "Small edge reach", \.tuning.stretch.smallEdgeReach, 0.05, 1, 0.01),
            .init("tuning.stretch.smallNeck", "Small neck", \.tuning.stretch.smallNeck, 0, 2, 0.05),
            .init("tuning.stretch.smallNeckWide", "Small neck wide", \.tuning.stretch.smallNeckWide, 0, 3, 0.05),
        ])

    private static let morph = StudioGroup(
        id: "morph", title: "Morph", hint: "Use the Popover or Dropdown Menu example.",
        controls: [
            .init("tuning.morph.openSpeed", "Open speed", \.tuning.morph.openSpeed, 4, 40, 0.5),
            .init("tuning.morph.openDamping", "Open damping", \.tuning.morph.openDamping, 0.3, 1, 0.01),
            .init("tuning.morph.crossSpeed", "Cross speed", \.tuning.morph.crossSpeed, 4, 40, 0.5),
            .init("tuning.morph.crossDamping", "Cross damping", \.tuning.morph.crossDamping, 0.3, 1, 0.01),
            .init("tuning.morph.pinch", "Pinch", \.tuning.morph.pinch, 0, 1.5, 0.05),
            .init("tuning.morph.calmSpeed", "Calm speed", \.tuning.morph.calmSpeed, 2, 30, 0.5),
            .init("tuning.morph.closePace", "Close pace", \.tuning.morph.closePace, 0.5, 6, 0.1),
            .init("tuning.morph.labelOut", "Label out", \.tuning.morph.labelOut, 0.02, 1, 0.01),
            .init("tuning.morph.contentFade", "Content fade", \.tuning.morph.contentFade, 0.02, 1, 0.01),
            .init("tuning.morph.labelBlur", "Label blur", \.tuning.morph.labelBlur, 0, 12, 0.5),
            .init("tuning.morph.contentBlur", "Content blur", \.tuning.morph.contentBlur, 0, 16, 0.5),
            .init("tuning.morph.zoom", "Zoom", \.tuning.morph.zoom, 0, 1, 0.05),
            .init("tuning.morph.gooey", "Gooey", \.tuning.morph.gooey, 0, 1, 0.01),
            .init("tuning.morph.softness", "Softness", \.tuning.morph.softness, 0, 40, 1),
            .init("tuning.morph.seed", "Seed", \.tuning.morph.seed, 0, 1, 0.05),
            .init("tuning.morph.cornersFrom", "Corners from", \.tuning.morph.cornersFrom, 0, 0.95, 0.01),
            .init("tuning.morph.weight", "Weight", \.tuning.morph.weight, 0.3, 8, 0.1),
            .init("tuning.morph.kick", "Kick", \.tuning.morph.kick, 0, 40, 0.5),
            .init("tuning.morph.swingSpeed", "Swing speed", \.tuning.morph.swingSpeed, 2, 40, 0.5),
            .init("tuning.morph.swingDamping", "Swing damping", \.tuning.morph.swingDamping, 0.05, 1, 0.01),
            .init("tuning.morph.throw", "Throw", \.tuning.morph.throw, 0, 80, 1),
            .init("tuning.morph.openDelay", "Open delay", \.tuning.morph.openDelay, 0, 0.6, 0.01),
            .init("tuning.morph.drop", "Drop", \.tuning.morph.drop, -200, 200, 5),
            .init("tuning.morph.dropDelay", "Drop delay", \.tuning.morph.dropDelay, 0, 0.8, 0.01),
            .init("tuning.morph.dropSpeed", "Drop speed", \.tuning.morph.dropSpeed, 2, 40, 0.5),
            .init("tuning.morph.dropDamping", "Drop damping", \.tuning.morph.dropDamping, 0.3, 1, 0.01),
            .init("tuning.morph.closeDelay", "Close delay", \.tuning.morph.closeDelay, 0, 0.6, 0.01),
            .init("tuning.morph.closeSoft", "Close soft", \.tuning.morph.closeSoft, 0, 1, 0.01),
            .init("tuning.morph.closeSpeed", "Close speed", \.tuning.morph.closeSpeed, 4, 40, 0.5),
            .init("tuning.morph.closeFade", "Close fade", \.tuning.morph.closeFade, 0.02, 0.6, 0.01),
            .init("tuning.morph.closeGlowReach", "Close glow reach", \.tuning.morph.closeGlowReach, 0.3, 3, 0.05),
            .init("tuning.morph.closeKick", "Close kick", \.tuning.morph.closeKick, 0, 1.5, 0.05),
            .init("tuning.morph.frostFrom", "Frost from", \.tuning.morph.frostFrom, 0, 0.95, 0.01),
            .init("tuning.morph.frostTo", "Frost to", \.tuning.morph.frostTo, 0.05, 1, 0.01),
        ])

    private static let popup = StudioGroup(
        id: "popup", title: "Popup lab",
        hint:
            "Try the Popup lab preset on a Select, Popover or Dropdown Menu. A return threshold of zero keeps the default fade.",
        controls: [
            .init("tuning.popupRate", "Playback rate", \.tuning.popupRate, 0.1, 3, 0.05),
            .init("tuning.stretch.closeFade", "List fade on close", \.tuning.stretch.closeFade, 0.01, 0.6, 0.01),
            .init("tuning.stretch.closeNeckPace", "Neck rewind speed", \.tuning.stretch.closeNeckPace, 0.1, 6, 0.05),
            .init("tuning.morph.carryLabel", "Carry the trigger label", \.tuning.morph.carryLabel),
            .init("tuning.morph.fitContent", "Fit inside rounded edges", \.tuning.morph.fitContent),
            .init("tuning.morph.closeLabel", "Return label from", \.tuning.morph.closeLabel, 0, 1, 0.01),
            .init("tuning.morph.closeLabelEnd", "Return label until", \.tuning.morph.closeLabelEnd, 0, 1, 0.01),
            .init("tuning.morph.melt", "Seam softness", \.tuning.morph.melt, 0, 80, 0.5),
            .init("tuning.morph.edgeSoft", "Opening edge blur", \.tuning.morph.edgeSoft, 0, 20, 0.1),
            .init("tuning.morph.edgeSharpAt", "Sharp edge at", \.tuning.morph.edgeSharpAt, 0.001, 1, 0.001),
        ])

    private static let menu = StudioGroup(
        id: "menu", title: "Grow", hint: "Open a Menu to see its corners and contents expand.",
        controls: [
            .init("tuning.menu.open", "Open", \.tuning.menu.open, 0.1, 1.5, 0.01),
            .init("tuning.menu.openBounce", "Open bounce", \.tuning.menu.openBounce, 0, 0.8, 0.01),
            .init("tuning.menu.close", "Close", \.tuning.menu.close, 0.1, 1.5, 0.01),
            .init("tuning.menu.closeBounce", "Close bounce", \.tuning.menu.closeBounce, 0, 0.8, 0.01),
            .init("tuning.menu.reach", "Reach", \.tuning.menu.reach, 0.1, 1.5, 0.005),
            .init("tuning.menu.reachBounce", "Reach bounce", \.tuning.menu.reachBounce, 0, 0.8, 0.01),
            .init("tuning.menu.size", "Size", \.tuning.menu.size, 0.1, 1.5, 0.005),
            .init("tuning.menu.sizeBounce", "Size bounce", \.tuning.menu.sizeBounce, 0, 0.8, 0.01),
            .init("tuning.menu.reachAcross", "Reach across", \.tuning.menu.reachAcross, 0.1, 1.5, 0.005),
            .init(
                "tuning.menu.reachAcrossBounce", "Reach across bounce", \.tuning.menu.reachAcrossBounce, 0, 0.8, 0.01),
            .init("tuning.menu.sizeAcross", "Size across", \.tuning.menu.sizeAcross, 0.1, 1.5, 0.005),
            .init("tuning.menu.sizeAcrossBounce", "Size across bounce", \.tuning.menu.sizeAcrossBounce, 0, 0.8, 0.01),
            .init("tuning.menu.round", "Round", \.tuning.menu.round, 0, 0.5, 0.01),
            .init("tuning.menu.roundFrom", "Round from", \.tuning.menu.roundFrom, 0, 1, 0.01),
            .init("tuning.menu.roundUntil", "Round until", \.tuning.menu.roundUntil, 0, 1, 0.01),
            .init("tuning.menu.labelFrom", "Label from", \.tuning.menu.labelFrom, 0, 1, 0.01),
            .init("tuning.menu.labelTo", "Label to", \.tuning.menu.labelTo, 0, 1, 0.01),
            .init("tuning.menu.labelBlur", "Label blur", \.tuning.menu.labelBlur, 0, 12, 0.5),
            .init("tuning.menu.contentFrom", "Content from", \.tuning.menu.contentFrom, 0, 1, 0.01),
            .init("tuning.menu.contentTo", "Content to", \.tuning.menu.contentTo, 0, 1, 0.01),
            .init("tuning.menu.closeFade", "Close fade", \.tuning.menu.closeFade, 0.01, 0.8, 0.01),
            .init("tuning.menu.contentBlur", "Content blur", \.tuning.menu.contentBlur, 0, 14, 0.5),
            .init("tuning.menu.contentZoom", "Content zoom", \.tuning.menu.contentZoom, 0, 0.6, 0.01),
            .init("tuning.menu.contentZoomFrom", "Content zoom from", \.tuning.menu.contentZoomFrom, 0, 0.95, 0.01),
            .init("tuning.menu.frostFrom", "Frost from", \.tuning.menu.frostFrom, 0, 1, 0.01),
            .init("tuning.menu.frostTo", "Frost to", \.tuning.menu.frostTo, 0, 1, 0.01),
        ])

    private static let dialog = StudioGroup(
        id: "dialog", title: "Dialog", hint: "Reopen the dialog to see changes. Set the rate to 0.25 to slow it down.",
        controls: [
            .init("tuning.dialog.rate", "Rate", \.tuning.dialog.rate, 0.1, 3, 0.05),
            .init("tuning.dialog.enterScale", "Enter scale", \.tuning.dialog.enterScale, 0.3, 1.4, 0.01),
            .init("tuning.dialog.exitScale", "Exit scale", \.tuning.dialog.exitScale, 0.3, 1.4, 0.01),
            .init("tuning.dialog.enterDuration", "Enter duration", \.tuning.dialog.enterDuration, 0.05, 2, 0.01),
            .init("tuning.dialog.enterFade", "Enter fade", \.tuning.dialog.enterFade, 0.01, 1, 0.01),
            .init("tuning.dialog.exitDuration", "Exit duration", \.tuning.dialog.exitDuration, 0.01, 1, 0.01),
            .init("tuning.dialog.spring.omega", "Spring Omega", \.tuning.dialog.spring.omega, 2, 60, 0.5),
            .init("tuning.dialog.spring.zeta", "Spring Zeta", \.tuning.dialog.spring.zeta, 0.05, 1.5, 0.01),
        ])

    private static let buds = StudioGroup(
        id: "buds", title: "Droplets",
        hint: "Focus an empty search field or open the carousel to see the droplets separate.",
        controls: [
            .init("tuning.buds.wait", "Wait", \.tuning.buds.wait, 0, 1, 0.005),
            .init("tuning.buds.lead", "Lead", \.tuning.buds.lead, 0, 0.5, 0.005),
            .init("tuning.buds.stagger", "Stagger", \.tuning.buds.stagger, 0, 0.2, 0.0005),
            .init("tuning.buds.from", "From", \.tuning.buds.from, 0, 1, 0.01),
            .init("tuning.buds.seed", "Seed", \.tuning.buds.seed, 0.05, 1, 0.01),
            .init("tuning.buds.grown", "Grown", \.tuning.buds.grown, 0.05, 1, 0.01),
            .init("tuning.buds.grownStep", "Grown step", \.tuning.buds.grownStep, 0, 0.3, 0.01),
            .init("tuning.buds.overshoot", "Overshoot", \.tuning.buds.overshoot, 0, 0.3, 0.01),
            .init("tuning.buds.softness", "Softness", \.tuning.buds.softness, 0, 1, 0.01),
            .init("tuning.buds.body.omega", "Body Omega", \.tuning.buds.body.omega, 2, 80, 0.5),
            .init("tuning.buds.body.zeta", "Body Zeta", \.tuning.buds.body.zeta, 0.05, 1.5, 0.01),
            .init("tuning.buds.out.omega", "Out Omega", \.tuning.buds.out.omega, 2, 80, 0.5),
            .init("tuning.buds.out.zeta", "Out Zeta", \.tuning.buds.out.zeta, 0.05, 1.5, 0.01),
            .init("tuning.buds.merge.omega", "Merge Omega", \.tuning.buds.merge.omega, 2, 80, 0.5),
            .init("tuning.buds.merge.zeta", "Merge Zeta", \.tuning.buds.merge.zeta, 0.05, 1.5, 0.01),
        ])

    private static let reel = StudioGroup(
        id: "reel", title: "Counter", hint: "Set the Bézier curve, digit spacing in time, blur and landing spring.",
        controls: [
            .init("reel.stepDuration", "Step duration", \.reel.stepDuration, 0.02, 0.5, 0.01),
            .init("reel.stagger", "Stagger", \.reel.stagger, 0, 0.5, 0.01),
            .init("reel.easeX1", "Ease x1", \.reel.easeX1, 0, 1, 0.01),
            .init("reel.easeY1", "Ease y1", \.reel.easeY1, -1, 2, 0.01),
            .init("reel.easeX2", "Ease x2", \.reel.easeX2, 0, 1, 0.01),
            .init("reel.easeY2", "Ease y2", \.reel.easeY2, -1, 2, 0.01),
            .init("reel.enterDuration", "Acceleration time", \.reel.enterDuration, 0, 0.8, 0.01),
            .init("reel.clearDuration", "Unblur time", \.reel.clearDuration, 0, 0.8, 0.01),
            .init("reel.stepAngle", "Degrees per digit", \.reel.stepAngle, 10, 80, 1),
            .init("reel.fadeEnd", "Fade distance", \.reel.fadeEnd, 1.1, 3, 0.01),
            .init("reel.landAt", "Landing distance", \.reel.landAt, 0.05, 1, 0.01),
            .init("reel.arriveAt", "Landing progress", \.reel.arriveAt, 0, 1, 0.01),
            .init("reel.sideScale", "Side scale", \.reel.sideScale, 0.2, 1.4, 0.01),
            .init("reel.sideOffset", "Side offset", \.reel.sideOffset, 0, 1.5, 0.01),
            .init("reel.sideOpacity", "Side opacity", \.reel.sideOpacity, 0, 1, 0.01),
            .init("reel.centerScale", "Center scale", \.reel.centerScale, 0.3, 1.4, 0.01),
            .init("reel.centerBlur", "Center blur", \.reel.centerBlur, 0, 0.2, 0.001),
            .init("reel.anticDuration", "Antic duration", \.reel.anticDuration, 0, 0.8, 0.01),
            .init("reel.anticScale", "Antic scale", \.reel.anticScale, 0.2, 1.4, 0.01),
            .init("reel.anticLift", "Antic lift", \.reel.anticLift, 0, 0.75, 0.005),
            .init("reel.landDuration", "Land duration", \.reel.landDuration, 0.05, 2, 0.01),
            .init("reel.landPeak", "Land peak", \.reel.landPeak, 0.5, 1.75, 0.01),
        ])

    private static let date = StudioGroup(
        id: "date", title: "Date reel", hint: "Tune the depth of the wheel and its response to a drag, scroll or tap.",
        controls: [
            .init("date.row", "Row", \.date.row, 24, 56, 1),
            .init("date.angle", "Angle", \.date.angle, 0.15, 0.65, 0.01),
            .init("date.radius", "Radius", \.date.radius, 2.1, 5, 0.01),
            .init("date.depth", "Depth", \.date.depth, 0, 15, 0.1),
            .init("date.fade", "Fade", \.date.fade, 0.05, 4, 0.05),
            .init("date.drag", "Drag", \.date.drag, 10, 100, 1),
            .init("date.friction", "Friction", \.date.friction, 0.5, 10, 0.1),
            .init("date.wheel", "Wheel", \.date.wheel, 10, 140, 1),
            .init("date.spring.omega", "Spring Omega", \.date.spring.omega, 3, 54, 0.25),
            .init("date.spring.zeta", "Spring Zeta", \.date.spring.zeta, 0.2, 1.5, 0.01),
            .init("date.set.omega", "Set Omega", \.date.set.omega, 3, 54, 0.25),
            .init("date.set.zeta", "Set Zeta", \.date.set.zeta, 0.2, 1.5, 0.01),
            .init("date.wheelSpring.omega", "Wheel spring Omega", \.date.wheelSpring.omega, 3, 88, 0.25),
            .init("date.wheelSpring.zeta", "Wheel spring Zeta", \.date.wheelSpring.zeta, 0.2, 1.5, 0.01),
            .init("date.stretchLimit", "Stretch limit", \.date.stretchLimit, 0.3, 10, 0.1),
            .init("date.resistance", "Resistance", \.date.resistance, 0.05, 2, 0.05),
            .init("date.stagger", "Stagger", \.date.stagger, 0, 0.5, 0.01),
            .init("date.intro", "Intro", \.date.intro, 0, 20, 1),
            .init("date.revealDuration", "Reveal duration", \.date.revealDuration, 0.05, 1.5, 0.01),
            .init("date.turn", "Turn", \.date.turn, 0, 1, 0.01),
            .init("date.fontSize", "Font size", \.date.fontSize, 12, 28, 1),
            .init("date.spacing", "Spacing", \.date.spacing, 0, 24, 1),
        ])

    private static let badge = StudioGroup(
        id: "badge", title: "Badge", hint: "Change the scroll speed, hover response and separator.",
        controls: [
            .init("badge.speed", "Speed", \.badge.speed, -3, 3, 0.05),
            .init("badge.hoverSpeed", "Hover speed", \.badge.hoverSpeed, 0, 12, 0.1),
            .init("badge.hoverAcceleration", "Hover acceleration", \.badge.hoverAcceleration, 0, 12, 0.1),
            .init("badge.dotSize", "Dot size", \.badge.dotSize, 0, 12, 0.5),
            .init("badge.gap", "Gap", \.badge.gap, 0, 18, 0.5),
        ])

    private static let card = StudioGroup(
        id: "card", title: "Card colors and lines",
        hint: "Test the light and dark colors separately on a card or widget. Widths and blur use points.",
        controls: [
            .init("card.light.tintColor", "Tint color · light", \.card.light.tintColor),
            .init("card.light.tint", "Tint opacity · light", \.card.light.tint, 0, 1, 0.01),
            .init("card.light.borderColor", "Border color · light", \.card.light.borderColor),
            .init("card.light.borderAlpha", "Border opacity · light", \.card.light.borderAlpha, 0, 1, 0.005),
            .init("card.light.outlineColor", "Outline color · light", \.card.light.outlineColor),
            .init("card.light.outlineAlpha", "Outline opacity · light", \.card.light.outlineAlpha, 0, 1, 0.005),
            .init("card.dark.tintColor", "Tint color · dark", \.card.dark.tintColor),
            .init("card.dark.tint", "Tint opacity · dark", \.card.dark.tint, 0, 1, 0.01),
            .init("card.dark.borderColor", "Border color · dark", \.card.dark.borderColor),
            .init("card.dark.borderAlpha", "Border opacity · dark", \.card.dark.borderAlpha, 0, 1, 0.005),
            .init("card.dark.outlineColor", "Outline color · dark", \.card.dark.outlineColor),
            .init("card.dark.outlineAlpha", "Outline opacity · dark", \.card.dark.outlineAlpha, 0, 1, 0.005),
            .init("card.borderWidth", "Border width", \.card.borderWidth, 0, 4, 0.05),
            .init("card.outlineWidth", "Outline width", \.card.outlineWidth, 0, 4, 0.05),
            .init("card.blur", "Blur", \.card.blur, 0, 20, 0.5),
            .init("card.saturation", "Saturation", \.card.saturation, 0, 3, 0.05),
        ])

    private static let searchGlass = StudioGroup(
        id: "searchGlass", title: "Search glass",
        hint:
            "Tune the search field and its droplets. Face light changes the shading, reflection and caustics together.",
        controls: [
            .init("searchGlass.tint", "Tint", \.searchGlass.tint, 0, 1, 0.01),
            .init("searchGlass.blur", "Blur", \.searchGlass.blur, 0, 40, 0.5),
            .init("searchGlass.outlineAlpha", "Outline opacity", \.searchGlass.outlineAlpha, 0, 1, 0.01),
            .init("searchGlass.outlineAlphaDark", "Outline opacity · dark", \.searchGlass.outlineAlphaDark, 0, 1, 0.01),
            .init("searchGlass.outlineWidth", "Outline width", \.searchGlass.outlineWidth, 0, 3, 0.05),
            .init("searchGlass.borderAlpha", "Border opacity", \.searchGlass.borderAlpha, 0, 1, 0.01),
            .init("searchGlass.borderAlphaDark", "Border opacity · dark", \.searchGlass.borderAlphaDark, 0, 1, 0.01),
            .init("searchGlass.borderWidth", "Border width", \.searchGlass.borderWidth, 0, 4, 0.1),
            .init("searchGlass.shadow", "Shadow", \.searchGlass.shadow, 0, 4, 0.01),
            .init("searchGlass.shadowSoftness", "Shadow softness", \.searchGlass.shadowSoftness, 0.1, 10, 0.01),
            .init("searchGlass.shadowOffset", "Shadow offset", \.searchGlass.shadowOffset, 0, 4, 0.01),
            .init("searchGlass.refraction", "Refraction", \.searchGlass.refraction, 0, 3, 0.05),
            .init("searchGlass.light", "Light", \.searchGlass.light, 0, 2, 0.05),
            .init("searchGlass.rim", "Rim", \.searchGlass.rim, 0, 3, 0.05),
            .init("searchGlass.mirror", "Mirror", \.searchGlass.mirror, 0, 2, 0.05),
            .init("searchGlass.saturation", "Saturation", \.searchGlass.saturation, 0, 2, 0.05),
        ])

    private static let search = StudioGroup(
        id: "search", title: "Search field",
        hint: "Focus the field or type a query. Replay the example for the arrival effect.",
        controls: [
            .init("search.rate", "Playback rate", \.search.rate, 0.1, 3, 0.05),
            .init("search.layersAfter", "Layers after", \.search.layersAfter, 0, 6, 0.05),
            .init("search.gap", "Gap", \.search.gap, 0, 24, 1),
            .init("search.bodyMin", "Body min", \.search.bodyMin, 40, 320, 4),
            .init("search.melt", "Melt", \.search.melt, 0, 1, 0.001),
            .init("search.row", "Row", \.search.row, 0, 2, 0.01),
            .init("search.rowBack", "Row back", \.search.rowBack, 0, 2, 0.001),
            .init("search.quickRow", "Quick row", \.search.quickRow, 0, 2, 0.01),
            .init("search.quickRowBack", "Quick row back", \.search.quickRowBack, 0, 2, 0.01),
            .init("search.iconFrom", "Icon from", \.search.iconFrom, 0, 0.98, 0.01),
            .init("search.iconTo", "Icon to", \.search.iconTo, 0.02, 1, 0.01),
            .init("search.iconScale", "Icon scale", \.search.iconScale, 0, 1, 0.01),
            .init("search.iconBlur", "Icon blur", \.search.iconBlur, 0, 20, 0.5),
            .init("search.flowSpeed", "Flow speed", \.search.flowSpeed, 0, 200, 1),
            .init("search.flowGap", "Flow gap", \.search.flowGap, 0, 160, 2),
            .init("search.arriveDuration", "Arrive duration", \.search.arriveDuration, 0, 2, 0.001),
            .init("search.arriveScale", "Arrive scale", \.search.arriveScale, 1, 1.4, 0.01),
            .init("search.arriveBlur", "Arrive blur", \.search.arriveBlur, 0, 20, 0.5),
            .init("search.maxResultsHeight", "Max results height", \.search.maxResultsHeight, 64, 720, 4),
        ])

    private static let results = StudioGroup(
        id: "results", title: "Search results", hint: "Type and clear a query to open and close the list.",
        controls: [
            .init("search.opening.mass", "Opening · Mass", \.search.opening.mass, 0.1, 10, 0.1),
            .init("search.opening.stiffness", "Opening · Stiffness", \.search.opening.stiffness, 20, 1200, 1),
            .init("search.opening.damping", "Opening · Damping", \.search.opening.damping, 1, 200, 1),
            .init("search.closing.mass", "Closing · Mass", \.search.closing.mass, 0.1, 10, 0.1),
            .init("search.closing.stiffness", "Closing · Stiffness", \.search.closing.stiffness, 20, 1200, 1),
            .init("search.closing.damping", "Closing · Damping", \.search.closing.damping, 1, 200, 1),
            .init("search.quickOpening.mass", "Quick opening · Mass", \.search.quickOpening.mass, 0.1, 10, 0.1),
            .init(
                "search.quickOpening.stiffness", "Quick opening · Stiffness", \.search.quickOpening.stiffness, 20, 1200,
                1),
            .init("search.quickOpening.damping", "Quick opening · Damping", \.search.quickOpening.damping, 1, 200, 1),
            .init("search.quickClosing.mass", "Quick closing · Mass", \.search.quickClosing.mass, 0.1, 10, 0.1),
            .init(
                "search.quickClosing.stiffness", "Quick closing · Stiffness", \.search.quickClosing.stiffness, 20, 1200,
                1),
            .init("search.quickClosing.damping", "Quick closing · Damping", \.search.quickClosing.damping, 1, 200, 1),
        ])

    private static let carousel = StudioGroup(
        id: "carousel", title: "Carousel", hint: "Drag the slides or replay the example to see the controls arrive.",
        controls: [
            .init("carousel.scale", "Scale", \.carousel.scale, 0.5, 1.2, 0.005),
            .init("carousel.dim", "Dim", \.carousel.dim, 0, 1, 0.01),
            .init("carousel.dot", "Dot", \.carousel.dot, 2, 24, 0.5),
            .init("carousel.bar", "Bar", \.carousel.bar, 4, 72, 1),
            .init("carousel.smallDot", "Small dot", \.carousel.smallDot, 2, 24, 0.5),
            .init("carousel.smallBar", "Small bar", \.carousel.smallBar, 4, 72, 1),
            .init("carousel.narrow", "Narrow", \.carousel.narrow, 100, 820, 10),
            .init("carousel.morph", "Morph", \.carousel.morph, 0.01, 2, 0.01),
            .init("carousel.slop", "Slop", \.carousel.slop, 0, 20, 1),
            .init("carousel.gap", "Gap", \.carousel.gap, 0, 64, 1),
            .init("carousel.glide", "Glide", \.carousel.glide, 0.5, 24, 0.1),
            .init("slideSize", "Maximum slide width", \.slideSize, 0, 420, 4),
            .init("fade", "Fade at edges", \.fade),
            .init("carousel.edge", "Edge width (−2 = automatic)", \.carousel.edge, 240, 2),
            .init("carousel.blur", "Blur", \.carousel.blur, 0, 48, 0.5),
            .init("carousel.blurLayers", "Blur layers", \.carousel.blurLayers, 1, 8, 1),
            .init("carousel.edgeShare", "Edge share", \.carousel.edgeShare, 0, 0.5, 0.01),
            .init("carousel.edgeMax", "Edge max", \.carousel.edgeMax, 0, 500, 2),
            .init("carousel.rise", "Rise", \.carousel.rise, 0, 160, 1),
            .init("carousel.arrival.omega", "Arrival Omega", \.carousel.arrival.omega, 1, 60, 0.5),
            .init("carousel.arrival.zeta", "Arrival Zeta", \.carousel.arrival.zeta, 0.05, 1.5, 0.01),
            .init("carousel.part", "Part", \.carousel.part, 0, 2, 0.01),
            .init("carousel.iconFrom", "Icon from", \.carousel.iconFrom, 0, 0.98, 0.01),
            .init("carousel.iconTo", "Icon to", \.carousel.iconTo, 0.02, 1, 0.01),
            .init("carousel.iconScale", "Icon scale", \.carousel.iconScale, 0, 1, 0.01),
            .init("carousel.iconBlur", "Icon blur", \.carousel.iconBlur, 0, 20, 0.5),
        ])

    private static let bend = StudioGroup(
        id: "bend", title: "Carousel bend", hint: "Drag the carousel to see each slide bend at the edges.",
        controls: [
            .init("bend.push", "Push", \.bend.push, 0, 2, 0.005),
            .init("bend.reach", "Reach", \.bend.reach, 0, 2, 0.005),
            .init("bend.swell", "Swell", \.bend.swell, 0, 1.5, 0.005),
            .init("bend.swellReach", "Swell reach", \.bend.swellReach, 0, 2, 0.005),
            .init("bend.bow", "Bow", \.bend.bow, 0, 4, 0.01),
            .init("bend.depth", "Depth", \.bend.depth, 0, 16, 0.05),
            .init("bend.split", "Split", \.bend.split, 0, 2, 0.005),
        ])

    private static let toast = StudioGroup(
        id: "toast", title: "Notifications", hint: "Add notifications to see their arrival, then dismiss one.",
        controls: [
            .init("toastTint", "Glass tint", \.toastTint, 0, 1, 0.01),
            .init("toastBlur", "Glass blur", \.toastBlur, 0, 24, 0.25),
            .init("toast.rate", "Playback rate", \.toast.rate, 0.1, 3, 0.05),
            .init("toast.lead", "Lead", \.toast.lead, 0, 0.4, 0.001),
            .init("toast.wait", "Wait", \.toast.wait, 0, 1.5, 0.05),
            .init("toast.from", "From", \.toast.from, 0.2, 1, 0.01),
            .init("toast.haze", "Haze", \.toast.haze, 0, 120, 0.5),
            .init("toast.arrival.mass", "Arrival · Mass", \.toast.arrival.mass, 0.2, 10, 0.1),
            .init("toast.arrival.stiffness", "Arrival · Stiffness", \.toast.arrival.stiffness, 20, 800, 2),
            .init("toast.arrival.damping", "Arrival · Damping", \.toast.arrival.damping, 2, 80, 0.2),
            .init("toast.leaveTime", "Leave time", \.toast.leaveTime, 0.05, 0.8, 0.01),
            .init("toast.leaveBlur", "Leave blur", \.toast.leaveBlur, 0, 24, 0.5),
            .init("toast.leaveScale", "Leave scale", \.toast.leaveScale, 0.9, 1.12, 0.005),
            .init("toast.gap", "Gap", \.toast.gap, 0, 48, 1),
            .init("toast.spacing", "Spacing", \.toast.spacing, 0, 48, 1),
            .init("toast.depth", "Depth", \.toast.depth, 0, 0.3, 0.005),
        ])

    private static let gather = StudioGroup(
        id: "gather", title: "Gather",
        hint: "Add a notification to see the page pull toward it. Times are in milliseconds.",
        controls: [
            .init("toast.gather.span", "Span", \.toast.gather.span, 150, 900, 10),
            .init("toast.gather.reach", "Reach", \.toast.gather.reach, 0.2, 3, 0.05),
            .init("toast.gather.attack", "Attack (ms)", \.toast.gather.attack, 60, 1500, 10),
            .init("toast.gather.release", "Release (ms)", \.toast.gather.release, 40, 1200, 10),
            .init("toast.gather.run", "Run (ms)", \.toast.gather.run, 200, 4000, 20),
            .init("toast.gather.ramp", "Ramp (ms)", \.toast.gather.ramp, 0, 600, 10),
            .init("toast.gather.ringIn", "Ring in (ms)", \.toast.gather.ringIn, 0, 600, 10),
            .init("toast.gather.peek", "Peek", \.toast.gather.peek, 0, 0.5, 0.01),
            .init("toast.gather.tight", "Tight", \.toast.gather.tight, 4, 80, 1),
            .init("toast.gather.pull", "Pull", \.toast.gather.pull, 0, 0.6, 0.01),
            .init("toast.gather.falloff", "Falloff", \.toast.gather.falloff, 0.1, 1, 0.01),
            .init("toast.gather.crest", "Crest", \.toast.gather.crest, 0, 80, 1),
            .init("toast.gather.trough", "Trough", \.toast.gather.trough, 0, 40, 1),
            .init("toast.gather.wake", "Wake", \.toast.gather.wake, 0, 40, 0.5),
            .init("toast.gather.split", "Split", \.toast.gather.split, 0, 10, 0.1),
        ])

    private static let haze = StudioGroup(
        id: "haze", title: "List header", hint: "Expand two notifications to see the blur behind the title.",
        controls: [
            .init("toast.header.x", "X", \.toast.header.x, 0, 120, 1),
            .init("toast.header.top", "Top", \.toast.header.top, 0, 160, 1),
            .init("toast.header.bottom", "Bottom", \.toast.header.bottom, 0, 120, 1),
            .init("toast.header.rampX", "Ramp x", \.toast.header.rampX, 0, 300, 1),
            .init("toast.header.rampTop", "Ramp top", \.toast.header.rampTop, 0, 240, 1),
            .init("toast.header.rampBottom", "Ramp bottom", \.toast.header.rampBottom, 0, 120, 1),
            .init("toast.header.layers", "Layers", \.toast.header.layers, 1, 8, 1),
            .init("toast.header.peak", "Peak", \.toast.header.peak, 0, 4, 0.05),
        ])

    private static let sweep = StudioGroup(
        id: "sweep", title: "Sweep and band",
        hint: "Choose Band in the Sweep example. The timing controls use milliseconds.",
        controls: [
            .init("sweep.rate", "Playback rate", \.sweep.rate, 0.1, 3, 0.05),
            .init("sweep.drag", "Drag", \.sweep.drag, 0, 1, 0.01),
            .init("sweep.dragCurve", "Drag curve", \.sweep.dragCurve, 0.2, 4, 0.05),
            .init("sweep.dragHaze", "Drag haze", \.sweep.dragHaze, 0, 1, 0.01),
            .init("sweep.gather", "Gather (ms)", \.sweep.gather, 100, 2000, 10),
            .init("sweep.hold", "Hold", \.sweep.hold, 0, 2, 0.01),
            .init("sweep.strike", "Strike", \.sweep.strike, 0, 2, 0.01),
            .init("sweep.snap", "Snap (ms)", \.sweep.snap, 60, 1500, 10),
            .init("sweep.ripple", "Ripple", \.sweep.ripple, 0, 2, 0.05),
            .init("sweep.rippleRun", "Ripple run (ms)", \.sweep.rippleRun, 200, 3000, 20),
            .init("sweep.release", "Release (ms)", \.sweep.release, 40, 1200, 10),
            .init("sweep.run", "Run (ms)", \.sweep.run, 600, 6000, 20),
            .init("sweep.ramp", "Ramp (ms)", \.sweep.ramp, 0, 600, 10),
            .init("sweep.peek", "Peek", \.sweep.peek, 0, 0.4, 0.01),
            .init("sweep.tight", "Tight", \.sweep.tight, 4, 120, 1),
            .init("sweep.curve", "Curve", \.sweep.curve, 0, 0.4, 0.01),
            .init("sweep.alpha", "Alpha", \.sweep.alpha, 0.2, 1.5, 0.01),
            .init("sweep.brightness", "Brightness", \.sweep.brightness, 0.4, 1.8, 0.01),
            .init("sweep.dim", "Dim", \.sweep.dim, 0.4, 1.8, 0.01),
            .init("sweep.swell", "Swell", \.sweep.swell, 0, 1, 0.01),
            .init("sweep.edge", "Edge", \.sweep.edge, 0, 240, 2),
            .init("sweep.tones", "Tones", \.sweep.tones, 0, 3, 0.05),
            .init("sweep.wake", "Wake", \.sweep.wake, 0, 600, 5),
            .init("sweep.line", "Line", \.sweep.line, 0, 30, 0.5),
            .init("sweep.dots", "Dots", \.sweep.dots, 0, 1, 0.05),
            .init("sweep.linger", "Linger", \.sweep.linger, 0.2, 3, 0.05),
            .init("sweep.letGo", "Let go (ms)", \.sweep.letGo, 0, 1400, 10),
            .init("sweep.soft", "Soft", \.sweep.soft, 0, 4, 0.05),
            .init("sweep.dusk", "Dusk", \.sweep.dusk, 0, 4, 0.05),
            .init("sweep.warm", "Warm (ms)", \.sweep.warm, 0, 8000, 50),
            .init("sweep.sink", "Sink", \.sweep.sink, 0, 2, 0.01),
            .init("sweep.beat", "Beat (ms)", \.sweep.beat, 0, 1500, 10),
            .init("sweep.fallbackBeat", "Slide fallback delay (ms)", \.sweep.fallbackBeat, 0, 1500, 10),
        ])

    private static let wave = StudioGroup(
        id: "wave", title: "Edge wave", hint: "Choose a screen edge and play the wave in Sweep.",
        controls: waveControls("sweep.wave", \.sweep.wave))
    private static let center = StudioGroup(
        id: "center", title: "Center wave", hint: "Choose Button in Sweep, or run a payment.",
        controls: waveControls("center", \.center))
    private static let labCenter = StudioGroup(
        id: "labCenter", title: "Card · center", hint: "In Wave Lab, play from the token or drag the time slider.",
        controls: waveControls("labCenter", \.labCenter))
    private static let labEdge = StudioGroup(
        id: "labEdge", title: "Card · edge", hint: "In Wave Lab, switch to Vertical or Horizontal.",
        controls: waveControls("labEdge", \.labEdge))
    static var cardControls: [StudioControl] { labCenter.controls + labEdge.controls }

    private static func waveControls(
        _ name: String, _ path: WritableKeyPath<StudioValues, SweepWave>
    ) -> [StudioControl] {
        func dial(
            _ property: String, _ title: String, _ key: WritableKeyPath<SweepWave, Double>, _ lo: Double, _ hi: Double,
            _ step: Double
        ) -> StudioControl {
            StudioControl(name + "." + property, title, path.appending(path: key), lo, hi, step)
        }
        return [
            dial("anticipation", "Anticipation", \.anticipation, 0, 1.5, 0.01),
            dial("travel", "Travel", \.travel, 0.5, 8, 0.01),
            dial("linger", "Linger", \.linger, -1, 1, 0.01),
            dial("rimFade", "Rim fade", \.rimFade, 0.2, 6, 0.01),
            dial("hairlineLinger", "Hairline linger", \.hairlineLinger, 0, 3, 0.01),
            dial("hairlineFade", "Hairline fade", \.hairlineFade, 0.2, 6, 0.01),
            dial("pull", "Pull", \.pull, 0, 60, 0.2),
            dial("inhale", "Inhale", \.inhale, 0, 120, 0.2),
            dial("amplitude", "Amplitude", \.amplitude, 0, 80, 0.2),
            dial("lensWidth", "Lens width", \.lensWidth, 20, 300, 1),
            dial("swell", "Swell", \.swell, 0, 60, 0.2),
            dial("aberration", "Aberration", \.aberration, 0, 2, 0.01),
            dial("blur", "Blur", \.blur, 0, 40, 0.2),
            dial("blurAhead", "Blur ahead", \.blurAhead, 10, 300, 1),
            dial("blurBehind", "Blur behind", \.blurBehind, 10, 500, 1),
            dial("lead", "Lead", \.lead, 10, 300, 1),
            dial("tail", "Tail", \.tail, 20, 600, 1),
            dial("strength", "Strength", \.strength, 0, 1, 0.01),
            dial("rimWidth", "Rim width", \.rimWidth, 0, 60, 0.5),
            dial("rimUnevenness", "Rim unevenness", \.rimUnevenness, 0, 2, 0.01),
            dial("rimStrength", "Rim strength", \.rimStrength, 0, 1, 0.01),
            dial("rimSoftness", "Rim softness", \.rimSoftness, 20, 600, 1),
            dial("rimPulse", "Rim pulse", \.rimPulse, 0, 1, 0.01),
            dial("hairlineWidth", "Hairline width", \.hairlineWidth, 0, 4, 0.1),
            dial("hairlineOpacity", "Hairline opacity", \.hairlineOpacity, 0, 1, 0.01),
            dial("hairlineWhite", "Hairline white", \.hairlineWhite, 0, 1, 0.01),
            dial("particleCount", "Particle count", \.particleCount, 0, 200, 1),
            dial("particleSize", "Particle size", \.particleSize, 0.5, 5, 0.1),
            dial("particleReach", "Particle reach", \.particleReach, 20, 300, 1),
            dial("particleFlight", "Particle flight", \.particleFlight, 0, 80, 1),
            dial("particleGap", "Particle gap", \.particleGap, 0, 60, 1),
            dial("particleLife", "Particle life", \.particleLife, 0.5, 8, 0.01),
            dial("particleSpread", "Particle spread", \.particleSpread, 0, 1, 0.01),
            dial("launchGap", "Launch gap", \.launchGap, 0, 2, 0.01),
            dial("returnSpeed", "Return speed", \.returnSpeed, 0.1, 4, 0.01),
            dial("easeX1", "Ease x1", \.easeX1, 0, 1, 0.01),
            dial("easeY1", "Ease y1", \.easeY1, -1, 2, 0.01),
            dial("easeX2", "Ease x2", \.easeX2, 0, 1, 0.01),
            dial("easeY2", "Ease y2", \.easeY2, -1, 2, 0.01),
            dial("orientation", "Orientation", \.orientation, -2, 2, 0.01),
            dial("gatherGlow", "Gather glow", \.gatherGlow, 0, 2, 0.05),
            dial("gatherDots", "Gather dots", \.gatherDots, 0, 2, 0.05),
            dial("cornerRadius", "Corner radius", \.cornerRadius, 0, 150, 1),
            dial("rendering.gain", "Lens and blur gain", \.rendering.gain, 0, 1, 0.01),
            StudioControl(name + ".rendering.alpha", "Transparent canvas", path.appending(path: \.rendering.alpha)),
            StudioControl(name + ".rendering.round", "Circular corners", path.appending(path: \.rendering.round)),
            StudioControl(name + ".rendering.same", "One picture", path.appending(path: \.rendering.same)),
            StudioControl(
                name + ".rendering.floor", "Min. coverage (−0.01 auto)", path.appending(path: \.rendering.floor), 1,
                0.01),
            StudioControl(
                name + ".rendering.release", "Release (−1 auto)", path.appending(path: \.rendering.release), 600, 1),
        ].filter { !name.hasPrefix("lab") || !$0.id.hasSuffix(".returnSpeed") && !$0.id.hasSuffix(".orientation") }
    }
}
