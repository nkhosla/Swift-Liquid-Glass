# Using the prebuilt library

Use [the source package](../Package.swift) when you want to edit components or build with your own SDK. The downloadable framework is a second way to use the same module.

1. Unzip the framework archive. Keep the entire `LiquidGlass.xcframework` directory together.
2. In Xcode, drag it into the project navigator. Select your app target, open **General → Frameworks, Libraries, and Embedded Content** and choose **Embed & Sign**.
3. Use `import LiquidGlass`. The [integration examples](../README.md#add-the-library) and [component guide](../Docs/Components.md) work with either distribution. Link only one copy of the module in a target.
4. Sign your app with your normal team for devices and distribution. Keep the [license](../LICENSE), [third-party credits](../ThirdPartyNotices.md) and font licenses with the library. Each framework slice already includes these resources.

The build uses Xcode 27.2 and emits stable Swift module interfaces. A consuming toolchain must be able to read the interfaces produced by that compiler. The source package is also available if you use a different toolchain. Deployment targets are macOS 14 and iOS/iPadOS 17. Each slice uses its own copy of the Metal source, Geist, Geist Mono and Cal Sans. The framework is dynamic. It is distributed locally without a Developer ID or App Store signature.

| Platform | Architectures |
| --- | --- |
| macOS | arm64, x86_64 |
| iPhone and iPad | arm64 |
| iOS Simulator | arm64, x86_64 with the included SDK |

## Build from source

Run from the package root on a Mac with Xcode selected.

```sh
Packaging/build-xcframework.sh
Packaging/check-xcframework.sh
```

The build creates three Release frameworks and includes their matching debug symbols in `Distribution/LiquidGlass.xcframework`. An existing framework is moved under `.build/Binary` when the replacement is ready. To reassemble existing builds use `--assemble-only`. When adding or removing source files, regenerate the checked-in project with `xcodegen generate --spec Packaging/project.yml`.

The check compares all bundled resources, verifies the architectures and type-checks the integration guide, documentation examples and all 72 gallery examples against each binary slice using Swift 6. It also checks the Inspector configuration exports if you ran [the Swift verification stage](../Verification/README.md#reproduce). It signs a private macOS test copy, loads the framework from an independent process, prepares every pipeline, reads the font descriptors, renders a custom control and uses that picture in a wave. This last check requires Metal. The framework delivered to apps stays unchanged.

## Local gallery and source archives

After checking the framework and generating the [offline report](../Verification/README.md), run `Packaging/distribute.sh` from the workspace root. Use `--gallery-only` to build just the macOS and iOS applications, or `--archives-only` to package the existing results.

The script verifies a universal, locally signed Mac application and compiles an unsigned arm64 iOS build. It does not contact a distribution service. The gallery is intended for local use. To share it outside your development team, use your normal Developer ID signing and notarization process. For an iOS device, open [the example project](../Examples/GlassGallery.xcodeproj) and select your own team.

The `Distribution` folder contains the app, the XCFramework, four ZIP archives and a checksum file. Unzip the comparison archive and open `Evidence/index.html` in a browser. Keep its assets and metrics together. The source archive includes the verification scripts. The raw captured frames and local build products stay in the original workspace.

```sh
cd Distribution
shasum -a 256 -c SHA256SUMS
```

