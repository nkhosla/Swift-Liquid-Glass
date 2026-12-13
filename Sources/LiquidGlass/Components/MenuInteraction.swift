import SwiftUI

/// Incremental, accent-insensitive matching for both closed pickers and open
/// lists. A repeated letter cycles, except when the longer prefix itself matches.
struct MenuTypeahead {
    var interval = 0.5
    private var query = ""
    private var previous = ""
    private var stepping = false
    private var last = -Double.infinity

    func active(at time: Double) -> Bool { !query.isEmpty && time - last < interval }
    mutating func reset() {
        query = ""
        previous = ""
        stepping = false
        last = -.infinity
    }

    mutating func find(
        _ key: String, labels: [String], enabled: [Int], current: Int?, now: Double = CACurrentMediaTime()
    ) -> Int? {
        guard key.count == 1, !enabled.isEmpty else { return nil }
        if !active(at: now) { reset() }
        if key == " ", query.isEmpty { return nil }
        func normalized(_ text: String) -> String {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        }
        let character = normalized(key)
        stepping = character == previous && (query.count == 1 || stepping)
        query += character
        previous = character
        last = now
        let cursor = current.flatMap { enabled.firstIndex(of: $0) } ?? -1
        func scan(_ prefix: String) -> Int? {
            let start = prefix.count == 1 ? cursor + 1 : max(0, cursor)
            for i in enabled.indices {
                let item = enabled[(i + start) % enabled.count]
                if labels.indices.contains(item),
                    normalized(labels[item]).trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(prefix)
                {
                    return item
                }
            }
            return nil
        }
        return scan(query) ?? (stepping ? scan(character) : nil)
    }
}

/// The opening input and current selection are independent. A finger doesn't
/// hover the first item. Up and Down can target an edge without changing value.
enum MenuEntry: Equatable {
    case automatic, first, last, touch
    func index(in enabled: [Int], selected: Int?, select: Bool, highlightTouch: Bool = false) -> Int? {
        switch self {
        case .first: enabled.first
        case .last: enabled.last
        case .touch where !highlightTouch: nil
        default: select ? selected.flatMap { enabled.contains($0) ? $0 : nil } ?? enabled.first : nil
        }
    }
}

@MainActor @Observable final class MenuInteraction {
    var entry = MenuEntry.automatic
    #if os(macOS)
    struct Release: Equatable {
        var menu: UUID
        var point: CGPoint
        let token = UUID()
    }
    private struct Pane {
        var id: UUID
        var rect: CGRect
    }
    @ObservationIgnored private var panes = [Pane]()
    @ObservationIgnored private var captured = false
    @ObservationIgnored private var serial = 0
    private(set) var released: Release?

    /// Keep only geometry. Item actions remain in SwiftUI, and no stored
    /// callback can retain a view after its pane closes.
    func locate(_ id: UUID, at rect: CGRect?) {
        if let index = panes.firstIndex(where: { $0.id == id }) {
            if let rect { panes[index].rect = rect } else { panes.remove(at: index) }
        } else if let rect {
            panes.append(Pane(id: id, rect: rect))
        }
    }
    func begin() {
        entry = .automatic
        serial &+= 1
        captured = true
        released = nil
    }
    func end(at point: CGPoint?, start: CGPoint, anchor: CGRect, held: Double, select: Bool) -> Bool {
        guard captured else { return false }
        // SwiftUI can still send the original Button's up action. Suppress that
        // one click, then accept keyboard and accessibility actions as usual.
        let token = serial
        Task { @MainActor [weak self] in
            guard let self, self.serial == token else { return }
            self.captured = false
        }
        guard let point else { return false }
        let moved = hypot(point.x - start.x, point.y - start.y) > 4
        if select {
            guard !anchor.contains(point), held >= 0.2 || moved else { return false }
        } else if held < 0.2 || (!moved && anchor.contains(point)) {
            return false
        }
        if let hit = panes.last(where: { $0.rect.contains(point) }) {
            released = Release(menu: hit.id, point: point)
            return false
        }
        return !select && !anchor.contains(point)
    }
    #endif
    func trigger(_ open: Binding<Bool>) -> Binding<Bool> {
        #if os(macOS)
        Binding(
            get: { open.wrappedValue },
            set: { value in
                if !self.captured { open.wrappedValue = value }
            })
        #else
        open
        #endif
    }
}

#if os(macOS)
@MainActor struct MenuPress {
    let state: MenuInteraction
    let open: Binding<Bool>
    let select: Bool
    let pressDrag: Bool
    func begin(in trigger: CGRect, at start: CGPoint, time: Double) -> (CGPoint?, Double, Bool) -> Void {
        if !pressDrag {
            // A long drag beyond the label can cancel SwiftUI's Button
            // tracking permanently. The reference still accepts a release
            // back on that label. Let a normal click run first.
            return { point, _, leftTrigger in
                guard leftTrigger, let point, trigger.contains(point) else { return }
                Task { @MainActor in
                    if !open.wrappedValue { open.wrappedValue = true }
                }
            }
        }
        state.begin()
        open.wrappedValue = true
        return { point, end, _ in
            if state.end(at: point, start: start, anchor: trigger, held: end - time, select: select), open.wrappedValue
            {
                open.wrappedValue = false
            }
        }
    }
}
private enum MenuPressKey: EnvironmentKey { static let defaultValue: MenuPress? = nil }
extension EnvironmentValues {
    var glassMenuPress: MenuPress? {
        get { self[MenuPressKey.self] }
        set { self[MenuPressKey.self] = newValue }
    }
}
#endif

public extension View {
    /// Mark a custom non-glass trigger or one group item for press-and-drag
    /// menu tracking on Mac. Buttons styled with GlassButtonStyle opt in directly.
    @ViewBuilder func glassMenuTrigger() -> some View {
        #if os(macOS)
        glassPointerChanges(menuTrigger: true) { _ in }
        #else
        self
        #endif
    }
}

struct MenuTriggerKeys: ViewModifier {
    let state: MenuInteraction
    let open: Binding<Bool>
    var select = false
    @Environment(\.glassMenuOptions) private var options
    @Environment(\.prefersGlassSheet) private var sheet
    @Environment(\.isEnabled) private var enabled
    func body(content: Content) -> some View {
        content
            #if os(macOS)
        .environment(
            \.glassMenuPress,
            enabled && !sheet
                ? MenuPress(state: state, open: open, select: select, pressDrag: options.pressDrag) : nil)
            #endif
            .onKeyPress(keys: [.upArrow, .downArrow, .home, .end]) { event in
                guard enabled, !open.wrappedValue else { return .ignored }
                switch event.key {
                case .home: state.entry = .first
                case .end: state.entry = .last
                case .upArrow: state.entry = select ? .automatic : .last
                default: state.entry = select ? .automatic : .first
                }
                open.wrappedValue = true
                return .handled
            }
            .onChange(of: open.wrappedValue) { _, visible in if !visible { state.entry = .automatic } }
    }
}

struct MenuTrackingPane: ViewModifier {
    let id: UUID
    let state: MenuInteraction?
    let active: Bool
    func body(content: Content) -> some View {
        #if os(macOS)
        content.background {
            if let state, active {
                GeometryReader { g in
                    Color.clear.onChange(of: g.frame(in: .global), initial: true) { _, rect in
                        state.locate(id, at: rect)
                    }
                    .onDisappear { state.locate(id, at: nil) }
                }.allowsHitTesting(false)
            }
        }
        #else
        content
        #endif
    }
}
struct MenuTrackingRow: ViewModifier {
    let id: UUID
    let state: MenuInteraction?
    let selected: () -> Void
    func body(content: Content) -> some View {
        #if os(macOS)
        content.background {
            if let state {
                GeometryReader { g in
                    Color.clear.onChange(of: state.released) { _, release in
                        if let release, release.menu == id, g.frame(in: .global).contains(release.point) { selected() }
                    }
                }.allowsHitTesting(false)
            }
        }
        #else
        content
        #endif
    }
}
