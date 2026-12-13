import SwiftUI

/// The stock toast face, reusable inside a custom region.
@MainActor public struct GlassToast: View {
    let item: GlassToastData
    let given: GlassToastCenter?
    private var center: GlassToastCenter { given ?? toast }
    public init(_ data: GlassToastData, toaster: GlassToastCenter? = nil) {
        self.item = data
        self.given = toaster
    }
    public var body: some View {
        HStack(spacing: 12) {
            if let icon = item.icon {
                icon
            } else if item.type != .default {
                ToastIcon(type: item.type).id(item.type).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                GlassToastTitle()
                GlassToastDescription()
            }.padding(.vertical, 2).frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            GlassToastActionButton(secondary: true)
            GlassToastActionButton()
        }
        .glassFont(size: 14)
        .environment(\.glassToastItem, item)
        .environment(\.glassToastCenter, center)
    }
}

private enum ToastContentKey: EnvironmentKey { static var defaultValue: GlassToastData? { nil } }
private enum ToastCenterKey: EnvironmentKey { static var defaultValue: GlassToastCenter? { nil } }
public extension EnvironmentValues {
    /// The current toast and its owner, also available to custom toast views.
    internal(set) var glassToastItem: GlassToastData? {
        get { self[ToastContentKey.self] }
        set { self[ToastContentKey.self] = newValue }
    }
    internal(set) var glassToastCenter: GlassToastCenter? {
        get { self[ToastCenterKey.self] }
        set { self[ToastCenterKey.self] = newValue }
    }
}
public struct GlassToastTitle: View {
    private let title: String?
    @Environment(\.glassToastItem) private var item
    public init(_ title: String? = nil) { self.title = title }
    public var body: some View {
        if let text = title ?? item?.title, !text.isEmpty {
            GlassText(text, size: 14, weight: .semibold, lineHeight: 19.25, alignment: .leading)
        }
    }
}
public struct GlassToastDescription: View {
    private let detail: String?
    @Environment(\.glassToastItem) private var item
    public init(_ description: String? = nil) { self.detail = description }
    public var body: some View {
        if let text = detail ?? item?.description, !text.isEmpty {
            GlassText(text, size: 14, lineHeight: 19.25, alignment: .leading).opacity(0.7)
        }
    }
}

/// Executes the current item's command and preserves pending, veto and
/// replacement semantics even when used in a completely custom layout.
@MainActor public struct GlassToastActionButton: View {
    let explicit: GlassToastAction?
    let secondary: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.glassToastItem) private var item
    @Environment(\.glassToastCenter) private var center
    public init(_ command: GlassToastAction? = nil, secondary: Bool = false) {
        self.explicit = command
        self.secondary = secondary
    }
    public var body: some View {
        if let center, let item, let command = explicit ?? (secondary ? item.cancel : item.action) {
            let pending = center.pending.contains(item.id)
            Button {
                if let url = command.href { openURL(url) }
                center.perform(command, for: item.id, cancel: secondary)
            } label: {
                GlassText(command.label, size: 13, weight: .semibold, lineHeight: 19.5).lineLimit(1).fixedSize()
                    .padding(.horizontal, secondary ? 10 : 14).frame(height: 32)
                    .background(.primary.opacity(secondary ? 0 : 0.1), in: Capsule())
                    .contentShape(Capsule())
                    .opacity(pending ? 0.6 : secondary ? 0.7 : 1)
            }.buttonStyle(.plain).disabled(pending).padding(.horizontal, secondary ? -6 : 0)
                .accessibilityAddTraits(command.href == nil ? .isButton : .isLink)
        }
    }
}

@MainActor public struct GlassToastClose<Label: View>: View {
    @Environment(\.glassToastItem) private var item
    @Environment(\.glassToastCenter) private var center
    @Environment(\.dismissGlass) private var dismiss
    let label: Label
    let action: (@MainActor () async throws -> Void)?
    public init(action: (@MainActor () async throws -> Void)? = nil, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }
    public var body: some View {
        Button {
            if let action, let item, let center {
                center.perform(.init("", perform: action), for: item.id, cancel: true)
            } else {
                dismiss()
            }
        } label: {
            label
        }
        .buttonStyle(.plain)
        .disabled(item?.dismissible == false || (item.map { center?.pending.contains($0.id) == true } ?? false))
    }
}
public extension GlassToastClose where Label == Text {
    init(_ title: String = "Close", action: (@MainActor () async throws -> Void)? = nil) {
        self.init(action: action) { Text(title) }
    }
}

private struct ToastIcon: View {
    let type: GlassToastType
    private var outline: Path {
        Path { p in
            if type == .warning {
                p.move(to: .init(x: 12, y: 4.5))
                p.addLine(to: .init(x: 20.5, y: 19))
                p.addLine(to: .init(x: 3.5, y: 19))
                p.closeSubpath()
            } else {
                p.addEllipse(in: .init(x: 3, y: 3, width: 18, height: 18))
            }
        }.applying(.init(scaleX: 5 / 6, y: 5 / 6))
    }
    private var mark: Path {
        Path { p in
            func line(_ x: Double, _ y: Double, _ end: Double, _ bottom: Double) {
                p.move(to: .init(x: x, y: y))
                p.addLine(to: .init(x: end, y: bottom))
            }
            switch type {
            case .success: break
            case .info:
                line(12, 11, 12, 16.5)
                line(12, 7.75, 12, 7.76)
            case .warning:
                line(12, 10.5, 12, 14.25)
                line(12, 16.9, 12, 16.91)
            case .error:
                line(9, 9, 15, 15)
                line(15, 9, 9, 15)
            case .loading:
                p.addArc(
                    center: .init(x: 12, y: 12), radius: 9, startAngle: .zero, endAngle: .degrees(-90), clockwise: true)
            case .default: break
            }
        }.applying(.init(scaleX: 5 / 6, y: 5 / 6))
    }
    var body: some View {
        let stroke = StrokeStyle(lineWidth: 5 / 3, lineCap: .round, lineJoin: .round)
        let icon = ZStack {
            outline.stroke(style: stroke).opacity(type == .loading ? 0.2 : 0.35)
            if type == .success { GlassCheck(kind: .toast) } else { mark.stroke(style: stroke) }
        }.frame(width: 20, height: 20)
        if type == .loading { icon.modifier(GlassSpin()) } else { icon }
    }
}
public extension View {
    @MainActor func glassToaster(
        _ toaster: GlassToastCenter? = nil, gather: Bool = true, side: GlassToastSide = .top,
        align: GlassToastAlign = .end
    ) -> some View {
        overlay { GlassToaster(toaster: toaster, gather: gather, side: side, align: align) }
    }
}
