// Tuner presets from Liquid Glass UI. The Glisse presets use the bezel
// model credited in ThirdPartyNotices.md.
import SwiftUI

/// The card lab's separate tint, inner line and outer outline for each
/// appearance. RGB values are packed as 0xRRGGBB. Stroke widths use points.
public struct GlassCardAppearance: Equatable, Codable, Sendable {
    public struct Tone: Equatable, Codable, Sendable {
        public var tint: Double
        public var tintColor, borderColor, outlineColor: UInt32
        public var borderAlpha, outlineAlpha: Double

        public init(
            tint: Double, tintColor: UInt32, borderColor: UInt32, borderAlpha: Double,
            outlineColor: UInt32, outlineAlpha: Double
        ) {
            self.tint = tint
            self.tintColor = tintColor
            self.borderColor = borderColor
            self.borderAlpha = borderAlpha
            self.outlineColor = outlineColor
            self.outlineAlpha = outlineAlpha
        }
    }
    public var light = Tone(
        tint: 0.85, tintColor: 0xffffff, borderColor: 0x000000, borderAlpha: 0,
        outlineColor: 0x000000, outlineAlpha: 0)
    public var dark = Tone(
        tint: 0.62, tintColor: 0x282828, borderColor: 0xffffff, borderAlpha: 0.45,
        outlineColor: 0x000000, outlineAlpha: 0.17)
    public var borderWidth = 0.95, outlineWidth = 0.1, blur = 3.0, saturation = 1.5

    public init() {}
    public func tone(for scheme: ColorScheme) -> Tone { scheme == .dark ? dark : light }
    public func optics(for scheme: ColorScheme) -> GlassOptics {
        let tone = tone(for: scheme)
        return .init(
            tintColor: Color(glassHex: tone.tintColor),
            borderColor: Color(glassHex: tone.borderColor), borderAlpha: tone.borderAlpha,
            borderWidth: borderWidth, outlineColor: Color(glassHex: tone.outlineColor),
            outlineAlpha: tone.outlineAlpha, outlineWidth: outlineWidth, saturation: saturation)
    }
}

/// The card and dialog tuner's complete value record. JSON keys and RGB
/// strings match the original tuner's exported values. Only colors,
/// tint opacity, border opacity and bezel shine vary with appearance.
public struct GlassPanelStyle: Codable, Equatable, Sendable {
    public struct Tone: Codable, Equatable, Sendable {
        public var tint: UInt32
        public var tintAlpha: Double
        public var border: UInt32
        public var borderAlpha: Double
        public var shine: Double
        public init(tint: UInt32, tintAlpha: Double, border: UInt32, borderAlpha: Double = 0.08, shine: Double = 0) {
            self.tint = tint
            self.tintAlpha = tintAlpha
            self.border = border
            self.borderAlpha = borderAlpha
            self.shine = shine
        }

        enum Key: String, CodingKey { case tint, tintAlpha, border, borderAlpha, shine }
        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Key.self)
            func rgb(_ key: Key) throws -> UInt32 {
                let string = try values.decode(String.self, forKey: key)
                guard string.utf8.count == 7, string.first == "#", let value = UInt32(string.dropFirst(), radix: 16)
                else {
                    throw DecodingError.dataCorruptedError(
                        forKey: key, in: values, debugDescription: "Expected #RRGGBB")
                }
                return value
            }
            try self.init(
                tint: rgb(.tint), tintAlpha: values.decode(Double.self, forKey: .tintAlpha),
                border: rgb(.border), borderAlpha: values.decode(Double.self, forKey: .borderAlpha),
                shine: values.decode(Double.self, forKey: .shine))
        }
        public func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: Key.self)
            try values.encode(String(format: "#%06x", tint & 0xffffff), forKey: .tint)
            try values.encode(tintAlpha, forKey: .tintAlpha)
            try values.encode(String(format: "#%06x", border & 0xffffff), forKey: .border)
            try values.encode(borderAlpha, forKey: .borderAlpha)
            try values.encode(shine, forKey: .shine)
        }
    }

    public var light = Tone(tint: 0xffffff, tintAlpha: 0.85, border: 0)
    public var dark = Tone(tint: 0x282828, tintAlpha: 0.62, border: 0xffffff)
    public var borderWidth = 0.5
    public var frostedRadius = 6.0, frostedOverlay = 1.0, frostEdge = 1.0
    public var saturation = 1.5, clearBlur = 0.35, clearBlurEdge = 2.2
    public var bendMode: GlassBendMode = .radial
    public var zoom = 1.0, refract = 1.0, bendDepth = 0.7, bendCurve = 12.0
    public var dispersion = 0.0, magnify = 0.0, lighting = 0.0
    public var rim = 1.0, rimWidth = 1.0, bevel = 1.0, fresnel = 1.0, inner = 1.0, reflection = 1.0, caustic = 1.0
    public var cursorLight = false
    public var shadow = 1.0, shadowSoftness = 1.0, shadowOffset = 1.0

    public init() {}
    /// The tuner calls this "Today". Its border and shadow are distinct
    /// from the defaults used by a GlassCard without a preset.
    public static let card = Self()
    public static let cardBefore221: Self = {
        var p = Self()
        p.light = .init(tint: 0xffffff, tintAlpha: 0.7, border: 0xffffff, borderAlpha: 0.6)
        p.dark = .init(tint: 0, tintAlpha: 0.7, border: 0xffffff, borderAlpha: 0.25)
        p.borderWidth = 1.3
        p.frostedRadius = 10
        p.saturation = 1
        p.bendDepth = 1.35
        p.bendCurve = 9.75
        return p
    }()
    public static let glisseDefault: Self = {
        var p = Self()
        p.light.tintAlpha = 0.6
        p.light.shine = 0.3
        p.dark.shine = 0.13
        p.bendMode = .bezel
        p.refract = 2
        p.bendDepth = 0.41
        p.dispersion = 0.6
        return p
    }()
    public static let glisseRegular: Self = {
        var p = Self.glisseDefault
        p.frostedRadius = 32
        return p
    }()
    public static let dialog: Self = {
        var p = Self()
        p.light.tintAlpha = 0.6
        p.dark = .init(tint: 0, tintAlpha: 0.6, border: 0xffffff, borderAlpha: 0.79)
        p.borderWidth = 0.3
        p.frostedRadius = 20.5
        p.frostedOverlay = 0.89
        p.frostEdge = 1.15
        return p
    }()

    /// The tuner's reference radius is twice the native blur in points.
    public var blur: Double { max(0, frostedRadius / 2) }
    public func tone(for scheme: ColorScheme) -> Tone { scheme == .dark ? dark : light }

    public func optics(for scheme: ColorScheme) -> GlassOptics {
        let t = tone(for: scheme)
        return .init(
            tintColor: Color(glassHex: t.tint), borderColor: Color(glassHex: t.border),
            borderAlpha: t.borderAlpha, borderWidth: borderWidth, frostMix: frostedOverlay,
            frostEdge: frostEdge, saturation: saturation, clearBlur: clearBlur, clearBlurEdge: clearBlurEdge,
            refraction: refract, bendMode: bendMode, bendDepth: bendDepth, bendCurve: bendCurve,
            dispersion: dispersion, magnify: magnify, zoom: zoom, rimShine: t.shine, light: lighting,
            rim: rim, rimWidth: rimWidth, bevel: bevel, fresnel: fresnel, inner: inner, reflection: reflection,
            caustic: caustic, cursorLight: cursorLight, shadow: shadow, shadowSoftness: shadowSoftness,
            shadowOffset: shadowOffset)
    }
}
