import SwiftUI

/// The two independently painted layers behind and in front of a refracting
/// surface. Both contexts use top-left coordinates in points. Return false to
/// keep the last upload if neither layer changed. On a new or resized surface
/// the first backing store is always uploaded.
public struct GlassSurfaceRefraction {
    public typealias Paint = @MainActor (_ back: CGContext, _ front: CGContext?) -> Bool

    /// Bending along a bezel in points. A negative bend pulls outward.
    public struct Bezel: Equatable, Sendable {
        public var depth, bend, zoom, split, shine: Double
        public init(depth: Double, bend: Double, zoom: Double = 1, split: Double = 0, shine: Double = 0) {
            self.depth = depth
            self.bend = bend
            self.zoom = zoom
            self.split = split
            self.shine = shine
        }
    }

    public var refract, magnify, dispersion, blurCenter, blurEdge: Double
    public var frost, blur, blurMix, radial: Double
    public var bezel: Bezel?
    /// Restrict background painting to the bounded source region of a simple
    /// lens. The context still accepts the same canvas coordinates.
    public var part: Bool
    public var hasForeground: Bool
    public var paint: Paint

    public init(
        refract: Double = 44, magnify: Double = 0, dispersion: Double = 0.12,
        blurCenter: Double = 0.35, blurEdge: Double = 2.2, frost: Double = 0,
        blur: Double = 0, blurMix: Double = 1, radial: Double = 0, bezel: Bezel? = nil,
        part: Bool = false, hasForeground: Bool = false, paint: @escaping Paint
    ) {
        self.refract = refract
        self.magnify = magnify
        self.dispersion = dispersion
        self.blurCenter = blurCenter
        self.blurEdge = blurEdge
        self.frost = frost
        self.blur = blur
        self.blurMix = blurMix
        self.radial = radial
        self.bezel = bezel
        self.part = part
        self.hasForeground = hasForeground
        self.paint = paint
    }
}

/// The reflected surroundings can be completely different from the refracted
/// picture. Painting extends by the supplied reach on every side of the canvas.
public struct GlassSurfaceReflection {
    public typealias Paint = @MainActor (_ around: CGContext, _ reach: Double) -> Void
    public var height: Double
    public var live: Bool
    public var paint: Paint
    public init(height: Double, live: Bool = false, paint: @escaping Paint) {
        self.height = height
        self.live = live
        self.paint = paint
    }
}

/// Full surface-engine input for a custom renderer. Unlike the control canvas,
/// the primary shape, additional shapes and picture all use canvas points.
/// Bevel, band, refraction, and shadow parameters use the specification's design unit.
public struct GlassSurfaceLens {
    public var rect: CGRect
    public var corners: GlassCorners
    public var bodyX: Double = 0
    /// The horizontal droplet uses x, radius and softness. The following four
    /// droplets have independent vertical positions as well.
    public var droplet: GlassDrop?
    public var droplets: [GlassDrop] = []
    public var blob: GlassBlob?
    public var bevel: Double = 50.4
    public var band: Double = 0
    public var shadow = 0.066
    public var shadowSoftness = 20.4
    public var shadowOffset = 11.0
    public var strength = 1.0
    public var color: Color
    public var surface: Color?
    public var edgeClear = 0.2
    /// Includes the outline, border, shadow flush, cursor, rim, reflection,
    /// Fresnel, caustic, saturation and bend tuning. The geometry and raw
    /// refraction values above take precedence over their multipliers.
    public var optics: GlassOptics
    public var refraction: GlassSurfaceRefraction?
    public var reflection: GlassSurfaceReflection?
    public var glow: GlassHighlight?
    public var pointerLight = true
    /// Follow another canvas's light at the same point in window coordinates.
    public var lightOf: GlassCanvasController?

    public init(
        rect: CGRect, corners: GlassCorners = .capsule, color: Color = .white,
        surface: Color? = nil, optics: GlassOptics = .init(),
        refraction: GlassSurfaceRefraction? = nil, reflection: GlassSurfaceReflection? = nil
    ) {
        self.rect = rect
        self.corners = corners
        self.color = color
        self.surface = surface
        self.optics = optics
        self.refraction = refraction
        self.reflection = reflection
    }

    /// Include the range of source pixels read by the bend and its mipmaps.
    /// Use the full image when the footprint is unbounded or covers most of it.
    func sourceRect(pixels: CGSize, scale: Double, unit: Double, joined: Bool) -> CGRect {
        let full = CGRect(origin: .zero, size: pixels)
        guard let r = refraction, r.part, !joined, r.blur <= 0, r.radial <= 0, (r.bezel?.depth ?? 0) <= 0,
            r.magnify > -1, blob == nil, (droplet?.radius ?? 0) <= 0, droplets.isEmpty
        else { return full }
        let s = r.magnify >= 0 ? 1 : 1 / (1 + r.magnify)
        let hx = max(rect.width / 2, unit / 2) + 2, hy = max(rect.height / 2, unit / 2) + 2
        let push = abs(r.refract) * (1 + 0.35 * abs(r.dispersion)) * unit
        let lod = max(r.blurCenter, r.blurEdge) + log2(max(unit * scale / 2.27, 0.001))
        let reach = pow(2, ceil(max(0, lod)) + 2) + 4
        func span(_ lo: Double, _ hi: Double, _ limit: Double) -> (Double, Double) {
            let a = max(0, floor(clamp(lo * scale, 0, limit) - reach))
            let b = min(limit, ceil(clamp(hi * scale, 0, limit) + reach))
            let length = min(limit, ceil((b - a) / 32) * 32)
            return (max(0, min(a, limit - length)), length)
        }
        let (x, w) = span(
            rect.midX + min(0, s * (bodyX - hx)) - push, rect.midX + max(0, s * (bodyX + hx)) + push, pixels.width)
        let (y, h) = span(rect.midY - s * hy - push, rect.midY + s * hy + push, pixels.height)
        return w > 0 && h > 0 && w * h < 0.85 * pixels.width * pixels.height
            ? CGRect(x: x, y: y, width: w, height: h) : full
    }
}

/// Displacement in points and a pair of stretch factors applied to a pulled canvas.
public struct GlassSurfacePull: Equatable, Sendable {
    public var x, y, sx, sy: Double
    public init(x: Double = 0, y: Double = 0, sx: Double = 1, sy: Double = 1) {
        self.x = x
        self.y = y
        self.sx = sx
        self.sy = sy
    }
}

/// Configure the native surface engine with a frame supplier. The supplier
/// receives true on first layout and after invalidation, resizing or theme
/// changes. Returning nil leaves the canvas transparent for this frame.
public struct GlassSurfaceSpec {
    public typealias Lens = @MainActor (_ refresh: Bool, _ theme: ColorScheme) -> GlassSurfaceLens?
    public typealias Callback = @MainActor () -> Void
    public var width, height, unit: Double
    public var scale: Double?
    public var viewport: CGSize?
    /// Override the canvas origin in the surrounding window, for example
    /// when drawing a view into a larger offscreen scene.
    public var origin: CGPoint?
    public var visible = true
    public var alwaysRender = false
    /// Buttons get a flash in addition to the light of a held pointer.
    public var button = false
    /// Use the supplied value, or automatically join buttons in a cohesion group.
    public var joinsNeighbors: Bool?
    public var pressArea: CGRect?
    /// The caller can register menu rows to receive individual flashes.
    public var choices = true
    public var choiceAreas: [CGRect] = []
    public var brief = false
    /// Follow a drag with the same resistance and spring settings as a button.
    public var pull = false
    /// Additional host scale applied about the center of the lens.
    public var grow = 1.0
    public var step: GlassCanvasSpec.Step?
    public var lens: Lens
    public var drawn: Callback?
    public var lost: Callback?

    public init(
        width: Double, height: Double, unit: Double = 1, scale: Double? = nil,
        step: GlassCanvasSpec.Step? = nil, lens: @escaping Lens
    ) {
        self.width = width
        self.height = height
        self.unit = unit
        self.scale = scale
        self.step = step
        self.lens = lens
    }

    var valid: Bool {
        width.isFinite && height.isFinite && width > 0 && height > 0 && width <= 16384 && height <= 16384
            && unit.isFinite && unit > 0 && (scale ?? 1).isFinite && (scale ?? 1) > 0
    }
}
