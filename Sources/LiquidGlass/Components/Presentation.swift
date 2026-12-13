import SwiftUI

/// Supply a single binding to any of the popup-based controls. A payload lets
/// several native triggers share one menu, including context-specific actions.
@MainActor @Observable public final class GlassPopupController<Payload> {
    public var isPresented: Bool
    public var payload: Payload?
    public var binding: Binding<Bool> { Binding(get: { self.isPresented }, set: { self.isPresented = $0 }) }
    public init(isPresented: Bool = false, payload: Payload? = nil) {
        self.isPresented = isPresented
        self.payload = payload
    }
    public func present(_ payload: Payload? = nil) {
        self.payload = payload
        isPresented = true
    }
    public func close() { isPresented = false }
}
@MainActor public func createMenuController() -> GlassPopupController<Void> { .init() }
@MainActor public func createPopoverController() -> GlassPopupController<Void> { .init() }

public enum GlassDismissReason: Sendable { case outsidePress, escape }
public enum GlassPresentationStyle: Sendable {
    case glass, sheet
    /// Use a native sheet in compact horizontal layouts and glass elsewhere.
    case automatic

    func usesSheet(compact: Bool) -> Bool { self == .sheet || (self == .automatic && compact) }
}

extension EnvironmentValues {
    var prefersGlassSheet: Bool {
        #if os(iOS)
        glassPresentationOptions.style.usesSheet(compact: horizontalSizeClass == .compact)
        #else
        glassPresentationOptions.style.usesSheet(compact: false)
        #endif
    }
}

/// Set on a popup, menu, popover or dialog. Durations in Swift are seconds.
/// Alert dialogs always require an explicit response to an outside press.
public struct GlassPresentationOptions {
    public var style: GlassPresentationStyle
    public var dismissible: Bool
    public var closeOnOutsidePress: Bool
    public var closeOnEscape: Bool
    public var modal: Bool?
    public var initialFocus: Bool
    /// Wait for the content to become visible before requesting keyboard focus.
    /// Useful when the first focus request would interrupt a touch transition.
    public var focusAfterReveal: Bool
    public var restoreFocus: Bool
    /// Keep native content state between presentations of a glass pane.
    public var keepMounted: Bool
    public var openOnHover: Bool
    public var delay: TimeInterval
    public var closeDelay: TimeInterval
    public var collisionPadding: Double
    /// Rectangles in global SwiftUI coordinates which should stay interactive.
    public var persistentElements: [CGRect]
    public var onDismissAttempt: (GlassDismissReason) -> Void
    public var onOpenChangeComplete: (Bool) -> Void
    public init(
        style: GlassPresentationStyle = .glass, dismissible: Bool = true,
        closeOnOutsidePress: Bool = true, closeOnEscape: Bool = true, modal: Bool? = nil,
        initialFocus: Bool = true, focusAfterReveal: Bool = false, restoreFocus: Bool = true, keepMounted: Bool = false,
        openOnHover: Bool = false,
        delay: TimeInterval = 0.3, closeDelay: TimeInterval = 0.15, collisionPadding: Double = 8,
        persistentElements: [CGRect] = [], onDismissAttempt: @escaping (GlassDismissReason) -> Void = { _ in },
        onOpenChangeComplete: @escaping (Bool) -> Void = { _ in }
    ) {
        self.style = style
        self.dismissible = dismissible
        self.closeOnOutsidePress = closeOnOutsidePress
        self.closeOnEscape = closeOnEscape
        self.modal = modal
        self.initialFocus = initialFocus
        self.focusAfterReveal = focusAfterReveal
        self.restoreFocus = restoreFocus
        self.keepMounted = keepMounted
        self.openOnHover = openOnHover
        self.delay = delay
        self.closeDelay = closeDelay
        self.collisionPadding = collisionPadding
        self.persistentElements = persistentElements
        self.onDismissAttempt = onDismissAttempt
        self.onOpenChangeComplete = onOpenChangeComplete
    }

    func requestsFocus(active: Bool, revealed: Bool) -> Bool {
        active && initialFocus && (!focusAfterReveal || revealed)
    }

    /// Rows in a sheet must observe the same Escape and focus policies.
    /// A nested popup is a new presentation and should not replay the
    /// enclosing sheet's completion callback or automatically open a sheet.
    var insideSheet: Self {
        var nested = self
        nested.style = .glass
        nested.onOpenChangeComplete = { _ in }
        nested.openOnHover = false
        return nested
    }
    func allows(_ reason: GlassDismissReason, alert: Bool = false) -> Bool {
        switch reason {
        case .outsidePress: dismissible && closeOnOutsidePress && !alert
        case .escape: dismissible && closeOnEscape
        }
    }
    func attempt(_ reason: GlassDismissReason, alert: Bool = false, close: () -> Void) {
        if allows(reason, alert: alert) { close() } else { onDismissAttempt(reason) }
    }
}
private enum PresentationOptionsKey: EnvironmentKey {
    static var defaultValue: GlassPresentationOptions { .init() }
}
public extension EnvironmentValues {
    var glassPresentationOptions: GlassPresentationOptions {
        get { self[PresentationOptionsKey.self] }
        set { self[PresentationOptionsKey.self] = newValue }
    }
}
public extension View {
    func glassPresentationOptions(_ options: GlassPresentationOptions) -> some View {
        environment(\.glassPresentationOptions, options)
    }
}

struct DismissRegion: Shape {
    let excluded: [CGRect]
    func path(in rect: CGRect) -> Path {
        excluded.reduce(Path(rect)) { path, region in
            guard !region.isNull, !region.isInfinite, region.intersects(rect) else { return path }
            return path.subtracting(Path(region))
        }
    }
}

struct GlassOutsideLayer: View {
    let opacity: Double
    let options: GlassPresentationOptions
    let action: () -> Void
    var body: some View {
        GeometryReader { g in
            let origin = g.frame(in: .global).origin
            let regions = options.persistentElements.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
            Color.black.opacity(max(0.0001, opacity))
                .contentShape(DismissRegion(excluded: regions))
                // The reference starts its return spring on contact, including
                // when the user holds the pointer before releasing it.
                .onLongPressGesture(
                    minimumDuration: 0, maximumDistance: .infinity,
                    pressing: { down in if down { action() } }, perform: {}
                )
                .accessibilityHidden(true)
        }
    }
}

/// Holding the state outside the tasks makes close a reversible operation.
/// A press while the pointer is still inside must not immediately reopen it.
struct PopupHoverState: Equatable {
    var anchor = false
    var panel = false
    var opened = false
    var waitForExit = false
    var over: Bool { anchor || panel }
    func request(isPresented: Bool, enabled: Bool) -> Bool? {
        guard enabled else { return nil }
        if over && !isPresented && !waitForExit { return true }
        if !over && opened && isPresented { return false }
        return nil
    }
    mutating func didClose() {
        opened = false
        waitForExit = anchor
        panel = false
    }
    mutating func active(_ value: Bool) {
        anchor = value
        if !value { waitForExit = false }
    }
}

/// Native sheet adaptation for a presentation chosen by the host. The same
/// bindings, controls, dismiss actions and typography work inside the sheet.
private enum InSheet: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var glassInSheet: Bool {
        get { self[InSheet.self] }
        set { self[InSheet.self] = newValue }
    }
}
/// A presentation that deliberately leaves focus at the trigger still needs a
/// scoped cancel action. SwiftUI resolves these shortcuts in the owning window.
/// When the pane takes focus, its normal key handlers take precedence instead.
struct GlassCancelShortcut: View {
    let enabled: Bool
    let options: GlassPresentationOptions
    let dismiss: () -> Void
    var body: some View {
        if enabled {
            ZStack {
                Button(action: dismiss) { Color.clear.frame(width: 1, height: 1) }
                    .keyboardShortcut(.cancelAction)
                #if os(macOS)
                Button(action: dismiss) { Color.clear.frame(width: 1, height: 1) }
                    .keyboardShortcut(".", modifiers: .command)
                #endif
            }
            .buttonStyle(.plain)
            // AppKit caches the action for an existing shortcut. Replace it
            // if the host changes its dismissal policy while it is visible.
            .id(options.allows(.escape))
            .frame(width: 0, height: 0).clipped().opacity(0)
            .accessibilityHidden(true).allowsHitTesting(false)
        }
    }
}

struct GlassSheet<Content: View>: View {
    @State private var sheetHeight = 248.0
    let options: GlassPresentationOptions
    let alert: Bool
    let close: () -> Void
    let content: Content
    var escape: (() -> Void)? = nil
    var pending = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content }
            .glassFont(size: 15).padding(20)
            .frame(minWidth: 240, maxWidth: .infinity)
            .environment(\.glassInSheet, true)
            #if os(iOS)
        .padding(.top, 10)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            GeometryReader { g in
                Color.clear.onChange(of: g.size.height, initial: true) { _, height in
                    if height > 0 { sheetHeight = max(128, height.rounded(.up)) }
                }
            }
        }
        .presentationDetents([.height(sheetHeight)])
        .presentationDragIndicator(.visible)
        .presentationBackground(.regularMaterial)
        .presentationCornerRadius(28)
            #endif
            .glassPresentationHost()
            .glassPresentationOptions(options.insideSheet)
            .environment(\.dismissGlass, close)
            .background {
                GlassCancelShortcut(enabled: !options.initialFocus, options: options) {
                    options.attempt(.escape, alert: alert, close: escape ?? close)
                }
            }
            .onKeyPress(.escape) {
                options.attempt(.escape, alert: alert, close: escape ?? close)
                return .handled
            }
            .accessibilityAction(.escape) { options.attempt(.escape, alert: alert, close: escape ?? close) }
            .interactiveDismissDisabled(pending || !options.allows(.outsidePress, alert: alert))
            .onAppear { options.onOpenChangeComplete(true) }
    }
}
