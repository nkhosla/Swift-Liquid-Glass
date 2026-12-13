// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "LiquidGlass",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "LiquidGlass", targets: ["LiquidGlass"]),
        .executable(name: "GlassGallery", targets: ["GlassGallery"])
    ],
    targets: [
        .target(name: "LiquidGlass", resources: [.copy("Shaders"), .copy("Fonts"), .copy("Notices")]),
        .executableTarget(name: "GlassGallery", dependencies: ["LiquidGlass"], resources: [.copy("Recipes")]),
        .testTarget(name: "LiquidGlassTests", dependencies: ["LiquidGlass"]),
        .testTarget(name: "GlassGalleryTests", dependencies: ["GlassGallery", "LiquidGlass"])
    ]
)
