import SwiftUI

/// The popover's standard anchor. The binding is shared with GlassPopover.
/// Pass any native label, or use the title and optional leading icon.
@MainActor public struct GlassPopoverTrigger<Label: View>: View {
    @Binding var isPresented: Bool
    let label: Label
    public init(isPresented: Binding<Bool>, @ViewBuilder label: () -> Label) {
        self._isPresented = isPresented
        self.label = label()
    }
    public var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            label.glassFont(size: 15, weight: .medium).padding(.horizontal, 21).frame(height: 48)
        }.buttonStyle(GlassButtonStyle(size: .lg, padding: false))
    }
}
public extension GlassPopoverTrigger where Label == AnyView {
    init(_ title: String, systemImage: String? = nil, isPresented: Binding<Bool>) {
        self.init(isPresented: isPresented) {
            AnyView(
                HStack(spacing: 8) {
                    if let systemImage { GlassIcon(systemImage, size: 16, strokeWidth: 1.5) }
                    GlassPopupText(popover: title)
                })
        }
    }
}

/// A heading with the inset used on the original popover's 16-point panel.
public struct GlassPopoverTitle: View {
    private let title: String
    public init(_ title: String) { self.title = title }
    public var body: some View {
        GlassText(title, size: 16, weight: .semibold, lineHeight: 24, alignment: .leading, tracking: -0.4)
            .frame(minHeight: 24).padding(.horizontal, 4).accessibilityAddTraits(.isHeader)
    }
}

public struct GlassPopoverDescription: View {
    private let message: String
    @Environment(\.glassPopupContentWidth) private var width
    public init(_ message: String) { self.message = message }
    public var body: some View {
        GlassText(message, size: 14, lineHeight: 22.75, maxWidth: width.map { max(1, $0 - 8) }, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, -8).padding(.horizontal, 4).opacity(0.7)
    }
}

public enum GlassPopoverVariant: Sendable { case quiet, solid }

@MainActor public struct GlassPopoverButtonStyle: ButtonStyle {
    public var variant: GlassPopoverVariant
    public var alignment: Alignment
    public var horizontalPadding: Double
    public init(_ variant: GlassPopoverVariant = .quiet, alignment: Alignment = .center, horizontalPadding: Double = 20)
    {
        self.variant = variant
        self.alignment = alignment
        self.horizontalPadding = horizontalPadding
    }
    public func makeBody(configuration: Configuration) -> some View {
        Face(style: self, pressed: configuration.isPressed, label: configuration.label)
    }
    private struct Face<Label: View>: View {
        var style: GlassPopoverButtonStyle
        var pressed: Bool
        var label: Label
        @State private var hover = false
        @Environment(\.glassReducedMotion) private var still
        @Environment(\.colorScheme) private var scheme
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            let solid = style.variant == .solid, dark = scheme == .dark
            let carbon = Color(glassHex: 0x171717)
            let ink = dark ? Color.white : carbon
            let high = dark ? Color(glassHex: 0xe5e5e5) : Color(glassHex: 0x262626)
            label.glassFont(size: 14, weight: .semibold).lineLimit(1)
                .foregroundStyle(solid ? (dark ? carbon : .white) : ink)
                .padding(.horizontal, style.horizontalPadding)
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40, alignment: style.alignment)
                .background(solid ? (hover ? high : ink) : ink.opacity(hover ? 0.15 : 0.10), in: Capsule())
                .contentShape(Capsule()).opacity(enabled ? 1 : 0.4)
                .scaleEffect(pressed && !still ? 0.97 : 1)
                .onHover { hover = $0 }
                .glassPointerChanges(.hover) { hover = $0.location != nil }
                .animation(still ? nil : .easeInOut(duration: 0.15), value: hover)
                .animation(still ? nil : .easeInOut(duration: 0.15), value: pressed)
        }
    }
}

/// Run the action and dismiss the nearest glass popover. A custom label can
/// contain any native image, text or other noninteractive SwiftUI content.
@MainActor public struct GlassPopoverClose<Label: View>: View {
    private let style: GlassPopoverButtonStyle
    private let action: () -> Void
    private let label: Label
    @Environment(\.dismissGlass) private var dismiss
    public init(
        variant: GlassPopoverVariant = .quiet, alignment: Alignment = .center, horizontalPadding: Double = 20,
        action: @escaping () -> Void = {}, @ViewBuilder label: () -> Label
    ) {
        self.style = GlassPopoverButtonStyle(variant, alignment: alignment, horizontalPadding: horizontalPadding)
        self.action = action
        self.label = label()
    }
    public var body: some View {
        Button {
            action()
            dismiss()
        } label: {
            label
        }.buttonStyle(style)
    }
}
public extension GlassPopoverClose where Label == Text {
    init(_ title: String, variant: GlassPopoverVariant = .quiet, action: @escaping () -> Void = {}) {
        self.init(variant: variant, action: action) { Text(title) }
    }
}
