import Foundation
import XCTest
@testable import LiquidGlass

final class PopupVariantTests: XCTestCase {
    func testLabFitsTheListAndSharesTheClosingFade() {
        let lab = GlassTuning.popupLab
        let anchor = CGRect(x: 198, y: 170, width: 112, height: 46)
        let panel = CGRect(x: 154, y: 111, width: 204, height: 182)
        let layout = GlassPopupLayout(opening: .morph)
        var motion = PopupMotion()
        motion.begin(true, kind: .morph, tuning: lab)
        var sawFit = false, sawFade = false
        for _ in 0..<110 {
            _ = motion.step(
                true, kind: .morph, quick: false, still: false, dt: 1 / 60, tuning: lab, anchor: anchor, panel: panel)
            let fitted = motion.geometry(anchor, panel, layout, tuning: lab)
            var original = lab
            original.morph.fitContent = false
            if fitted.zoom.width < motion.geometry(anchor, panel, layout, tuning: original).zoom.width { sawFit = true }
        }
        XCTAssertTrue(sawFit)
        XCTAssertEqual(motion.out, 1, accuracy: 1e-5)
        motion.begin(false, kind: .morph, tuning: lab)
        for _ in 0..<110 {
            if !motion.step(
                false, kind: .morph, quick: false, still: false, dt: 1 / 60, tuning: lab, anchor: anchor, panel: panel)
            {
                break
            }
            let fade = motion.labelFade(.morph, tuning: lab)
            if fade > 0 && fade < 1 {
                XCTAssertLessThanOrEqual(motion.out, fade + 0.00001)
                sawFade = true
            }
        }
        XCTAssertTrue(sawFade)
        XCTAssertEqual(motion.out, 0)
    }

    func testSlowPreview() {
        var normal = PopupMotion(), slow = PopupMotion()
        var lab = GlassTuning.popupLab
        lab.popupRate = 0.25
        normal.begin(true, kind: .grow)
        slow.begin(true, kind: .grow)
        for _ in 0..<15 {
            _ = normal.step(true, kind: .grow, quick: false, still: false, dt: 1 / 60)
            _ = slow.step(true, kind: .grow, quick: false, still: false, dt: 1 / 60, tuning: lab)
        }
        XCTAssertLessThan(slow.open.x, normal.open.x)
        XCTAssertEqual(slow.time, normal.time / 4, accuracy: 1e-7)
    }
}

final class MotionTests: XCTestCase {
    let anchor = CGRect(x: 230, y: 160, width: 132, height: 48)
    let panel = CGRect(x: 160, y: 220, width: 272, height: 250)

    func testLensDetectsOrientationClampsAndFavorsRows() throws {
        let first = CGRect(x: 0, y: 0, width: 88, height: 36)
        let second = first.offsetBy(dx: 0, dy: 40)
        var layout = LensLayout(boxes: ["A": first, "B": second], orientation: nil)
        XCTAssertTrue(layout.vertical)
        XCTAssertEqual(layout.goal(at: .init(x: 200, y: 300)), second)
        XCTAssertEqual(layout.nearest(.init(x: 8, y: 8))?.key, "A")
        layout.boxes["C"] = first.offsetBy(dx: 92, dy: 0)
        XCTAssertFalse(layout.vertical)
        XCTAssertEqual(layout.nearest(.init(x: 110, y: 53))?.key, "B")
        XCTAssertEqual(layout.goal(at: .init(x: 400, y: 20)), layout.boxes["C"])
        layout.orientation = .vertical
        XCTAssertEqual(layout.nearest(.init(x: 100, y: 41))?.key, "C")
        layout.boxes.removeAll()
        XCTAssertNil(layout.goal(at: .zero))
    }

    func testLensFlashesOnArrivalAndShrinksOnCancellation() {
        var lens = TravelingState(anchor)
        var lit = false
        for _ in 0..<300 {
            let more = lens.step(panel, vertical: false, held: false, dragging: false, dt: 1 / 120)
            lit = lit || lens.flash > 0
            if !more { break }
        }
        XCTAssertTrue(lit)
        XCTAssertLessThan(lens.flash, 0.003)
        XCTAssertEqual(lens.box, panel)
        var retracted = false
        for _ in 0..<100 {
            if !lens.step(panel, vertical: false, held: false, dragging: false, leaving: true, dt: 1 / 120) {
                retracted = true
                break
            }
        }
        XCTAssertTrue(retracted)
        XCTAssertLessThan(lens.bud.x, 0.02)
    }

    func testMenuSpaceUsesLargerSideAndRespectsOverAndOffsets() {
        let screen = CGRect(x: 20, y: 30, width: 360, height: 520)
        let trigger = CGRect(x: 160, y: 330, width: 64, height: 48)
        var layout = GlassPopupLayout(sideOffset: 14)
        let room = layout.menuSpace(anchor: trigger, viewport: screen)
        XCTAssertEqual(room, .init(width: 344, height: 278))
        let frame = layout.destination(anchor: trigger, size: .init(width: 250, height: room.height), viewport: screen)
        XCTAssertTrue(screen.insetBy(dx: 8, dy: 8).contains(frame))
        XCTAssertEqual(frame.maxY, trigger.minY - 14, accuracy: 0.01)
        layout.over = .center
        XCTAssertEqual(layout.menuSpace(anchor: trigger, viewport: screen).height, 504)
        layout.over = nil
        layout.side = .right
        XCTAssertEqual(layout.menuSpace(anchor: trigger, viewport: screen).height, 504)
        XCTAssertEqual(layout.menuSpace(anchor: .zero, viewport: .zero), .init(width: 1, height: 1))
    }

    func testReboundUsesReturnDirectionAndStopsWithoutHoldingPortal() {
        for soft in [true, false] {
            for sign in [1.0, -1.0] {
                for kick in [0.0, 1.8] {
                    let destination = panel.offsetBy(dx: 0, dy: sign > 0 ? -400 : 0)
                    var p = PopupMotion(), t = GlassTuning()
                    t.morph.closeSoft = soft ? 1 : 0
                    t.morph.closeKick = kick
                    func frame(_ visible: Bool) -> Bool {
                        p.step(
                            visible, kind: .morph, quick: false, still: false, dt: 1 / 120, tuning: t, anchor: anchor,
                            panel: destination)
                    }
                    p.begin(true, kind: .morph, tuning: t)
                    for _ in 0..<500 { if !frame(true) { break } }
                    XCTAssertEqual(p.open.x, 1, accuracy: 0.005)
                    p.begin(false, kind: .morph, tuning: t)
                    var first: Double?
                    for _ in 0..<500 {
                        let more = frame(false)
                        if p.rebounding, first == nil {
                            first = p.recoil.velocity
                            XCTAssertEqual(p.open.x, 0)
                        }
                        if !more { break }
                    }
                    XCTAssertEqual(first ?? 0, soft ? 0 : sign * t.morph.kick * kick / t.morph.weight, accuracy: 1e-7)
                    XCTAssertFalse(p.rebounding)
                    XCTAssertEqual(p.recoil.x, 0)
                    XCTAssertEqual(p.recoil.velocity, 0)
                }
            }
        }
    }
    func testOnlyInnermostGlassGetsThePress() {
        var regions = GlassPointerTargets()
        let card = UUID(), control = UUID(), sheet = UUID(), choice = UUID()
        regions.set(card, .init(bounds: panel, level: 0, kind: .surface))
        let rect = panel.insetBy(dx: 80, dy: 80)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        regions.set(control, .init(bounds: rect, level: 0, kind: .control))
        XCTAssertEqual(regions.target(at: center), control)
        XCTAssertEqual(regions.target(at: CGPoint(x: panel.minX + 12, y: panel.midY)), card)
        regions.set(sheet, .init(bounds: panel, level: 1, kind: .shield))
        XCTAssertEqual(regions.target(at: center), sheet)
        regions.set(choice, .init(bounds: panel, level: 1, kind: .surface))
        XCTAssertEqual(regions.target(at: center), choice)
        regions.set(choice, nil)
        regions.set(sheet, nil)
        XCTAssertEqual(regions.target(at: center), control)
        XCTAssertNil(regions.target(at: .zero))
        let pointer = GlassPointer(location: .zero, press: center).local(in: rect)
        XCTAssertNil(pointer.location)
        XCTAssertEqual(pointer.press, CGPoint(x: rect.width / 2, y: rect.height / 2))
    }
    func testPassiveSurfacesReceiveLightAndChoicesReceiveASeparateFlash() {
        for isChoice in [false, true] {
            var motion = GlassMotionState()
            var input = GlassInteraction(down: true, location: CGPoint(x: 32, y: 12))
            func step() -> Bool {
                motion.step(
                    1 / 60, input: input, box: anchor, droplet: .none, swell: false, pull: false, pulseHold: nil,
                    settings: .init(), selection: isChoice)
            }
            for _ in 0..<12 { _ = step() }
            XCTAssertGreaterThan(motion.light.x, 0.01)
            XCTAssertEqual(motion.spot, CGPoint(x: -34, y: -12))
            XCTAssertEqual(motion.scale.x, 1)
            XCTAssertEqual(motion.glow.x > 0.01, isChoice)
            input.down = false
            for _ in 0..<400 { if !step() { break } }
            XCTAssertEqual(motion.light.x, 0, accuracy: 0.001)
            XCTAssertEqual(motion.glow.x, 0, accuracy: 0.001)
        }
    }

    func testSpringsAreIndependentOfDisplayRefresh() {
        for spring in [GlassSpring.press, .hoverY, .drag, .budIn, .slide, .init(10, 1), .init(5, 0.05)] {
            for velocity in [-1.0, 0, 2] {
                var thirty = GlassSpringState(0, velocity: velocity)
                var proMotion = thirty
                for _ in 0..<14 {
                    thirty.step(to: 1, spring: spring, dt: 1 / 30)
                    for _ in 0..<4 { proMotion.step(to: 1, spring: spring, dt: 1 / 120) }
                    XCTAssertEqual(thirty.x, proMotion.x, accuracy: 0.001)
                    XCTAssertEqual(thirty.velocity, proMotion.velocity, accuracy: 0.01)
                }
            }
        }
    }

    func testRubberBandLimitsAndSymmetry() {
        for x in stride(from: 0.0, to: 10_000, by: 20) {
            let v = glassRubberBand(x, limit: 14)
            XCTAssertGreaterThanOrEqual(v, 0)
            XCTAssertLessThan(v, 14)
            XCTAssertEqual(-v, glassRubberBand(-x, limit: 14))
        }
        XCTAssertEqual(glassRubberBand(10, limit: 0), 0)
    }

    func testPullGeometryPressStackAndRecovery() {
        var state = GlassMotionState()
        var input = GlassInteraction(down: true, drag: .init(width: 22, height: 0))
        var tuning = GlassTuning()
        func play(_ box: CGRect, _ n: Int) {
            for _ in 0..<n {
                _ = state.step(
                    1 / 120, input: input, box: box, droplet: .none, swell: true, pull: true, pulseHold: nil,
                    settings: tuning)
            }
        }
        play(anchor, 60)
        XCTAssertEqual(state.dx.x, 0)
        XCTAssertEqual(state.press.x, 1, accuracy: 0.015)
        XCTAssertEqual(state.x.x, 0, "A touch without a mouse must not count as hovering")
        let single = state.glow.x
        input.down = false
        play(anchor, 1)
        input.down = true
        play(anchor, 20)
        XCTAssertGreaterThan(state.glow.x, single)
        input.drag.width = 84
        play(anchor, 100)
        XCTAssertEqual(state.dx.x, glassRubberBand(18, limit: 8.28), accuracy: 0.001)
        XCTAssertGreaterThan(state.stretch.width, 1)
        XCTAssertLessThan(state.stretch.height, 1)
        input.drag.width = 22
        let small = CGRect(x: 0, y: 0, width: 40, height: 40)
        play(small, 100)
        XCTAssertEqual(state.dx.x, glassRubberBand(22, limit: 10), accuracy: 0.001)
        tuning.pull.on = false
        play(small, 180)
        XCTAssertEqual(state.dx.x, 0, accuracy: 0.001)
        input.down = false
        play(small, 240)
        XCTAssertEqual(state.glow.x, 0, accuracy: 0.001)
        XCTAssertEqual(state.transform.width, 1, accuracy: 0.001)
    }

    func testBudsStaggerAndRejoin() {
        var row = GlassBudMotion()
        for _ in 0..<14 { _ = row.advance(apart: true, count: 4, dt: 1 / 120) }
        XCTAssertGreaterThan(row.body.x, 0)
        XCTAssertEqual(row.buds.first?.x, 0)
        for _ in 0..<5 { _ = row.advance(apart: true, count: 4, dt: 1 / 120) }
        XCTAssertGreaterThan(row.buds[0].x, 0)
        XCTAssertEqual(row.buds[1].x, 0)
        for _ in 0..<240 { _ = row.advance(apart: true, count: 4, dt: 1 / 120) }
        XCTAssertEqual(row.buds[3].x, 1, accuracy: 0.001)
        for _ in 0..<120 { _ = row.advance(apart: false, count: 4, dt: 1 / 120) }
        XCTAssertTrue(row.buds.allSatisfy { $0.x == 0 })
        XCTAssertEqual(row.closing, 1)
    }

    func testAllPopupPathsSettleAndReverse() {
        for kind in [GlassPopupOpening.stretch, .morph, .grow] {
            for quick in [false, true] {
                for soft in [0.0, 1] {
                    for interval in [1.0 / 30, 1.0 / 60, 1.0 / 120] {
                        var motion = PopupMotion()
                        var tuning = GlassTuning()
                        tuning.morph.closeSoft = soft
                        let layout = GlassPopupLayout(opening: kind)
                        for showing in [true, false] {
                            motion.begin(showing, kind: kind, tuning: tuning)
                            var running = true
                            for _ in 0..<Int(10 / interval) where running {
                                running = motion.step(
                                    showing, kind: kind, quick: quick, still: false, dt: interval,
                                    tuning: tuning, anchor: anchor, panel: panel)
                                let g = motion.geometry(anchor, panel, layout, tuning: tuning)
                                XCTAssertTrue(g.rect.origin.x.isFinite && g.rect.origin.y.isFinite)
                                XCTAssertGreaterThan(g.rect.width, 0)
                                XCTAssertGreaterThan(g.rect.height, 0)
                                XCTAssertLessThanOrEqual(g.radius, 0.001 + min(g.rect.width, g.rect.height) / 2)
                            }
                            XCTAssertFalse(running, "\(kind) did not settle")
                            XCTAssertEqual(motion.open.x, showing ? 1 : 0, accuracy: 0.001)
                            XCTAssertEqual(motion.out, showing ? 1 : 0, accuracy: 0.001)
                            if showing {
                                let rect = motion.geometry(anchor, panel, layout, tuning: tuning).rect
                                XCTAssertEqual(rect.width, panel.width, accuracy: 0.1)
                                XCTAssertEqual(rect.height, panel.height, accuracy: 0.1)
                            }
                        }
                    }
                }
            }
        }
    }

    func testStretchInterruptedReverseAndReopen() {
        var popup = PopupMotion()
        let dt = 1.0 / 60
        popup.begin(true, kind: .stretch)
        var history = [Double]()
        for _ in 0..<22 {
            _ = popup.step(true, kind: .stretch, quick: false, still: false, dt: dt, anchor: anchor, panel: panel)
            history.append(popup.open.x)
        }
        popup.begin(false, kind: .stretch)
        for i in 1...5 {
            _ = popup.step(
                false, kind: .stretch, quick: false, still: false, dt: dt * 11 / 26, anchor: anchor, panel: panel)
            XCTAssertEqual(popup.open.x, history[21 - i], accuracy: 0.0001)
        }
        let last = popup.open.x
        popup.begin(true, kind: .stretch)
        _ = popup.step(true, kind: .stretch, quick: false, still: false, dt: dt, anchor: anchor, panel: panel)
        XCTAssertGreaterThan(popup.open.x, last)
        XCTAssertLessThan(popup.open.x - last, 0.08)
    }

    func testPopupCollisionsAndReducedMotion() {
        let viewport = CGRect(x: 0, y: 0, width: 360, height: 560)
        let a = CGRect(x: 305, y: 490, width: 48, height: 40)
        let layout = GlassPopupLayout(side: .bottom, align: .start)
        let target = layout.destination(anchor: a, size: panel.size, viewport: viewport)
        XCTAssertEqual(target.maxY, a.minY - 12)
        XCTAssertLessThanOrEqual(target.maxX, 352)
        for kind in [GlassPopupOpening.stretch, .grow, .morph] {
            var motion = PopupMotion()
            for showing in [true, false] {
                motion.begin(showing, kind: kind)
                XCTAssertFalse(motion.step(showing, kind: kind, quick: false, still: true, dt: 0))
                XCTAssertEqual(motion.open.x, showing ? 1 : 0)
                XCTAssertEqual(motion.out, showing ? 1 : 0)
            }
        }
    }
}
