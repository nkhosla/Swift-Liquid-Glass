import SwiftUI

extension GlassOptics {
    func forPane(tint: Double) -> Self {
        var base = Self.pane
        base.dark = base.dark?.applying(
            .init(
                tint: tint, tintColor: tintColor, borderColor: borderColor, borderAlpha: borderAlpha,
                outlineColor: outlineColor, outlineAlpha: outlineAlpha))
        return base.applying(self)
    }
    public static let pane = GlassOptics(
        borderColor: .black, borderAlpha: 0.08, borderWidth: 0.3,
        frostMix: 0.89, frostEdge: 1.15, saturation: 1.5, refraction: 1, bendMode: .radial, bendDepth: 0.7,
        bendCurve: 12,
        dispersion: 0, magnify: 0, light: 0, cursorLight: false, shadow: 0,
        dark: .init(tint: 0.6, tintColor: .black, borderColor: .white, borderAlpha: 0.79))
    public static let field = GlassOptics(
        outlineColor: .black, outlineAlpha: 0.13, outlineWidth: 0.85, saturation: 2,
        rim: 0.75, inner: 0.25, reflection: 0.25, caustic: 0.25, mirror: 0.25, shadow: 1.74, shadowSoftness: 4.17,
        shadowOffset: 1.82, shadowFlush: true)
}

// A tinted group becomes the entire anchor. Its color continues into the
// expanding panel, even when the surrounding screen uses the opposite tone.
private enum PopupTrigger: EnvironmentKey { static let defaultValue = false }
private enum OnlyPopupLabel: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var glassLabelOnly: Bool {
        get { self[OnlyPopupLabel.self] }
        set { self[OnlyPopupLabel.self] = newValue }
    }
    var glassPopupTrigger: Bool {
        get { self[PopupTrigger.self] }
        set { self[PopupTrigger.self] = newValue }
    }
}
enum PopupFill: PreferenceKey {
    static let defaultValue: Color? = nil
    static func reduce(value: inout Color?, nextValue: () -> Color?) { value = value ?? nextValue() }
}

struct GlassPortal: Identifiable {
    let id: UUID
    let active: Bool
    let anchor: Anchor<CGRect>
    let view: (CGRect, CGRect) -> AnyView
}
private struct Portals: PreferenceKey {
    static var defaultValue: [GlassPortal] { [] }
    static func reduce(value: inout [GlassPortal], nextValue: () -> [GlassPortal]) { value += nextValue() }
}
private enum PortalKey: EnvironmentKey { static let defaultValue = false }
private enum DismissKey: EnvironmentKey { static var defaultValue: () -> Void { {} } }
private enum MenuSpaceKey: EnvironmentKey {
    static let defaultValue = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
}
private enum PopupContentWidth: EnvironmentKey { static let defaultValue: Double? = nil }
private enum MenuInput: EnvironmentKey { static let defaultValue = true }
private enum PopupTextHiddenKey: EnvironmentKey { static let defaultValue = false }
private enum ArrivalKey: EnvironmentKey { static let defaultValue = 99.0 }
struct PopupItemCount: PreferenceKey {
    static let defaultValue = 1
    static func reduce(value: inout Int, nextValue: () -> Int) { value = max(value, nextValue()) }
}
private struct PanelMeasurement: Equatable {
    var anchor: CGRect = .zero
    var destination: CGRect = .zero
    var count = 1
}
extension EnvironmentValues {
    var presentsGlass: Bool {
        get { self[PortalKey.self] }
        set { self[PortalKey.self] = newValue }
    }
    public var dismissGlass: () -> Void {
        get { self[DismissKey.self] }
        set { self[DismissKey.self] = newValue }
    }
    var glassPopupContentWidth: Double? {
        get { self[PopupContentWidth.self] }
        set { self[PopupContentWidth.self] = newValue }
    }
    var glassMenuSpace: CGSize {
        get { self[MenuSpaceKey.self] }
        set { self[MenuSpaceKey.self] = newValue }
    }
    var glassMenuInput: Bool {
        get { self[MenuInput.self] }
        set { self[MenuInput.self] = newValue }
    }
    fileprivate var popupTextHidden: Bool {
        get { self[PopupTextHiddenKey.self] }
        set { self[PopupTextHiddenKey.self] = newValue }
    }
    var glassArrival: Double {
        get { self[ArrivalKey.self] }
        set { self[ArrivalKey.self] = newValue }
    }
}
public extension View {
    /// Add at the window or navigation root to present over scroll views and
    /// clip boundaries. The anchor remains attached to its source as it scrolls.
    func glassPresentationHost() -> some View {
        self.environment(\.presentsGlass, true)
            .overlayPreferenceValue(Portals.self) { items in
                GeometryReader { g in
                    let viewport = CGRect(origin: .zero, size: g.size)
                    ForEach(items) { item in
                        item.view(g[item.anchor], viewport).glassPointerOverlay(active: item.active).environment(
                            \.presentsGlass, false)
                    }
                }
            }
            .transformPreference(Portals.self) { $0 = [] }.glassPointerScope()
    }
}

struct GlassPortalModifier<Panel: View>: ViewModifier {
    var visible: Bool
    var inline: Bool
    var keepMounted = false
    @ViewBuilder var overlay: (CGRect, CGRect) -> Panel
    @State private var id = UUID()
    @Environment(\.presentsGlass) private var host
    func body(content: Content) -> some View {
        content.anchorPreference(key: Portals.self, value: .bounds) { anchor in
            guard host && !inline && (visible || keepMounted) else { return [] }
            return [GlassPortal(id: id, active: visible, anchor: anchor, view: { a, v in AnyView(overlay(a, v)) })]
        }
        .overlay {
            if (visible || keepMounted) && (!host || inline) {
                GeometryReader { g in
                    let a = CGRect(origin: .zero, size: g.size)
                    overlay(a, inline ? a : a.insetBy(dx: -2048, dy: -2048)).glassPointerOverlay(active: visible)
                }
            }
        }.zIndex(visible ? 100 : 0)
    }
}

@MainActor public struct GlassPopup<Trigger: View, Content: View>: View {
    @Binding var isPresented: Bool
    let layout: GlassPopupLayout
    let tempo: GlassTempo?
    let tint, blur: Double
    let optics: GlassOptics
    let trigger: Trigger
    let content: Content
    // MenuList has its own focus target for roving selection.
    private var ownsFocus = true
    func listFocus() -> Self {
        var copy = self
        copy.ownsFocus = false
        return copy
    }
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.glassTempo) private var inherited
    @Environment(\.glassSource) private var source
    @Environment(\.glassSurfaceColor) private var surface
    @Environment(\.prefersGlassSheet) private var sheet
    @Environment(\.glassPresentationOptions) private var options
    @Environment(\.glassMenuOptions) private var menuOptions
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var hover = PopupHoverState()
    @Environment(\.displayScale) private var scale
    @State private var labelImage: CGImage?
    @State private var mounted = false
    @State private var motion = PopupMotion()
    @State private var measured = PanelMeasurement()
    @State private var fill: Color?
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassTuning) private var tuning
    public init(
        isPresented: Binding<Bool>, layout: GlassPopupLayout = .init(), tempo: GlassTempo? = nil,
        tint: Double = 0.6, blur: Double = 10.25, optics: GlassOptics = .init(),
        @ViewBuilder trigger: () -> Trigger, @ViewBuilder content: () -> Content
    ) {
        self._isPresented = isPresented
        self.layout = layout
        self.tempo = tempo
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.trigger = trigger()
        self.content = content()
    }
    private var placement: GlassPopupLayout {
        var p = layout
        if options.collisionPadding != 8 { p.collisionPadding = max(0, options.collisionPadding) }
        return p
    }

    public var body: some View {
        if sheet {
            trigger.focused($focused).environment(\.glassPopupTrigger, true)
                .sheet(
                    isPresented: $isPresented,
                    onDismiss: {
                        if options.restoreFocus { focused = true }
                        options.onOpenChangeComplete(false)
                    }
                ) {
                    GlassSheet(options: options, alert: false, close: { isPresented = false }, content: content)
                }
        } else {
            anchor
        }
    }
    // Move only an inert label across the portal. The actual trigger stays
    // in its original location, with its native focus and action intact.
    private func captureLabel() -> CGImage? {
        guard layout.opening == .morph, tuning.morph.carryLabel, !still else { return nil }
        let r = ImageRenderer(
            content:
                trigger
                .environment(\.glassLabelOnly, true)
                .environment(\.colorScheme, scheme)
                .environment(\.glassPopupTrigger, true)
                .glassTuning(tuning)
                .fixedSize())
        r.scale = clamp(scale, 1, 3)
        return r.cgImage
    }

    private var anchor: some View {
        let layout = placement
        let request = hover.request(isPresented: isPresented, enabled: options.openOnHover && enabled)
        let quick = (tempo ?? inherited ?? GlassDefaults.shared.tempo) == .quick
        let gone = mounted ? motion.labelFade(layout.opening, tuning: tuning) : 0
        let a = measured.anchor
        let sway = motion.geometry(a, measured.destination, layout, tuning: tuning).anchor
        let panelOptics = fill.map { GlassOptics(tintColor: $0, dark: .init(tintColor: $0)).applying(optics) } ?? optics
        let tone: ColorScheme = fill.map { $0.rgba(scheme == .dark).brightness > 0.5 ? .light : .dark } ?? scheme
        return
            trigger
            .focused($focused)
            .environment(\.glassPopupTrigger, true)
            .onPreferenceChange(PopupFill.self) { fill = $0 }
            .environment(\.popupTextHidden, layout.opening == .morph && !tuning.morph.carryLabel && gone > 0.995)
            .environment(\.glassTempo, tempo ?? inherited)
            .scaleEffect(x: a.isEmpty ? 1 : sway.width / a.width, y: a.isEmpty ? 1 : sway.height / a.height)
            .offset(y: a.isEmpty ? 0 : sway.midY - a.midY)
            .blur(radius: gone * (layout.opening == .grow ? tuning.menu.labelBlur : tuning.morph.labelBlur))
            .opacity(mounted && labelImage != nil ? 0 : 1 - gone)
            .allowsHitTesting(!mounted)
            .glassPointerChanges(.hover) { pointer in
                if options.openOnHover { hover.active(pointer.location != nil) }
            }
            .onHover { over in if options.openOnHover { hover.active(over) } }
            .task(id: request) {
                guard let request else { return }
                do { try await Task.sleep(for: .seconds(max(0, request ? options.delay : options.closeDelay))) } catch {
                    return
                }
                if request {
                    hover.opened = true
                    isPresented = true
                } else {
                    options.attempt(.outsidePress) { isPresented = false }
                }
            }
            .onChange(of: isPresented) { _, value in
                if !value {
                    hover.didClose()
                    if options.restoreFocus { focused = true }
                }
            }
            .modifier(
                GlassPortalModifier(visible: mounted, inline: false, keepMounted: options.keepMounted) { a, v in
                    PopupPanel(
                        anchor: a, viewport: v, layout: layout, motion: motion, tint: fill == nil ? tint : 0.92,
                        blur: blur, optics: panelOptics, anchorFill: fill,
                        labelImage: labelImage, options: options, ownsFocus: ownsFocus, hover: $hover,
                        dismiss: { isPresented = false }, content: content, report: $measured,
                        select: { point in motion.select(at: point) }
                    )
                    .glassTuning(tuning)
                    .glassMenuOptions(menuOptions)
                    .glassPresentationOptions(options)
                    .environment(\.colorScheme, tone)
                    .environment(\.glassSource, source).environment(\.glassSurfaceColor, surface)
                    .environment(\.glassTempo, tempo ?? inherited)
                }
            )
            .task(id: isPresented) {
                if isPresented { mounted = true }
                guard mounted else { return }
                labelImage = captureLabel()
                motion.begin(isPresented, kind: layout.opening, tuning: tuning, count: measured.count)
                await animateFrames { _, dt in
                    let running = motion.step(
                        isPresented, kind: layout.opening, quick: quick, still: still, dt: dt, tuning: tuning,
                        anchor: measured.anchor, panel: measured.destination, count: measured.count)
                    if !isPresented && (!running || motion.rebounding) { mounted = false }
                    return running
                }
                if !Task.isCancelled {
                    if !isPresented { labelImage = nil }
                    options.onOpenChangeComplete(isPresented)
                }
            }
    }
}

@MainActor private struct PopupPanel<Content: View>: View {
    let anchor, viewport: CGRect
    let layout: GlassPopupLayout
    let motion: PopupMotion
    let tint, blur: Double
    let optics: GlassOptics
    let anchorFill: Color?
    let labelImage: CGImage?
    let options: GlassPresentationOptions
    let ownsFocus: Bool
    @Binding var hover: PopupHoverState
    let dismiss: () -> Void
    let content: Content
    @Binding var report: PanelMeasurement
    let select: (CGPoint) -> Void
    @Environment(\.glassTuning) private var tuning
    @Environment(\.glassPortalActive) private var active
    @State private var measured = CGSize.zero
    @FocusState private var focused: Bool
    @Environment(\.colorScheme) var scheme
    var body: some View {
        let destination = layout.destination(anchor: anchor, size: measured, viewport: viewport)
        let geo = motion.geometry(anchor, destination, layout, tuning: tuning)
        let highlight = motion.highlight(
            anchor: anchor, panel: destination, geo: geo, kind: layout.opening, tuning: tuning)
        let rect = geo.rect
        let ready = measured.width > 0 && measured.height > 0
        let enter = motion.out
        let wantsFocus = options.requestsFocus(active: active, revealed: motion.isOpening && enter > 0.9)
        ZStack(alignment: .topLeading) {
            if options.modal != false {
                GlassOutsideLayer(
                    opacity: 0.001, options: options, action: { options.attempt(.outsidePress, close: dismiss) }
                )
                .frame(width: viewport.width, height: viewport.height)
                .position(x: viewport.midX, y: viewport.midY)
            }
            if ready && active {
                CardShadow(corners: .init(geo.radius), style: scheme == .dark ? .darkPopup : .popup)
                    .frame(width: rect.width, height: rect.height)
                    .opacity(geo.exposure)
                    .position(x: rect.midX, y: rect.midY)
                if let blob = geo.blob, geo.drawsBridge {
                    joined(blob, geo: geo, highlight: highlight).blur(radius: geo.edgeBlur)
                } else {
                    GlassLayer(
                        tint: tint, blur: blur * geo.frost, corners: .init(geo.radius), swell: false,
                        optics: optics.forPane(tint: tint)
                    )
                    .glassHighlight(highlight)
                    .frame(width: rect.width, height: rect.height)
                    .blur(radius: geo.edgeBlur)
                    .position(x: rect.midX, y: rect.midY)
                }
                if let labelImage {
                    let gone = motion.labelFade(layout.opening, tuning: tuning)
                    Image(decorative: labelImage, scale: 1)
                        .resizable()
                        .frame(width: anchor.width, height: anchor.height)
                        .opacity(1 - gone)
                        .blur(radius: max(0, tuning.morph.labelBlur) * gone)
                        .position(x: anchor.midX, y: motion.isOpening ? geo.anchor.midY : anchor.midY)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            content
                .glassFont(size: 15, weight: .medium)
                .environment(\.dismissGlass, dismiss)
                .environment(\.glassMenuSpace, layout.menuSpace(anchor: anchor, viewport: viewport))
                .environment(\.glassArrival, layout.opening == .stretch ? motion.reveal : 99)
                .environment(\.glassMenuInput, motion.isOpening && enter > 0.9)
                .onPreferenceChange(PopupItemCount.self) { report.count = $0 }
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { g in Color.clear.onChange(of: g.size, initial: true) { _, s in measured = s } }
                }
                .scaleEffect(geo.zoom)
                .offset(geo.ride)
                .opacity(ready ? enter : 0)
                .blur(radius: geo.blur)
                .mask {
                    RoundedRectangle(cornerRadius: geo.radius, style: .circular)
                        .frame(width: rect.width, height: rect.height)
                        .offset(
                            x: layout.opening == .morph ? 0 : rect.midX - destination.midX,
                            y: layout.opening == .morph ? 0 : rect.midY - destination.midY)
                }
                .glassPointerChanges(.hover) { value in
                    if options.openOnHover { hover.panel = value.location != nil }
                }
                .onHover { over in if options.openOnHover { hover.panel = over } }
                .glassOutsidePress(excluding: options.persistentElements) {
                    if options.modal == false && motion.isOpening { options.attempt(.outsidePress, close: dismiss) }
                }
                .position(
                    x: layout.opening == .morph ? rect.midX : destination.midX,
                    y: layout.opening == .morph ? rect.midY : destination.midY
                )
                .allowsHitTesting(enter > 0.45 && (layout.opening != .stretch || motion.reveal > 0))
        }
        .frame(width: max(1, viewport.width), height: max(1, viewport.height), alignment: .topLeading)
        .onChange(of: anchor, initial: true) { _, v in report.anchor = v }
        .onChange(of: destination, initial: true) { _, v in report.destination = v }
        .simultaneousGesture(
            SpatialTapGesture().onEnded { v in
                if destination.contains(v.location) { select(v.location) }
            }
        )
        .glassPresentationHost()
        .environment(\.dismissGlass, dismiss)
        .accessibilityAddTraits(options.modal != false ? .isModal : [])
        .focusable(ownsFocus && wantsFocus)
        .focusEffectDisabled().focused($focused)
        .onChange(of: wantsFocus, initial: true) { _, value in
            if ownsFocus { focused = value }
        }
        .background {
            GlassCancelShortcut(enabled: active && !wantsFocus && motion.isOpening, options: options) {
                options.attempt(.escape, close: dismiss)
            }
        }
        .onKeyPress(.escape) {
            options.attempt(.escape, close: dismiss)
            return .handled
        }
        .accessibilityAction(.escape) { options.attempt(.escape, close: dismiss) }
    }
    private func joined(_ blob: GlassBlob, geo: PopupMotion.Geometry, highlight: GlassHighlight?) -> some View {
        var b = blob
        b.tint = tint
        b.blur = blur * geo.frost
        b.excludesBody = layout.opening == .stretch
        b.color = scheme == .dark ? optics.dark?.tintColor ?? .black : optics.tintColor ?? .white
        return GlassLayer(
            tint: anchorFill == nil ? 0.6 : 1, swell: false, restHeight: anchor.height,
            optics: GlassOptics(tintColor: anchorFill, shadow: 0), blob: b
        )
        .glassHighlight(highlight)
        .frame(width: geo.anchor.width, height: geo.anchor.height)
        .allowsHitTesting(false)
        .position(x: geo.anchor.midX, y: geo.anchor.midY)
    }
}

@MainActor public struct GlassPopupAnchor<Label: View>: View {
    @Binding var isPresented: Bool
    let size: GlassSize
    let label: Label
    public init(isPresented: Binding<Bool>, size: GlassSize = .lg, @ViewBuilder label: () -> Label) {
        self._isPresented = isPresented
        self.size = size
        self.label = label()
    }
    public var body: some View {
        GlassButton(size: size, action: { isPresented.toggle() }) { label }
    }
}
@MainActor public struct GlassPopupSurface<Content: View>: View {
    let content: Content
    let width: Double
    let padding: Double
    @Environment(\.glassMenuSpace) private var space
    public init(width: Double = 288, padding: Double = 16, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.width = width
        self.padding = padding
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .environment(\.glassPopupContentWidth, max(1, min(width, space.width) - 2 * padding))
            .padding(padding).frame(width: min(width, space.width), alignment: .leading)
            .contentShape(Rectangle())
    }
}
@MainActor public struct GlassPopupText: View {
    let text: String
    let delay: TimeInterval
    @Environment(\.glassArrival) private var amount
    @Environment(\.glassTempo) private var tempo
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.popupTextHidden) private var hidden
    @Environment(\.glassPopupTrigger) private var inTrigger
    @Environment(\.glassTuning) private var tuning
    @State private var spelling = false
    private struct Spelling: Equatable {
        var text: String
        var hidden, active: Bool
    }
    private var buttonSize: GlassSize?
    private var popoverLabel = false
    init(popover title: String) {
        self.init(title)
        popoverLabel = true
    }
    public init(_ text: String, delay: TimeInterval = 0) {
        self.text = text
        self.delay = max(0, delay)
    }
    public init(_ text: String, buttonSize: GlassSize, delay: TimeInterval = 0) {
        self.init(text, delay: delay)
        self.buttonSize = buttonSize
    }
    @ViewBuilder private var label: some View {
        if let size = buttonSize {
            GlassText(text, size: size.font, weight: .semibold, lineHeight: size.pick(20, 20, 22.5, 28))
        } else if popoverLabel {
            GlassText(text, size: 15, weight: .medium, lineHeight: 22.5)
        } else {
            Text(text)
        }
    }
    public var body: some View {
        let progress = clamp((amount - delay) / max(0.01, tuning.stretch.itemsFade))
        let quick = (tempo ?? GlassDefaults.shared.tempo) == .quick
        label.opacity(hidden || spelling ? 0 : progress)
            .blur(radius: (1 - progress) * 4)
            .overlay {
                if spelling && !hidden {
                    GlassLetters(text, quick: quick, delay: delay).id(text).fixedSize().accessibilityHidden(true)
                }
            }
            .onChange(of: hidden) { _, now in if now { spelling = !still } }
            .onChange(of: text) { _, _ in spelling = !(inTrigger && tuning.morph.carryLabel) }
            .task(id: Spelling(text: text, hidden: hidden, active: spelling)) {
                guard !hidden, spelling else { return }
                do {
                    try await Task.sleep(
                        for: .seconds(
                            delay
                                + (still
                                    ? max(0, tuning.swap.reducedDuration)
                                    : tuning.swap.timeForLetters(text.count, quick: quick))))
                } catch { return }
                spelling = false
            }
    }
}

@MainActor public struct GlassPopover<Trigger: View, Content: View>: View {
    @Binding var isPresented: Bool
    let layout: GlassPopupLayout
    let width: Double
    let tempo: GlassTempo?
    let trigger: Trigger
    let content: Content
    public init(
        isPresented: Binding<Bool>, over: GlassPopupOver = .center, side: GlassPopupSide = .bottom,
        from: GlassPopupFrom = .bottom,
        align: GlassPopupAlignment = .center, sideOffset: Double? = nil, alignOffset: Double = 0, width: Double = 288,
        tempo: GlassTempo? = nil, @ViewBuilder trigger: () -> Trigger, @ViewBuilder content: () -> Content
    ) {
        self._isPresented = isPresented
        self.width = width
        self.tempo = tempo
        self.trigger = trigger()
        self.content = content()
        layout = .init(
            opening: .morph, from: from, side: side, align: align, over: sideOffset == nil ? over : nil,
            sideOffset: sideOffset ?? 0, alignOffset: alignOffset, radius: 26)
    }
    public var body: some View {
        GlassPopup(isPresented: $isPresented, layout: layout, tempo: tempo) {
            trigger
        } content: {
            GlassPopupSurface(width: width) { content }
        }
    }
}
