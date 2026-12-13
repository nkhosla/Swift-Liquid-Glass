import Foundation

/// Optional process-wide controls for Metal compilation and display.
@MainActor public enum GlassRendering {
    public enum Effect: String, CaseIterable, Hashable, Sendable {
        /// Buttons, layers, joined shapes, cards, badges and popup surfaces.
        case surface = "Surface"
        /// Switches, sliders, checkboxes and custom control canvases.
        case control = "Control"
        case wave = "Wave", waveFilter = "WaveFilter", band = "Band", gather = "Gather", bend = "Bend"
        case mirror = "Mirror", edgeBlend = "EdgeBlend"
    }

    /// Device availability alone does not compile a pipeline.
    public static var isMetalAvailable: Bool { GlassRenderer.shared != nil }

    /// Submit multiple draws before the compositor requests their bytes.
    /// Turn this off for synchronous GPU diagnostics. Standalone calls to
    /// GlassCanvasController.render always wait for the image to finish.
    public static var defersImageReads = true

    /// Ask the shared animation driver for 30–120 Hz with a preference for
    /// 120 Hz. The default is Core Animation’s automatic rate. This is a hint,
    /// not a measured refresh rate. iPhone apps also need the Info.plist
    /// key CADisableMinimumFrameDurationOnPhone set to true.
    public static var prefersHighFrameRate: Bool {
        get { GlassDisplayClock.shared.prefersHighFrameRate }
        set { GlassDisplayClock.shared.prefersHighFrameRate = newValue }
    }

    /// Compile selected effects away from the main actor. The renderer also
    /// compiles on first use, so there is no required initialization step.
    /// Returns false if cancelled, Metal is unavailable or an effect fails.
    @discardableResult
    public static func prepare(_ effects: Set<Effect> = Set(Effect.allCases)) async -> Bool {
        guard let renderer = GlassRenderer.shared else { return false }
        let passes = effects.contains(.wave) ? effects.union([.waveFilter]) : effects
        for effect in Effect.allCases where passes.contains(effect) {
            guard !Task.isCancelled, await renderer.prepare(effect) else { return false }
        }
        return !Task.isCancelled
    }
}
