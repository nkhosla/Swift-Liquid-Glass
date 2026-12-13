import Foundation

/// Both the Swift package and the standalone dynamic framework keep these
/// resources next to the library. No lookup depends on the host app's name.
enum GlassResources {
    #if SWIFT_PACKAGE
    static let bundle = Bundle.module
    #else
    private final class Location: NSObject {}
    static let bundle = Bundle(for: Location.self)
    #endif
}
