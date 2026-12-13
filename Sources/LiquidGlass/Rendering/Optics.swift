import SwiftUI

public enum GlassMaterial: Equatable, Sendable {
    case clear
    case tinted(Color)
}
public enum GlassBendMode: String, CaseIterable, Sendable, Codable { case edge, radial, bezel }
public enum GlassDroplet: Sendable { case none, apart, merged }
public enum GlassSize: String, CaseIterable, Sendable {
    case sm, md, lg, xl
    public var height: Double { pick(32, 40, 48, 64) }
    public var icon: Double { pick(14, 16, 18, 20) }
    public var font: Double { pick(13, 14, 15, 18) }
    public func pick<T>(_ small: T, _ medium: T, _ large: T, _ extra: T? = nil) -> T {
        switch self {
        case .sm: small
        case .md: medium
        case .lg: large
        case .xl: extra ?? large
        }
    }
}

public struct GlassDarkOptics: Equatable, Sendable {
    public var tint: Double?
    public var tintColor: Color?
    public var borderColor: Color?
    public var borderAlpha: Double?
    public var outlineColor: Color?
    public var outlineAlpha: Double?
    public init(
        tint: Double? = nil,
        tintColor: Color? = nil,
        borderColor: Color? = nil,
        borderAlpha: Double? = nil,
        outlineColor: Color? = nil,
        outlineAlpha: Double? = nil
    ) {
        self.tint = tint
        self.tintColor = tintColor
        self.borderColor = borderColor
        self.borderAlpha = borderAlpha
        self.outlineColor = outlineColor
        self.outlineAlpha = outlineAlpha
    }

    public func applying(_ overrides: Self) -> Self {
        Self(
            tint: overrides.tint ?? tint,
            tintColor: overrides.tintColor ?? tintColor,
            borderColor: overrides.borderColor ?? borderColor,
            borderAlpha: overrides.borderAlpha ?? borderAlpha,
            outlineColor: overrides.outlineColor ?? outlineColor,
            outlineAlpha: overrides.outlineAlpha ?? outlineAlpha
        )
    }
}

/// A nil field inherits the component's own value. Dimensions for strokes
/// and blur are points. Light, shadow and bend controls scale design values.
public struct GlassOptics: Equatable, Sendable {
    public var tintColor: Color?
    public var borderColor: Color?
    public var borderAlpha: Double?
    public var borderWidth: Double?
    public var outlineColor: Color?
    public var outlineAlpha: Double?
    public var outlineWidth: Double?
    public var frostMix: Double?
    public var frostEdge: Double?
    public var saturation: Double?
    public var clearBlur: Double?
    public var clearBlurEdge: Double?
    public var refraction: Double?
    public var bendMode: GlassBendMode?
    public var bendDepth: Double?
    public var bendCurve: Double?
    public var dispersion: Double?
    public var magnify: Double?
    public var zoom: Double?
    public var rimShine: Double?
    public var light: Double?
    public var rim: Double?
    public var rimWidth: Double?
    public var bevel: Double?
    public var fresnel: Double?
    public var inner: Double?
    public var reflection: Double?
    public var caustic: Double?
    public var mirror: Double?
    public var cursorLight: Bool?
    public var shadow: Double?
    public var shadowSoftness: Double?
    public var shadowOffset: Double?
    public var shadowFlush: Bool?
    public var dark: GlassDarkOptics?
    public init(
        tintColor: Color? = nil,
        borderColor: Color? = nil,
        borderAlpha: Double? = nil,
        borderWidth: Double? = nil,
        outlineColor: Color? = nil,
        outlineAlpha: Double? = nil,
        outlineWidth: Double? = nil,
        frostMix: Double? = nil,
        frostEdge: Double? = nil,
        saturation: Double? = nil,
        clearBlur: Double? = nil,
        clearBlurEdge: Double? = nil,
        refraction: Double? = nil,
        bendMode: GlassBendMode? = nil,
        bendDepth: Double? = nil,
        bendCurve: Double? = nil,
        dispersion: Double? = nil,
        magnify: Double? = nil,
        zoom: Double? = nil,
        rimShine: Double? = nil,
        light: Double? = nil,
        rim: Double? = nil,
        rimWidth: Double? = nil,
        bevel: Double? = nil,
        fresnel: Double? = nil,
        inner: Double? = nil,
        reflection: Double? = nil,
        caustic: Double? = nil,
        mirror: Double? = nil,
        cursorLight: Bool? = nil,
        shadow: Double? = nil,
        shadowSoftness: Double? = nil,
        shadowOffset: Double? = nil,
        shadowFlush: Bool? = nil,
        dark: GlassDarkOptics? = nil
    ) {
        self.tintColor = tintColor
        self.borderColor = borderColor
        self.borderAlpha = borderAlpha
        self.borderWidth = borderWidth
        self.outlineColor = outlineColor
        self.outlineAlpha = outlineAlpha
        self.outlineWidth = outlineWidth
        self.frostMix = frostMix
        self.frostEdge = frostEdge
        self.saturation = saturation
        self.clearBlur = clearBlur
        self.clearBlurEdge = clearBlurEdge
        self.refraction = refraction
        self.bendMode = bendMode
        self.bendDepth = bendDepth
        self.bendCurve = bendCurve
        self.dispersion = dispersion
        self.magnify = magnify
        self.zoom = zoom
        self.rimShine = rimShine
        self.light = light
        self.rim = rim
        self.rimWidth = rimWidth
        self.bevel = bevel
        self.fresnel = fresnel
        self.inner = inner
        self.reflection = reflection
        self.caustic = caustic
        self.mirror = mirror
        self.cursorLight = cursorLight
        self.shadow = shadow
        self.shadowSoftness = shadowSoftness
        self.shadowOffset = shadowOffset
        self.shadowFlush = shadowFlush
        self.dark = dark
    }

    public func applying(_ overrides: Self) -> Self {
        Self(
            tintColor: overrides.tintColor ?? tintColor,
            borderColor: overrides.borderColor ?? borderColor,
            borderAlpha: overrides.borderAlpha ?? borderAlpha,
            borderWidth: overrides.borderWidth ?? borderWidth,
            outlineColor: overrides.outlineColor ?? outlineColor,
            outlineAlpha: overrides.outlineAlpha ?? outlineAlpha,
            outlineWidth: overrides.outlineWidth ?? outlineWidth,
            frostMix: overrides.frostMix ?? frostMix,
            frostEdge: overrides.frostEdge ?? frostEdge,
            saturation: overrides.saturation ?? saturation,
            clearBlur: overrides.clearBlur ?? clearBlur,
            clearBlurEdge: overrides.clearBlurEdge ?? clearBlurEdge,
            refraction: overrides.refraction ?? refraction,
            bendMode: overrides.bendMode ?? bendMode,
            bendDepth: overrides.bendDepth ?? bendDepth,
            bendCurve: overrides.bendCurve ?? bendCurve,
            dispersion: overrides.dispersion ?? dispersion,
            magnify: overrides.magnify ?? magnify,
            zoom: overrides.zoom ?? zoom,
            rimShine: overrides.rimShine ?? rimShine,
            light: overrides.light ?? light,
            rim: overrides.rim ?? rim,
            rimWidth: overrides.rimWidth ?? rimWidth,
            bevel: overrides.bevel ?? bevel,
            fresnel: overrides.fresnel ?? fresnel,
            inner: overrides.inner ?? inner,
            reflection: overrides.reflection ?? reflection,
            caustic: overrides.caustic ?? caustic,
            mirror: overrides.mirror ?? mirror,
            cursorLight: overrides.cursorLight ?? cursorLight,
            shadow: overrides.shadow ?? shadow,
            shadowSoftness: overrides.shadowSoftness ?? shadowSoftness,
            shadowOffset: overrides.shadowOffset ?? shadowOffset,
            shadowFlush: overrides.shadowFlush ?? shadowFlush,
            dark: overrides.dark.map { (dark ?? .init()).applying($0) } ?? dark
        )
    }
}

extension GlassOptics {
    public static let card = GlassOptics(
        borderColor: .black, borderAlpha: 0, borderWidth: 0.95,
        outlineColor: .black, outlineAlpha: 0, outlineWidth: 0.1,
        frostMix: 1, frostEdge: 1, saturation: 1.5, refraction: 1,
        bendMode: .radial, bendDepth: 0.7, bendCurve: 12, dispersion: 0,
        magnify: 0, light: 0, cursorLight: false, shadow: 0,
        dark: .init(
            tint: 0.62, tintColor: Color(glassHex: 0x282828), borderColor: .white, borderAlpha: 0.45,
            outlineColor: .black, outlineAlpha: 0.17)
    )
    func forCard(tint: Double?) -> Self {
        var base = Self.card
        base.dark = base.dark?.applying(
            .init(
                tint: tint, tintColor: tintColor, borderColor: borderColor, borderAlpha: borderAlpha,
                outlineColor: outlineColor, outlineAlpha: outlineAlpha))
        return base.applying(self)
    }
}

public struct GlassCorners: Equatable, Sendable {
    public var topLeft, topRight, bottomRight, bottomLeft: Double
    public init(_ radius: Double) {
        self.init(topLeft: radius, topRight: radius, bottomRight: radius, bottomLeft: radius)
    }
    public init(topLeft: Double, topRight: Double, bottomRight: Double, bottomLeft: Double) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomRight = bottomRight
        self.bottomLeft = bottomLeft
    }
    var radii: [Double] { [topLeft, topRight, bottomRight, bottomLeft] }
    public static let capsule = GlassCorners(9999)
}

public struct GlassHighlight: Equatable, Sendable {
    public var point: CGPoint
    public var radius, amount, spill: Double
    public var halo, panel: Bool
    public var haloAmount: Double?
    public init(
        point: CGPoint = .zero, radius: Double, amount: Double, spill: Double = 1, halo: Bool = true,
        panel: Bool = false, haloAmount: Double? = nil
    ) {
        self.point = point
        self.radius = radius
        self.amount = amount
        self.spill = spill
        self.halo = halo
        self.panel = panel
        self.haloAmount = haloAmount
    }
}

public struct GlassDrop: Equatable, Sendable {
    /// Offset in points from the centre of the host.
    public var x, y, radius, softness: Double
    public init(x: Double, y: Double = 0, radius: Double, softness: Double = 0) {
        self.x = x
        self.y = y
        self.radius = radius
        self.softness = softness
    }
}
public struct GlassBlob: Equatable, Sendable {
    /// Bounds relative to the centre of the host. A positive softness joins the two shapes.
    public var bounds: CGRect
    public var radius, softness: Double
    public var neck: CGPoint?
    public var fade: Double = 0
    public var fadeReach: Double = 0.5
    /// Reserve the main body for an independently rendered native trigger.
    public var excludesBody = false
    public var tint: Double?
    public var blur: Double = 0
    public var color: Color?
    /// A tint (including zero) enables the panel's own material. Without
    /// one, the two shapes share the main body's material throughout.
    public var bendCurve: Double
    public var bendDepth: Double
    public var borderAlpha: Double
    public var borderWidth: Double
    public var borderShade: Double
    public var saturation: Double?
    public init(
        bounds: CGRect, radius: Double, softness: Double, neck: CGPoint? = nil, fade: Double = 0, tint: Double? = nil,
        blur: Double = 0, color: Color? = nil, bendCurve: Double = 1.6, bendDepth: Double = 1,
        borderAlpha: Double = 0, borderWidth: Double = 0, borderShade: Double = 1, saturation: Double? = nil,
        fadeReach: Double = 0.5, excludesBody: Bool = false
    ) {
        self.bounds = bounds
        self.radius = radius
        self.softness = softness
        self.neck = neck
        self.fade = fade
        self.tint = tint
        self.blur = blur
        self.color = color
        self.bendCurve = bendCurve
        self.bendDepth = bendDepth
        self.borderAlpha = borderAlpha
        self.borderWidth = borderWidth
        self.borderShade = borderShade
        self.saturation = saturation
        self.fadeReach = fadeReach
        self.excludesBody = excludesBody
    }
}
