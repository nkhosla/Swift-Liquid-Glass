import SwiftUI

public enum GlassToastSide: Sendable { case top, bottom }
public enum GlassToastAlign: Sendable { case start, center, end }
public struct GlassToastLabels: Sendable {
    public var less: String, clear: String
    public init(less: String = "Show less", clear: String = "Clear") {
        self.less = less
        self.clear = clear
    }
}
/// Progressive backdrop blur under the header of an expanded toast stack.
public struct GlassToastHaze: Sendable, Equatable {
    public var x = 40.0, top = 50.0, bottom = 40.0
    public var rampX = 143.0, rampTop = 120.0, rampBottom = 0.0
    public var layers = 4, peak = 2.0
    public init() {}
}
public struct GlassToastMotion: Sendable {
    public var header = GlassToastHaze()
    public var gather = GlassGatherOptions()
    /// Scale the entrance, page response and exit without changing the
    /// notification's expiration time.
    public var rate: Double {
        get { gather.rate }
        set { gather.rate = newValue }
    }
    var playback: Double { clamp(rate, 0.01, 10) }
    public var arrival = GlassSpringParameters(mass: 1, stiffness: 256, damping: 19.2)
    public var lead = 0.048, wait = 0.5, from = 0.8, haze = 40.0
    public var spring: GlassSpring {
        get { arrival.spring }
        set {
            arrival = .init(
                mass: 1, stiffness: newValue.omega * newValue.omega, damping: 2 * newValue.zeta * newValue.omega)
        }
    }
    public var leaveTime = 0.15, leaveBlur = 10.0, leaveScale = 1.03
    public var gap = 10.0, spacing = 10.0, depth = 0.05
    public init() {}
}
private struct ToastPlacement: Layout {
    var amount: Double
    let motion: GlassToastMotion
    var animatableData: Double {
        get { amount }
        set { amount = newValue }
    }
    func heights(_ width: Double, _ subviews: Subviews) -> [Double] {
        subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 360
        let sizes = heights(width, subviews)
        let gaps = Double(max(0, sizes.count - 1))
        let pile = (sizes.first ?? 0) + motion.spacing * gaps
        let list = sizes.reduce(0, +) + motion.gap * gaps
        return .init(width: width, height: mix(pile, list, amount))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = heights(bounds.width, subviews)
        var y = bounds.minY
        for (i, s) in subviews.enumerated() {
            let here = mix(bounds.minY + Double(i) * motion.spacing, y, amount)
            s.place(
                at: .init(x: bounds.minX, y: here), anchor: .topLeading,
                proposal: .init(width: bounds.width, height: mix(sizes[0], sizes[i], amount)))
            y += sizes[i] + motion.gap
        }
    }
}

@MainActor public struct GlassToaster: View {
    let given: GlassToastCenter?, gather: Bool, offset: Double, width: Double, title: AnyView?, labels: GlassToastLabels
    let tint: Double, blur: Double, optics: GlassOptics, side: GlassToastSide, align: GlassToastAlign
    let maxVisible: Int, expanded: Bool, shortcut: KeyboardShortcut?, pendingAnnouncement: String, regionLabel: String
    let motion: GlassToastMotion
    let custom: ((GlassToastData, Int) -> AnyView)?
    @Environment(\.glassReducedMotion) private var still
    @Environment(\.scenePhase) private var phase
    @State private var listed = false
    @State private var hover = false
    @State private var dragging = false
    @FocusState private var focus: Bool
    public init(
        toaster: GlassToastCenter? = nil, gather: Bool = true, offset: Double = 16, width: Double = 360,
        title: AnyView? = nil,
        labels: GlassToastLabels = .init(), tint: Double = 0.6, blur: Double = 10.25, optics: GlassOptics = .init(),
        side: GlassToastSide = .top, align: GlassToastAlign = .end, maxVisible: Int = 3, expanded: Bool = false,
        shortcut: KeyboardShortcut? = KeyboardShortcut(KeyEquivalent("\u{F709}"), modifiers: []),
        pendingAnnouncement: String = "Pending", label: String = "Notifications", motion: GlassToastMotion = .init(),
        content: ((GlassToastData, Int) -> AnyView)? = nil
    ) {
        self.given = toaster
        self.gather = gather
        self.offset = max(0, offset)
        self.width = width
        self.title = title
        self.labels = labels
        self.tint = tint
        self.blur = blur
        self.optics = optics
        self.side = side
        self.align = align
        self.maxVisible = max(0, maxVisible)
        self.expanded = expanded
        self.shortcut = shortcut
        self.pendingAnnouncement = pendingAnnouncement
        self.regionLabel = label
        self.motion = motion
        self.custom = content
    }
    private var center: GlassToastCenter { given ?? toast }
    private var visible: [GlassToastData] { Array(center.toasts.prefix(maxVisible)) }
    private var open: Bool { expanded || (listed && visible.count > 1) }
    private var alignment: Alignment {
        Alignment(
            horizontal: align == .center ? .center : align == .start ? .leading : .trailing,
            vertical: side == .top ? .top : .bottom)
    }
    private var animation: Animation? { still ? nil : .timingCurve(0.22, 1, 0.36, 1, duration: 0.45 / motion.playback) }
    private var paused: Bool {
        // A finger has no hover state. Keep a manually expanded list alive
        // until the reader collapses it, clears it, or dismisses all but one.
        #if os(iOS)
        if listed && !expanded && visible.count > 1 { return true }
        #endif
        return hover || focus || dragging || phase != .active
    }
    public var body: some View {
        let items = visible
        let ids = items.map(\.id)
        let clock = paused ? [] : items.map(\.version)
        VStack(spacing: 10) {
            if open && items.count > 1 { header.transition(.opacity.combined(with: .offset(y: still ? 0 : 8))) }
            ToastPlacement(amount: open ? 1 : 0, motion: motion) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, data in
                    ToastCell(
                        center: center, data: data, index: i, open: open, gather: gather, tint: tint, blur: blur,
                        optics: optics, motion: motion, pendingAnnouncement: pendingAnnouncement,
                        custom: custom?(data, i), dragging: $dragging, expand: { if items.count > 1 { listed = true } }
                    )
                    .scaleEffect(still || open ? 1 : max(0.1, 1 - Double(i) * motion.depth), anchor: .bottom)
                    .zIndex(-Double(i)).allowsHitTesting(open || i == 0).accessibilityHidden(!open && i > 0)
                    .transition(
                        .asymmetric(
                            insertion: .identity,
                            removal: .opacity.combined(with: .scale(scale: still ? 1 : motion.leaveScale))
                                .combined(
                                    with: .modifier(
                                        active: ToastBlur(radius: still ? 0 : motion.leaveBlur),
                                        identity: ToastBlur(radius: 0))
                                )
                                .animation(.easeOut(duration: motion.leaveTime / motion.playback))))
                }
            }
        }
        .animation(animation, value: open).animation(animation, value: ids)
        .frame(maxWidth: width)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .glassPointerChanges(.hover) { hover = $0.location != nil }
        .focusable(!items.isEmpty).focusEffectDisabled().focused($focus)
        .onChange(of: focus) { _, focused in
            guard focused, items.count > 1 else { return }
            #if os(macOS)
            // AppKit may focus the stack at mount or on mouse down. Opening
            // then would move the action button away before mouse up.
            guard NSApplication.shared.currentEvent?.type == .keyDown else { return }
            #endif
            listed = true
        }
        .onChange(of: ids) { _, v in
            if v.count < 2 { listed = false }
            if v.isEmpty {
                focus = false
                hover = false
                dragging = false
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(regionLabel).accessibilityHidden(items.isEmpty)
        .onKeyPress(.escape) {
            guard let entry = items.first else { return .ignored }
            center.close(entry.id, reason: .escapeKey)
            return .handled
        }
        .background {
            if let shortcut, !items.isEmpty {
                Button {
                    focus = true
                    listed = true
                } label: {
                    Color.clear.frame(width: 0, height: 0)
                }
                .buttonStyle(.plain).keyboardShortcut(shortcut).accessibilityHidden(true)
            }
        }
        .task(id: clock) {
            guard !clock.isEmpty else { return }
            var last = CACurrentMediaTime()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
                let now = CACurrentMediaTime()
                center.advance(now - last, visible: ids)
                last = now
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .padding(offset)
    }
    private var header: some View {
        ToastHeader(
            title: title, labels: labels, side: side, expanded: expanded, haze: motion.header, blur: blur,
            close: {
                listed = false
                focus = false
            }, clear: { center.dismiss() })
    }
}
@MainActor private struct ToastHeader: View {
    @Environment(\.glassTuning) private var tuning
    let title: AnyView?, labels: GlassToastLabels, side: GlassToastSide, expanded: Bool
    let haze: GlassToastHaze, blur: Double
    let close, clear: () -> Void
    @State private var hover = false
    @FocusState private var focused: Bool
    @Environment(\.glassReducedMotion) private var still
    var body: some View {
        let revealing = hover || focused
        HStack(spacing: 8) {
            title.glassFont(size: 15, weight: .semibold).lineLimit(1)
            Spacer(minLength: 0)
            if !expanded { button(labels.less, word: !revealing, cross: false, action: close) }
            button(labels.clear, word: revealing, cross: true, action: clear)
                .onHover { hover = $0 }
                .glassPointerChanges(.hover) { hover = $0.location != nil }
                .focused($focused)
        }
        .padding(.leading, 16).padding(.trailing, 6).frame(height: 44)
        .background { ToastFrost(settings: haze, blur: blur) }
        .animation(still ? nil : tuning.reveal.animation, value: revealing)
    }
    private func button(_ label: String, word: Bool, cross: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            GlassReveal(label, shown: word) {
                Path { p in
                    if cross {
                        p.move(to: .init(x: 3, y: 3))
                        p.addLine(to: .init(x: 9, y: 9))
                        p.move(to: .init(x: 9, y: 3))
                        p.addLine(to: .init(x: 3, y: 9))
                    } else {
                        let y = side == .top ? 7.5 : 4.5
                        p.move(to: .init(x: 3, y: y))
                        p.addLine(to: .init(x: 6, y: 12 - y))
                        p.addLine(to: .init(x: 9, y: y))
                    }
                }.stroke(style: .init(lineWidth: 1.25, lineCap: .round, lineJoin: .round))
                    .frame(width: 12, height: 12)
            }
            .padding(.horizontal, word ? 14 : 10).frame(height: 32)
        }
        .buttonStyle(GlassButtonStyle(size: .sm, tint: 1, pull: false, padding: false))
        .accessibilityLabel(label)
    }
}

/// Gaussian layers combine by adding their variances. Each successive mask
/// starts one step further in on each axis, until it reaches the full frost.
@MainActor private struct ToastFrost: View {
    let settings: GlassToastHaze, blur: Double
    @Environment(\.glassSource) private var source
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        GeometryReader { g in
            if !opaque, blur > 0, settings.peak > 0, let source, let picture = source.image() {
                let b = g.frame(in: .global)
                let area = CGRect(
                    x: b.minX - settings.x, y: b.minY - settings.top,
                    width: b.width + 2 * settings.x, height: b.height + settings.top + settings.bottom)
                let n = max(1, min(8, settings.layers))
                let norm = Double(n * (n + 1) * (2 * n + 1)) / 6
                ZStack {
                    ForEach(0..<n, id: \.self) { i in
                        let sum = Double((i + 1) * (i + 2) * (2 * i + 3)) / 6
                        Image(decorative: picture, scale: 1).resizable()
                            .frame(width: source.bounds.width, height: source.bounds.height)
                            .blur(radius: blur * settings.peak * sqrt(sum / norm), opaque: true)
                            .offset(x: source.bounds.minX - area.minX, y: source.bounds.minY - area.minY)
                            .frame(width: max(1, area.width), height: max(1, area.height), alignment: .topLeading)
                            .mask { ramp(i, n, settings.rampX, settings.rampX, area.width, true) }
                            .mask { ramp(i, n, settings.rampTop, settings.rampBottom, area.height, false) }
                    }
                }.offset(x: -settings.x, y: -settings.top)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func ramp(
        _ i: Int, _ count: Int, _ from: Double, _ to: Double, _ length: Double, _ horizontal: Bool
    ) -> LinearGradient {
        let a = max(0, from) / max(1, length) / Double(count)
        let b = max(0, to) / max(1, length) / Double(count)
        let p = clamp(a * Double(i)), q = clamp(a * Double(i + 1))
        let r = max(q, 1 - b * Double(i + 1)), s = max(q, 1 - b * Double(i))
        return LinearGradient(
            stops: [
                .init(color: from > 0 ? .clear : .black, location: p),
                .init(color: .black, location: q), .init(color: .black, location: r),
                .init(color: to > 0 ? .clear : .black, location: s),
            ],
            startPoint: horizontal ? .leading : .top, endPoint: horizontal ? .trailing : .bottom)
    }
}

private struct ToastBlur: ViewModifier {
    let radius: Double
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

private struct ToastCornerStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.glassReducedMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        let dark = scheme == .dark
        configuration.label
            .foregroundStyle(Color(glassHex: dark ? 0xd4d4d4 : 0x525252))
            .frame(width: 22, height: 22)
            .background(Color(glassHex: dark ? 0x262626 : 0xffffff), in: Circle())
            .overlay { Circle().stroke((dark ? Color.white : Color.black).opacity(0.12), lineWidth: 0.5) }
            .shadow(color: .black.opacity(dark ? 0.3 : 0.12), radius: 3, y: 2)
            .scaleEffect(configuration.isPressed && !still ? 0.92 : 1)
            .animation(still ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
            #if os(iOS)
        .padding(11).contentShape(Rectangle())
            #endif
    }
}

@MainActor private struct ToastCell: View {
    let center: GlassToastCenter, data: GlassToastData, index: Int, open: Bool, gather: Bool, tint: Double, blur: Double
    let optics: GlassOptics, motion: GlassToastMotion, pendingAnnouncement: String, custom: AnyView?
    @Binding var dragging: Bool
    let expand: () -> Void
    @Environment(\.glassSweepController) private var sweep
    @Environment(\.glassReducedMotion) private var still
    @State private var frame = CGRect.zero
    @State private var shown = false
    @State private var hover = false
    @State private var drag = CGSize.zero
    @State private var point: CGPoint?
    @State private var pulse = 0
    private var showClose: Bool {
        #if os(iOS)
        return front
        #else
        return hover && front
        #endif
    }
    private var front: Bool { index == 0 || open }
    private var pending: Bool { center.pending.contains(data.id) }
    var body: some View {
        Group {
            if let custom { custom } else { GlassToast(data, toaster: center) }
        }
        .environment(\.dismissGlass, { center.close(data.id, reason: .closePress) })
        .environment(\.glassToastItem, data)
        .environment(\.glassToastCenter, center)
        .glassFont(size: 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12).padding(.leading, 16).padding(.trailing, 12)
        .frame(maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .circular))
        .opacity(front ? 1 : 0).animation(
            .easeOut(duration: 0.2 / motion.playback).delay(front || still ? 0 : 0.3 / motion.playback), value: front
        )
        .background {
            GlassLayer(
                tint: tint, blur: blur, corners: .init(22), swell: false, pulse: pulse,
                optics: optics.forPane(tint: tint), pointer: point
            )
            .shadow(color: .black.opacity(0.1), radius: 15, y: 10)
        }
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture(perform: expand)
        .simultaneousGesture(
            SpatialTapGesture().onEnded { tap in
                point = tap.location
                pulse += 1
            }
        )
        .overlay(alignment: .topLeading) {
            if data.dismissible && showClose {
                Button {
                    center.close(data.id, reason: .closePress)
                } label: {
                    Path { path in
                        path.move(to: .init(x: 2.5, y: 2.5))
                        path.addLine(to: .init(x: 7.5, y: 7.5))
                        path.move(to: .init(x: 7.5, y: 2.5))
                        path.addLine(to: .init(x: 2.5, y: 7.5))
                    }
                    .stroke(style: .init(lineWidth: 2.75 * 10 / 24, lineCap: .round))
                    .frame(width: 10, height: 10)
                }
                .buttonStyle(ToastCornerStyle()).accessibilityLabel("Close")
                #if os(iOS)
                .offset(x: -17, y: -17)
                #else
                .offset(x: -6, y: -6)
                #endif
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: showClose)
        .onHover { hover = $0 }
        .glassPointerChanges(.hover) { hover = $0.location != nil }
        .simultaneousGesture(swipe)
        .background {
            GeometryReader { g in Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, r in frame = r } }
        }
        .offset(drag)
        .opacity(shown ? 1 : 0).animation(.easeOut(duration: 0.2 / motion.playback), value: shown)
        .scaleEffect(shown || still ? 1 : motion.from, anchor: .bottom)
        .animation(still ? nil : motion.arrival.animation.speed(motion.playback), value: shown)
        .accessibilityAction(.escape) { center.close(data.id, reason: .escapeKey) }
        .task { await arrive() }
        .onChange(of: data.version, initial: true) { _, _ in
            announce(data.title + (data.description.map { ". " + $0 } ?? ""))
        }
        .onChange(of: pending) { _, value in if value { announce(pendingAnnouncement) } }
    }
    private func announce(_ message: String) {
        guard !message.isEmpty, index == 0 else { return }
        var announcement = AttributedString(message)
        announcement[AttributeScopes.AccessibilityAttributes.AnnouncementPriorityAttribute.self] =
            data.announcementPriority == .assertive ? .high : .default
        AccessibilityNotification.Announcement(announcement).post()
    }
    private func arrive() async {
        if !still, gather, index == 0, let sweep, sweep.capture != nil {
            do {
                try await Task.sleep(for: .seconds(motion.lead / motion.playback))
                var options = motion.gather
                options.haze = motion.haze
                sweep.gather(at: frame, options: options)
                try await Task.sleep(for: .seconds(options.attack * motion.wait / 1000 / motion.playback))
            } catch { return }
        }
        shown = true
    }
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global).onChanged { value in
            guard data.dismissible else { return }
            dragging = true
            let d = value.translation
            drag = abs(d.width) > abs(d.height) ? .init(width: d.width, height: 0) : .init(width: 0, height: d.height)
        }.onEnded { value in
            dragging = false
            let past = value.translation
            let forecast = value.predictedEndTranslation
            let d = CGSize(
                width: abs(past.width) > abs(forecast.width) ? past.width : forecast.width,
                height: abs(past.height) > abs(forecast.height) ? past.height : forecast.height)
            let across = abs(d.width) > abs(d.height)
            let far = across ? abs(d.width) > frame.width * 0.4 : abs(d.height) > max(32, frame.height * 0.55)
            if far && data.dismissible {
                let target =
                    across
                    ? CGSize(width: frame.width * (d.width < 0 ? -1.1 : 1.1), height: 0)
                    : CGSize(width: 0, height: frame.height * (d.height < 0 ? -1 : 1))
                if center.close(data.id, reason: .swipe) {
                    withAnimation(still ? nil : .timingCurve(0.32, 0.72, 0, 1, duration: 0.3)) { drag = target }
                    return
                }
            }
            withAnimation(still ? nil : GlassSpring.press.animation) { drag = .zero }
        }
    }
}
