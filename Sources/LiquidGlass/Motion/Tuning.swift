import SwiftUI

/// Runtime equivalents of the engine's lab constants. Override a single
/// setting with `.glassTuning(\.pull.reachMax, 14)` or install an entire
/// value on a scene. Values are inherited by native controls and popups.
/// Geometry is in points and times are seconds, except for `mirror.fade` (ms).
public struct GlassTuning: Equatable, Sendable {
    public struct Springs: Equatable, Sendable {
        public var press = GlassSpring.press
        public var hoverX = GlassSpring.hoverX
        public var hoverY = GlassSpring.hoverY
        public var dropletOut = GlassSpring.dropletOut
        public var dropletIn = GlassSpring.dropletIn
        public var slide = GlassSpring.slide
        public var drag = GlassSpring.drag
        public init() {}
    }

    /// Idle cues and keyboard timing for Slide to Confirm. Shimmer reach is
    /// a fraction of the label width on either side of its center. Spread
    /// is the half-width of the band in points per UTF-16 code unit.
    public struct Slide: Equatable, Sendable, Codable {
        public var shimmerSeconds = 2.0, spread = 2.0, reach = 0.75
        public var hintEvery = 4.2, hintSpeed = 8.0, holdDuration = 0.9
        public init() {}

        func band(at time: Double, width: Double, letters: Int) -> (center: Double, width: Double) {
            let t = max(0, time).truncatingRemainder(dividingBy: max(0.01, shimmerSeconds))
            let phase = t / max(0.01, shimmerSeconds)
            return ((0.5 + (2 * phase - 1) * reach) * width, max(0, 2 * spread * Double(letters)))
        }
    }

    public struct Dialog: Equatable, Sendable {
        public var enterScale = 0.92, exitScale = 0.97
        public var enterDuration = 0.6, enterFade = 0.2, exitDuration = 0.15
        public var spring = GlassSpring(16, 0.6)
        public var rate = 1.0
        public init() {}
    }
    public struct Glow: Equatable, Sendable {
        public var wide = GlassGlowProfile.wide
        public var small = GlassGlowProfile.small
        public var morph = GlassGlowProfile.morph
        public var morphSmall = GlassGlowProfile.morphSmall
        public var briefHold: Double = 0.05
        public var briefRise: Double = 90
        public var briefFade: Double = 11
        public var briefSpread: Double = 10
        public init() {}

        /// A choice within an ordinary surface uses wide values. Popup
        /// choices inherit the shape of their trigger. Brief presses replace
        /// only the four timing values after interpolation.
        public func resolved(
            for size: CGSize, morphing: Bool = false, brief: Bool = false, choice: Bool = false
        ) -> GlassGlowProfile {
            let t = choice ? 0 : 1 - smooth(2, 2.4, size.width / max(size.height, 1))
            var light = (morphing ? morph : wide).interpolated(to: morphing ? morphSmall : small, by: t)
            if brief {
                light.hold = briefHold
                light.riseSpeed = briefRise
                light.fadeSpeed = briefFade
                light.spreadSpeed = briefSpread
            }
            return light
        }
    }

    public struct Mirror: Equatable, Sendable {
        public var line: Double = 1
        public var band: Double = 0.7
        public var depth: Double = 0.58
        public var fall: Double = 1
        public var soft: Double = 1
        public var gain: Double = 1.8
        public var dim: Double = 0.65
        public var under: Double = 0.08
        public var underFull: Double = 0.24
        public var reach: Double = 0.55
        public var reachMin: Double = 24
        public var reachMax: Double = 96
        public var near: Double = 0.25
        public var mid: Double = 0.35
        public var far: Double = 0.4
        public var bounce: Double = 0.6
        public var tint: Double = 1
        public var fade: Double = 600
        public init() {}
    }

    public struct Light: Equatable, Sendable {
        public var on: Bool = true
        public var strength: Double = 0.3
        public var strengthDark: Double = 0.16
        public var press: Double = 1
        public var size: Double = 0.9
        public var sizeMin: Double = 36
        public var sizeMax: Double = 180
        public var rise: Double = 0.24
        public var riseBounce: Double = 0.2
        public var fade: Double = 0.42
        public init() {}
    }

    public struct Pull: Equatable, Sendable {
        public var on: Bool = true
        public var smallUntil: Double = 72
        public var smallReach: Double = 4
        public var smallReachPerPx: Double = 0.15
        public var reach: Double = 3
        public var reachPerPx: Double = 0.04
        public var reachMax: Double = 10
        public var resistance: Double = 0.55
        public var follow: Double = 0.18
        public var followPerPx: Double = 0.0005
        public var release: Double = 0.5
        public var releaseBounce: Double = 0.42
        public var stretch: Double = 0.5
        public var stretchPerSpeed: Double = 0.00007
        public var stretchPerDrift: Double = 0.00005
        public var smallStretchMax: Double = 0.2
        public var stretchMax: Double = 0.12
        public var driftIn: Double = 12
        public var driftOut: Double = 10
        public init() {}
    }

    public struct Cohesion: Equatable, Sendable {
        public var on: Bool = true
        public var reach: Double = 1.2
        public var reachMin: Double = 2
        public var reachMax: Double = 6
        public var light: Double = 0.07
        public var lightFade: Double = 1
        public init() {}
    }

    public struct Stretch: Equatable, Sendable {
        public var weight: Double = 6
        public var openSpeed: Double = 11
        public var openDamping: Double = 1
        public var closeSpeed: Double = 26
        public var detachAt: Double = 0.1
        public var snapSpeed: Double = 5.6
        public var neckSoftness: Double = 50
        public var neckPull: Double = 11
        public var kick: Double = 6
        public var recoilSpeed: Double = 4
        public var recoilDamping: Double = 1
        public var triggerJolt: Double = 0
        public var panelJolt: Double = 0
        public var triggerSag: Double = 6
        public var itemsAt: Double = 0.85
        public var itemsGap: Double = 0.06
        public var closeFade: Double = 0.07
        public var closeNeckPace: Double = 1
        public var itemsFade: Double = 0.22
        public var smallNeckSoftness: Double = 14
        public var smallEdgeFade: Double = 1
        public var smallEdgeReach: Double = 0.5
        public var smallNeck: Double = 0.6
        public var smallNeckWide: Double = 1.2
        public init() {}
    }

    public struct Morph: Equatable, Sendable {
        public var openSpeed: Double = 30
        public var openDamping: Double = 1
        public var crossSpeed: Double = 16
        public var crossDamping: Double = 0.58
        public var pinch: Double = 0
        public var calmSpeed: Double = 12
        public var closePace: Double = 1.7
        public var labelOut: Double = 0.02
        public var carryLabel = false
        public var fitContent = false
        public var closeLabel: Double = 0
        public var closeLabelEnd: Double = 0
        public var melt: Double = 0
        public var edgeSoft: Double = 0
        public var edgeSharpAt: Double = 0.001
        public var contentFade: Double = 0.75
        public var labelBlur: Double = 0
        public var contentBlur: Double = 5.5
        public var zoom: Double = 1
        public var gooey: Double = 0
        public var softness: Double = 40
        public var seed: Double = 1
        public var cornersFrom: Double = 0.3
        public var weight: Double = 8
        public var kick: Double = 8
        public var swingSpeed: Double = 17.5
        public var swingDamping: Double = 0.6
        public var `throw`: Double = 80
        public var openDelay: Double = 0.1
        public var drop: Double = 60
        public var dropDelay: Double = 0.2
        public var dropSpeed: Double = 9
        public var dropDamping: Double = 1
        public var closeDelay: Double = 0
        public var closeSoft: Double = 1
        public var closeSpeed: Double = 14
        public var closeFade: Double = 0.12
        public var closeGlowReach: Double = 1
        public var closeKick: Double = 1
        public var frostFrom: Double = 0
        public var frostTo: Double = 0.05
        public init() {}
    }

    public struct Menu: Equatable, Sendable {
        public var open: Double = 0.94
        public var openBounce: Double = 0.18
        public var close: Double = 0.56
        public var closeBounce: Double = 0.1
        public var reach: Double = 0.43
        public var reachBounce: Double = 0.47
        public var size: Double = 0.33
        public var sizeBounce: Double = 0
        public var reachAcross: Double = 0.54
        public var reachAcrossBounce: Double = 0.28
        public var sizeAcross: Double = 0.58
        public var sizeAcrossBounce: Double = 0.2
        public var round: Double = 0.5
        public var roundFrom: Double = 0.55
        public var roundUntil: Double = 0.85
        public var labelFrom: Double = 0.01
        public var labelTo: Double = 0.12
        public var labelBlur: Double = 3
        public var contentFrom: Double = 0.3
        public var contentTo: Double = 0.7
        public var closeFade: Double = 0.12
        public var contentBlur: Double = 8
        public var contentZoom: Double = 0.22
        public var contentZoomFrom: Double = 0.45
        public var frostFrom: Double = 0
        public var frostTo: Double = 0.3
        public init() {}
    }

    public struct Quick: Equatable, Sendable {
        public var stretchOpen: Double = 2.12
        public var stretchClose: Double = 1.12
        public var morphOpen: Double = 3.4
        public var morphClose: Double = 2.08
        public var menuOpen: Double = 0.4
        public var menuClose: Double = 0.27
        public init() {}
    }

    public struct Swell: Equatable, Sendable {
        public var pressScale: Double = 1.08
        public var hoverScale: Double = 1.04
        public var hoverGrow: Double = 0.08
        public var maxGrow: Double = 6
        public var dropletGap: Double = 0.25
        public var pulse: Double = 0.16
        public var kickX: Double = 24
        public var kickY: Double = 20
        public init() {}
    }

    /// Slow down or accelerate popup motion locally without changing the
    /// delay before a hover opens a menu or a command completes.
    public var popupRate = 1.0

    /// The alternative transition in the upstream popup motion lab.
    /// The documentation examples use the ordinary initializer.
    public static let popupLab: Self = {
        var t = Self()
        t.applyPopupLab()
        return t
    }()
    public mutating func applyPopupLab() {
        glow.wide.halo = 0.5
        glow.small.halo = 0.5
        glow.morph.halo = 0.5
        glow.morphSmall.halo = 0.5
        glow.morph.amount = 1.4
        glow.morphSmall.amount = 1.4
        glow.morph.riseSpeed = 9
        glow.morphSmall.riseSpeed = 9
        stretch.itemsAt = 0.3
        stretch.closeFade = 0.2
        stretch.closeNeckPace = 3
        morph.openSpeed = 18
        morph.labelOut = 0.5
        morph.labelBlur = 4
        morph.carryLabel = true
        morph.fitContent = true
        morph.closeLabel = 0.45
        morph.closeLabelEnd = 0.08
        morph.melt = 18
        morph.edgeSoft = 0
        morph.edgeSharpAt = 0.001
    }

    public var slide = Slide()
    public var control = GlassControlOptics()
    public var input = GlassInputMotion()
    public var reveal = GlassRevealStyle()
    public var swap = GlassSwapStyle()
    public var dialog = Dialog()
    public var springs = Springs()
    public var buds = GlassBudOptions()
    public var glow = Glow()
    public var mirror = Mirror()
    public var light = Light()
    public var pull = Pull()
    public var cohesion = Cohesion()
    public var stretch = Stretch()
    public var morph = Morph()
    public var menu = Menu()
    public var quick = Quick()
    public var swell = Swell()
    public init() {}
}

private enum GlassTuningKey: EnvironmentKey {
    static let defaultValue = GlassTuning()
}

public extension EnvironmentValues {
    var glassTuning: GlassTuning {
        get { self[GlassTuningKey.self] }
        set { self[GlassTuningKey.self] = newValue }
    }
}

public extension View {
    func glassTuning(_ settings: GlassTuning) -> some View {
        environment(\.glassTuning, settings)
    }
    func glassTuning<Value>(_ key: WritableKeyPath<GlassTuning, Value>, _ value: Value) -> some View {
        transformEnvironment(\.glassTuning) { $0[keyPath: key] = value }
    }
}

extension GlassTuning.Cohesion {
    func softness(height: Double) -> Double {
        on ? max(0, clamp(reach * height, reachMin, max(reachMin, reachMax))) : 0
    }
}

/// Each of the four original light profiles has its own set of values.
/// Widths between two and 2.4 times the height blend the corresponding profiles.
public struct GlassGlowProfile: Equatable, Codable, Sendable {
    public var amount: Double = 3.55
    public var stack: Double = 3
    public var select: Double = 0.45
    public var selectReach: Double = 1.6
    public var selectSpread: Double = 1.2
    public var selectLeave: Double = 0.5
    public var reach: Double = 1.65
    public var spread: Double = 3
    public var hold: Double = 0.2
    public var riseSpeed: Double = 60
    public var fadeSpeed: Double = 5.5
    public var spreadSpeed: Double = 5
    public var cover: Double = 0.9
    public var coverUntil: Double = 0.1
    public var coverFadeSpeed: Double = 10
    public var halo: Double = 0.35
    public init() {}
    public static let wide = Self()
    public static let small: Self = {
        var light = Self()
        light.reach = 0.7
        light.spread = 0.7
        light.riseSpeed = 24
        light.coverUntil = 0.5
        return light
    }()
    public static let morph: Self = {
        var light = Self()
        light.stack = 3.5
        light.hold = 0.5
        return light
    }()
    public static let morphSmall: Self = {
        var light = Self.small
        light.stack = Self.morph.stack
        light.hold = Self.morph.hold
        return light
    }()

    func interpolated(to other: Self, by t: Double) -> Self {
        if t <= 0 { return self }
        if t >= 1 { return other }
        var profile = Self()
        profile.amount = mix(amount, other.amount, t)
        profile.stack = mix(stack, other.stack, t)
        profile.select = mix(select, other.select, t)
        profile.selectReach = mix(selectReach, other.selectReach, t)
        profile.selectSpread = mix(selectSpread, other.selectSpread, t)
        profile.selectLeave = mix(selectLeave, other.selectLeave, t)
        profile.reach = mix(reach, other.reach, t)
        profile.spread = mix(spread, other.spread, t)
        profile.hold = mix(hold, other.hold, t)
        profile.riseSpeed = mix(riseSpeed, other.riseSpeed, t)
        profile.fadeSpeed = mix(fadeSpeed, other.fadeSpeed, t)
        profile.spreadSpeed = mix(spreadSpeed, other.spreadSpeed, t)
        profile.cover = mix(cover, other.cover, t)
        profile.coverUntil = mix(coverUntil, other.coverUntil, t)
        profile.coverFadeSpeed = mix(coverFadeSpeed, other.coverFadeSpeed, t)
        profile.halo = mix(halo, other.halo, t)
        return profile
    }

    func radius(height: Double, progress: Double, choice: Bool) -> Double {
        height * (choice ? selectReach + selectSpread * clamp(progress) : reach + spread * clamp(progress))
    }
}
