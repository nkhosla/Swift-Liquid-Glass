import SwiftUI

extension View {
    @ViewBuilder func glassScrollWheel(enabled: Bool = true, _ action: @escaping (CGSize) -> Bool) -> some View {
        #if os(macOS)
        self.background { if enabled { WheelObserver(action: action) } }
        #else
        self
        #endif
    }
}
#if os(macOS)
/// Local to the hosting app. Leave clicks, taps and key events with SwiftUI.
private struct WheelObserver: NSViewRepresentable {
    let action: (CGSize) -> Bool
    final class WheelView: NSView {
        var handle: ((CGSize) -> Bool)?
        var monitor: Any?
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] e in
                guard let self, let w = self.window, e.window === w, !self.isHiddenOrHasHiddenAncestor,
                    self.visibleRect.contains(self.convert(e.locationInWindow, from: nil))
                else { return e }
                let factor = e.hasPreciseScrollingDeltas ? -1.0 : -16.0
                let delta = CGSize(width: e.scrollingDeltaX * factor, height: e.scrollingDeltaY * factor)
                return self.handle?(delta) == true ? nil : e
            }
        }
        func stop() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
    func makeNSView(context: Context) -> WheelView { WheelView() }
    func updateNSView(_ view: WheelView, context: Context) { view.handle = action }
    static func dismantleNSView(_ view: WheelView, coordinator: ()) {
        view.stop()
        view.handle = nil
    }
}
#endif
