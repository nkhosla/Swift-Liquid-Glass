#if os(macOS)
import SwiftUI
import XCTest
import Metal
@testable import LiquidGlass

/// Verify capture at the layer where SwiftUI state and the GPU meet.
@MainActor private struct TwoPages: View {
    let controller: GlassSweepController
    let commands: Commands
    @State private var second = false
    @MainActor final class Commands {
        var flip: () -> Void = {}
    }
    var body: some View {
        Group {
            if second { Color(.sRGB, red: 0, green: 0, blue: 1) } else { Color(.sRGB, red: 1, green: 0, blue: 0) }
        }
        .onAppear { commands.flip = { second.toggle() } }
        .glassSweeps(controller)
        .frame(width: 128, height: 80)
        .padding(20)
        .background(Color.green)
    }
}

final class PageCaptureTests: XCTestCase {
    @MainActor func testMountedPageCapture() async throws {
        _ = NSApplication.shared
        guard GlassRenderer.shared != nil else { throw XCTSkip("Requires a Metal device") }
        let commands = TwoPages.Commands()
        let page = GlassSweepController()
        let host = NSHostingView(rootView: TwoPages(controller: page, commands: commands))
        let rect = CGRect(x: 0, y: 0, width: 168, height: 120)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.colorSpace = .sRGB
        window.ignoresMouseEvents = true
        window.setFrameOrigin(.init(x: -4000, y: -4000))
        window.contentView = host
        window.orderBack(nil)
        defer {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        try await Task.sleep(for: .milliseconds(150))
        let o = SweepOptions()
        func center(_ t: MTLTexture) -> [UInt8] {
            var data = [UInt8](repeating: 0, count: 4)
            data.withUnsafeMutableBytes { bytes in
                t.getBytes(
                    bytes.baseAddress!, bytesPerRow: 4, from: MTLRegionMake2D(t.width / 2, t.height / 2, 1, 1),
                    mipmapLevel: 0)
            }
            return data
        }
        let token = try XCTUnwrap(page.begin(at: .init(x: 50, y: 40, width: 24, height: 20), options: o))
        let before = try XCTUnwrap(page.turn?.original?.sharp)
        XCTAssertEqual(before.width * 80, before.height * 128)
        XCTAssertGreaterThan(center(before)[2], 245)
        XCTAssertLessThan(center(before)[0], 10)
        commands.flip()
        page.finish(token)
        try await Task.sleep(for: .milliseconds(120))
        let after = try XCTUnwrap(page.capture?(o)?.sharp)
        XCTAssertGreaterThan(center(after)[0], 245)
        XCTAssertLessThan(center(after)[2], 10)
        page.detach()
        XCTAssertFalse(page.isPlaying)
        XCTAssertNil(page.capture)
    }
}
#endif
