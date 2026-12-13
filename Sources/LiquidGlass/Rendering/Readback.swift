import CoreGraphics
import Foundation
import Metal
import os

/// Core Graphics may request the bytes on any thread, more than once, or
/// discard an old frame without reading it. Hold the backing buffer for the
/// image's lifetime and synchronize on the first actual reader only.
private final class PendingGlassPixels {
    private let lock = NSLock()
    private let buffer: MTLBuffer
    private var command: MTLCommandBuffer?
    private static let logger = Logger(subsystem: "LiquidGlass", category: "Metal")

    init(buffer: MTLBuffer, command: MTLCommandBuffer) {
        self.buffer = buffer
        self.command = command
    }

    func access() -> UnsafeRawPointer {
        lock.lock()
        defer { lock.unlock() }
        if let command {
            if command.status != .completed { command.waitUntilCompleted() }
            if command.status != .completed {
                Self.logger.error("Frame failed: \(command.error?.localizedDescription ?? "Unknown error")")
                // A failed GPU submission must not expose partial data.
                memset(buffer.contents(), 0, buffer.length)
            }
            self.command = nil
        }
        return UnsafeRawPointer(buffer.contents())
    }
}

enum GlassReadback {
    static func provider(buffer: MTLBuffer, command: MTLCommandBuffer) -> CGDataProvider? {
        let storage = PendingGlassPixels(buffer: buffer, command: command)
        let retained = Unmanaged.passRetained(storage)
        var callbacks = CGDataProviderDirectCallbacks(
            version: 0,
            getBytePointer: { info in
                guard let info else { return nil }
                return Unmanaged<PendingGlassPixels>.fromOpaque(info).takeUnretainedValue().access()
            },
            releaseBytePointer: nil,
            getBytesAtPosition: nil,
            releaseInfo: { info in
                if let info { Unmanaged<PendingGlassPixels>.fromOpaque(info).release() }
            })
        guard
            let provider = CGDataProvider(
                directInfo: retained.toOpaque(), size: off_t(buffer.length), callbacks: &callbacks)
        else {
            retained.release()
            return nil
        }
        return provider
    }
}
