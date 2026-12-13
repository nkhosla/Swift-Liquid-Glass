import SwiftUI

struct GlassNeighbor: Equatable {
    let id: UUID
    let frame: GlassFrame
}
enum NeighborKey: PreferenceKey, EnvironmentKey {
    static let defaultValue: [GlassNeighbor] = []
    static func reduce(value: inout [GlassNeighbor], nextValue: () -> [GlassNeighbor]) { value += nextValue() }
}
extension EnvironmentValues {
    var glassNeighbors: [GlassNeighbor] {
        get { self[NeighborKey.self] }
        set { self[NeighborKey.self] = newValue }
    }
}

private struct CohesionGroup: ViewModifier {
    @State private var neighbors: [GlassNeighbor] = []
    func body(content: Content) -> some View {
        content.environment(\.glassNeighbors, neighbors)
            .onPreferenceChange(NeighborKey.self) { values in
                if neighbors != values { neighbors = values }
            }
            .transformPreference(NeighborKey.self) { $0 = [] }
    }
}

public extension View {
    /// Adjacent lenses within this group fuse at their edges as they swell.
    func glassCohesion() -> some View { modifier(CohesionGroup()).glassPointerScope() }
}

extension GlassFrame {
    func nearby(_ neighbors: [GlassNeighbor], id: UUID) -> [(GlassFrame, Bool)] {
        guard tuning.cohesion.on else { return [] }
        let index = neighbors.firstIndex { $0.id == id } ?? -1
        let matches = neighbors.enumerated().compactMap { (i, b) -> (Double, GlassFrame, Bool)? in
            guard b.id != id, !box.contains(b.frame.box), !b.frame.box.contains(box) else { return nil }
            let delta = gap(b.frame)
            guard b.frame.tuning.cohesion.on, delta < tuning.cohesion.softness(height: min(sh, b.frame.sh)) else {
                return nil
            }
            return (delta, b.frame, i > index)
        }.sorted { $0.0 < $1.0 }
        return matches.prefix(4).map { ($0.1, $0.2) }
    }
    private func gap(_ b: Self) -> Double {
        max(abs(b.center.x - center.x) - hx - b.hx, abs(b.center.y - center.y) - hy - b.hy)
    }
    func addNeighbors(_ neighbors: [(GlassFrame, Bool)], to u: inout SurfaceUniforms) {
        u.uNearFade = vec(max(0, tuning.cohesion.lightFade))
        var i = 0
        for (b, under) in neighbors.prefix(4) {
            let soft = tuning.cohesion.softness(height: min(sh, b.sh)), distance = gap(b)
            guard soft > 0 else { continue }
            let k = soft * (1 - smooth(0.5, 1, distance / soft))
            guard k > 0.05 else { continue }
            let join = (1 - smooth(soft / 4, soft / 2, distance)) * tuning.cohesion.light
            let v = b.uniforms(backdrop: nil), scale = Float(b.unit / unit)
            let dx = (b.center.x - box.midX) / unit, dy = (b.center.y - box.midY) / unit
            place(&u.uNear, i, vec(dx, dy, b.hx / unit, b.hy / unit))
            place(
                &u.uNearShape, i, V4(v.uRadius.x * scale, v.uFieldRadius.x * scale, Float(k / unit), v.uBevel.x * scale)
            )
            place(&u.uNearTint, i, v.uColor.withAlpha(Double(v.uFrost.x)))
            place(&u.uNearLine, i, v.uBorder.withAlpha(Double(v.uBorderAlpha.x)))
            place(
                &u.uNearLook, i,
                V4(v.uRefract.x * scale, v.uTextured.x, v.uBorderWidth.x * scale, atan2(v.uLightDir.y, v.uLightDir.x)))
            place(&u.uNearShade, i, V4(v.uShadow.x, v.uShadowSoft.x * scale, v.uShadowOffset.x * scale, scale))
            place(
                &u.uNearMirror, i,
                V4(
                    v.uMirror.z * scale, v.uReach.x * scale, v.uSoft.x * scale,
                    u.uMirror.x > 0 ? v.uMirror.x / u.uMirror.x : 0))
            let base = vec((b.box.midX - box.midX) / unit, dy)
            place(&u.uNearGlow, i, base + v.uGlow * V4(scale, scale, scale, 1))
            place(&u.uNearLight, i, base + v.uLight * V4(scale, scale, scale, 1))
            place(&u.uNearPair, i, vec(under ? 1 : 0, join))
            i += 1
        }
        u.uNearCount = vec(Double(i))
    }
}

/// A change to one control updates its group's list of neighbors. Most of the
/// other controls are too far away to fuse. Retain just their last raster and
/// never hold the source view trees or previous live textures in this cache.
@MainActor final class GlassRasterCache {
    private var last: GlassFrame?
    private var related: [(GlassFrame, Bool)] = []
    private var back, around: UUID?
    private var lastImage: CGImage?

    func draw(
        _ frame: GlassFrame, source: GlassSource?, custom: MTLTexture? = nil, front: MTLTexture? = nil,
        customOrigin: CGPoint? = nil, near: [(GlassFrame, Bool)] = [], mirror: GlassMirror? = nil,
        reflection: GlassSource? = nil, at now: Double
    ) -> CGImage? {
        let reusable =
            !frame.live && custom == nil && front == nil && frame.pixels.width * frame.pixels.height <= 2_000_000
        let key = frame.material == .clear ? source?.id : nil
        let reflects = frame.material == .clear && (frame.optics.mirror ?? 1) > 0
        let reflected = reflects ? reflection?.id : nil
        if reusable, let lastImage, mirror?.isFading != true, key == back, reflected == around, frame == last,
            near.elementsEqual(related, by: { $0.1 == $1.1 && $0.0 == $1.0 })
        {
            return lastImage
        }
        let image = frame.render(
            source: source, custom: custom, front: front, customOrigin: customOrigin, near: near,
            mirror: mirror, reflection: reflection, at: now)
        if reusable, let image, mirror?.isFading != true {
            last = frame
            back = key
            around = reflected
            related = near
            lastImage = image
        } else {
            lastImage = nil
            last = nil
            related.removeAll()
        }
        return image
    }
}

@MainActor struct GlassRaster: View {
    let frame: GlassFrame
    var join = false
    var custom: MTLTexture?
    var front: MTLTexture?
    var customOrigin: CGPoint?
    var cursorOrigin: CGPoint?
    @Environment(\.glassCursor) private var cursor
    @Environment(\.glassSource) private var source
    @Environment(\.glassReflectionSource) private var reflected
    @Environment(\.glassNeighbors) private var neighbors
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.glassReducedMotion) private var still
    @State private var mirror = GlassMirror()
    @State private var cache = GlassRasterCache()
    @State private var refresh = 0.0
    @State private var id = UUID()
    var body: some View {
        let near = join ? frame.nearby(neighbors, id: id) : []
        let lit = frame.lit(by: cursor, origin: cursorOrigin ?? customOrigin ?? .zero, reduced: still)
        let image =
            opaque
            ? nil
            : cache.draw(
                lit, source: source, custom: custom, front: front,
                customOrigin: customOrigin, near: near, mirror: still ? nil : mirror, reflection: reflected,
                at: max(refresh, CACurrentMediaTime()))
        let moving = !still && !opaque && ((frame.live && source?.pushed != true) || mirror.isFading)
        Group {
            if let image {
                Image(decorative: image, scale: frame.scale).resizable()
                    .frame(width: frame.canvas.width, height: frame.canvas.height)
                    .offset(x: frame.canvas.midX - frame.box.midX, y: frame.canvas.midY - frame.box.midY)
            } else {
                FlatGlassSurface(frame: frame, opaque: opaque)
                    .offset(x: frame.canvas.midX - frame.box.midX, y: frame.canvas.midY - frame.box.midY)
            }
        }
        .frame(width: frame.w, height: frame.h)
        .task(id: moving) {
            guard moving else {
                if still || opaque { mirror.reset() }
                return
            }
            await animateFrames { _, _ in
                refresh = CACurrentMediaTime()
                return true
            }
        }
        .modifier(TintedReflection(frame: frame))
        .preference(key: NeighborKey.self, value: join ? [GlassNeighbor(id: id, frame: frame)] : [])
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
