import SwiftUI

#if os(macOS)
import AppKit

/// Use the native hosting view directly in an AppKit hierarchy.
public typealias GlassHostingView<Content: View> = NSHostingView<Content>
#elseif os(iOS)
import UIKit

/// An embeddable UIView for an individual control or a complete GlassScene.
/// Adopts the nearest view controller when added, including when an ancestor
/// first moves into a window. Removing the view ends containment.
@MainActor public final class GlassHostingView<Content: View>: UIView {
    private let host: UIHostingController<Content>

    public var rootView: Content {
        get { host.rootView }
        set {
            host.rootView = newValue
            invalidateIntrinsicContentSize()
        }
    }
    public init(rootView: Content) {
        host = UIHostingController(rootView: rootView)
        super.init(frame: .zero)
        isOpaque = false
        host.view.backgroundColor = .clear
        host.view.isOpaque = false
        host.safeAreaRegions = []
        host.sizingOptions = [.intrinsicContentSize]
        host.view.translatesAutoresizingMaskIntoConstraints = false
    }
    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("Create with init(rootView:)") }

    public override var intrinsicContentSize: CGSize { host.view.intrinsicContentSize }
    public override func sizeThatFits(_ size: CGSize) -> CGSize { host.sizeThatFits(in: size) }
    public override func didMoveToSuperview() {
        super.didMoveToSuperview()
        synchronizeContainer()
    }
    public override func didMoveToWindow() {
        super.didMoveToWindow()
        synchronizeContainer()
    }
    public override func layoutSubviews() {
        super.layoutSubviews()
        if host.view.intrinsicContentSize != lastSize {
            lastSize = host.view.intrinsicContentSize
            invalidateIntrinsicContentSize()
        }
    }
    private var lastSize = CGSize.zero
    private var container: UIViewController? {
        var responder: UIResponder? = superview
        while let current = responder {
            if let controller = current as? UIViewController { return controller }
            responder = current.next
        }
        return nil
    }
    fileprivate func synchronizeContainer() {
        let parent = container
        guard host.parent !== parent || (superview != nil) != (host.view.superview === self) else { return }
        let moving = host.parent != nil
        if moving { host.willMove(toParent: nil) }
        host.view.removeFromSuperview()
        if moving { host.removeFromParent() }
        guard superview != nil else { return }
        parent?.addChild(host)
        addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: trailingAnchor),
            host.view.topAnchor.constraint(equalTo: topAnchor),
            host.view.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        if let parent { host.didMove(toParent: parent) }
        invalidateIntrinsicContentSize()
    }
}
#endif

#if os(macOS)
public typealias GlassControlBase = NSControl
#elseif os(iOS)
public typealias GlassControlBase = UIControl
#endif

/// A SwiftUI glass control with the ordinary AppKit or UIKit target-action
/// interface. The wrapped control continues to receive native input and
/// to own its accessibility, keyboard, hover and spring behavior.
@MainActor public final class GlassNativeControl<Value>: GlassControlBase {
    private let model: NativeControlState<Value>
    private let hosted: GlassHostingView<NativeControlBody<Value>>
    private let actionOnly: Bool
    private var measured = CGSize.zero

    /// Changing this property updates the display without emitting an event.
    public var value: Value {
        get { model.value }
        set { model.value = newValue }
    }
    public var tuning: GlassTuning {
        get { model.tuning }
        set { model.tuning = newValue }
    }
    public var tempo: GlassTempo {
        get { model.tempo }
        set { model.tempo = newValue }
    }
    public override var isEnabled: Bool {
        didSet { model.enabled = isEnabled }
    }

    /// On iOS, editing through this binding sends .valueChanged.
    public convenience init<Content: View>(
        value: Value, @ViewBuilder content: @escaping @MainActor (Binding<Value>) -> Content
    ) {
        self.init(value: value, actionOnly: false, content: content)
    }

    /// Use this initializer for a single button. Activating the button sends
    /// .primaryActionTriggered on iOS or the control's action on macOS.
    public convenience init<Content: View>(
        @ViewBuilder button: @escaping @MainActor (@escaping () -> Void) -> Content
    ) where Value == Void {
        self.init(value: (), actionOnly: true) { binding in
            button { binding.wrappedValue = () }
        }
    }

    private init<Content: View>(
        value: Value, actionOnly: Bool, @ViewBuilder content: @escaping @MainActor (Binding<Value>) -> Content
    ) {
        let state = NativeControlState(value)
        self.model = state
        self.actionOnly = actionOnly
        hosted = GlassHostingView(rootView: NativeControlBody(model: state, build: { AnyView(content($0)) }))
        super.init(frame: .zero)
        state.changed = { [weak self] in self?.dispatchAction() }
        #if os(macOS)
        setAccessibilityElement(false)
        #else
        isAccessibilityElement = false
        isOpaque = false
        #endif
        hosted.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hosted)
        NSLayoutConstraint.activate([
            hosted.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosted.trailingAnchor.constraint(equalTo: trailingAnchor),
            hosted.topAnchor.constraint(equalTo: topAnchor),
            hosted.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("Create with a SwiftUI control builder") }

    private func dispatchAction() {
        guard isEnabled else { return }
        #if os(macOS)
        _ = sendAction(action, to: target)
        #else
        sendActions(for: actionOnly ? .primaryActionTriggered : .valueChanged)
        #endif
    }

    public override var intrinsicContentSize: CGSize { hosted.intrinsicContentSize }

    private func updateSize() {
        let size = hosted.intrinsicContentSize
        if measured != size {
            measured = size
            invalidateIntrinsicContentSize()
        }
    }

    #if os(macOS)
    public override func layout() {
        super.layout()
        updateSize()
    }
    public override func performClick(_ sender: Any?) {
        if actionOnly { dispatchAction() } else { super.performClick(sender) }
    }
    #else
    public override func didMoveToSuperview() {
        super.didMoveToSuperview()
        hosted.synchronizeContainer()
    }
    public override func layoutSubviews() {
        super.layoutSubviews()
        updateSize()
    }
    public override func sizeThatFits(_ size: CGSize) -> CGSize { hosted.sizeThatFits(size) }
    #endif
}

@MainActor private final class NativeControlState<Value>: ObservableObject {
    @Published var value: Value
    @Published var enabled = true
    @Published var tuning = GlassTuning()
    @Published var tempo = glassTempo()
    var changed: (() -> Void)?

    init(_ initial: Value) { self.value = initial }
    var binding: Binding<Value> {
        Binding(
            get: { self.value },
            set: { new in
                guard self.enabled else { return }
                self.value = new
                self.changed?()
            })
    }
}

@MainActor private struct NativeControlBody<Value>: View {
    @ObservedObject var model: NativeControlState<Value>
    let build: (Binding<Value>) -> AnyView

    var body: some View {
        build(model.binding)
            .glassTuning(model.tuning)
            .glassTempo(model.tempo)
            .disabled(!model.enabled)
    }
}
