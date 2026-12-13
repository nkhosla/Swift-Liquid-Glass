import SwiftUI

public enum GlassPopupOpening: Sendable { case stretch, morph, grow }
public enum GlassPopupFrom: Sendable { case top, bottom }
public enum GlassPopupSide: Sendable, CaseIterable { case top, bottom, left, right }
public enum GlassPopupOver: Sendable { case center, edge }
public enum GlassPopupAlignment: Sendable { case start, center, end }

public struct GlassPopupLayout: Sendable {
    public var opening: GlassPopupOpening
    public var from: GlassPopupFrom
    public var side: GlassPopupSide
    public var align: GlassPopupAlignment
    public var over: GlassPopupOver?
    public var sideOffset: Double
    public var alignOffset: Double
    public var radius: Double
    public var avoidsCollisions: Bool
    public var collisionPadding: Double
    public init(
        opening: GlassPopupOpening = .stretch, from: GlassPopupFrom = .top, side: GlassPopupSide = .bottom,
        align: GlassPopupAlignment = .center, over: GlassPopupOver? = nil, sideOffset: Double = 12,
        alignOffset: Double = 0, radius: Double = 24, avoidsCollisions: Bool = true, collisionPadding: Double = 8
    ) {
        self.opening = opening
        self.from = from
        self.side = side
        self.align = align
        self.over = over
        self.sideOffset = sideOffset
        self.alignOffset = alignOffset
        self.radius = radius
        self.avoidsCollisions = avoidsCollisions
        self.collisionPadding = max(0, collisionPadding)
    }
    /// Scroll a long menu inside the available area so its first row
    /// stays attached to the trigger without clipping the last choices.
    func menuSpace(anchor: CGRect, viewport: CGRect) -> CGSize {
        var result = CGSize(
            width: max(1, viewport.width - 2 * collisionPadding), height: max(1, viewport.height - 2 * collisionPadding)
        )
        guard avoidsCollisions, over == nil else { return result }
        if side == .top || side == .bottom {
            let room = max(anchor.minY - viewport.minY, viewport.maxY - anchor.maxY) - sideOffset - collisionPadding
            if room >= 108 { result.height = min(result.height, room) }
        }
        return result
    }
    func destination(anchor a: CGRect, size: CGSize, viewport: CGRect) -> CGRect {
        let w = size.width, h = size.height
        let k = align == .start ? 0.0 : align == .end ? 1 : 0.5
        var x = a.minX + (a.width - w) * k + alignOffset
        var y = a.minY + (a.height - h) * k + alignOffset
        if over == .center {
            y = a.midY - h / 2
        } else if over == .edge {
            y = side == .top ? a.maxY - h : a.minY
        } else {
            var actual = side
            if avoidsCollisions {
                let top = a.minY - viewport.minY, bottom = viewport.maxY - a.maxY, left = a.minX - viewport.minX,
                    right = viewport.maxX - a.maxX
                if side == .bottom, bottom < h + sideOffset, top > bottom { actual = .top }
                if side == .top, top < h + sideOffset, bottom > top { actual = .bottom }
                if side == .right, right < w + sideOffset, left > right { actual = .left }
                if side == .left, left < w + sideOffset, right > left { actual = .right }
            }
            switch actual {
            case .top: y = a.minY - sideOffset - h
            case .bottom: y = a.maxY + sideOffset
            case .left: x = a.minX - sideOffset - w
            case .right: x = a.maxX + sideOffset
            }
        }
        if avoidsCollisions {
            x = clamp(x, viewport.minX + collisionPadding, viewport.maxX - collisionPadding - w)
            y = clamp(y, viewport.minY + collisionPadding, viewport.maxY - collisionPadding - h)
        }
        return CGRect(x: x, y: y, width: w, height: h)
    }
}

extension PopupMotion {
    struct Geometry {
        var rect: CGRect
        var radius: Double
        var anchor: CGRect
        var blob: GlassBlob?
        var joined = false
        var frost = 1.0
        var zoom = CGSize(width: 1, height: 1)
        var ride = CGSize.zero
        var blur = 0.0
        var edgeBlur = 0.0
        var exposure = 0.0
        var drawsBridge: Bool { blob != nil && (joined || frost < 0.999) }

        // Largest scale at which all four list corners remain on the
        // morphing surface. The rows are inset from the outer pane.
        func fit(content: CGSize) -> Double {
            let hx = rect.width / 2, hy = rect.height / 2
            let r = max(0, min(radius, hx, hy))
            func fits(_ factor: Double) -> Bool {
                let dx = content.width / 2 * zoom.width * factor
                let dy = content.height / 2 * zoom.height * factor
                guard dx <= hx + 0.5 && dy <= hy + 0.5 else { return false }
                let qx = dx - hx + r, qy = dy - hy + r
                return qx <= 0 || qy <= 0 || qx * qx + qy * qy <= (r + 0.5) * (r + 0.5)
            }
            if fits(1) { return 1 }
            var lo = 0.2, hi = 1.0
            for _ in 0..<12 {
                let mid = (lo + hi) / 2
                if fits(mid) { lo = mid } else { hi = mid }
            }
            return lo
        }
    }

    func highlight(
        anchor a: CGRect, panel c: CGRect, geo: Geometry, kind: GlassPopupOpening, tuning: GlassTuning
    ) -> GlassHighlight? {
        guard shine.x > 0.004 else { return nil }
        let g = tuning.glow.resolved(for: a.size, morphing: kind == .morph)
        let p = clamp(open.x)
        let wide = chosen == nil && g.cover > 0 ? smooth(0, 1, p) : 0
        let carry = kind == .morph && chosen != nil && tuning.morph.closeSoft > 0.5 && !isOpening
        let home = carry ? 1 - smooth(0, 1, p) : 0
        let reach = g.radius(height: a.height, progress: spread.x, choice: chosen != nil)
        let radius = mix(
            mix(reach, min(reach, a.height * tuning.morph.closeGlowReach), home),
            max(reach, g.cover * hypot(geo.rect.width, geo.rect.height)), wide)
        let amount = shine.x * g.amount * (chosen != nil && !carry ? smooth(min(g.selectLeave, 0.99), 1, p) : 1)
        let target = chosen ?? CGPoint(x: a.midX, y: a.midY)
        let origin = geo.drawsBridge ? geo.anchor : geo.rect
        let x = mix(mix(target.x, a.midX, home), geo.rect.midX, wide) - origin.midX
        let y = mix(mix(target.y, a.midY, home), geo.rect.midY, wide) - origin.midY
        return .init(
            point: CGPoint(x: x, y: y), radius: radius, amount: amount, panel: geo.drawsBridge,
            haloAmount: geo.exposure * g.halo)
    }
    func closeLabelFade(_ m: GlassTuning.Morph) -> Double {
        smooth(m.closeLabelEnd, max(m.closeLabel, m.closeLabelEnd + 0.01), clamp(open.x))
    }
    func labelFade(_ opening: GlassPopupOpening, tuning: GlassTuning) -> Double {
        switch opening {
        case .stretch: return 0
        case .grow:
            let n = tuning.menu
            return smooth(n.labelFrom, max(n.labelTo, n.labelFrom + 0.01), clamp(open.x))
        case .morph:
            let m = tuning.morph
            if !isOpening, m.closeLabel > 0 { return closeLabelFade(m) }
            return smooth(0, max(0.001, m.labelOut), clamp(m.carryLabel && isOpening ? calm.x : open.x))
        }
    }

    func geometry(_ a: CGRect, _ c: CGRect, _ layout: GlassPopupLayout, tuning: GlassTuning = .init()) -> Geometry {
        let p = clamp(open.x), r = max(0, layout.radius)
        let g = tuning.stretch, m = tuning.morph, n = tuning.menu
        let rc = (recoil.x * 128).rounded() / 128
        var result = Geometry(rect: c, radius: r, anchor: a)
        switch layout.opening {
        case .stretch:
            let dir: Double = c.minY < a.minY ? -1 : 1
            let edge = dir < 0 ? a.minY : a.maxY
            let panelNear = dir < 0 ? c.maxY : c.minY
            let panelFar = dir < 0 ? c.minY : c.maxY
            let b = clamp(bridge.x, 0, 1.1), hold = b * smooth(0, 0.6, p)
            let jolt = dir * g.panelJolt * rc * smooth(0, 0.35, p)
            let near = mix(edge - dir * 6, panelNear - dir * g.neckPull * b, smooth(0, 0.3, p)) + jolt
            let y = clamp(open.x, -0.04, 1.08)
            let far = mix(edge - dir, panelFar, y) + jolt * 0.5
            let hx = max(0.5, mix(a.width * 0.3, c.width / 2, y) * (1 - 0.012 * rc))
            let hy = max(abs(far - near) / 2, 0.5)
            let small = 1 - smooth(2, 2.4, a.width / max(1, a.height))
            let k = max(mix(g.neckSoftness, g.smallNeckSoftness, small) * b * smooth(0, 90, dir * (far - edge)), 0.05)
            let anchor = a.insetBy(dx: 1.5 * hold - 3.2 * rc, dy: 2 * rc - hold)
                .offsetBy(dx: 0, dy: dir * (g.triggerSag * hold - g.triggerJolt * rc))
            result.anchor = anchor
            result.rect = CGRect(
                x: mix(a.midX, c.midX, p) - hx, y: (near + far) / 2 - hy, width: hx * 2, height: hy * 2)
            result.radius = min(mix(r, r * 1.8, b), hx, hy)
            let neck = max(
                a.width * mix(0.2, 0.6, clamp(b)), small * a.height * mix(g.smallNeck, g.smallNeckWide, clamp(b)))
            result.blob = GlassBlob(
                bounds: result.rect.offsetBy(dx: -anchor.midX, dy: -anchor.midY), radius: result.radius, softness: k,
                neck: CGPoint(x: 0, y: neck), fade: small * clamp(g.smallEdgeFade), tint: 0.6, blur: 10.25)
            result.blob?.fadeReach = g.smallEdgeReach
            result.joined = k > 2 * max(dir * (near - (anchor.midY + dir * anchor.height / 2)), 0)
            result.frost = (1 - smooth(0, 0.35, clamp(b))) * smooth(0.35, 0.8, p)
            result.ride.height = 0.75 * jolt
            result.exposure = smooth(0, 48, dir * (far - edge))
        case .morph:
            let tall = abs(c.height - a.height) >= abs(c.width - a.width)
            let lead = open.x, follow = cross.x
            let way: Double = layout.from == .top ? 1 : -1
            let lean = clamp(1 - m.pinch * (lead - follow), 0.5, 1.3)
            let seed = mix(min(a.width, a.height), a.width, clamp(m.seed))
            let w = max(2, mix(seed, c.width, tall ? follow : lead) * (tall ? lean : 1))
            let h = max(2, mix(a.height, c.height, tall ? lead : follow) * (tall ? 1 : lean))
            let x = mix(a.midX, c.midX, tall ? follow : lead)
            result.anchor = a.offsetBy(dx: 0, dy: way * m.throw * rc)
            let y = mix(result.anchor.midY, c.midY, tall ? lead : follow) - way * m.drop * (p - min(drop.x, p))
            result.rect = CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h)
            result.radius = min(w / 2, h / 2, mix(min(w, h) / 2, r, smooth(min(m.cornersFrom, 0.99), 1, clamp(calm.x))))
            let fx = w / max(1, c.width), fy = h / max(1, c.height), even = sqrt(fx * fy)
            func zoom(_ f: Double) -> Double {
                mix(1, clamp(even * clamp(f / even, 1 / 1.06, 1.06), 0.1, 1.5), clamp(m.zoom))
            }
            result.zoom = CGSize(width: zoom(fx), height: zoom(fy))
            result.exposure = smooth(0, 48, max(w - a.width, h - a.height))
            if m.fitContent
                && (abs(open.x - 1) > 0.001 || abs(cross.x - 1) > 0.001 || calm.x < 0.999 || drop.x < 0.9995)
            {
                let inset = min(16, max(0, c.width / 4), max(0, c.height / 4))
                let fit = result.fit(content: c.insetBy(dx: inset, dy: inset).size)
                result.zoom.width *= fit
                result.zoom.height *= fit
            }
            result.edgeBlur =
                max(0, m.edgeSoft) * result.exposure * (1 - smooth(0, max(0.01, m.edgeSharpAt), clamp(calm.x)))
            result.blur = m.contentBlur * (1 - smooth(0, 1, clamp(calm.x)))
            result.frost = smooth(m.frostFrom, max(m.frostTo, m.frostFrom + 0.01), clamp(calm.x))
            if m.melt > 0 { result.frost *= smooth(0, 0.5, result.exposure) }
            if (m.gooey > 0.5 || m.melt > 0) && result.frost < 1 {
                let softness = m.gooey > 0.5 ? m.softness : m.melt * result.exposure
                result.blob = GlassBlob(
                    bounds: result.rect.offsetBy(dx: -result.anchor.midX, dy: -result.anchor.midY),
                    radius: result.radius, softness: max(0.05, softness))
            }
        case .grow:
            let apartY = c.minY >= a.maxY - 0.5 || c.maxY <= a.minY + 0.5
            let apartX = c.minX >= a.maxX - 0.5 || c.maxX <= a.minX + 0.5
            let offX = abs(c.midX - a.midX) / max(1, c.width), offY = abs(c.midY - a.midY) / max(1, c.height)
            let yAxis = apartY == apartX ? offY >= offX : apartY
            func axis(
                _ c0: Double, _ h0: Double, _ c1: Double, _ h1: Double, _ edge: Double, _ scale: Double
            ) -> (Double, Double) {
                let dh = h1 - h0
                let w = clamp(abs(c1 - c0) / max(abs(dh), 1))
                let q = mix(edge, scale, w)
                let mid = c0 + (c1 - c0) * edge + w * (c1 < c0 ? -1 : 1) * dh * (edge - q)
                return (mid, max(h0 + dh * q, 0.5))
            }
            let (x, hx) = axis(
                a.midX, a.width / 2, c.midX, c.width / 2, yAxis ? edgeX.x : edgeA.x, yAxis ? sizeX.x : sizeA.x)
            let (y, hy) = axis(
                a.midY, a.height / 2, c.midY, c.height / 2, yAxis ? edgeA.x : edgeX.x, yAxis ? sizeA.x : sizeX.x)
            result.rect = CGRect(x: x - hx, y: y - hy, width: hx * 2, height: hy * 2)
            let half = min(hx, hy)
            let own = mix(min(a.width, a.height) / 2, min(r, half), p)
            let rounded = min(half, max(own, 2 * n.round * half))
            result.radius = min(half, mix(rounded, own, smooth(n.roundFrom, max(n.roundUntil, n.roundFrom + 0.01), p)))
            let far = clamp((p - n.contentZoomFrom) / max(1 - n.contentZoomFrom, 0.01))
            let z = 1 + n.contentZoom * pow(1 - far, 1.5)
            result.zoom = CGSize(width: z, height: z)
            if yAxis {
                result.ride.height = (c.midY < a.midY ? -1 : 1) * (z - 1) * c.height / 2
            } else {
                result.ride.width = (c.midX < a.midX ? -1 : 1) * (z - 1) * c.width / 2
            }
            result.exposure = smooth(0, 48, max(2 * hx - a.width, 2 * hy - a.height))
            result.blur = n.contentBlur * (1 - out)
            result.frost = smooth(n.frostFrom, max(n.frostTo, n.frostFrom + 0.01), p)
        }
        return result
    }
}
