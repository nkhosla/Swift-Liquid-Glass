import QuartzCore
import SwiftUI
import XCTest
@testable import LiquidGlass

final class ClockTests: XCTestCase {
    func testEngineWakeAndLongFrameCap() {
        var clock = GlassFrameClock()
        XCTAssertEqual(clock.tick(0), 1 / 60, accuracy: 1e-7)
        XCTAssertEqual(clock.tick(0.011), 0.011, accuracy: 1e-7)
        XCTAssertEqual(clock.tick(0.09), 1 / 30, accuracy: 1e-7)
        clock.reset()
        XCTAssertEqual(clock.tick(0.1), 1 / 60, accuracy: 1e-7)
    }

    func testLongRenderUsesBoundedStepsAndStopsOnCompletion() {
        var times = [Double](), steps = [Double]()
        XCTAssertTrue(
            GlassFrameClock.advance(age: 0.12, interval: 0.077) { age, dt in
                times.append(age)
                steps.append(dt)
                return true
            })
        XCTAssertEqual(times.count, 3)
        XCTAssertTrue(zip(times, times.dropFirst()).allSatisfy(<))
        XCTAssertEqual(times.last!, 0.12, accuracy: 1e-9)
        XCTAssertEqual(steps.reduce(0, +), 0.077, accuracy: 1e-9)
        XCTAssertTrue(steps.allSatisfy { $0 <= 1.0 / 30 })
        var completions = 0
        XCTAssertFalse(
            GlassFrameClock.advance(age: 0.197, interval: 0.077) { _, _ in
                completions += 1
                return false
            })
        XCTAssertEqual(completions, 1)
        XCTAssertTrue(
            GlassFrameClock.advance(age: 6.5, interval: 6.303) { _, dt in
                XCTAssertEqual(dt, 1.0 / 60, accuracy: 1e-9)
                return true
            })
    }

    @MainActor func testPageEffectRateScalesEachPhase() async {
        var full = GlassSweepController.Turn(at: .zero, options: SweepOptions(from: .top, look: .band))
        full.start = 0
        var slow = full
        slow.options.rate = 0.25
        func compare(_ time: Double) {
            XCTAssertEqual(full.sample(time), slow.sample(time * 4))
        }
        compare(0.11)
        full.ready = 1
        slow.ready = 4
        compare(1.05)
        full.release = 2
        slow.release = 8
        compare(2.45)
        full.canceled = true
        slow.canceled = true
        compare(2.115)
        full.gatherOnly = true
        slow.gatherOnly = true
        slow.gatherOptions.rate = 0.5
        full.release = nil
        slow.release = nil
        XCTAssertEqual(full.sample(0.15), slow.sample(0.30))
    }

    @MainActor func testDisplayClockAdvancesCoalescesAndParks() async throws {
        #if os(macOS)
        _ = NSApplication.shared
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("Requires a display") }
        #endif
        let clock = GlassDisplayClock.shared
        var ticks = [TimeInterval]()
        var intervals = [TimeInterval]()
        let collectors = (0..<8).map { _ in
            Task { @MainActor in
                if let tick = await clock.next() { ticks.append(tick) }
            }
        }
        let animation = Task { @MainActor in
            await animateFrames { time, _ in
                intervals.append(time)
                return intervals.count < 9
            }
        }
        try await Task.sleep(for: .milliseconds(600))
        for t in collectors {
            t.cancel()
            await t.value
        }
        animation.cancel()
        await animation.value
        XCTAssertEqual(ticks.count, 8)
        XCTAssertLessThanOrEqual(Set(ticks).count, 2)
        XCTAssertEqual(intervals.count, 9)
        XCTAssertEqual(intervals.first, 0)
        XCTAssertTrue(zip(intervals, intervals.dropFirst()).allSatisfy(<))
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(clock.subscriberCount, 0)
        XCTAssertTrue(clock.isPaused)
    }

    @MainActor func testChangingRefreshHintDoesNotWakeAnIdleClock() async throws {
        let clock = GlassDisplayClock.shared
        let prior = GlassRendering.prefersHighFrameRate
        defer { GlassRendering.prefersHighFrameRate = prior }
        _ = await clock.next()
        try await Task.sleep(for: .milliseconds(90))
        XCTAssertTrue(clock.isPaused)
        GlassRendering.prefersHighFrameRate = true
        XCTAssertEqual(clock.refreshHint.minimum, 30)
        XCTAssertEqual(clock.refreshHint.maximum, 120)
        XCTAssertEqual(clock.refreshHint.preferred, 120)
        XCTAssertTrue(clock.isPaused)
        GlassRendering.prefersHighFrameRate = false
        XCTAssertEqual(clock.refreshHint.minimum, CAFrameRateRange.default.minimum)
        XCTAssertEqual(clock.refreshHint.maximum, CAFrameRateRange.default.maximum)
        XCTAssertTrue(clock.isPaused)
    }

    @MainActor func testMissingDisplayStillDeliversAndParks() async throws {
        let clock = GlassDisplayClock(usesDisplayLink: false)
        for _ in 0..<2 {
            var samples = [TimeInterval]()
            let collector = Task { @MainActor in
                for _ in 0..<6 {
                    if let stamp = await clock.next() { samples.append(stamp) }
                }
            }
            try await Task.sleep(for: .milliseconds(320))
            collector.cancel()
            await collector.value
            XCTAssertEqual(samples.count, 6)
            XCTAssertTrue(zip(samples, samples.dropFirst()).allSatisfy(<))
            XCTAssertEqual(clock.subscriberCount, 0)
            XCTAssertTrue(clock.isPaused)
        }
    }

    @MainActor func testCancelledTasksLeaveNoWaiters() async throws {
        let clock = GlassDisplayClock.shared
        var stopped = 0
        let jobs = (0..<60).map { index in
            let job = Task { @MainActor in
                await animateFrames { _, _ in true }
                stopped += 1
            }
            if index % 2 == 0 { job.cancel() }
            return job
        }
        try await Task.sleep(for: .milliseconds(32))
        for job in jobs { job.cancel() }
        for job in jobs { await job.value }
        XCTAssertEqual(stopped, 60)
        XCTAssertEqual(clock.subscriberCount, 0)
    }
}
