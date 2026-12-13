import SwiftUI
import XCTest
@testable import LiquidGlass

final class SurfaceCanvasTests: XCTestCase {
    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> [UInt8] {
        let data = try XCTUnwrap(image.dataProvider?.data)
        let p = try XCTUnwrap(CFDataGetBytePtr(data)) + y * image.bytesPerRow + x * 4
        return [p[2], p[1], p[0], p[3]]
    }
    private var rect: CGRect { CGRect(x: 42, y: 44, width: 180, height: 74) }

    @MainActor func testGeometryAndOpticalOverrides() async {
        let area = CGRect(x: 12, y: 47, width: 108, height: 38)
        let canvas = GlassSurfaceSpec(width: 207, height: 184, unit: 0.5) { _, _ in nil }
        var lens = GlassSurfaceLens(
            rect: area, corners: .init(topLeft: 2, topRight: 6, bottomRight: 12, bottomLeft: 20),
            optics: .init(borderColor: .black, borderWidth: 2, outlineColor: .blue, outlineAlpha: 0.2, outlineWidth: 1))
        lens.bodyX = -4
        lens.droplet = .init(x: 59, radius: 15, softness: 2)
        lens.droplets = (0...5).map { GlassDrop(x: Double($0) * 6, y: 2, radius: 3, softness: 1) }
        lens.blob = GlassBlob(
            bounds: .init(x: -48, y: 32, width: 96, height: 68), radius: 14, softness: 9,
            neck: CGPoint(x: 4, y: 6), fade: 0.32, tint: 0.73, blur: 8, color: .red, bendCurve: 1.4, bendDepth: 0.8,
            borderAlpha: 0.45, borderWidth: 2.25, borderShade: 0.4, saturation: 0.62, fadeReach: 0.33)
        lens.glow = GlassHighlight(
            point: CGPoint(x: 20, y: 15), radius: 40, amount: 0.6, spill: 0.25, panel: true, haloAmount: 0.39)
        lens.refraction = .init(
            refract: 17, magnify: -0.1, dispersion: 0.6, blurMix: 0.65,
            bezel: .init(depth: 7, bend: -6, zoom: 1.4, split: 0.45, shine: 0.55)
        ) { _, _ in false }
        lens.strength = 0.67
        lens.shadow = 0.3
        lens.shadowOffset = 8
        let region = CGRect(x: 0, y: 0, width: 207, height: 184)
        let f = lens.frame(canvas, scale: 2, theme: .light, surface: nil, tuning: .init(), light: .init())
        let u = lens.uniforms(f, backdrop: region, viewport: region.size)
        XCTAssertEqual(f.canvas, region)
        XCTAssertEqual(u.uHalf, vec(108, 38))
        XCTAssertEqual(u.uCenter, vec(area.midX * 2, area.midY * 2))
        XCTAssertEqual(u.uCorners, vec(4, 12, 24, 37))
        XCTAssertEqual(u.uFieldCorners, vec(14, 14, 24, 37))
        XCTAssertEqual(u.uBodyX, vec(-8))
        XCTAssertEqual(u.uDrop, vec(118, 30, 4))
        XCTAssertEqual(u.uDropCount.x, 4)
        XCTAssertEqual(u.uDrops.3, vec(36, 4, 6, 2))
        XCTAssertEqual(u.uBlobMat, vec(0.73, 16, 1.4, 0.28))
        XCTAssertEqual(u.uBlobLine, vec(4.5, 0.45, 1, 0.4))
        XCTAssertEqual(u.uBlobLook.w, 0.62)
        XCTAssertEqual(u.uBlobFade, vec(0.32, 0.33))
        XCTAssertEqual(u.uBlobNeck, vec(8, 12))
        XCTAssertEqual(u.uGlow, vec(40, 30, 80, 0.6))
        XCTAssertEqual(u.uGlowHalo, vec(2, 0.39))
        XCTAssertEqual(u.uGlowBlob.x, 0.25)
        XCTAssertEqual(u.uBezel, vec(14, -12, 1.4, 0.45))
        XCTAssertEqual(u.uBezelShine.x, 0.55)
        XCTAssertEqual(u.uMag.x, -0.1)
        XCTAssertEqual(u.uShadow.x, 0.201, accuracy: 0.00001)
        XCTAssertEqual(u.uBorderWidth.x, 6)
        XCTAssertEqual(u.uOutlineWidth.x, 2)
        XCTAssertEqual(u.uFrostMix.x, 0.65)
        XCTAssertEqual(u.uShadowOffset.x, 8)
        lens.refraction?.radial = 0.025
        lens.refraction?.bezel = nil
        lens.band = 26
        let r = lens.uniforms(f, backdrop: region, viewport: .init(width: 440, height: 810))
        XCTAssertEqual(r.uRadial, vec(22, 40.5))
        XCTAssertEqual(r.uBand.x, 26)
    }

    @MainActor func testReuseFrontReflectionAndControllerLifecycle() async throws {
        let handle = GlassCanvasController(), light = GlassCanvasController()
        var rebuilds = [Bool](), rim = [Double](), draws = 0
        let source = CGRect(x: 0, y: 0, width: 264, height: 184)
        var item = GlassSurfaceLens(rect: rect)
        item.strength = 0
        var fresh = true
        item.refraction = .init(refract: 0, dispersion: 0, blurCenter: 0, blurEdge: 0, hasForeground: true) {
            back, front in
            if fresh {
                back.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
                back.fill(source)
                front?.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
                front?.fill(source)
            }
            return fresh
        }
        item.reflection = .init(height: 100) { ctx, amount in
            rim.append(amount)
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(source.insetBy(dx: -amount, dy: -amount))
        }
        item.lightOf = light
        var spec = GlassSurfaceSpec(width: source.width, height: source.height, unit: 0.5) { refresh, theme in
            rebuilds.append(refresh)
            return item
        }
        spec.drawn = { draws += 1 }
        let first = try XCTUnwrap(handle.render(spec))
        XCTAssertEqual(first.width, 528)
        XCTAssertEqual(first.height, 368)
        let before = try XCTUnwrap(handle.surfaceStorage?.back)
        XCTAssertLessThan(try pixel(first, 264, 162)[1], 15)
        XCTAssertGreaterThan(try pixel(first, 264, 162)[2], 245)
        XCTAssertEqual(try pixel(first, 24, 24)[3], 0)
        fresh = false
        item.refraction?.frost = 1
        let second = try XCTUnwrap(handle.render(spec))
        XCTAssertTrue(before === handle.surfaceStorage?.back)
        XCTAssertEqual(try pixel(second, 264, 162), [0, 255, 0, 255])
        XCTAssertEqual(rebuilds, [true, false])
        XCTAssertEqual(rim.count, 1)
        XCTAssertEqual(rim[0], 55, accuracy: 0.00001)
        light.light(at: .zero, glow: .init(radius: 30, amount: 0.8))
        XCTAssertTrue(light.lit)
        handle.invalidate()
        fresh = true
        let third = try XCTUnwrap(handle.render(spec, scale: 1))
        XCTAssertEqual(third.width, 264)
        XCTAssertEqual(rebuilds.last, true)
        XCTAssertEqual(rim.count, 2)
        XCTAssertEqual(draws, 3)
        XCTAssertEqual(handle.stats().renders, 3)
        XCTAssertTrue(before !== handle.surfaceStorage?.back)
        XCTAssertGreaterThan(try pixel(first, 264, 162)[2], 245)
        light.light(amount: 0)
        XCTAssertFalse(light.lit)
        spec.width = .nan
        XCTAssertNil(handle.render(spec))
        spec.width = 264
        spec.visible = false
        XCTAssertNil(handle.render(spec))
        spec.visible = true
        var count = 0
        await handle.drive { dt in
            XCTAssertGreaterThanOrEqual(dt, 0)
            count += 1
            return count < 3
        }.value
        XCTAssertEqual(count, 3)
        handle.dispose()
        XCTAssertNil(handle.surfaceStorage)
        XCTAssertNil(handle.render(spec))
    }

    @MainActor func testCroppedPaintKeepsCanvasCoordinates() async throws {
        let controller = GlassCanvasController()
        let full = CGRect(x: 0, y: 0, width: 512, height: 360)
        var item = GlassSurfaceLens(rect: CGRect(x: 260, y: 205, width: 92, height: 62))
        item.strength = 0
        var sizes = [CGSize]()
        item.refraction = .init(refract: 0, dispersion: 0, blurCenter: 0, blurEdge: 0) { ctx, front in
            XCTAssertNil(front)
            sizes.append(CGSize(width: ctx.width, height: ctx.height))
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(full)
            ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
            ctx.fill(CGRect(x: 265, y: 207, width: 49, height: 32))
            return true
        }
        let spec = GlassSurfaceSpec(width: full.width, height: full.height) { _, _ in item }
        let a = try XCTUnwrap(controller.render(spec))
        item.refraction?.part = true
        let b = try XCTUnwrap(controller.render(spec))
        XCTAssertGreaterThan(sizes[0].width, sizes[1].width)
        XCTAssertGreaterThan(sizes[0].height, sizes[1].height)
        XCTAssertEqual(try pixel(a, 590, 450), try pixel(b, 590, 450))
        XCTAssertEqual(try pixel(a, 640, 490), try pixel(b, 640, 490))
        XCTAssertGreaterThan(try pixel(b, 590, 450)[2], 248)
        XCTAssertGreaterThan(try pixel(b, 640, 490)[0], 248)
        item.refraction?.blur = 2
        _ = try XCTUnwrap(controller.render(spec))
        XCTAssertEqual(sizes.first, sizes.last)
        item.refraction?.blur = 0
        item.droplet = .init(x: 40, radius: 8)
        _ = try XCTUnwrap(controller.render(spec))
        XCTAssertEqual(sizes.first, sizes.last)
    }

    @MainActor func testContinuationUsesWindowCoordinatesAndDoesNotInheritFlash() async throws {
        let left = GlassCanvasController(), right = GlassCanvasController()
        var lens = GlassSurfaceLens(rect: rect)
        lens.bodyX = 12
        var spec = GlassSurfaceSpec(width: 264, height: 184) { _, _ in lens }
        spec.origin = CGPoint(x: 22, y: 33)
        _ = try XCTUnwrap(left.render(spec))
        left.light(at: CGPoint(x: 12, y: -8), amount: 0.8, glow: .init(radius: 24, amount: 0.4))
        lens.lightOf = left
        spec.origin = CGPoint(x: 84, y: 61)
        _ = try XCTUnwrap(right.render(spec))
        let source = try XCTUnwrap(left.surfaceCenter)
        let destination = try XCTUnwrap(right.surfaceCenter)
        let shared = right.lighting(for: lens, at: destination)
        XCTAssertEqual(shared.amount, 0.8)
        XCTAssertNil(shared.glow)
        XCTAssertEqual(shared.point.x + destination.x, source.x + 12)
        XCTAssertEqual(shared.point.y + destination.y, source.y - 8)
        XCTAssertEqual(shared.point, CGPoint(x: -50, y: -36))
        left.dispose()
        XCTAssertEqual(right.lighting(for: lens, at: destination).amount, 0)
    }

    @MainActor func testFlatSurfacePreservesPanelCutoutAndSeparateDrops() async throws {
        let spec = GlassSurfaceSpec(width: 240, height: 120) { _, _ in nil }
        var lens = GlassSurfaceLens(
            rect: CGRect(x: 22, y: 38, width: 60, height: 44),
            corners: .init(topLeft: 0, topRight: 0, bottomRight: 16, bottomLeft: 16), color: .red)
        lens.blob = GlassBlob(
            bounds: CGRect(x: 24, y: -35, width: 80, height: 70), radius: 12, softness: 8,
            tint: 0.4, color: .blue)
        lens.droplets = [GlassDrop(x: 126, y: 0, radius: 14)]
        lens.droplet = GlassDrop(x: 164, radius: 12)
        func render() throws -> CGImage {
            let frame = lens.frame(spec, scale: 1, theme: .light, surface: .white, tuning: .init(), light: .init())
            let renderer = ImageRenderer(
                content: FlatGlassSurface(frame: frame, opaque: true, horizontalDrop: lens.droplet))
            renderer.scale = 1
            let image = try XCTUnwrap(renderer.cgImage)
            let context = try XCTUnwrap(SurfaceStorage.context(.init(x: 0, y: 0, width: 240, height: 120), scale: 1))
            context.translateBy(x: 0, y: 120)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(x: 0, y: 0, width: 240, height: 120))
            return try XCTUnwrap(context.makeImage())
        }
        let full = try render()
        XCTAssertEqual(try pixel(full, 52, 60)[3], 255)
        XCTAssertGreaterThan(try pixel(full, 52, 60)[0], 230)
        XCTAssertEqual(try pixel(full, 24, 40)[3], 255)
        XCTAssertEqual(try pixel(full, 24, 80)[3], 0)
        XCTAssertGreaterThan(try pixel(full, 110, 60)[2], 235)
        for x in [178, 216] { XCTAssertEqual(try pixel(full, x, 60)[3], 255) }
        lens.blob?.excludesBody = true
        let cut = try render()
        XCTAssertEqual(try pixel(cut, 52, 60)[3], 0)
        XCTAssertEqual(try pixel(cut, 79, 60)[3], 0)
        XCTAssertEqual(try pixel(cut, 104, 60)[3], 255)
    }

    #if os(macOS)
    @MainActor func testMountedSurfaceRelightsRepaintsAndStops() async throws {
        _ = NSApplication.shared
        final class Log {
            var steps = 0, paints = 0, reflections = 0
            var refresh: [Bool] = []
        }
        let log = Log()
        let handle = GlassCanvasController()
        let area = rect
        var spec = GlassSurfaceSpec(
            width: 264, height: 184,
            step: { dt, still in
                XCTAssertFalse(still)
                XCTAssertGreaterThan(dt, 0)
                log.steps += 1
                return log.steps < 3
            }
        ) { refresh, _ in
            log.refresh.append(refresh)
            return GlassSurfaceLens(
                rect: area,
                refraction: .init { ctx, _ in
                    log.paints += 1
                    ctx.setFillColor(gray: 0.65, alpha: 1)
                    ctx.fill(CGRect(x: 0, y: 0, width: 264, height: 184))
                    return true
                },
                reflection: .init(height: 50) { c, _ in
                    log.reflections += 1
                    c.setFillColor(gray: 0.4, alpha: 1)
                    c.fill(area)
                })
        }
        spec.button = true
        spec.pressArea = CGRect(x: 104, y: 52, width: 58, height: 60)
        let view = GlassSurfaceCanvas(spec, controller: handle).environment(\.scenePhase, .active)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: .init(x: -4000, y: -4000, width: 264, height: 184),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        func mouse(_ event: NSEvent.EventType, _ x: Double) throws {
            let ev = try XCTUnwrap(
                NSEvent.mouseEvent(
                    with: event, location: CGPoint(x: x, y: 108),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber,
                    context: nil, eventNumber: 1, clickCount: 1, pressure: event == .leftMouseUp ? 0 : 1))
            NSApplication.shared.sendEvent(ev)
        }
        for _ in 0..<100 where log.steps < 3 { try await Task.sleep(for: .milliseconds(15)) }
        try await Task.sleep(for: .milliseconds(180))
        XCTAssertEqual(log.steps, 3)
        let paints = log.paints, rims = log.reflections, frames = handle.stats().renders
        XCTAssertGreaterThan(paints, 1)
        XCTAssertGreaterThanOrEqual(rims, 1)
        handle.light(at: .zero, amount: 0.5)
        for _ in 0..<50 where handle.stats().renders == frames { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertGreaterThan(handle.stats().renders, frames)
        XCTAssertEqual(log.paints, paints)
        handle.light(amount: 0)
        handle.surroundingsChanged(moving: true)
        handle.repaint()
        for _ in 0..<50 where log.paints == paints { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertGreaterThan(log.paints, paints)
        XCTAssertEqual(log.refresh.last, false)
        XCTAssertEqual(log.reflections, rims)
        let refreshed = log.paints
        handle.surroundingsChanged()
        for _ in 0..<50 where log.reflections == rims { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(log.reflections, rims + 1)
        XCTAssertEqual(log.paints, refreshed)
        handle.invalidate()
        for _ in 0..<50 where log.steps < 4 { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertEqual(log.steps, 4)
        XCTAssertGreaterThanOrEqual(log.refresh.filter { $0 }.count, 2)
        try mouse(.leftMouseDown, 70)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertFalse(handle.lit)
        try mouse(.leftMouseUp, 70)
        try await Task.sleep(for: .milliseconds(50))
        try mouse(.leftMouseDown, 146)
        for _ in 0..<50 where !handle.lit { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertTrue(handle.held)
        XCTAssertTrue(handle.lit)
        XCTAssertEqual(handle.surfaceLight.point, CGPoint(x: 14, y: -5))
        try mouse(.leftMouseUp, 220)
        for _ in 0..<50 where handle.held { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertFalse(handle.held)
        window.contentView = nil
        for _ in 0..<100 where handle.lit { try await Task.sleep(for: .milliseconds(15)) }
        XCTAssertFalse(handle.lit)
        handle.dispose()
        let final = handle.stats()
        handle.repaint()
        handle.surroundingsChanged()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(final, handle.stats())
    }
    #endif
}
