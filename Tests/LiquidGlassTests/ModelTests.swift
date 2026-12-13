import SwiftUI
import XCTest
@testable import LiquidGlass

final class ModelTests: XCTestCase {
    func clock(
        _ mode: GlassDateReelMode = .datetime, _ locale: String = "en_US", hours: Int? = nil, step: Int = 5,
        min: Date? = nil, max: Date? = nil
    ) -> ReelDate {
        ReelDate(
            mode: mode, locale: Locale(identifier: locale), timeZone: TimeZone(identifier: "America/Los_Angeles")!,
            hourCycle: hours, step: step, min: min, max: max, now: Date(timeIntervalSince1970: 1_704_110_400))
    }
    func testVisibilityUsesAreaWithinScrollViewport() {
        let size = CGSize(width: 100, height: 80)
        XCTAssertEqual(glassVisibleShare(size: .zero, viewport: nil), 0)
        XCTAssertEqual(glassVisibleShare(size: size, viewport: nil), 1)
        XCTAssertEqual(glassVisibleShare(size: size, viewport: .init(x: 10, y: 81, width: 400, height: 240)), 0)
        XCTAssertEqual(glassVisibleShare(size: size, viewport: .init(x: 20, y: 30, width: 120, height: 80)), 0.5)
        XCTAssertEqual(glassVisibleShare(size: size, viewport: .init(x: -5, y: -2, width: 105, height: 50)), 0.6)
    }
    func testReducedIntroStaggersButNeverRollsThroughIntermediateEntries() {
        let days = ReelSpec(id: .day, minimum: 1, count: 31)
        var motion = ReelMotion()
        motion.start(at: 12, spec: days, order: 2, options: .init(), intro: true)
        XCTAssertEqual(motion.position, 3)
        XCTAssertEqual(motion.target, 11)
        XCTAssertEqual(motion.wait, 0.26, accuracy: 1e-10)
        for _ in 0..<16 {
            XCTAssertTrue(motion.step(dt: 1 / 60, spec: days, still: true))
            XCTAssertEqual(motion.position, 3)
        }
        XCTAssertFalse(motion.step(dt: 1 / 60, spec: days, still: true))
        XCTAssertEqual(motion.position, 11)
        XCTAssertEqual(motion.kind, .rest)
        motion.settle(17, commit: false, wait: 1, pace: DATE_REEL.spring)
        XCTAssertFalse(motion.step(dt: 1 / 60, spec: days, still: true))
        XCTAssertEqual(motion.position, 17)
    }
    func testSlideShimmerMovesRelativeToWhenItBecameVisible() {
        var style = GlassTuning.Slide()
        let label = "Slide ✅"
        let start = style.band(at: 0, width: 140, letters: label.utf16.count)
        XCTAssertEqual(start.width, 28)
        XCTAssertEqual(start.center, -35)
        XCTAssertEqual(style.band(at: 1, width: 140, letters: 7).center, 70)
        XCTAssertEqual(style.band(at: 2, width: 140, letters: 7).center, start.center)
        style.shimmerSeconds = 3
        style.spread = 3
        style.reach = 1.25
        let sample = style.band(at: 0.75, width: 144, letters: 7)
        XCTAssertEqual(sample.width, 42)
        XCTAssertEqual(sample.center, -18)
    }
    func testReelVelocityUsesTheFinalSixtyMilliseconds() {
        var drag = ReelDrag(origin: 13, y: 254, time: 2.45)
        XCTAssertTrue(drag.isTap)
        drag.sample(y: 227, time: 2.77)
        drag.sample(y: 193.55, time: 2.912)
        drag.sample(y: 189.77777777777777, time: 2.937)
        drag.sample(y: 186, time: 2.962)
        let speed = drag.velocity(at: 2.995, row: 42)
        XCTAssertEqual(speed, 3.598, accuracy: 0.001)
        XCTAssertEqual(drag.velocity(at: 3.05, row: 42), 0)
        let days = ReelSpec(id: .day, minimum: 1, count: 31)
        var motion = ReelMotion()
        motion.drag(13 + 68.0 / 42, spec: days, options: .init())
        motion.release(velocity: speed, spec: days, options: .init())
        XCTAssertEqual(days.value(at: Int(motion.target)), 17)
        drag.sample(y: 254, time: 3.065)
        XCTAssertFalse(drag.isTap)
        XCTAssertEqual(drag.velocity(at: 3.07, row: 42), 0)
    }

    func testLocalDateParsingAndMonthLengths() throws {
        let picker = clock()
        let jan = try XCTUnwrap(picker.parse("2024-01-31T10:05"))
        let feb = try XCTUnwrap(picker.changing(.month, to: 2, on: jan))
        XCTAssertEqual(picker.string(feb), "2024-02-29T10:05")
        XCTAssertEqual(picker.specs(feb).first { $0.id == .day }?.count, 29)
        let next = try XCTUnwrap(picker.changing(.year, to: 2025, on: feb))
        XCTAssertEqual(picker.string(next), "2025-02-28T10:05")
        for invalid in [
            "2025-02-29T10:05", "0000-12-10T22:50", "2026-02-01T24:00", "2024-10-05T8:04",
            "2024-04-31T14:00", "2024-04-11T08:03Z", "2025-01-02", "",
        ] {
            XCTAssertNil(picker.parse(invalid), invalid)
        }
        XCTAssertNotNil(clock(.date).parse("2024-02-29"))
        XCTAssertNotNil(clock(.time).parse("23:59"))
    }
    func testLocalTimeGapAndTwelveHourBoundary() throws {
        let picker = clock()
        XCTAssertNil(picker.parse("2025-03-09T02:15"))
        let one = try XCTUnwrap(picker.parse("2025-03-09T01:15"))
        XCTAssertNil(picker.changing(.hour, to: 2, on: one))
        let fall = try XCTUnwrap(picker.parse("2025-11-02T01:15"))
        XCTAssertEqual(picker.string(fall), "2025-11-02T01:15")
        let midnight = try XCTUnwrap(picker.parse("2024-01-01T00:00"))
        XCTAssertEqual(picker.value(.hour, on: midnight), 12)
        let noon = try XCTUnwrap(picker.changing(.dayPeriod, to: 1, on: midnight))
        XCTAssertEqual(picker.string(noon), "2024-01-01T12:00")
        XCTAssertEqual(picker.value(.hour, on: noon), 12)
        let afternoon = try XCTUnwrap(picker.changing(.hour, to: 1, on: noon))
        XCTAssertEqual(picker.string(afternoon), "2024-01-01T13:00")
    }
    func testLocaleColumnOrderAndMinuteStep() throws {
        let us = clock(), gb = clock(.datetime, "en_GB")
        let date = try XCTUnwrap(us.parse("2024-04-01T09:10"))
        XCTAssertEqual(us.specs(date).map(\.id), [.month, .day, .year, .hour, .minute, .dayPeriod])
        XCTAssertEqual(gb.specs(date).map(\.id), [.day, .month, .year, .hour, .minute])
        XCTAssertFalse(clock(.time, hours: 24).twelve)
        XCTAssertEqual(clock(.time, step: 7).step, 1)
        let reel = try XCTUnwrap(us.specs(date).first { $0.id == .minute })
        XCTAssertEqual(reel.count, 12)
        XCTAssertEqual(reel.value(at: -1), 55)
        XCTAssertEqual(reel.nearest(0, to: 11), 12)
        XCTAssertEqual(reel.nearest(55, to: 0), -1)
        XCTAssertEqual(reel.label(5), "05")
    }
    func testDateBoundsAreInclusiveAndRespectMode() throws {
        let parser = clock()
        let start = try XCTUnwrap(parser.parse("2024-01-01T08:00"))
        let end = try XCTUnwrap(parser.parse("2024-09-30T17:00"))
        let before = start.addingTimeInterval(-60)
        let constrained = clock(min: start, max: end)
        XCTAssertTrue(constrained.inRange(start))
        XCTAssertTrue(constrained.inRange(end))
        XCTAssertFalse(constrained.inRange(before))
        XCTAssertFalse(constrained.inRange(end.addingTimeInterval(60)))
        XCTAssertTrue(clock(.date, min: start, max: end).inRange(before))
        let years = try XCTUnwrap(constrained.specs(start).first { $0.id == .year })
        XCTAssertEqual(years.minimum, 2024)
        XCTAssertEqual(years.count, 1)
        XCTAssertFalse(years.cyclic)
    }

    @MainActor func testSearchOrderingRemoteAndDuplicates() async {
        let people = GlassSearchLayer(
            "people", systemImage: "person",
            items: [
                .init("1", label: "Félix", keywords: ["city"]),
                .init("2", label: "Electricity"),
                .init("3", label: "New City"),
                .init("4", label: "City hall"),
                .init("4", label: "City hall (duplicate)"),
            ])
        let files = GlassSearchLayer("files", systemImage: "folder", items: [.init("1", label: "City hall.pdf")])
        let remote: [String: [GlassSearchItem]] = [
            "people": [.init("1", label: "City centre"), .init("5", label: "Server match")]
        ]
        let found = SearchResults(layers: [people, files], layer: nil, query: " cİTy ", remote: remote, limit: 10)
        XCTAssertEqual(
            found.rows.map { $0.item.label },
            ["City hall", "City hall.pdf", "New City", "Electricity", "Félix", "Server match"])
        XCTAssertEqual(found.chips.map(\.id), ["people", "files"])
        XCTAssertEqual(found.completion(for: "Ci"), "ty hall")
        XCTAssertNil(found.completion(for: "xyz"))
        let scoped = SearchResults(layers: [people, files], layer: "people", query: "felix", remote: [:], limit: 1)
        XCTAssertEqual(scoped.rows.first?.item.id, "1")
        XCTAssertTrue(scoped.chips.isEmpty)
        XCTAssertEqual(GlassSearchItem.fold("Iğdır"), "igdir")
    }

    @MainActor func testCarouselControllerAndSelection() async {
        let c = createCarouselController(page: 4, playing: true)
        c.attach(count: 3, loop: false)
        XCTAssertEqual(c.page, 3)
        XCTAssertEqual(c.reason, .contentResize)
        XCTAssertFalse(c.canNext)
        XCTAssertFalse(c.next())
        XCTAssertTrue(c.previous(reason: .previousPress))
        XCTAssertFalse(c.isPlaying)
        XCTAssertEqual(c.playReason, .previousPress)
        c.attach(count: 3, loop: true)
        XCTAssertTrue(c.setPage(0))
        XCTAssertEqual(c.page, 3)
        XCTAssertTrue(c.next())
        XCTAssertEqual(c.page, 1)
        XCTAssertTrue(c.play())
        XCTAssertTrue(c.next(reason: .timeout))
        XCTAssertTrue(c.isPlaying)
        c.attach(count: 0, loop: false)
        XCTAssertFalse(c.canNext)
        XCTAssertFalse(c.canPrevious)
        XCTAssertEqual(c.page, 1)
    }
    @MainActor func testCarouselAtlasFollowsLongCollections() async {
        let opts = GlassCarouselOptions()
        let dims = CarouselDimensions(
            axis: .vertical, width: 392, height: 512, length: nil, controls: true, options: opts)
        XCTAssertEqual(dims.slide.width, 264)
        XCTAssertEqual(dims.slideLength, 307.2, accuracy: 0.001)
        for count in [1, 2, 7, 16, 17, 32, 503] {
            for loop in [true, false] {
                for x in [1.0, 1.55, max(1, Double(count) / 2), Double(count)] {
                    let visible = dims.frames(count: count, position: x, loop: loop, options: opts).map(\.index)
                    let window = CarouselAtlas.window(count: count, position: x, loop: loop)
                    XCTAssertEqual(Set(window).count, min(16, count))
                    XCTAssertTrue(Set(visible).isSubset(of: Set(window)))
                    XCTAssertTrue(window.allSatisfy { 0..<count ~= $0 })
                }
            }
        }
    }
    @MainActor func testAccordionSingleAndMultiple() async {
        let c = createAccordionController(["a"], collapsible: false)
        c.toggle("a")
        c.close()
        XCTAssertEqual(c.value, ["a"])
        c.open("b")
        XCTAssertEqual(c.value, ["b"])
        c.multiple = true
        c.open("a")
        XCTAssertEqual(c.value, ["a", "b"])
        c.toggle("b")
        XCTAssertEqual(c.value, ["a"])
        c.collapsible = true
        c.close()
        XCTAssertTrue(c.value.isEmpty)
    }
}
