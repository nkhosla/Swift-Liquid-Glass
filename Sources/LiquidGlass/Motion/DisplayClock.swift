import SwiftUI
import QuartzCore
#if os(macOS)
import AppKit
#endif

/// Concurrent effects share a single display refresh. Each animation only
/// subscribes to the next tick, so an idle scene does no work.
@MainActor final class GlassDisplayClock: NSObject {
    static let shared = GlassDisplayClock(usesDisplayLink: true)
    private let usesDisplayLink: Bool
    private var link: CADisplayLink?
    var prefersHighFrameRate = false {
        didSet {
            guard prefersHighFrameRate != oldValue else { return }
            link?.preferredFrameRateRange = refreshHint
        }
    }
    var refreshHint: CAFrameRateRange {
        prefersHighFrameRate ? CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120) : .default
    }
    private var backup: Timer?
    private var lastRefresh: TimeInterval = 0
    private var sequence: UInt64 = 0
    private var waiting: [UInt64: CheckedContinuation<TimeInterval?, Never>] = [:]
    var subscriberCount: Int { waiting.count }
    var isPaused: Bool { backup == nil && (link?.isPaused ?? true) }

    init(usesDisplayLink: Bool) {
        self.usesDisplayLink = usesDisplayLink
        super.init()
        #if os(macOS)
        if usesDisplayLink {
            NotificationCenter.default.addObserver(
                self, selector: #selector(displayChanged),
                name: NSApplication.didChangeScreenParametersNotification, object: nil)
        }
        #endif
    }

    private func prepare() {
        guard usesDisplayLink, link == nil else { return }
        #if os(macOS)
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let driver = screen.displayLink(target: self, selector: #selector(displayTick))
        #else
        let driver = CADisplayLink(target: self, selector: #selector(displayTick))
        #endif
        driver.isPaused = true
        driver.preferredFrameRateRange = refreshHint
        driver.add(to: .main, forMode: .common)
        link = driver
    }

    private func wake() {
        prepare()
        link?.isPaused = false
        guard backup == nil else { return }
        // An attached screen may stop sending refreshes altogether when it
        // goes to sleep. Keep finite transitions, completions and offscreen
        // renderers running even in that state. The timer checks for a missed
        // frame and takes over at 60 Hz only while the link is silent.
        lastRefresh = CACurrentMediaTime()
        let grace = usesDisplayLink ? GlassFrameClock.limit : GlassFrameClock.initial
        let timer = Timer(
            fireAt: Date(timeIntervalSinceNow: grace), interval: GlassFrameClock.initial,
            target: self, selector: #selector(checkForMissedRefresh), userInfo: nil, repeats: true)
        backup = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func park() {
        link?.isPaused = true
        backup?.invalidate()
        backup = nil
    }

    @objc private func displayChanged() {
        link?.invalidate()
        link = nil
        if !waiting.isEmpty { wake() }
    }

    @objc private func checkForMissedRefresh() {
        guard !waiting.isEmpty else {
            park()
            return
        }
        let now = CACurrentMediaTime()
        if link == nil || now - lastRefresh >= GlassFrameClock.limit {
            deliver(now)
        } else {
            // Skip the next check while the display is supplying frames.
            backup?.fireDate = Date(timeIntervalSinceNow: GlassFrameClock.limit - (now - lastRefresh))
        }
    }

    @objc private func displayTick(_ sender: CADisplayLink) {
        guard !waiting.isEmpty else {
            park()
            return
        }
        lastRefresh = CACurrentMediaTime()
        deliver(lastRefresh)
    }

    private func deliver(_ timestamp: TimeInterval) {
        let batch = waiting.values
        waiting.removeAll(keepingCapacity: true)
        for continuation in batch { continuation.resume(returning: timestamp) }
    }

    private func cancel(_ id: UInt64) {
        waiting.removeValue(forKey: id)?.resume(returning: nil)
        if waiting.isEmpty { park() }
    }

    func next() async -> TimeInterval? {
        guard !Task.isCancelled else { return nil }
        sequence &+= 1
        let ticket = sequence
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                waiting[ticket] = continuation
                wake()
            }
        } onCancel: {
            Task { @MainActor in self.cancel(ticket) }
        }
    }
}
