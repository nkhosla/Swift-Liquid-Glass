import SwiftUI

/// A caller-driven page distortion. Keep the handle for the gesture or async
/// operation that owns it. Ending an older handle cannot affect a later one.
@MainActor public final class GlassPageLean: Identifiable {
    public let id: UUID
    private weak var controller: GlassSweepController?
    init(id: UUID, controller: GlassSweepController) {
        self.id = id
        self.controller = controller
    }

    public var isActive: Bool { controller?.isActiveLean(id) == true }
    public var isFrozen: Bool { isActive && controller?.turn?.frozen == true }

    /// Use this layer when leanPage was called with automaticOverlay: false.
    /// Match the capture host's size and position. SwiftUI controls its order
    /// relative to overlays, toolbars and any transition above the content.
    public var canvas: some View { GlassLeanCanvas(id: id, controller: controller) }

    /// One is a full gather. Two is the strongest pull. Haze defaults to the pull amount.
    public func lean(_ amount: Double, haze: Double? = nil) {
        guard amount.isFinite, (haze ?? amount).isFinite else { return }
        controller?.adjustLean(id) { sample in
            sample.gather = clamp(amount, 0, 2)
            sample.haze = clamp(haze ?? amount)
        }
    }

    /// Set the position of the crest as a fraction of reach and its strength in 0...2.
    public func ripple(_ along: Double, strength: Double) {
        guard along.isFinite, strength.isFinite else { return }
        controller?.adjustLean(id) { sample in
            sample.front = clamp(along)
            sample.ring = clamp(strength, 0, 2)
        }
    }

    /// Refresh the texture now, for example after an image finishes loading.
    @discardableResult public func refresh() -> Bool { controller?.refreshLean(id) ?? false }
    /// Keep the last picture when the content underneath is about to change.
    public func still() { controller?.freezeLean(id) }
    public func end() { controller?.endLean(id) }

    deinit {
        let token = id
        Task { @MainActor [weak controller] in controller?.endLean(token) }
    }
}

@MainActor private struct GlassLeanCanvas: View {
    let id: UUID
    let controller: GlassSweepController?
    @Environment(\.glassReducedMotion) private var reduced
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale
    var body: some View {
        GeometryReader { proxy in
            if !reduced, let controller, let turn = controller.turn, turn.id == id, turn.manual != nil {
                let size = proxy.size
                let dpr = min(scale, 2, sqrt(9_000_000 / max(1, size.width * size.height)))
                SweepOverlay(turn: turn, size: size, scale: dpr, dark: scheme == .dark, controller: controller)
                    .id(id)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
