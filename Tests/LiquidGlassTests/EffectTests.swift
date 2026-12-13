import SwiftUI
import XCTest
import Metal
@testable import LiquidGlass

final class EffectTests: XCTestCase {
    let bounds = CGRect(x: 60, y: 25, width: 402, height: 874)
    let button = CGRect(x: 180, y: 673, width: 162, height: 52)

    func testBandAndWaveExposeEveryCornerInEachDirection() {
        let center = CGPoint(x: 201, y: 437)
        let rect = CGRect(x: 130, y: 410, width: 142, height: 54)
        let probes = [
            CGPoint(x: 2, y: 2), CGPoint(x: 400, y: 2), CGPoint(x: 2, y: 872), CGPoint(x: 400, y: 872), center,
        ]
        for side in SweepFrom.allCases {
            var s = SweepOptions(from: side)
            s.under = rect
            let start = GlassWaveFrame(size: bounds.size, at: rect, options: s, time: 0)
            let end = GlassWaveFrame(size: bounds.size, at: rect, options: s, time: s.wave.duration)
            let startBand = GlassBand(
                size: bounds.size, scale: 2, point: center, options: s, time: 0, dark: false, phase: .init())
            var endBand = startBand
            endBand.phase = .init(progress: 1)
            for p in probes {
                XCTAssertTrue(start.mask().contains(p, eoFill: true), "\(side) \(p)")
                XCTAssertFalse(end.mask().contains(p, eoFill: true), "\(side) \(p)")
                XCTAssertTrue(startBand.mask().contains(p, eoFill: true), "\(side) \(p)")
                XCTAssertFalse(endBand.mask().contains(p, eoFill: true), "\(side) \(p)")
            }
            if side == .center {
                XCTAssertEqual(start.keepOpacity, 1)
                XCTAssertEqual(startBand.keepOpacity, 1)
                XCTAssertEqual(end.keepOpacity, 0)
                XCTAssertEqual(endBand.keepOpacity, 0)
            }
        }
    }
    func testHandOffAndPhaseLengths() {
        var s = SweepOptions(look: .band, colors: [.orange, .blue])
        s.beat = 40
        s.sink = 0.8
        var t = SweepTimeline(settings: s)
        t.fromDrag = 0.5
        XCTAssertEqual(t.initial.gather, s.drag / 8, accuracy: 1e-7)
        XCTAssertEqual(t.initial.haze, s.dragHaze / 8, accuracy: 1e-7)
        XCTAssertEqual(t.waitAfterWork(ms: 50), s.gather - 50 + s.beat)
        XCTAssertEqual(t.waitAfterWork(ms: 2500), s.beat)
        XCTAssertEqual(t.waiting(ms: 0), t.initial)
        XCTAssertEqual(t.waiting(ms: 2000).gather, t.snapping(ms: 0).gather, accuracy: 1e-7)
        XCTAssertEqual(t.snapping(ms: t.snapLength).gather, t.running(ms: 0).gather, accuracy: 1e-7)
        XCTAssertLessThan(t.scale(lean: t.peak), t.scale(lean: t.initial.gather))
        XCTAssertEqual(t.scale(lean: t.initial.gather), 1)
        XCTAssertGreaterThan(t.running(ms: 100).ring, 0)
        XCTAssertEqual(t.running(ms: s.run).strength, 0)
        XCTAssertEqual(t.running(ms: s.run).progress, 1)
        XCTAssertEqual(t.running(ms: s.run).ring, 0)
        XCTAssertEqual(t.duration, s.run / 1000)
        s.hold = 2
        s.strike = 1
        XCTAssertEqual(SweepTimeline(settings: s).snapLength, 0)
        XCTAssertEqual(GATHER.sample(ms: GATHER.attack).gather, 1)
        XCTAssertEqual(GATHER.sample(ms: GATHER.attack + GATHER.run), .init())
    }
    func testSlideBulgeAndConfirmationThresholds() {
        var s = SlideSpringState()
        func layout() -> SlideGeometry { .init(width: 320, height: 64, state: s, dragging: false) }
        let rest = layout()
        XCTAssertEqual(rest.outline(fill: false).boundingRect, CGRect(x: 0, y: 0, width: 320, height: 64))
        XCTAssertEqual(rest.outline(fill: true).boundingRect, CGRect(x: 4, y: 4, width: 56, height: 56))
        s.swell.x = 1
        s.x.x = 128
        s.tail.x = 96
        s.x.velocity = 600
        let moving = layout()
        XCTAssertGreaterThan(moving.outline(fill: false).boundingRect.height, 64)
        XCTAssertGreaterThan(moving.outline(fill: true).boundingRect.height, 56)
        XCTAssertGreaterThan(moving.scaleX, 1)
        XCTAssertLessThan(moving.scaleY, 1)
        XCTAssertEqual(moving.progress, 0.5)
        XCTAssertFalse(SlideSpringState.shouldConfirm(49.9, travel: 100, threshold: 0.9, velocity: 10000))
        XCTAssertTrue(SlideSpringState.shouldConfirm(50, travel: 100, threshold: 0.9, velocity: 600))
        XCTAssertFalse(SlideSpringState.shouldConfirm(89.9, travel: 100, threshold: 0.9, velocity: 599.9))
        XCTAssertTrue(SlideSpringState.shouldConfirm(90, travel: 100, threshold: 0.9, velocity: 0))
        XCTAssertFalse(SlideSpringState.shouldConfirm(5, travel: 0, threshold: 0, velocity: 20))
        s.x.x = -30
        XCTAssertGreaterThan(layout().scaleY, 1)
        s.x.x = 256
        s.collapse.x = 1
        s.swell.x = 0
        s.x.velocity = 0
        XCTAssertEqual(layout().outline(fill: false).boundingRect.width, 64)
        XCTAssertEqual(layout().labelOpacity, 0)
    }

    @MainActor private func solid(_ red: CGFloat, _ blue: CGFloat, size: Int = 128) throws -> CGImage {
        let c = try XCTUnwrap(
            CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8,
                bytesPerRow: size * 4, space: GlassRenderer.space, bitmapInfo: GlassRenderer.format))
        c.setFillColor(red: red, green: 0, blue: blue, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: size, height: size))
        return try XCTUnwrap(c.makeImage())
    }
    /// Values sampled from waveFront in the original model at 380 × 386.
    @MainActor func testLocalWaveGeometryAndHandover() async throws {
        let first = try solid(1, 0), second = try solid(0, 1)
        let size = CGSize(width: 380, height: 386)
        let probes: [(SweepFrom, Double, Double, Double)] = [
            (.center, 4.18, 424.7066143078, 1.3705666161),
            (.bottom, 3.62, 269.1191145131, 1.2936060524),
            (.left, 3.62, 303.5171229621, 1.3379389763),
        ]
        for (from, duration, radius, clearAt) in probes {
            let rect =
                from == .center
                ? CGRect(x: 167, y: 31, width: 46, height: 46) : CGRect(x: 21, y: 317, width: 338, height: 48)
            let wave = GlassWave(before: first, after: second, progress: 0.18, from: from, source: rect)
            func frame(_ p: Double) -> GlassWaveFrame { wave.frame(size: size, radius: 38, progress: p) }
            let sample = frame(0.18)
            XCTAssertEqual(sample.factor, 0.6618649424686827, accuracy: 1e-9)
            XCTAssertEqual(sample.style.duration, duration, accuracy: 1e-8)
            XCTAssertEqual(sample.radius, radius, accuracy: 0.002)
            XCTAssertEqual(sample.ox, 287.06762937, accuracy: 1e-6)
            XCTAssertEqual(sample.oy, from == .center ? 81.587642 : 515.21085, accuracy: 1e-6)
            XCTAssertEqual(sample.style.cornerRadius * sample.factor, 38, accuracy: 0.0001)
            XCTAssertEqual(sample.handover, 0)
            XCTAssertEqual(frame((clearAt + 0.06) / duration).handover, 0.5, accuracy: 0.0001)
            XCTAssertEqual(frame((clearAt + 0.13) / duration).handover, 0)
        }
        for axis in SweepFrom.allCases {
            let rect = CGRect(x: 32, y: 25, width: 120, height: 36)
            let wave = GlassWave(before: first, after: second, progress: 0.5, from: axis, source: rect, scale: 2.5)
            let state = wave.frame(size: size, radius: 0, progress: 0.5)
            XCTAssertEqual(state.factor, 2.5)
            XCTAssertEqual(
                state.ox * state.factor, axis == .right ? size.width - rect.midX : rect.midX, accuracy: 0.001)
            XCTAssertEqual(state.oy * state.factor, axis == .top ? size.height - rect.midY : rect.midY, accuracy: 0.001)
        }
    }

    @MainActor func testStandAlonePalettesAndStops() async throws {
        XCTAssertNil(SweepColorSet.kit.colors)
        for set in SweepColorSet.allCases { XCTAssertEqual(set.swatches.count, 4) }
        let mono = GlassWavePalette.single(Color(glassHex: 0x0000ff))
        XCTAssertEqual(mono.colors.count, 4)
        XCTAssertEqual(mono.ahead.rgba(false).x, 0.45, accuracy: 0.001)
        XCTAssertEqual(mono.behind.rgba(false).z, 0.7, accuracy: 0.001)
        XCTAssertEqual(SweepOptions.landing.beat, 380)
        for count in [0, 1, 2, 4, 7, 9, 12] {
            var options = SweepOptions(from: .center)
            options.wave.palette = GlassWavePalette(
                colors: Array(repeating: .red, count: count), ahead: .green, behind: .blue)
            let frame = GlassWaveFrame(size: bounds.size, at: button, options: options, time: 0.5)
            let u = frame.uniforms(pixels: bounds.size, dark: false, texture: true, same: false)
            XCTAssertEqual(u.uPalCount.x, Float(count == 0 ? 7 : min(9, count)))
            if count > 0 {
                XCTAssertEqual(u.uAhead, okLab(Color.green.rgba(false)))
                XCTAssertEqual(u.uBehind, okLab(Color.blue.rgba(false)))
            }
        }
    }

    @MainActor func testWavePlayerScrubCancelResumeAndFinish() async throws {
        let player = GlassWavePlayer()
        let style = SweepWave.lab(from: .center)
        var finishes = 0
        player.play(style: style) { finishes += 1 }
        XCTAssertTrue(player.isPlaying)
        player.scrub(0.38)
        XCTAssertFalse(player.isPlaying)
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(player.progress, 0.38)
        XCTAssertEqual(finishes, 0)
        player.play(style: style, speed: 5, startingAt: player.progress, reducedMotion: true) { finishes += 1 }
        for _ in 0..<100 where player.isPlaying { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertEqual(player.progress, 1)
        XCTAssertEqual(finishes, 1)
        player.play(style: style, speed: 5) { finishes += 1 }
        player.reset()
        XCTAssertEqual(player.progress, 0)
        XCTAssertFalse(player.isPlaying)
        XCTAssertEqual(finishes, 1)
        player.scrub(.nan)
        XCTAssertEqual(player.progress, 0)
    }

    @MainActor func testPageExclusionOnlyChangesTheLocalControlAndItsShadow() async throws {
        let backdrop = try solid(0, 1), page = try solid(1, 0)
        let region = CGRect(x: 60, y: 55, width: 128, height: 128)
        let source = GlassSource(bounds: CGRect(x: 10, y: 20, width: 200, height: 200), color: .blue) { backdrop }
        let button = CGRect(x: 16, y: 8, width: 28, height: 18)
        let image = try XCTUnwrap(PageCapture.excluding(button, from: page, region: region, background: source))
        let bytes = try XCTUnwrap(image.dataProvider?.data)
        let pointer = try XCTUnwrap(CFDataGetBytePtr(bytes))
        func blue(_ x: Int, _ y: Int) -> UInt8 { pointer[y * image.bytesPerRow + x * 4] }
        XCTAssertEqual(blue(30, 18), 255)
        XCTAssertEqual(blue(46, 30), 255)
        XCTAssertEqual(blue(4, 100), 0)
        XCTAssertEqual(blue(80, 18), 0)
        XCTAssertNil(PageCapture.excluding(.zero, from: page, region: region, background: source))
        XCTAssertNil(
            PageCapture.excluding(button.offsetBy(dx: 160, dy: 0), from: page, region: region, background: source))
    }
    @MainActor func testManualLeanFreezesRefreshAndIgnoresOldHandles() async throws {
        let page = GlassSweepController()
        XCTAssertFalse(page.canGather)
        page.bounds = bounds
        let source = try XCTUnwrap(GlassPicture(try solid(1, 0), sigma: 0, scale: 1))
        var captures = 0
        page.capture = { _ in
            captures += 1
            return source
        }
        XCTAssertTrue(page.canGather)
        page.warmLean()
        let point = CGPoint(x: 90, y: 55)
        let a = try XCTUnwrap(page.leanPage(at: point, refreshInterval: 0, automaticOverlay: false))
        XCTAssertEqual(page.turn?.automaticOverlay, false)
        _ = a.canvas
        XCTAssertTrue(a.isActive)
        XCTAssertEqual(page.turn?.at.origin, CGPoint(x: 30, y: 30))
        XCTAssertEqual(page.turn?.sample(0), .init())
        XCTAssertEqual(captures, 1)
        a.lean(4)
        a.ripple(1.5, strength: 3)
        a.ripple(.nan, strength: 0)
        a.lean(.infinity)
        XCTAssertEqual(page.turn?.sample(500), .init(gather: 2, haze: 1, front: 1, ring: 2))
        a.lean(0.6, haze: 0.15)
        a.ripple(0.4, strength: 0.7)
        XCTAssertEqual(page.turn?.sample(600), .init(gather: 0.6, haze: 0.15, front: 0.4, ring: 0.7))
        XCTAssertTrue(a.refresh())
        XCTAssertEqual(captures, 2)
        a.still()
        page.pageMoved()
        XCTAssertTrue(a.isFrozen)
        XCTAssertFalse(a.refresh())
        XCTAssertEqual(captures, 2)
        let b = try XCTUnwrap(page.leanPage(at: point, refreshInterval: 0.02))
        XCTAssertEqual(page.turn?.automaticOverlay, true)
        b.lean(0.8)
        a.end()
        a.lean(1)
        XCTAssertTrue(b.isActive)
        XCTAssertFalse(a.isActive)
        XCTAssertEqual(page.turn?.sample(0).gather, 0.8)
        try await Task.sleep(for: .milliseconds(120))
        XCTAssertGreaterThan(captures, 3)
        b.still()
        let frozen = captures
        try await Task.sleep(for: .milliseconds(60))
        XCTAssertEqual(captures, frozen)
        b.end()
        XCTAssertFalse(page.isPlaying)
        let manual = try XCTUnwrap(page.leanPage(at: point, refreshInterval: 0))
        manual.lean(0.7)
        let id = try XCTUnwrap(page.gatherPage(at: point))
        XCTAssertEqual(page.turn?.idleGather, 0.7)
        manual.end()
        XCTAssertEqual(page.turn?.id, id)
        page.pageMoved()
        XCTAssertFalse(page.isPlaying)
        page.reduced = true
        XCTAssertFalse(page.canGather)
        XCTAssertNil(page.leanPage(at: point))
        XCTAssertNil(page.gatherPage(at: point))
    }

    @MainActor func testGatherKeepsExclusionsSoftnessAndTopLimit() async throws {
        let controller = GlassSweepController()
        controller.bounds = bounds
        controller.exclusions = [
            CGRect(x: 45, y: 33, width: 30, height: 40), CGRect(x: 800, y: 860, width: 20, height: 25),
        ]
        let backdrop = try solid(0, 1), page = try solid(1, 0)
        let picture = try XCTUnwrap(GlassPicture(page, sigma: 0, scale: 1))
        controller.capture = { _ in picture }
        var options = GlassGatherOptions()
        options.keep = button
        options.soft = 8
        options.keepRadius = 11
        options.above = 85
        options.skip = [.init(x: 140, y: 40, width: 14, height: 22)]
        let id = try XCTUnwrap(controller.gather(at: button, options: options))
        let applied = try XCTUnwrap(controller.turn?.options)
        XCTAssertEqual(applied.keep, button.offsetBy(dx: -60, dy: -25))
        XCTAssertEqual(applied.keepRadius, 11)
        XCTAssertEqual(applied.keepSoftness, 8)
        XCTAssertEqual(applied.above, 60)
        XCTAssertEqual(
            applied.skip, [.init(x: 80, y: 15, width: 14, height: 22), .init(x: 0, y: 8, width: 15, height: 40)])
        controller.adjust(keep: button.offsetBy(dx: 0, dy: 4), for: id)
        XCTAssertEqual(controller.turn?.options.keep, button.offsetBy(dx: -60, dy: -21))
        controller.stop()

        let region = CGRect(x: 60, y: 25, width: 128, height: 128)
        let source = GlassSource(bounds: region, color: .blue) { backdrop }
        let image = try XCTUnwrap(PageCapture.removing(applied.skip, from: page, region: region, background: source))
        let bytes = try XCTUnwrap(image.dataProvider?.data)
        let pointer = try XCTUnwrap(CFDataGetBytePtr(bytes))
        for y in 0..<128 {
            for x in 0..<128 {
                let inside = applied.skip.contains { $0.contains(CGPoint(x: Double(x) + 0.5, y: Double(y) + 0.5)) }
                XCTAssertEqual(pointer[y * image.bytesPerRow + x * 4], inside ? 255 : 0)
            }
        }
    }

    @MainActor func testReflectionThresholdRetargetAndLiveCadence() async throws {
        XCTAssertFalse(GlassMirror.unlike([20, 40, 60, 255], [22, 38, 60, 255]))
        XCTAssertTrue(GlassMirror.unlike([20, 40, 60, 255], [20, 40, 63, 255]))
        let m = GlassMirror()
        func source(_ red: CGFloat, _ blue: CGFloat, _ size: Int = 128) throws -> GlassSource {
            let picture = try solid(red, blue, size: size)
            return GlassSource(bounds: CGRect(x: 0, y: 0, width: size, height: size), color: .white) { picture }
        }
        let a = try source(1, 0), b = try source(0, 1), c = try source(0, 0), larger = try source(1, 0, 144)
        let a0 = try XCTUnwrap(a.texture(live: false)), b0 = try XCTUnwrap(b.texture(live: false))
        let c0 = try XCTUnwrap(c.texture(live: false)), large = try XCTUnwrap(larger.texture(live: false))
        _ = m.sample(a0, source: a, fade: 600, live: false, at: 0)
        XCTAssertFalse(m.isFading)
        XCTAssertTrue(m.sample(b0, source: b, fade: 600, live: false, at: 1) === a0)
        XCTAssertEqual(m.share(at: 1.15), 0.5 - 0.5 * cos(.pi / 4), accuracy: 1e-7)
        let halfway = m.sample(b0, source: b, fade: 600, live: false, at: 1.3)
        XCTAssertEqual(m.share(at: 1.3), 0.5, accuracy: 1e-7)
        XCTAssertFalse(halfway === a0 || halfway === b0)
        let retarget = m.sample(c0, source: c, fade: 600, live: false, at: 1.3)
        XCTAssertFalse(retarget === a0 || retarget === b0 || retarget === c0)
        XCTAssertEqual(m.share(at: 1.3), 0)
        XCTAssertTrue(m.sample(c0, source: c, fade: 600, live: false, at: 2) === c0)
        XCTAssertFalse(m.isFading)
        _ = m.sample(large, source: larger, fade: 600, live: false, at: 3)
        XCTAssertFalse(m.isFading)
        m.reset()
        _ = m.sample(a0, source: a, fade: 600, live: true, at: 0)
        XCTAssertTrue(m.sample(b0, source: b, fade: 600, live: true, at: 0.39) === a0)
        _ = m.sample(b0, source: b, fade: 600, live: true, at: 0.41)
        XCTAssertEqual(m.share(at: 0.51), 0.25, accuracy: 1e-7)
        XCTAssertTrue(m.sample(b0, source: b, fade: 600, live: true, at: 0.82) === b0)
        XCTAssertFalse(m.isFading)
    }
    @MainActor func testLandingSlideShowsSuccessBeforeTheWaveAndKeepsOneCompletion() async throws {
        let picture = try XCTUnwrap(GlassPicture(try solid(1, 0), sigma: 0, scale: 1))
        let page = GlassSweepController()
        page.bounds = bounds
        page.capture = { _ in picture }
        var style = SweepOptions.landing
        XCTAssertTrue(style.coverSource)
        XCTAssertEqual(style.fallbackBeat, 520)
        style.gather = 0
        style.beat = 25
        style.snap = 0
        let source = GlassSweepSource(button, options: style, endingSlide: true)
        XCTAssertNil(source.options.under)
        let id = try XCTUnwrap(page.begin(at: source.frame, options: style))
        XCTAssertNil(page.turn?.options.under)
        let model = GlassActionController()
        var steps = [String]()
        model.run(onSuccess: {
            steps.append("change")
            page.finish(id)
        }) {
            await page.strike(id) {
                XCTAssertNil(page.turn?.ready)
                model.showSuccess()
                XCTAssertEqual(model.state, .success)
                steps.append("check")
            }
        }
        let end = ContinuousClock.now + .seconds(3)
        while page.turn?.release == nil, ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertEqual(steps, ["check", "change"])
        XCTAssertEqual(model.landed, 1)
        page.stop()
        let clear = GlassActionButton("Pay", sweep: .init(from: .center)) {}
        let tinted = GlassActionButton("Pay", sweep: .init(from: .center), material: .tinted(.blue)) {}
        XCTAssertEqual(clear.sweep?.options.coverSource, true)
        XCTAssertEqual(tinted.sweep?.options.coverSource, false)
    }

    @MainActor func testPullReusesTextureAndUpdatesSourceInLocalCoordinates() async throws {
        let picture = try XCTUnwrap(GlassPicture(try solid(1, 0), sigma: 0, scale: 1))
        let c = GlassSweepController()
        c.bounds = bounds
        var captures = 0
        c.capture = { _ in
            captures += 1
            return picture
        }
        var s = SweepOptions(from: .center)
        s.focus = CGPoint(x: 221, y: 522)
        s.above = 75
        s.gather = 0
        s.snap = 0
        let id = try XCTUnwrap(c.pullPage(0.6, at: button, options: s))
        XCTAssertNil(c.pullPage(.infinity, at: button, options: s))
        XCTAssertFalse(c.turn?.original == nil)
        XCTAssertEqual(c.turn?.options.above, 50)
        XCTAssertEqual(c.turn?.options.focus, CGPoint(x: 161, y: 497))
        XCTAssertNil(c.begin(at: button.offsetBy(dx: 0, dy: 80)))
        XCTAssertEqual(c.begin(at: button, options: s), id)
        XCTAssertNil(c.turn?.drag)
        XCTAssertEqual(c.turn?.pulled, 0.6)
        XCTAssertEqual(captures, 1)
        await c.strike(id)
        XCTAssertNotNil(c.turn?.ready)
        let larger = button.insetBy(dx: -16, dy: 0)
        c.adjust(keep: larger, for: id)
        XCTAssertEqual(c.turn?.options.keep, larger.offsetBy(dx: -60, dy: -25))
        XCTAssertEqual(c.turn?.options.under, c.turn?.options.keep)
        c.finish(id)
        XCTAssertEqual(captures, 2)
        XCTAssertNotNil(c.turn?.release)
        c.dismiss()
        XCTAssertFalse(c.isPlaying)
        s.coverSource = true
        _ = c.pullPage(0.4, at: button, options: s)
        XCTAssertNil(c.turn?.options.under)
        _ = c.pullPage(0, at: button, options: s)
        let canceled = try XCTUnwrap(c.turn)
        XCTAssertTrue(canceled.canceled)
        XCTAssertEqual(canceled.sample(try XCTUnwrap(canceled.release) + 0.34).gather, 0)
        c.stop()
    }
    @MainActor func testFailedSweepLeavesContentAndReduceMotionStillPerformsWork() async throws {
        enum Failure: Error { case expected }
        let picture = try XCTUnwrap(GlassPicture(try solid(1, 0), sigma: 0, scale: 1))
        let c = GlassSweepController()
        c.bounds = bounds
        var calls = [String]()
        c.capture = { _ in
            calls.append("capture")
            return picture
        }
        do {
            try await sweepPage(
                controller: c, at: button,
                work: {
                    calls.append("work")
                    throw Failure.expected
                },
                change: { calls.append("change") })
            XCTFail("A throwing operation should propagate its error")
        } catch Failure.expected {}
        XCTAssertEqual(calls, ["capture", "work"])
        XCTAssertTrue(try XCTUnwrap(c.turn).canceled)
        c.stop()
        c.reduced = true
        try await sweepPage(
            controller: c, at: button, work: { calls.append("work") }, change: { calls.append("change") })
        XCTAssertEqual(calls, ["capture", "work", "work", "change"])
        XCTAssertFalse(c.isPlaying)
    }
}
