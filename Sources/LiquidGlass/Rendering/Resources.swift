import Foundation

/// Both the Swift package and the standalone dynamic framework keep these
/// resources next to the library. No lookup depends on the host app's name.
enum GlassResources {
    #if SWIFT_PACKAGE
    /// A signed Mac app keeps the package's resource bundle in `Contents/Resources`. The lookup SwiftPM
    /// generates for a command-line build tries only the app's root, where a code signature cannot seal
    /// anything, and then the directory the package was built in.
    static let bundle = packaged(in: Bundle.main.resourceURL) ?? Bundle.module

    /// The package's resource bundle inside an app's resources directory, when the app carries one there.
    static func packaged(in resources: URL?) -> Bundle? {
        guard let resources else { return nil }
        return Bundle(url: resources.appendingPathComponent("LiquidGlass_LiquidGlass.bundle"))
    }
    #else
    private final class Location: NSObject {}
    static let bundle = Bundle(for: Location.self)
    #endif
}
