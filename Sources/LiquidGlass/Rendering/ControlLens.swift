import SwiftUI

public extension GlassControlOptics {
    /// Scale the spatial coefficients for a lens with a different design
    /// height. Color, magnification and light intensity stay unchanged.
    func scaled(by factor: Double) -> Self {
        var copy = self
        copy.refraction *= factor
        copy.restRefraction *= factor
        copy.bevelWidth *= factor
        copy.shadowSoftness *= factor
        copy.shadowOffset *= factor
        return copy
    }
}

/// One freely positioned lens in a GlassCanvas. Geometry uses design units.
/// The canvas maps these units to local points with GlassCanvasSpec.unit.
public struct GlassLensState: Equatable, Sendable {
    public var x, y, hx, hy: Double
    public var radius, bevel, refract, mag, disp: Double
    public var blurCenter, blurEdge, frost, rim, caustic, inner, topRefl: Double
    public var shadowOpacity, shadowSoftness, shadowOffset: Double
    public var stretchX = 1.0, stretchY = 1.0, shiftX = 0.0
    public var frostCenter, frostEdge: Color?
    public var visible = true

    public init(center: CGPoint, size: CGSize, cornerRadius: Double? = nil, optics: GlassControlOptics = .init()) {
        x = center.x
        y = center.y
        hx = size.width / 2
        hy = size.height / 2
        radius = cornerRadius ?? min(optics.cornerRadius, min(hx, hy) - 1)
        bevel = optics.bevelWidth
        refract = optics.refraction
        mag = optics.magnification
        disp = optics.dispersion
        blurCenter = optics.blurCenter
        blurEdge = optics.blurEdge
        frost = 0
        rim = optics.rimIntensity
        caustic = optics.causticStrength
        inner = optics.innerShading
        topRefl = optics.topReflection
        shadowOpacity = optics.shadowOpacity
        shadowSoftness = optics.shadowSoftness
        shadowOffset = optics.shadowOffset
    }

    /// The same spring overshoot, frost, highlights and shadow used by the
    /// supplied slider, switch and checkbox. A 120-unit lens uses the default optics.
    public static func pressed(
        _ press: Double, center: CGPoint, rest: CGSize, lens: CGSize, frostAtRest: Double = 1,
        optics o: GlassControlOptics = .init()
    ) -> Self {
        let p = clamp(press, -0.12, 1.15), pc = clamp(press)
        let hx = max(0.5, mix(rest.width / 2, lens.width / 2, p)),
            hy = max(0.5, mix(rest.height / 2, lens.height / 2, p))
        let frost = clamp(frostAtRest) * (1 - pc), clear = 1 - frost
        var state = Self(center: center, size: CGSize(width: 2 * hx, height: 2 * hy), optics: o)
        state.radius = min(mix(rest.height / 2, o.cornerRadius, pc), min(hx, hy) - 1)
        state.bevel = max(2, mix(rest.height * 0.42, o.bevelWidth, pc))
        state.refract = mix(o.restRefraction, o.refraction, pc) * mix(0.06, 1, clear)
        state.mag *= pc
        state.disp *= clear
        state.blurCenter = mix(o.blurCenter, o.frostBlur, frost)
        state.blurEdge = mix(o.blurEdge, o.frostBlur, frost)
        state.frost = frost
        state.rim *= mix(0.04, 1, clear)
        state.caustic *= clear
        state.inner *= clear
        state.topRefl *= clear
        state.shadowOpacity *= mix(0.55, 1, pc) * clear
        state.shadowSoftness *= mix(0.6, 1, pc)
        state.shadowOffset *= mix(0.5, 1, pc)
        return state
    }

    func uniforms(
        pixels: CGSize, unit: Double, scale: Double, dark: Bool, tokens: GlassTokens,
        fgUnderLens: Double = 0, pointer: CGPoint? = nil, pointerMix: Double = 1, cursorAim: GlassCursorAim? = nil,
        light: Double = 0, anchor: CGPoint? = nil, settings l: GlassTuning.Light = .init()
    ) -> ControlUniforms {
        var u = ControlUniforms()
        u.uSize = vec(pixels.width, pixels.height)
        u.uUnit = vec(unit * scale)
        u.uDevicePx = vec(1 / (unit * scale))
        u.uBlurShift = vec(log2(max(unit * scale / 2.27, 0.001)))
        u.uCenter = vec(x, y)
        u.uHalf = vec(max(hx, 0.5), max(hy, 0.5))
        u.uRadius = vec(clamp(radius, 0, min(hx, hy) - 0.5))
        u.uBevel = vec(max(1, bevel))
        u.uRefract = vec(refract)
        u.uMag = vec(mag)
        u.uDisp = vec(disp)
        u.uBlurC = vec(blurCenter)
        u.uBlurE = vec(blurEdge)
        u.uFrost = vec(frost)
        u.uRim = vec(rim)
        u.uCaustic = vec(caustic)
        u.uInner = vec(inner)
        u.uTopRefl = vec(topRefl)
        u.uShOp = vec(shadowOpacity)
        u.uShSoft = vec(shadowSoftness)
        u.uShOff = vec(shadowOffset)
        u.uStretch = vec(max(0.001, stretchX), max(0.001, stretchY))
        u.uShift = vec(shiftX)
        u.uFrostCenter = (frostCenter ?? tokens.frostCenter).rgba(dark)
        u.uFrostEdge = (frostEdge ?? tokens.frostEdge).rgba(dark)
        u.uSurface = tokens.surface.rgba(dark)
        u.uLensOn = vec(visible ? 1 : 0)
        u.uFgHide = vec(clamp(fgUnderLens))
        u.uLightDir = vec(0, -1)
        let aim =
            cursorAim
            ?? pointer.map { p in
                GlassCursorAim(direction: .init(x: p.x - x * unit, y: p.y - y * unit), amount: pointerMix)
            }
        if let aim {
            u.uLightDir = aim.vector
            u.uLightMix = vec(aim.amount)
        }
        if l.on && light > 0 {
            let local =
                anchor ?? pointer.map {
                    CGPoint(x: $0.x - Double(u.uCenter.x) * unit, y: $0.y - Double(u.uCenter.y) * unit)
                } ?? .zero
            let span = clamp(max(hx, hy) * 2 * unit * l.size, max(0, l.sizeMin), max(l.sizeMin, l.sizeMax))
            u.uLight = vec(
                local.x / unit, local.y / unit, max(0.01, span) / unit,
                clamp(dark ? l.strengthDark : l.strength) * clamp(light))
        } else {
            u.uLight = vec(0, 0, 1, 0)
        }
        return u
    }
}
