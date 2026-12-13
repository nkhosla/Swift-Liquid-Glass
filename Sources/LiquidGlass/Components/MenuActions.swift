import SwiftUI

/// Menu behavior shared by every nested list. Submenu delay is in seconds.
public struct GlassMenuOptions {
    public var loop: Bool
    public var delay: TimeInterval
    public var submenuGrace: TimeInterval
    public var itemShortcuts: Bool
    /// Open on mouse-down and let the same drag select an item.
    public var pressDrag: Bool
    /// Give touch-opened selects an initial highlight, like a pointer.
    public var highlightOnTouch: Bool
    public var pendingAnnouncement: String
    public var onAction: (@MainActor (String) async throws -> Void)?
    public var onActionError: (String, Error) -> Void
    public var onCheckedChange: (String, Bool) -> Void
    public var onValueChange: (String, String) -> Void

    public init(
        loop: Bool = true, delay: TimeInterval = 0.1, submenuGrace: TimeInterval = 0.3, itemShortcuts: Bool = true,
        pressDrag: Bool = false, highlightOnTouch: Bool = false, pendingAnnouncement: String = "Loading",
        onAction: (@MainActor (String) async throws -> Void)? = nil,
        onActionError: @escaping (String, Error) -> Void = { _, _ in },
        onCheckedChange: @escaping (String, Bool) -> Void = { _, _ in },
        onValueChange: @escaping (String, String) -> Void = { _, _ in }
    ) {
        self.loop = loop
        self.delay = delay
        self.submenuGrace = submenuGrace
        self.itemShortcuts = itemShortcuts
        self.pressDrag = pressDrag
        self.highlightOnTouch = highlightOnTouch
        self.pendingAnnouncement = pendingAnnouncement
        self.onAction = onAction
        self.onActionError = onActionError
        self.onCheckedChange = onCheckedChange
        self.onValueChange = onValueChange
    }
    func next(_ offset: Int, current: Int?, indices: [Int]) -> Int? {
        guard !indices.isEmpty else { return nil }
        guard let current, let i = indices.firstIndex(of: current) else {
            return offset > 0 ? indices.first : indices.last
        }
        let next = i + offset
        if indices.indices.contains(next) { return indices[next] }
        if !loop { return current }
        return offset > 0 ? indices.first : indices.last
    }
}

/// While the pointer crosses another row on its way to a submenu, keep
/// the current choice as long as it moves toward the child's near edge.
struct MenuCorridor: Equatable {
    var start: CGPoint
    private var last: CGPoint
    init(from point: CGPoint) {
        start = point
        last = point
    }
    mutating func contains(_ point: CGPoint, toward panel: CGRect) -> Bool {
        guard !panel.isEmpty, !panel.isNull else { return false }
        let edge = panel.minX >= start.x ? panel.minX : panel.maxX
        let span = edge - start.x
        guard abs(span) > 0.001 else { return false }
        let progress = (point.x - start.x) / span
        let closer = abs(edge - point.x) <= abs(edge - last.x) + 1
        last = point
        guard closer, (0...1).contains(progress) else { return false }
        let top = mix(start.y, panel.minY - 8, progress)
        let bottom = mix(start.y, panel.maxY + 8, progress)
        return point.y >= top && point.y <= bottom
    }
}

private enum MenuOptionsKey: EnvironmentKey {
    static var defaultValue: GlassMenuOptions { .init() }
}
public extension EnvironmentValues {
    var glassMenuOptions: GlassMenuOptions {
        get { self[MenuOptionsKey.self] }
        set { self[MenuOptionsKey.self] = newValue }
    }
}
public extension View {
    func glassMenuOptions(_ options: GlassMenuOptions) -> some View { environment(\.glassMenuOptions, options) }
}

public struct GlassMenuCommand {
    let title: String
    let value: String?
    let icon: String?
    let shortcut: String?
    let destructive: Bool
    let disabled: Bool
    let closeOnSelect: Bool
    let perform: @MainActor () async throws -> Void
}

public extension GlassMenuItem {
    /// While pending the row is unavailable. Throwing keeps the menu open.
    static func asyncAction(
        _ title: String, systemImage: String? = nil, shortcut: String? = nil, destructive: Bool = false,
        disabled: Bool = false, closeOnSelect: Bool = true, value: String? = nil,
        perform: @escaping @MainActor () async throws -> Void
    ) -> Self {
        .command(
            .init(
                title: title, value: value, icon: systemImage, shortcut: shortcut, destructive: destructive,
                disabled: disabled, closeOnSelect: closeOnSelect, perform: perform))
    }
}

extension GlassMenuItem {
    var actionValue: String? {
        switch self {
        case .action(let label, _, _, _, _, _, let value, _): value ?? label
        case .command(let command): command.value ?? command.title
        case .custom(let title, _, _, _, _, _): title
        default: nil
        }
    }
    var shortcut: String? {
        switch self {
        case .action(_, _, let key, _, _, _, _, _), .checkbox(_, _, let key, _, _, _): key
        case .command(let cmd): cmd.shortcut
        default: nil
        }
    }
    var shortcutTargets: [GlassMenuItem] {
        if case .group(_, let children) = self { return children.flatMap(\.shortcutTargets) }
        guard selectable else { return [] }
        if case .submenu(_, _, _, _, let children) = self { return children.flatMap(\.shortcutTargets) }
        return shortcut != nil ? [self] : []
    }
    var closeOnSelect: Bool {
        switch self {
        case .action(_, _, _, _, _, let close, _, _), .custom(_, _, _, _, let close, _),
            .checkbox(_, _, _, _, let close, _), .radio(_, _, _, _, let close, _):
            close
        case .command(let cmd): cmd.closeOnSelect
        default: false
        }
    }
    var key: String { actionValue ?? name }
}

/// In-flight actions are shared by a trigger's keyboard shortcuts, its visible
/// rows and nested menus. Finishing an old action must not close a newer menu.
@MainActor @Observable final class GlassMenuActivity {
    private(set) var pending = Set<String>()
    private(set) var errors = [String: String]()
    @ObservationIgnored private var session = UUID()
    @ObservationIgnored private var work = [String: Task<Void, Never>]()
    func transitioned() { session = UUID() }
    func cancel() {
        transitioned()
        for task in work.values { task.cancel() }
        work.removeAll()
        pending.removeAll()
        errors.removeAll()
    }
    func run(_ item: GlassMenuItem, options: GlassMenuOptions, close: @escaping () -> Void) {
        let key = item.key
        guard item.selectable, !pending.contains(key), !item.isSubmenu else { return }
        errors[key] = nil
        item.activate()
        switch item {
        case .checkbox(let title, let flag, _, _, _, let id): options.onCheckedChange(id ?? title, flag.wrappedValue)
        case .radio(let title, let value, _, _, _, let group): options.onValueChange(group ?? title, value)
        default: break
        }
        let execution: (@MainActor () async throws -> Void)?
        if case let .command(c) = item { execution = c.perform } else { execution = nil }
        guard let value = item.actionValue, execution != nil || options.onAction != nil else {
            if item.closeOnSelect { close() }
            return
        }
        let stamp = session
        pending.insert(key)
        work[key] = Task { [weak self] in
            let voice = Task { @MainActor in
                guard !options.pendingAnnouncement.isEmpty else { return }
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                if !Task.isCancelled { AccessibilityNotification.Announcement(options.pendingAnnouncement).post() }
            }
            defer { voice.cancel() }
            do {
                try Task.checkCancellation()
                try await execution?()
                try Task.checkCancellation()
                try await options.onAction?(value)
                guard let self, !Task.isCancelled else { return }
                self.work[key] = nil
                self.pending.remove(key)
                if item.closeOnSelect, stamp == self.session { close() }
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.work[key] = nil
                self.pending.remove(key)
                self.errors[key] = error.localizedDescription
                options.onActionError(value, error)
            }
        }
    }
}

/// Accept common cross-platform spellings as well as the Apple symbols.
struct MenuKey {
    var key: KeyEquivalent
    var modifiers: EventModifiers
    var legend: String
    init?(_ raw: String?) {
        guard var text = raw?.lowercased(), !text.isEmpty else { return nil }
        for (glyph, name) in [("⌘", "cmd+"), ("⇧", "shift+"), ("⌥", "option+"), ("⌃", "control+")] {
            text = text.replacingOccurrences(of: glyph, with: name)
        }
        var tokens = text.split(separator: "+").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let name = tokens.popLast() else { return nil }
        var flags: EventModifiers = []
        for modifier in tokens {
            switch modifier {
            case "mod", "command", "cmd", "meta": flags.insert(.command)
            case "ctrl", "control": flags.insert(.control)
            case "option", "alt", "opt": flags.insert(.option)
            case "shift": flags.insert(.shift)
            default: return nil
            }
        }
        let display: String
        switch name {
        case "enter", "return", "↩":
            key = .return
            display = "↩"
        case "tab", "⇥":
            key = .tab
            display = "⇥"
        case "delete", "backspace", "⌫":
            key = .delete
            display = "⌫"
        case "left", "arrowleft", "←":
            key = .leftArrow
            display = "←"
        case "right", "arrowright", "→":
            key = .rightArrow
            display = "→"
        case "up", "arrowup", "↑":
            key = .upArrow
            display = "↑"
        case "down", "arrowdown", "↓":
            key = .downArrow
            display = "↓"
        case "space":
            key = .space
            display = "Space"
        default:
            guard name.count == 1, let c = name.first else { return nil }
            key = KeyEquivalent(c)
            display = name.uppercased()
        }
        self.modifiers = flags
        let glyphs: [(EventModifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        legend = glyphs.filter { flags.contains($0.0) }.map { $0.1 }.joined() + display
    }
}

struct MenuShortcut: ViewModifier {
    let hint: String?
    @ViewBuilder func body(content: Content) -> some View {
        if let key = MenuKey(hint) { content.keyboardShortcut(key.key, modifiers: key.modifiers) } else { content }
    }
}

struct GlassMenuShortcuts: ViewModifier {
    let items: [GlassMenuItem]
    let activity: GlassMenuActivity
    let open: Binding<Bool>
    @Environment(\.glassMenuOptions) private var options
    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    if options.itemShortcuts && !open.wrappedValue {
                        let commands = items.flatMap(\.shortcutTargets)
                        ForEach(Array(commands.enumerated()), id: \.offset) { _, item in
                            if let key = MenuKey(item.shortcut) {
                                Button {
                                    activity.run(item, options: options) {}
                                } label: {
                                    Color.clear.frame(width: 1, height: 1)
                                }.buttonStyle(.plain).accessibilityHidden(true)
                                    .keyboardShortcut(key.key, modifiers: key.modifiers)
                                    .disabled(activity.pending.contains(item.key))
                            }
                        }
                    }
                }.frame(width: 0, height: 0).clipped().opacity(0).accessibilityHidden(true).allowsHitTesting(false)
            }
            .onChange(of: open.wrappedValue) { _, _ in activity.transitioned() }
            .onDisappear { activity.cancel() }
    }
}
