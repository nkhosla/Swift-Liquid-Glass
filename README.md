# Liquid Glass for SwiftUI

Native SwiftUI components for **macOS 14+** and **iOS / iPadOS 17+**, ported from [Bilal Abdullah Gürşen’s Liquid Glass](https://github.com/bilalgursen/liquid-glass/tree/7780238992b64e7938f45a8273a42c84c7e68f1c). The [web demos](https://liquidglass.onemorethink.dev/docs) are the visual and interaction reference. Metal draws the glass. SwiftUI, AppKit and UIKit handle layout, input and accessibility. The library has no package dependencies and runs offline.

- [Component guide with Swift examples](Docs/Components.md)
- [Original options mapped to Swift](Docs/API.md)
- [Comparison results and known differences](Verification/Results.md)
- [Verification and reproduction](Verification/README.md)
- [Local comparison viewer](Verification/Evidence/index.html) in the full workspace. To use the links in the source ZIP, extract `LiquidGlass-Comparisons.zip` into the `Verification` folder.

![Button materials, tint, sizes and icons compared with the original](Docs/ButtonComparison.png)

*From left to right, the web controls, the native Mac controls and their amplified pixel differences. Black pixels match exactly.*

## Try it

Open [GlassGallery.xcodeproj](Examples/GlassGallery.xcodeproj). Choose **GlassGalleryMac** with My Mac, or **GlassGallery** with an iPhone or iPad simulator. If Xcode lists **GlassGallery** twice, use the project scheme that runs **GlassGalleryIOS**. To run on your own device, choose your development team in Signing & Capabilities. XcodeGen is only needed if you change the project specification.

You can also run the Mac gallery from the package directory.

```sh
swift run GlassGallery
```

The gallery contains **72 examples**. All 56 documentation demos are included. Use the sidebar to pick a family and the bottom menu to switch examples. The toolbar lets you reset an example, change tempo and toggle appearance.

Choose **Show Swift example** beside the example name (⇧⌘E on Mac) for a self-contained SwiftUI starting point. Each of the 72 examples comes with copyable Swift. In Optics Lab this button is in the toolbar. The [example files](Sources/GlassGallery/Recipes) use only SwiftUI and the public LiquidGlass module. They focus on the selected behavior, with simpler artwork, content and state. See [the gallery implementation](Sources/GlassGallery/Catalog.swift) for the full scenes and [the Inspector](Sources/GlassGallery/TuningPanel.swift) for the export of your own settings.

Six examples under **Explore** let you try the rendering tools directly.

- **Optics Lab** lets you adjust light, rim, corners, blur and refraction on a custom layer. Switch to **Lens** to drag a magnifier over an illustration. **Card** compares the current glass with your changes, including the historical and Glisse presets. **Dialog** previews a pane over an article. The lens, card and dialog editors save independently and export Swift and JSON.
- **Wave Lab** lets you play, pause and scrub a card transition. Change the direction or palette, then copy the Swift configuration.
- **Custom Control** reveals a colored waveform under a draggable lens. Adjust the color reveal, resting frost and cursor light.
- **Joined Glass** lets you drag a circular lens in and out of a second pane. Change how the two join, tune the pane’s frost and switch the reflected surroundings on or off.
- **Reflection Lab** lets you move a colored object above or below five glass controls. Change the gap, height and color, then tune how the rim catches the reflection.
- **Live Backdrop** refracts a scrolling view inside the app.

For the search field’s optional entrance animation, open **Search → Arrival**. For an async close action, open **Dialog → Async**. Select **Fail the next attempt**, then try publishing and retrying. The example simulates the request locally.

Choose **Tune controls** to open the Inspector. Search across **748 settings**, type an exact value or use a slider, then filter to your changes. **Presets** saves named configurations on this device. It also has a slower preview speed and the repository’s alternative popup motion. Choose **Swift code** to copy the changes into an app. The Page Sweep options example has a context menu on the sample code to show or copy Swift.

## Add the library

In Xcode choose **File → Add Package Dependencies → Add Local**, select the directory containing [Package.swift](Package.swift), then add the **LiquidGlass** product to your app target. Keep the package resources with the target. SwiftPM bundles the fonts, Metal source and license notices automatically. An app assembled from a command-line `swift build`, without Xcode, copies `LiquidGlass_LiquidGlass.bundle` from the build directory into its `Contents/Resources` before signing. The library looks there first. You can also use `.package(path: "../LiquidGlass")` and `.product(name: "LiquidGlass", package: "LiquidGlass")` in a client manifest when the local directory is named `LiquidGlass`.

For a prebuilt module, add the local `LiquidGlass.xcframework` to your target with **Embed & Sign**. See [binary integration and build checks](Packaging/README.md). Choose either the package or the framework for each app.

Use a full-size `GlassScene` to share one backdrop across controls. Put the artwork that bends behind the lens in the first closure. Supply a surface color that matches the surrounding page.

```swift
import SwiftUI
import LiquidGlass

struct Transport: View {
    @State private var playing = false
    @State private var level = 60.0

    var body: some View {
        GlassScene(surface: .white) {
            LinearGradient(
                colors: [.cyan, .indigo, .pink],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        } content: {
            VStack(spacing: 28) {
                GlassButton(
                    playing ? "Pause" : "Play",
                    systemImage: playing ? "pause.fill" : "play.fill",
                    iconPosition: .start, size: .xl, tint: 0.24,
                    optics: .init(refraction: 1.1, dispersion: 0.14)
                ) {
                    playing.toggle()
                }
                GlassRangeSlider(value: $level, label: "Volume")
                    .frame(maxWidth: 320)
            }
            .padding(28)
            .glassPresentationHost()
        }
        .glassTempo(.default)
    }
}
```

A single control can sit directly on a flat background. Use `.glassSurface(color)` to specify the page color or `.glassBackdrop { ... }` on a container with its own artwork. `GlassScene` supplies a presentation host. For menus and dialogs outside a scene, put `.glassPresentationHost()` on a full-size ancestor, inside any clipping boundary that should contain the popup.

### AppKit and UIKit

For a control with target-action, use `GlassNativeControl`. It subclasses `NSControl` on Mac and `UIControl` on iOS. Editing the binding sends the control’s action on Mac or `.valueChanged` on iOS. Assigning `value` directly updates the display silently. Buttons use the activation closure and `.primaryActionTriggered`. You can set `isEnabled`, `tempo` and `tuning` on the wrapper or customize the wrapped control in the builder.

```swift
@MainActor
func makeSwitch(target: AnyObject, action: Selector) -> GlassNativeControl<Bool> {
    let control = GlassNativeControl(value: true) { value in
        GlassSwitch(checked: value, label: "Sound", size: .lg)
    }
    #if os(macOS)
    control.target = target
    control.action = action
    #else
    control.addTarget(target, action: action, for: .valueChanged)
    #endif
    return control
}

@MainActor
func makePlayButton() -> GlassNativeControl<Void> {
    GlassNativeControl { activate in
        GlassButton("Play", systemImage: "play.fill", action: activate)
    }
}
```

`GlassHostingView` is an `NSHostingView` on macOS and an embeddable `UIView` with a child hosting controller on iOS. Both expose `rootView`. If an existing sibling view should refract through the glass, [use `GlassBackdropSource`](Docs/Components.md#existing-appkit-or-uikit-views). A native view controller can install the view using the same constraints on both platforms.

```swift
#if os(macOS)
import AppKit
typealias ParentView = NSView
#else
import UIKit
typealias ParentView = UIView
#endif

@MainActor
func installTransport(in container: ParentView) {
    let glass = GlassHostingView(rootView: Transport())
    glass.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(glass)
    NSLayoutConstraint.activate([
        glass.leadingAnchor.constraint(equalTo: container.leadingAnchor),
        glass.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        glass.topAnchor.constraint(equalTo: container.topAnchor),
        glass.bottomAnchor.constraint(equalTo: container.bottomAnchor)
    ])
}
```

## Rendering and limits

- The package uses its own shaders on Metal devices. It compiles and caches each pass on first use. For faster first interactions, call `await GlassRendering.prepare([.surface, .control])` from a launch task, or pass no argument to precompile every effect. `GlassRendering.isMetalAvailable` checks the device. Set `.glassReduceMotion()` to preview the motion fallback. The library honors the system’s Reduce Motion setting. Reduce Transparency and unavailable Metal use simplified rendering for surfaces.
- For fast motion, turn on **Tune controls → Presets → Prefer 120 Hz** in the gallery, or set `GlassRendering.prefersHighFrameRate = true` on the main actor. This requests a 30–120 Hz range for the shared animation clock. Turn it off to return to the system default. The gallery includes the `CADisableMinimumFrameDurationOnPhone` Boolean. Add it to your iPhone app’s Info.plist with a value of `YES` to enable these hints. The system decides the actual cadence. Higher rates can use more power. See [Apple’s ProMotion guide](https://developer.apple.com/documentation/quartzcore/optimizing-iphone-and-ipad-apps-to-support-promotion-displays).
- Mounted glass can submit multiple Metal draws before the compositor reads their pixels. Standalone calls to `GlassCanvasController.render` return a finished image. For synchronous display diagnostics, set `GlassRendering.defersImageReads = false` on the main actor.
- The default refracted picture is an explicit SwiftUI backdrop rendered at up to 2×. Gradients, images, text and paths work well. Arbitrary live video, protected content, other windows and some platform-backed views cannot be reproduced by SwiftUI’s image renderer. Choose [mounted sampling](Docs/Components.md#scrolling-and-native-backgrounds) for app-owned scrolling, use `GlassBackdropSource` for a native view already in the window, or supply your own `CGImage` per frame. The animated page effects capture the mounted host’s own rectangle.
- The reference typography uses bundled Geist, Geist Mono and Cal Sans. Native font rasterization, pointer handling, touch, scrolling, keyboard focus and animation scheduling differ from Chrome. The comparisons include these differences. Identical raw shader samples do not guarantee identical screens.
- The test data covers Mac, iPhone Simulator and iPad Simulator stills in light and dark appearances, timed Mac and iPhone interactions against Chrome, and native iOS interaction tests. Physical-device rendering, refresh rates and performance are unverified. See [the evidence guide](Verification/README.md) for the measurement definitions and limitations.

## Development

```sh
swift build --target LiquidGlass
swift test
```

The regular tests exercise renderer pipelines, motion, state machines, keyboard and pointer routing, accessibility-related behavior, and the public tuning surface. Fixture recording and web comparison are opt-in. No Node or browser dependency ships in either the app or the library.

## Credits

The port follows [upstream revision 7780238](https://github.com/bilalgursen/liquid-glass/tree/7780238992b64e7938f45a8273a42c84c7e68f1c) under its [MIT license](LICENSE). Keep [third-party notices](ThirdPartyNotices.md) and the included font licenses when redistributing.
