import SwiftUI
import CoreText

@MainActor @Observable public final class GlassDateInputController {
    public var value: String?
    public init(_ value: String? = nil) { self.value = value }
    @discardableResult public func setValue(_ value: String?) -> Bool {
        guard self.value != value else { return false }
        self.value = value
        return true
    }
    public func getValue() -> String? { value }
    public var binding: Binding<String?> { Binding(get: { self.value }, set: { self.value = $0 }) }
}
@MainActor public func createDateInputController(_ value: String? = nil) -> GlassDateInputController { .init(value) }
@MainActor public func createTimeInputController(_ value: String? = nil) -> GlassDateInputController { .init(value) }

@MainActor public struct GlassDateReel: View {
    let model: ReelDate, external: Binding<Date?>?, intro: Bool, readOnly: Bool, required: Bool, label: String
    let name, form: String?
    let options: GlassDateReelOptions
    let unavailable: (Date) -> Bool, onValueChange: (Date?) -> Void
    @State private var own: Date?
    @State private var rejection = 0
    @State private var seen = false
    @FocusState private var focus: ReelSpec.Segment?
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    public init(
        mode: GlassDateReelMode = .datetime, value: Binding<Date?>? = nil, defaultValue: Date? = nil, min: Date? = nil,
        max: Date? = nil,
        hourCycle: Int? = nil, locale: Locale = .current, timeZone: TimeZone = .current, minuteStep: Int = 1,
        intro: Bool = true,
        readOnly: Bool = false, required: Bool = false, label: String = "Date and time", name: String? = nil,
        form: String? = nil, options: GlassDateReelOptions = .init(),
        unavailable: @escaping (Date) -> Bool = { _ in false }, onValueChange: @escaping (Date?) -> Void = { _ in }
    ) {
        model = ReelDate(
            mode: mode, locale: locale, timeZone: timeZone, hourCycle: hourCycle, step: minuteStep, min: min, max: max)
        self.external = value
        self._own = State(initialValue: defaultValue ?? model.now())
        self.intro = intro
        self.readOnly = readOnly
        self.name = name
        self.form = form
        self.required = required
        self.label = label
        self.options = options
        self.unavailable = unavailable
        self.onValueChange = onValueChange
    }
    public init(
        mode: GlassDateReelMode = .datetime, date: Binding<Date>, min: Date? = nil, max: Date? = nil,
        hourCycle: Int? = nil, locale: Locale = .current, timeZone: TimeZone = .current, minuteStep: Int = 1,
        intro: Bool = true,
        readOnly: Bool = false, required: Bool = true, label: String = "Date and time", name: String? = nil,
        form: String? = nil, options: GlassDateReelOptions = .init(),
        unavailable: @escaping (Date) -> Bool = { _ in false }, onValueChange: @escaping (Date) -> Void = { _ in }
    ) {
        self.init(
            mode: mode,
            value: Binding(get: { date.wrappedValue }, set: { if let value = $0 { date.wrappedValue = value } }),
            min: min, max: max, hourCycle: hourCycle, locale: locale, timeZone: timeZone, minuteStep: minuteStep,
            intro: intro,
            readOnly: readOnly, required: required, label: label, name: name, form: form, options: options,
            unavailable: unavailable,
            onValueChange: { if let value = $0 { onValueChange(value) } })
    }
    public init(
        mode: GlassDateReelMode = .datetime, isoValue: Binding<String?>, min: String? = nil, max: String? = nil,
        hourCycle: Int? = nil, locale: Locale = .current, timeZone: TimeZone = .current, minuteStep: Int = 1,
        intro: Bool = true,
        readOnly: Bool = false, required: Bool = false, label: String = "Date and time", name: String? = nil,
        form: String? = nil, options: GlassDateReelOptions = .init(),
        unavailable: @escaping (Date) -> Bool = { _ in false }, onValueChange: @escaping (String?) -> Void = { _ in }
    ) {
        let fmt = ReelDate(
            mode: mode, locale: locale, timeZone: timeZone, hourCycle: hourCycle, step: minuteStep, min: nil, max: nil)
        let dates = Binding<Date?>(
            get: { isoValue.wrappedValue.flatMap(fmt.parse) }, set: { isoValue.wrappedValue = $0.map(fmt.string) })
        self.init(
            mode: mode, value: dates, min: min.flatMap(fmt.parse), max: max.flatMap(fmt.parse), hourCycle: hourCycle,
            locale: locale,
            timeZone: timeZone, minuteStep: minuteStep, intro: intro, readOnly: readOnly, required: required,
            label: label, name: name, form: form, options: options,
            unavailable: unavailable, onValueChange: { onValueChange($0.map(fmt.string)) })
    }
    @Environment(\.glassTypography) private var typeface
    // A stack of Text views rounds each column up separately. Measure the
    // tabular font's fractional advances so the reels stay over the same band.
    private func measuredWidth(for spec: ReelSpec) -> CGFloat? {
        guard typeface.sans == .reference else { return nil }
        let base = typeface.coreFont(size: options.fontSize, weight: .medium)
        let descriptor = CTFontDescriptorCreateCopyWithFeature(
            CTFontCopyFontDescriptor(base),
            NSNumber(value: kNumberSpacingType), NSNumber(value: kMonospacedNumbersSelector))
        let font = CTFontCreateWithFontDescriptor(descriptor, CTFontGetSize(base), nil)
        return spec.samples.map { sample in
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: sample, attributes: [.font: font]))
            return CTLineGetTypographicBounds(line, nil, nil, nil)
        }.max()
    }
    private var binding: Binding<Date?> { external ?? $own }
    private var current: Date { binding.wrappedValue ?? own ?? model.now() }
    private func valid(_ date: Date) -> Bool { model.inRange(date) && (model.mode == .time || !unavailable(date)) }
    private func change(_ kind: ReelSpec.Segment, _ number: Int?) -> Bool {
        guard !readOnly, enabled else { return false }
        guard let number else {
            if required { return false }
            binding.wrappedValue = nil
            onValueChange(nil)
            return true
        }
        guard let next = model.changing(kind, to: number, on: current), valid(next) else {
            rejection += 1
            return false
        }
        if binding.wrappedValue.map(model.string) != model.string(next) {
            binding.wrappedValue = next
            onValueChange(next)
        }
        return true
    }
    public var body: some View {
        let date = current
        let columns = model.specs(date)
        let invalid = binding.wrappedValue == nil ? required : !valid(date)
        HStack(spacing: 0) {
            ForEach(Array(columns.enumerated()), id: \.element.id) { order, spec in
                ReelColumn(
                    spec: spec, value: model.value(spec.id, on: date), order: order, options: options, intro: intro,
                    ready: seen || !intro, readOnly: readOnly,
                    invalid: invalid, empty: binding.wrappedValue == nil, focus: $focus,
                    commit: { change(spec.id, $0) },
                    move: { step in if columns.indices.contains(order + step) { focus = columns[order + step].id } },
                    measuredWidth: measuredWidth(for: spec))
            }
        }.frame(height: options.height)
            .background {
                RoundedRectangle(cornerRadius: 12).fill(.primary.opacity(scheme == .dark ? 0.1 : 0.05)).frame(
                    height: options.row)
            }
            .onGeometryChange(for: Bool.self, of: { $0.glassVisibleShare >= 0.5 }) { visible in
                if visible { seen = true }
            }
            .opacity(enabled ? 1 : 0.5)
            .accessibilityElement(children: .contain).accessibilityLabel(label)
            .glassFormField(name, value: binding.wrappedValue.map(model.string), form: form)
            .onChange(of: rejection) { _, _ in AccessibilityNotification.Announcement("Unavailable date").post() }
    }
}

@MainActor private struct ReelColumn: View {
    let spec: ReelSpec, value: Int, order: Int, options: GlassDateReelOptions, intro: Bool, ready: Bool, readOnly: Bool,
        invalid: Bool, empty: Bool
    let focus: FocusState<ReelSpec.Segment?>.Binding
    let commit: (Int?) -> Bool
    let move: (Int) -> Void
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @State private var motion = ReelMotion()
    @State private var started = false
    @State private var revealed = false
    @State private var running = 0
    @State private var typed = ""
    @State private var lastKey = -Double.infinity
    @State private var drag: ReelDrag?
    @State private var byPress = false
    @GestureState private var dragging = false
    let measuredWidth: CGFloat?
    private var editable: Bool { enabled && !readOnly }
    private var shown: Double { started ? motion.position : Double(spec.bound(spec.index(value))) }
    private var active: Bool { focus.wrappedValue == spec.id }
    private var ink: Color {
        if invalid { return Color(glassHex: scheme == .dark ? 0xff453a : 0xff3b30) }
        return scheme == .dark ? .white : Color(glassHex: 0x171717)
    }
    var body: some View {
        ZStack {
            ZStack {
                ForEach(Array(spec.samples.enumerated()), id: \.offset) { _, sample in Text(sample) }
            }.glassFont(size: options.fontSize, weight: .medium).monospacedDigit().fixedSize().hidden()
        }
        .frame(width: measuredWidth, height: options.height)
        .overlay {
            ReelDrum(spec: spec, position: shown, options: options, ink: ink)
                .opacity(revealed || !intro ? 1 : 0)
                .animation(
                    .timingCurve(0.22, 1, 0.36, 1, duration: options.revealDuration)
                        .delay(Double(order) * options.stagger), value: revealed)
        }
        .padding(.horizontal, options.spacing)
        .contentShape(Rectangle())
        .overlay {
            if active && !byPress {
                RoundedRectangle(cornerRadius: 8).stroke(Color.accentColor, lineWidth: 2).frame(height: options.row)
                    .allowsHitTesting(false)
            }
        }
        .focusable(enabled).focusEffectDisabled().focused(focus, equals: spec.id)
        .gesture(gesture, including: enabled ? .all : .none)
        .glassScrollWheel(enabled: editable) { delta in
            guard abs(delta.height) > abs(delta.width) else { return false }
            motion.wheel(delta.height, spec: spec, options: options)
            running += 1
            return true
        }
        .onKeyPress(phases: [.down, .repeat], action: keyboard)
        .onChange(of: ready, initial: true) { _, ready in
            guard ready, !started else { return }
            motion.start(at: value, spec: spec, order: order, options: options, intro: intro)
            started = true
            revealed = true
            running += 1
        }
        .onChange(of: spec) { _, _ in
            if started && motion.kind != .drag {
                motion.start(at: value, spec: spec, order: order, options: options, intro: false)
                running += 1
            }
        }
        .onChange(of: value) { _, next in follow(next) }
        .onChange(of: active) { _, focused in
            if !focused {
                typed = ""
                byPress = false
            }
        }
        .onChange(of: dragging) { _, now in
            if !now && drag != nil {
                drag = nil
                motion.release(velocity: 0, spec: spec, options: options)
                running += 1
            }
        }
        .task(id: running) { await turn() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.id == .dayPeriod ? "AM or PM" : spec.id.rawValue.capitalized)
        .accessibilityValue(empty ? "Empty" : spec.label(value))
        .accessibilityAdjustableAction { direction in
            if editable { step(direction == .increment ? 1 : -1) }
        }
    }
    private func follow(_ next: Int) {
        guard started, motion.kind != .drag else { return }
        let to = spec.nearest(next, to: motion.target)
        if abs(to - motion.target) < 0.001 { return }
        let keys = CACurrentMediaTime() - lastKey < 0.25
        motion.settle(
            to, commit: false, wait: keys ? 0 : Double(order) * options.stagger,
            pace: keys ? options.spring : options.set)
        running += 1
    }
    private func turn() async {
        guard started, motion.kind != .rest, motion.kind != .drag else { return }
        await animateFrames { _, dt in
            guard !Task.isCancelled else { return false }
            if motion.step(dt: min(dt, 0.05), spec: spec, still: still) { return true }
            if motion.commit && motion.kind == .rest {
                motion.commit = false
                let new = spec.value(at: Int(motion.target))
                if (new != value || empty) && !commit(new) {
                    motion.settle(spec.nearest(value, to: motion.target), commit: false, pace: options.spring)
                    return true
                }
            }
            return false
        }
    }
    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0).updating($dragging) { _, state, _ in state = true }
            .onChanged { event in
                if drag == nil {
                    byPress = true
                    focus.wrappedValue = spec.id
                }
                guard editable else { return }
                let time = event.time.timeIntervalSinceReferenceDate
                if drag == nil {
                    drag = ReelDrag(origin: motion.position, y: event.startLocation.y, time: time)
                    running += 1
                }
                drag?.sample(y: event.location.y, time: time)
                let raw = (drag?.origin ?? shown) - event.translation.height / max(1, options.drag)
                motion.drag(raw, spec: spec, options: options)
            }
            .onEnded { event in
                guard editable, let finished = drag else { return }
                drag = nil
                if finished.isTap {
                    let offset = clamp((event.location.y - options.height / 2) / max(1, options.height / 2), -1, 1)
                    let index = motion.land(motion.position + asin(offset) / max(0.001, options.angle), spec: spec)
                    motion.settle(index, commit: true, pace: options.spring)
                } else {
                    let now = event.time.timeIntervalSinceReferenceDate
                    let velocity = finished.velocity(at: now, row: options.drag)
                    motion.release(velocity: velocity, spec: spec, options: options)
                }
                running += 1
            }
    }
    private func step(_ amount: Int) {
        lastKey = CACurrentMediaTime()
        _ = commit(spec.value(at: spec.index(value) + amount))
    }
    private func keyboard(_ key: KeyPress) -> KeyPress.Result {
        byPress = false
        if key.key == .leftArrow {
            move(-1)
            return .handled
        }
        if key.key == .rightArrow {
            move(1)
            return .handled
        }
        guard editable else { return .ignored }
        let elapsed = CACurrentMediaTime() - lastKey
        lastKey = CACurrentMediaTime()
        switch key.key {
        case .upArrow: step(1)
        case .downArrow: step(-1)
        case .pageUp: step(spec.id == .year ? 5 : 3)
        case .pageDown: step(spec.id == .year ? -5 : -3)
        case .home: _ = commit(spec.minimum)
        case .end: _ = commit(spec.maximum)
        case .delete, .deleteForward: _ = commit(nil)
        default:
            guard !key.characters.isEmpty, !key.modifiers.contains(.command) else { return .ignored }
            if elapsed > 1 { typed = "" }
            let input = key.characters.lowercased()
            if let digit = Int(input) {
                let length = spec.id == .year ? 4 : 2
                if typed.count >= length { typed = "" }
                typed += String(digit)
                var n = Int(typed) ?? 0
                if n > spec.maximum && spec.id != .year {
                    typed = String(digit)
                    n = digit
                }
                if n >= spec.minimum && n <= spec.maximum {
                    _ = commit(spec.value(at: spec.index(n)))
                }
                if typed.count == length || n * 10 > spec.maximum {
                    typed = ""
                    move(1)
                }
                return .handled
            }
            guard !spec.names.isEmpty else { return .ignored }
            typed += input
            if !spec.names.contains(where: { $0.lowercased().hasPrefix(typed) }) { typed = input }
            guard let found = spec.names.firstIndex(where: { $0.lowercased().hasPrefix(typed) }) else {
                return .ignored
            }
            _ = commit(spec.minimum + found)
            return .handled
        }
        typed = ""
        return .handled
    }
}
private struct ReelDrum: View {
    @Environment(\.glassTypography) private var typography
    @Environment(\.displayScale) private var scale
    @Environment(\.legibilityWeight) private var legibility
    let spec: ReelSpec, position: Double, options: GlassDateReelOptions, ink: Color
    @Environment(\.colorScheme) private var scheme

    /// Rasterize a row before applying perspective. The original transforms
    /// a fixed glyph layer on its drum rather than re-hinting at every angle.
    private struct Row {
        var label: String
        var y, scaleX, scaleY, opacity: Double
        var faint, selected: GlassGlyphMask?
    }

    private var rows: [Row] {
        let radius = options.radius * options.row
        let base = Int(floor(position + 0.5))
        func mask(_ label: String, _ weight: Font.Weight) -> GlassGlyphMask? {
            guard legibility != .bold else { return nil }
            return GlassGlyphMask.render(
                label, typography: typography, size: options.fontSize,
                weight: weight, role: .sans, height: options.row, scale: scale, limit: nil, alignment: .center,
                tabular: true)
        }
        return ((base - 5)...(base + 5)).compactMap { index in
            guard spec.cyclic || (0..<spec.count).contains(index) else { return nil }
            let angle = (Double(index) - position) * options.angle
            guard abs(angle) < Double.pi / 2 - 0.001 else { return nil }
            let c = cos(angle), p = options.depth / (max(0.01, options.depth) + 1 - c)
            let text = spec.label(spec.value(at: index))
            return Row(
                label: text, y: (radius * sin(angle) * 100).rounded() / 100,
                scaleX: (p * 10000).rounded() / 10000, scaleY: (p * c * 10000).rounded() / 10000,
                opacity: (pow(c, options.fade) * 1000).rounded() / 1000,
                faint: mask(text, .regular), selected: mask(text, .medium))
        }
    }

    var body: some View {
        let faint = Color(glassHex: scheme == .dark ? 0xa3a3a3 : 0x737373)
        let visible = rows
        return GeometryReader { geometry in
            // Each web column is composited as its own transformed layer.
            // Anchor all rows to the same point-aligned column bounds.
            let rect = geometry.frame(in: .global)
            let mid = (floor(rect.minX + 0.5) + floor(rect.maxX + 0.5)) * 0.5 - rect.minX
            Canvas { context, size in
                for lens in [false, true] {
                    var drum = context
                    if lens {
                        drum.clip(
                            to: Path(
                                CGRect(x: 0, y: (size.height - options.row) / 2, width: size.width, height: options.row)
                            ))
                    }
                    for row in visible {
                        if lens, abs(row.y) > options.row * (1 + row.scaleY) / 2 { continue }
                        var g = drum
                        g.translateBy(x: mid, y: size.height / 2 + row.y)
                        g.scaleBy(x: row.scaleX, y: row.scaleY)
                        g.opacity = lens ? 1 : row.opacity
                        let color = lens ? ink : faint
                        if let glyphs = lens ? row.selected : row.faint {
                            var image = g.resolve(
                                Image(decorative: glyphs.image, scale: glyphs.scale).renderingMode(.template))
                            image.shading = .color(color)
                            g.draw(image, at: .zero, anchor: .center)
                        } else {
                            let text = Text(row.label).font(
                                typography.font(size: options.fontSize, weight: lens ? .medium : .regular)
                            )
                            .monospacedDigit().foregroundColor(color)
                            g.draw(text, at: .zero, anchor: .center)
                        }
                    }
                }
            }
        }.allowsHitTesting(false)
    }
}
