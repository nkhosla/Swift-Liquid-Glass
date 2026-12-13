#if SWIFT_PACKAGE
import XCTest
@testable import LiquidGlass

final class ResourceLookupTests: XCTestCase {
    func testAnAppThatCarriesTheBundleInItsResourcesIsServedFromThere() throws {
        let resources = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: resources) }
        XCTAssertNil(GlassResources.packaged(in: nil))
        XCTAssertNil(GlassResources.packaged(in: resources))

        let copy = resources.appendingPathComponent("LiquidGlass_LiquidGlass.bundle")
        try FileManager.default.copyItem(at: GlassResources.bundle.bundleURL, to: copy)
        let packaged = try XCTUnwrap(GlassResources.packaged(in: resources))
        XCTAssertEqual(packaged.bundleURL.standardizedFileURL, copy.standardizedFileURL)
        XCTAssertNotNil(packaged.url(forResource: "Common", withExtension: "metal", subdirectory: "Shaders"))
        XCTAssertNotNil(packaged.urls(forResourcesWithExtension: "ttf", subdirectory: "Fonts")?.first)
    }
}
#endif
