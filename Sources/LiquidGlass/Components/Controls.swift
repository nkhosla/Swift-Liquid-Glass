import SwiftUI

@MainActor public struct RangeSlider: View {
    @ControlValue private var value: Double
    let stepOrigin: GlassStepOrigin
    let disabled: Bool
    private var active: Bool { enabled && !disabled }
    let range: ClosedRange<Double>
    let step: Double
    let label: String
    let size: GlassSize
    let theme: ColorScheme?
    let color: Color?
    let name, form: String?
    let tokens: GlassTokens?
    let startIcon, endIcon: String?
    let showValue: Bool
    let restFrost, lensScale, motionStretch, motionSmoothing, pressSpeed, pressBounce: Double
    let refraction, dispersion, rimIntensity, magnification: Double?
    @Environment(\.glassTuning.control) private var optics
    let onEditingChanged: (Bool) -> Void
    @Environment(\.isEnabled) private var enabled
    @GestureState private var finger: CGPoint?
    private var held: Bool { finger != nil }
    @State private var drag: SliderDrag?
    public init(
        value: Binding<Double>? = nil, defaultValue: Double = 50, in range: ClosedRange<Double> = 0...100,
        step: Double = 1,
        stepOrigin: GlassStepOrigin = .zero, label: String = "Volume", name: String? = nil, form: String? = nil,
        theme: ColorScheme? = nil, color: Color? = nil, size: GlassSize = .md, startIcon: String? = nil,
        endIcon: String? = nil,
        showValue: Bool = true, restFrost: Double = 1, lensScale: Double = 1, refraction: Double? = nil,
        dispersion: Double? = nil,
        rimIntensity: Double? = nil, magnification: Double? = nil, motionStretch: Double = 3,
        motionSmoothing: Double = 30,
        pressSpeed: Double = 16, pressBounce: Double = 0.4, tokens: GlassTokens? = nil, disabled: Bool = false,
        onChange: @escaping (Double) -> Void = { _ in }, onEditingChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.name = name
        self.form = form
        self._value = ControlValue(
            value, initial: clamp(defaultValue, range.lowerBound, range.upperBound), onChange: onChange)
        self.stepOrigin = stepOrigin
        self.disabled = disabled
        self.range = range
        self.step = step
        self.label = label
        self.theme = theme
        self.color = color
        self.size = size
        self.startIcon = startIcon
        self.endIcon = endIcon
        self.showValue = showValue
        self.restFrost = restFrost
        self.lensScale = lensScale
        self.refraction = refraction
        self.dispersion = dispersion
        self.rimIntensity = rimIntensity
        self.magnification = magnification
        self.motionStretch = motionStretch
        self.motionSmoothing = motionSmoothing
        self.pressSpeed = pressSpeed
        self.pressBounce = pressBounce
        self.tokens = tokens
        self.onEditingChanged = onEditingChanged
    }
    private var formNumber: String? {
        guard name != nil else { return nil }
        let raw = String(value)
        return raw.hasSuffix(".0") ? String(raw.dropLast(2)) : raw
    }
    private var length: Double { range.upperBound - range.lowerBound }
    private var unit: Double { size.pick(8.0, 12, 18, 26) / 32 }
    private var fraction: Double { length > 0 ? clamp((value - range.lowerBound) / length) : 0 }
    static func quantized(
        _ raw: Double, range: ClosedRange<Double>, step: Double, origin: GlassStepOrigin = .zero
    ) -> Double {
        let anchor = origin == .minimum ? range.lowerBound : 0
        let v = step > 0 && step.isFinite ? anchor + floor((raw - anchor) / step + 0.5) * step : raw
        return clamp(v, range.lowerBound, range.upperBound)
    }
    private func set(_ raw: Double) {
        guard active else { return }
        value = Self.quantized(raw, range: range, step: step, origin: stepOrigin)
    }
    private func change(_ direction: Double) { set(value + (step > 0 ? step : length / 100) * direction) }
    public var body: some View {
        VStack(spacing: 8) {
            if !label.isEmpty || showValue {
                HStack {
                    if !label.isEmpty { GlassText(label, size: 13, weight: .medium, lineHeight: 19.5).inColumn() }
                    Spacer()
                    if showValue {
                        GlassCounter(value: value.rounded(), follow: true, fontSize: 13, weight: .medium)
                            .glassCounterMetrics(lineHeight: 19.5).foregroundStyle(
                                tokens?.textMuted ?? Color(glassHex: 0x737373))
                    }
                }.glassFont(size: 13, weight: .medium).frame(height: 19.5).padding(.horizontal, 4)
                    .visualEffect { text, geometry in
                        let y = geometry.frame(in: .global).minY
                        return text.offset(y: floor(y + 0.5) - y)
                    }
            }
            HStack(spacing: 16) {
                if let startIcon { symbol(startIcon) }
                GeometryReader { g in track(max(1, g.size.width)) }.frame(height: 68 * unit + 8)
                if let endIcon { symbol(endIcon) }
            }
        }
        .modifier(ControlAppearance(theme: theme, tokens: tokens))
        .frame(maxWidth: 448).opacity(active ? 1 : 0.4)
        .glassFormField(name, value: formNumber, form: form)
        .focusable(active)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .pageUp, .pageDown]) { e in
            guard active else { return .ignored }
            switch e.key {
            case .home: value = range.lowerBound
            case .end: value = range.upperBound
            case .pageUp: set(value + length / 10)
            case .pageDown: set(value - length / 10)
            case .leftArrow, .downArrow: change(-1)
            default: change(1)
            }
            return .handled
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(label).accessibilityValue(value.formatted())
        .accessibilityAdjustableAction { change($0 == .increment ? 1 : -1) }
        .disabled(disabled)
    }
    @ViewBuilder private func symbol(_ name: String) -> some View {
        if name != "none" {
            GlassIcon(name, size: max(14, unit * 32 + 4)).foregroundStyle(
                tokens?.textMuted ?? Color(glassHex: 0x737373))
        }
    }
    private func track(_ width: Double) -> some View {
        let kind = ControlFrame.Kind.slider(
            width: width, restFrost: restFrost, lensScale: lensScale, refraction: refraction ?? optics.refraction,
            dispersion: dispersion ?? optics.dispersion, rim: rimIntensity ?? optics.rimIntensity,
            magnification: magnification ?? optics.magnification)
        return GlassControl(
            kind: kind, unit: unit, position: fraction, down: held, tokens: tokens, color: color, theme: theme,
            smoothing: motionSmoothing, motionStretch: motionStretch,
            pressSpring: .init(pressSpeed, clamp(1 - pressBounce, 0.05, 1)), contact: finger
        )
        .contentShape(Rectangle())
        .simultaneousGesture(
            DragGesture(minimumDistance: 0).updating($finger) { v, state, _ in state = v.startLocation }
                .onChanged { v in
                    guard active else { return }
                    if drag == nil {
                        drag = SliderDrag(
                            before: value, fraction: fraction, x: v.startLocation.x, width: width, unit: unit)
                        onEditingChanged(true)
                    }
                    guard var current = drag else { return }
                    let wasVertical = current.vertical
                    let next = current.change(translation: v.translation, width: width)
                    drag = current
                    if let next {
                        set(range.lowerBound + next * length)
                    } else if current.vertical && !wasVertical && value != current.before {
                        value = current.before
                    }
                }
                .onEnded { _ in finish(cancelled: false) }
        )
        .onChange(of: held) { _, active in if !active { finish(cancelled: true) } }
        .onDisappear { finish(cancelled: true) }
    }
    private func finish(cancelled: Bool) {
        guard let current = drag else { return }
        drag = nil
        if cancelled && !current.moved && value != current.before { value = current.before }
        onEditingChanged(false)
    }
}

public enum GlassLabelSide: Sendable { case left, right }
public enum GlassCheckboxShape: Sendable { case rounded, circle }

@MainActor public struct Switch: View {
    @ControlValue private var checked: Bool
    let label, description: String
    let theme: ColorScheme?
    let color: Color?
    let size: GlassSize
    let labelSide: GlassLabelSide
    let disabled: Bool
    let lensScale, knobBounce: Double
    let refraction: Double?
    @Environment(\.glassTuning.control) private var optics
    let name, form: String?
    let tokens: GlassTokens?
    @GestureState private var held = false
    @State private var drag: SwitchDrag?
    @Environment(\.isEnabled) private var enabled
    public init(
        checked: Binding<Bool>? = nil, defaultChecked: Bool = false, label: String = "Notifications",
        description: String = "", name: String? = nil, form: String? = nil, theme: ColorScheme? = nil,
        color: Color? = nil, size: GlassSize = .md, labelSide: GlassLabelSide = .right, disabled: Bool = false,
        lensScale: Double = 1.55, refraction: Double? = nil, knobBounce: Double = 0.3, tokens: GlassTokens? = nil,
        onChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.name = name
        self.form = form
        self._checked = ControlValue(checked, initial: defaultChecked, onChange: onChange)
        self.label = label
        self.description = description
        self.theme = theme
        self.color = color
        self.size = size
        self.labelSide = labelSide
        self.disabled = disabled
        self.lensScale = lensScale
        self.refraction = refraction
        self.knobBounce = knobBounce
        self.tokens = tokens
    }
    private var unit: Double { size.pick(22.0, 28, 36) / 60 }
    private var pos: Double { checked ? 1 : 0 }
    public var body: some View {
        HStack(spacing: 12) {
            if labelSide == .left { caption }
            GlassControl(
                kind: .toggle(lensScale: lensScale, refraction: refraction ?? optics.switchRefraction), unit: unit,
                position: drag?.position ?? pos,
                down: held, dragging: drag?.moved == true, tokens: tokens, color: color, theme: theme,
                knobBounce: knobBounce, contact: drag?.contact
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($held) { _, state, _ in state = true }
                    .onChanged { v in
                        guard enabled, !disabled else { return }
                        let time = v.time.timeIntervalSinceReferenceDate
                        if drag == nil { drag = SwitchDrag(checked: checked, location: v.startLocation, time: time) }
                        drag?.move(x: v.location.x, time: time, travel: 47 * unit)
                    }
                    .onEnded { v in
                        defer { drag = nil }
                        guard enabled, !disabled, let drag else { return }
                        checked = drag.final(
                            x: v.location.x, time: v.time.timeIntervalSinceReferenceDate, current: checked)
                    }
            )
            .onChange(of: held) { _, active in if !active { drag = nil } }
            if labelSide == .right { caption }
        }
        .opacity(disabled || !enabled ? 0.4 : 1)
        .focusable(!disabled && enabled)
        .onKeyPress(.space) {
            checked.toggle()
            return .handled
        }
        .accessibilityRepresentation { Toggle(isOn: $checked) { GlassCaption(title: label, detail: description) } }
        .glassFormField(name, value: checked ? "on" : nil, form: form)
        .modifier(ControlAppearance(theme: theme, tokens: tokens))
        .disabled(disabled)
    }
    @ViewBuilder private var caption: some View {
        if !label.isEmpty {
            GlassCaption(title: label, detail: description, secondary: tokens?.textMuted).contentShape(Rectangle())
                .onTapGesture { checked.toggle() }
        }
    }
}
@MainActor public struct Checkbox: View {
    @ControlValue private var checked: Bool
    let label, description: String
    let theme: ColorScheme?
    let color: Color?
    let shape: GlassCheckboxShape
    let size: GlassSize
    let disabled: Bool
    let swell: Double
    let name, form: String?
    let tokens: GlassTokens?
    public init(
        checked: Binding<Bool>? = nil, defaultChecked: Bool = true, label: String = "Remember this device",
        description: String = "", name: String? = nil, form: String? = nil, theme: ColorScheme? = nil,
        color: Color? = nil, shape: GlassCheckboxShape = .rounded, size: GlassSize = .md, disabled: Bool = false,
        swell: Double = 1.18, tokens: GlassTokens? = nil, onChange: @escaping (Bool) -> Void = { _ in }
    ) {
        self.name = name
        self.form = form
        self._checked = ControlValue(checked, initial: defaultChecked, onChange: onChange)
        self.label = label
        self.description = description
        self.theme = theme
        self.color = color
        self.shape = shape
        self.size = size
        self.disabled = disabled
        self.swell = swell
        self.tokens = tokens
    }
    public var body: some View {
        Button {
            checked.toggle()
        } label: {
            GlassCaption(title: label, detail: description, secondary: tokens?.textMuted)
        }
        .buttonStyle(CheckAppearance(check: self))
        .accessibilityRepresentation { Toggle(isOn: $checked) { GlassCaption(title: label, detail: description) } }
        .glassFormField(name, value: checked ? "on" : nil, form: form)
        .modifier(ControlAppearance(theme: theme, tokens: tokens))
        .disabled(disabled)
    }
    @MainActor private struct CheckAppearance: ButtonStyle {
        let check: Checkbox
        @Environment(\.isEnabled) var enabled
        func makeBody(configuration: Configuration) -> some View {
            HStack(alignment: .top, spacing: 12) {
                GlassControl(
                    kind: .check(circle: check.shape == .circle, swell: check.swell),
                    unit: check.size.pick(18.0, 22, 28) / 100,
                    position: check.checked ? 1 : 0, down: configuration.isPressed, tokens: check.tokens,
                    color: check.color, theme: check.theme)
                if !check.label.isEmpty { configuration.label.frame(minHeight: check.size.pick(18.0, 22, 28)) }
            }.contentShape(Rectangle()).opacity(enabled ? 1 : 0.4)
        }
    }
}
struct GlassCaption: View {
    @Environment(\.displayScale) private var scale
    var title: String
    var detail: String
    var secondary: Color?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !title.isEmpty {
                GlassText(
                    title, size: 13, weight: .medium, lineHeight: 20,
                    alignment: !detail.isEmpty && scale > 2 ? .leading : .center
                ).inColumn()
            }
            if !detail.isEmpty {
                GlassText(detail, size: 12, lineHeight: 18).inColumn().foregroundStyle(
                    secondary ?? Color(glassHex: 0x737373))
            }
        }
    }
}
public typealias GlassRangeSlider = RangeSlider
public typealias GlassSwitch = Switch
public typealias GlassCheckbox = Checkbox
