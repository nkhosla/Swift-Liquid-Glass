# Component guide

These examples share the imports below. Each view can be dropped into a SwiftUI screen. [The gallery](../Sources/GlassGallery) has complete layouts and interactions. The [API crosswalk](API.md) maps the original package’s property names to native initializers, modifiers and bindings.

```swift
import SwiftUI
import LiquidGlass
```

## Glass surfaces

`GlassScene` fills its proposed size. It shares a refraction source, tracks local pointer input and lets neighboring lenses join. Place `.glassBackdrop` on a smaller subtree for an independent source. A plain SwiftUI `.background` only paints behind the control. The glass needs a source to sample it.

```swift
struct OpticsExample: View {
    @State private var count = 0

    var body: some View {
        HStack(spacing: 8) {
            GlassButton("Add", systemImage: "plus", size: .lg, tint: 0.2,
                        corners: .init(topLeft: 24, topRight: 9,
                                       bottomRight: 9, bottomLeft: 24),
                        optics: .init(bendMode: .bezel, zoom: 1.08,
                                      rimShine: 0.5, shadow: 0.7)) {
                count += 1
            }
            GlassCounter(value: Double(count), fontSize: 23, weight: .medium)
                .glassCounterMetrics(lineHeight: 30, tracking: -0.3)
                .padding(.horizontal, 18)
                .frame(height: 48)
                .glassEffectLayer(GlassLayer(tint: 0.2))
        }
        .glassCohesion()
        .padding(40)
        .glassBackdrop {
            LinearGradient(colors: [.cyan, .mint, .yellow],
                           startPoint: .leading, endPoint: .trailing)
        }
        .glassTuning(\.pull.reachMax, 14)
    }
}
```

- `GlassLayer` draws a noninteractive surface in the space offered by the parent. Put it in a background or use `.glassEffectLayer(...)` to forward press, drag and hover from a custom host. `GlassButtonStyle` supplies the same treatment to a standard `Button` or `Link`. A custom label can set its own font, accessibility description and icon.
- Clear materials bend the supplied picture. A lower `tint` lets more of the picture through. `.tinted(color)` uses a fill and the surrounding surface color for edge lighting. Choose foreground ink for contrast. Set separate corner radii with `GlassCorners` or use `.capsule`. Add `slack` when a strong highlight or shadow exceeds the output bounds.
- `GlassOptics` controls border, outline, frost, saturation, refraction, dispersion, magnification, rim, lighting, reflections and shadow. `.edge` concentrates bending near the rim, `.radial` draws toward the center, and `.bezel` adds a lens with adjustable center zoom and rim shine. Use `.card`, `.field` or `.pane` as a starting point. Explicit settings override the component defaults, including `GlassDarkOptics`. A radial bend scales to the outer `GlassScene`, even if the card samples a smaller local backdrop. Use `.glassViewport(CGSize(width: 402, height: 874))` on a subtree to supply your own reference dimensions.
- Use `.glassReflector(version:)` for a sibling whose image should appear in the rim. Update the version when its appearance changes without a layout change. Tinted glass contributes its fill automatically. Put `.glassRefractionExcluded()` on a rendered SwiftUI backdrop element to keep it out of the sampled picture. Keep the backdrop free of other glass that would recursively sample itself.
- `live: true` refreshes a card or layer’s texture on animation frames. Animate the underlying value in the owner of the scene and supply it to the background builder. Give the source the smallest bounds that include the needed pixels. Use normal cached rendering for static artwork.
- `.glassCohesion()` groups adjacent surfaces outside a scene. `.glassPointerScope()` enables a shared local mouse or touch observer and is included in a scene, cohesion group and presentation host. A mouse or trackpad steers reflections across the scope in half-degree steps. Only the pressed control takes the flash. Set `GlassOptics(cursorLight: false)` to keep a rim fixed. With Reduce Motion, surface rims remain still and control lenses change direction immediately. `GlassDrop` and `GlassBlob` describe additional geometry. The surface shader accepts up to four drops and four nearby lenses.
- Use `.glassTypography(.system)` or `GlassTypography(sans: .custom("PostScriptName"), scale: 1.15)` for different typography. `GlassText("Continue", size: 15, weight: .semibold, lineHeight: 22.5)` draws short Latin captions with grayscale antialiasing and fractional advances. Use `maxWidth` for short wrapped text. It falls back to SwiftUI text for other scripts, custom fonts and Bold Text. Use `GlassTypography(matchesWebWeight: false)` for native text rendering at the original font weights. Default sizes use the reference’s fixed metrics. Apply a scale for your app’s text-size policy. `.glassIconSet` accepts custom vector paths. `GlassIcon` resolves those first, then built-in shapes and SF Symbols.

### Magnifier and panel presets

Use `GlassMagnifier` above an explicit source. Its position binding measures points relative to the center of the stage. Omit it to keep the position inside the view. Drag from anywhere in the lens, use the arrow keys for ten-point steps or hold Shift for forty-point steps. VoiceOver users can move the lens in four directions and recenter it.

```swift
struct MapLens: View {
    @State private var position = CGPoint.zero
    let artwork: Image

    var body: some View {
        GlassScene {
            artwork.resizable().scaledToFill().clipped()
        } content: {
            GlassMagnifier(
                options: .init(size: 170, depth: 0.55, bend: 1.7,
                               dispersion: 1.4, zoom: 1.29, blur: 0),
                position: $position,
                label: "Map magnifier"
            )
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }
}

struct PresetExample: View {
    @State private var open = false

    var body: some View {
        GlassScene {
            LinearGradient(colors: [.pink, .yellow, .indigo],
                           startPoint: .leading, endPoint: .trailing)
        } content: {
            GlassCard(style: .glisseRegular) {
                GlassDialog(isPresented: $open, style: .dialog, dim: 0.3) {
                    GlassButton("Preview") { open = true }
                } content: {
                    GlassDialogTitle("Panel preview")
                    GlassDialogFooter { GlassDialogClose("Done", variant: .solid) }
                }
                .padding(32)
            }
        }
    }
}
```

`GlassMagnifierOptions` exposes size, depth, bend, dispersion, zoom and blur. Negative bend reverses refraction. A press increases the diameter by up to 6% and adds up to 0.16 to zoom. Set `live: true` for a continuously changing source. A static source reuses the same texture as the lens moves.

`GlassPanelStyle` includes the tuner’s `.card`, `.cardBefore221`, `.glisseRegular`, `.glisseDefault` and `.dialog` presets. Its light and dark tones store tint, border and bezel shine separately. The blur in points is half the frosted radius. You can pass `optics:` to override individual properties of a preset. To use JSON from the original tuner, decode `GlassPanelStyle` or `GlassMagnifierOptions` with `JSONDecoder`. Read a dialog’s additional `dim` key separately and pass it to the dialog. Use **View code** in the gallery to inspect or copy the values.

### Scrolling and native backgrounds

```swift
struct MovingBackdrop: View {
    var body: some View {
        GlassScene(surface: .white, sampling: .mounted(framesPerSecond: 30, scale: 1.5)) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<24) { row in
                        Text("Swatch \(row + 1)")
                            .font(.largeTitle.bold())
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .background(Color(hue: Double(row) / 24, saturation: 0.6, brightness: 0.9))
                    }
                }
            }
        } content: {
            GlassLayer(tint: 0.04, swell: false, optics: .init(magnify: 0.7))
                .frame(width: 160, height: 160)
        }
        .clipped()
    }
}
```

The default `.rendered` option uses SwiftUI’s image renderer. Choose `.mounted` for a scroll view or representable. The scene hosts the background separately, forwards the environment and captures only that view. Keep interactive background content in the scene’s first closure. A `.glassBackdrop` modifier is decorative and disables background hit testing. A static foreground can update its lenses as the background scrolls without enabling `live` on each control.

Sampling defaults to a maximum of 30 frames per second at 1×. When a snapshot costs more than half of the interval, the sampler waits up to half a second to give input and layout time on the main thread. The requested scale is limited by display scale and a 4-megapixel budget. The lens itself keeps its usual resolution. An unchanged picture skips foreground updates. A rate of zero takes a single sample after layout and again when size or appearance changes. Continuous capture pauses for inactive scenes and Reduce Transparency. Faster rates increase CPU work and memory traffic. Profile your layout on a device.

Mounted snapshots include the visible background as a whole, including visible content marked `.glassRefractionExcluded`. Keep excluded content in the foreground, or pass `sampling: .image(frame)` with a `CGImage` covering exactly the scene bounds. The supplied image controls refraction while the background closure still paints what the user sees. Refresh that value when your own renderer produces a new frame. Some system surfaces, video and protected content cannot be captured.

### Existing AppKit or UIKit views

You can put a glass control above an existing sibling view without reparenting it. The source must be in the same window as the host. Do not pass their common parent or a view containing the foreground. The source holds the view weakly.

```swift
@MainActor
func overlayButton(on picture: GlassPlatformView, action: @escaping () -> Void) -> GlassPlatformView {
    let source = GlassBackdropSource(picture)
    let content = GlassButton("Details", size: .lg, tint: 0.2, action: action)
        .padding(30)
        .glassBackdrop(from: source, surface: .white, framesPerSecond: 24,
                       scale: 2, reach: 32)
    return GlassHostingView(rootView: content)
}
```

Add the returned host to the same container as the picture and position it over the region you want to bend. `GlassPlatformView` means `NSView` or `UIView`. At a zero frame rate, keep a reference to the source and call `invalidate()` after layout, scrolling or an image load. `invalidateAfterSettling()` coalesces repeated updates. Changing `source.options.cacheKey` triggers a new sample. The `onStale` closure is for application-specific invalidation work. A live source polls for changes when its scene is active.

- The sibling modifier converts its frame into the source’s local coordinates and includes `reach` points around it. Use a view without rotation or perspective. A rectangular crop cannot undo those transforms.
- For a custom canvas, `source.image(in:scale:)`, `source.draw(in:region:origin:scale:)` and `source.drawAround(_:reach:in:scale:)` use top-left coordinates on both platforms. For a raw native rectangle, `GlassViewSnapshot.image(in:rect:scale:)` uses the source view’s own coordinate system.
- Use `source.options.skip` to mask a subview’s rectangular area. It becomes transparent unless a `replacement` image of the clean background is supplied. Supply `isPinned` to identify pinned subviews and `pinnedIn` to limit their visible areas. `source.found` reports their identities, whether they intersect the sampled region and whether a visible subview has Core Animation activity. The original views keep their visibility and event handling.
- These captures include only the specified app-owned view. They are suitable for ordinary text, images and drawing. Video, secure content, other GPU surfaces and remote views may be missing. Use an explicit rendered image whenever the source contains content you need to omit reliably.

### Drawing your own control

``GlassCanvas`` runs the control shader over two transparent Core Graphics layers. Draw in points from the top left. Set ``fgUnderLens`` to one to hide the foreground inside the lens, or to zero to keep it. Lens geometry uses design units. With ``unit: 1``, a unit is one point.

```swift
struct StripeLens: View {
    @Environment(\.glassTuning.control) private var optics
    @State private var handle = GlassCanvasController()

    var body: some View {
        let spec = GlassCanvasSpec(width: 280, height: 144, fgUnderLens: 1,
                                   cursorLight: true) { back, front, _, _ in
            for index in 0..<14 {
                let rect = CGRect(x: 5 + 20 * index, y: 20, width: 12, height: 104)
                back.setFillColor(red: 0.1, green: CGFloat(index) / 14, blue: 1, alpha: 1)
                back.fill(rect)
                front.setFillColor(gray: 0.55, alpha: 1)
                front.fill(rect)
            }
            return GlassLensState(center: CGPoint(x: 140, y: 72),
                                  size: CGSize(width: 128, height: 96),
                                  cornerRadius: 32, optics: optics)
        }
        GlassCanvas(spec, controller: handle)
            .accessibilityLabel("Striped lens")
    }
}
```

Use ``GlassControlOptics.scaled(by:)`` to scale the spatial coefficients, or ``GlassLensState.pressed`` to interpolate between resting and held shapes. The optional ``step`` closure receives elapsed seconds and Reduce Motion. Return true while the animation needs another frame. Use ``alwaysRender`` for continuous drawing. ``GlassCanvasController`` provides ``invalidate()``, ``render(_:scale:theme:surface:pointer:)`` for a still image, ``stats()``, ``resetStats()`` and permanent ``dispose()``. The [custom control example](../Sources/GlassGallery/ControlLab.swift) adds drag and accessibility adjustments.

For a standalone displacement texture, call ``createRefractionMap(shape:width:height:radius:strength:basis:)`` with a rectangle, rounded rectangle, circle or ellipse. ``basis`` is the picture size. Subtract 0.5 from the image’s normalized red and green channels and multiply by the returned ``scale`` to obtain the x and y displacements. Use ``pngData()`` to export the map.

### Drawing your own surface

Use ``GlassSurfaceCanvas`` to paint a scene through a lens and a different picture in its rim. Everything you see outside the glass comes from your own view. This example repeats the three bands in the back texture and shows a white reflection from above.

```swift
struct JoinedPane: View {
    @State private var handle = GlassCanvasController()

    private static func stripes(_ c: CGContext) {
        for i in 0..<3 {
            c.setFillColor(red: 0.1, green: 0.28 * CGFloat(i + 1), blue: 1, alpha: 1)
            c.fill(CGRect(x: 100 * i, y: 0, width: 100, height: 160))
        }
    }

    private var spec: GlassSurfaceSpec {
        var canvas = GlassSurfaceSpec(width: 300, height: 160) { refresh, _ in
            var lens = GlassSurfaceLens(
                rect: CGRect(x: 42, y: 34, width: 112, height: 92),
                corners: .init(24), optics: .init(rim: 1.35, mirror: 1.3),
                refraction: .init(refract: 34, magnify: 0.08) { back, _ in
                    Self.stripes(back)
                    return refresh
                },
                reflection: .init(height: 92) { around, reach in
                    around.setFillColor(gray: 1, alpha: 1)
                    around.fill(CGRect(x: -reach, y: -reach, width: 300, height: reach + 24))
                }
            )
            lens.blob = GlassBlob(
                bounds: CGRect(x: 64, y: -46, width: 92, height: 92),
                radius: 46, softness: 40, tint: 0.28, blur: 4,
                color: .white, borderAlpha: 0.4, borderWidth: 1
            )
            return lens
        }
        canvas.button = true
        return canvas
    }

    var body: some View {
        Canvas { context, _ in context.withCGContext { Self.stripes($0) } }
            .frame(width: 300, height: 160)
            .overlay { GlassSurfaceCanvas(spec, controller: handle) }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .accessibilityLabel("Two joined glass panes")
    }

    func stillFrame() -> CGImage? {
        GlassCanvasController().render(spec, scale: 2, theme: .light)
    }
}
```

- ``rect``, corners, the painted layers, press regions and the reflection reach use top-left canvas coordinates in points. ``bodyX`` shifts the main body horizontally. ``blob.bounds``, droplets and the highlight point are offsets from the lens center. A primary horizontal droplet and up to four additional droplets can coexist. ``unit`` converts design dimensions such as bevel and refraction to points. ``scale`` selects pixels per point.
- ``GlassBlob`` can share the main material or use its own tint, blur, bend, saturation and border. Pass a tint, including zero, to enable an independent material. ``neck.x`` is the neck center and ``neck.y`` its width. ``fade`` and ``fadeReach`` control the blend. ``excludesBody`` leaves room for a separate trigger. ``GlassHighlight`` can target the body or panel with its own halo strength.
- The lens supplier gets ``refresh`` on first layout, after size, theme or origin changes and on ``invalidate()``. A nil lens clears the drawing. The painter runs with empty contexts. Return true for fresh content or false to allow the last upload to be reused. Always paint the requested region when ``part`` is enabled and the lens moves. ``hasForeground`` adds an independent front texture. The optical options include a radial field and a bezel with signed bend, zoom, color split and shine.
- ``repaint()`` updates the painted picture. ``surroundingsChanged(moving: true)`` holds the old reflection while a neighboring view scrolls. Call ``surroundingsChanged()`` when it stops to take another picture and fade into it. A live reflection samples up to 2.5 times per second. Use a separate controller for each canvas. ``lightOf`` shares a press across canvases using window coordinates. Supply ``origin`` for offscreen rendering.
- ``button`` adds a press flash. ``pressArea`` restricts presses and ``choiceAreas`` lists selectable rows. ``pull`` enables the same elastic resistance as a button. ``grow`` scales the result. The controller reports ``held``, ``pulled`` and the window rectangles of joined neighbors in ``near``. To join a non-button surface, set ``joinsNeighbors`` and wrap siblings in ``.glassCohesion()``. Attach native actions and accessibility to the enclosing control.
- ``step`` advances an animation while it returns true. ``drive`` lets an external animation request frames and returns a cancellable task. ``drawn`` and ``lost`` report rendering results. The standalone ``render`` call returns the transparent glass layer for compositing over your artwork, without advancing time. The [Joined Glass example](../Sources/GlassGallery/SurfaceLab.swift) includes a draggable surface and keyboard adjustments.

## Buttons, groups and async work

```swift
struct ActionsExample: View {
    @State private var saved = 0
    @State private var revision = 0

    var body: some View {
        VStack(spacing: 24) {
            GlassButtonGroup {
                GlassButtonGroupItem(reveal: "New", action: { revision += 1 }) {
                    GlassIcon("plus", size: 16)
                }
                GlassButtonGroupSeparator()
                GlassButtonGroupText("Draft \(revision)")
            }
            .foregroundStyle(.black)

            GlassActionButton(
                "Save", pendingLabel: "Saving", successLabel: "Saved",
                errorLabel: "Retry", resetAfter: 1.4, resetKey: revision,
                material: .tinted(.blue), size: .lg
            ) {
                try await Task.sleep(for: .milliseconds(650))
                saved += 1
            }
            .foregroundStyle(.white)

            GlassSlideToConfirm(
                "Slide to archive", pendingLabel: "Archiving",
                successLabel: "Archived", threshold: 0.9,
                resetAfter: 1.5, fillColor: .indigo, mirror: true
            ) {
                try await Task.sleep(for: .milliseconds(450))
                revision += 1
            }
            .glassSlideFill { fraction in
                LinearGradient(colors: [.purple.opacity(0.6 + 0.4 * fraction), .indigo],
                               startPoint: .leading, endPoint: .trailing)
            }
            .frame(maxWidth: 340)
            Text("Saved \(saved) times")
        }
    }
}
```

Use `.disabled(true)` to remove a button from keyboard navigation. `.glassDisabled(unavailable, focusableWhenDisabled: true)` keeps a keyboard stop while disabling clicks, shortcuts and activation. The accordion uses this behavior for Previous and Next at the ends of its list. Disabling the containing group removes every stop.

Compose `GlassButtonGroup` instances inside an outer group to separate clusters. Set `orientation`, `size`, `loop`, `expanded` or individual `horizontalPadding`. A label supplied through `reveal` appears on focus, hover or touch. `.glassButtonGroupItem()` applies group focus behavior to another native control. `GlassSwap(text)` animates a changing string one character at a time. `GlassSwap(key) { … }` animates custom content as a unit. `GlassReveal` measures both faces and clips the word as the width changes. Use `keep: true` to keep the icon, `gap:` for spacing and the `word:` builder for rich content. Apply `GlassRevealStyle().animation` to match a change in the surrounding layout. Customize `GlassTuning.swap` and `GlassTuning.reveal` to adjust timing, curves, blur and touch hold.

A plain `GlassButton` also supports an `asyncAction`. It disables repeat activation, announces slow work after one second and reports errors to `onError`. Supply a `GlassButtonActivity` to read `isPending`, inspect the last `error` or cancel early. Use `@Environment(\.isGlassButtonPending)` in a child label for custom progress feedback. Leaving the screen cancels the task.

`GlassSlideToConfirm` has separate switches for the idle hint, shimmer, fill and mirrored thumb. The `slide` section of `GlassTuning` sets the shimmer period, reach and width, how frequently and how fast the thumb nudges, and how long to hold Return or Space. For example, `.glassTuning(\.slide.shimmerSeconds, 2.5)` slows the shimmer. The band starts when the slider is visible. Turning on Reduce Motion disables it.

`GlassCounter` can roll forward or follow the direction of the value with `follow: true`. For a custom format, pass a locale and number format or a formatter closure. To tune the drums, use `GlassReelStyle` with `.glassReelStyle`. You can set the angle between digits, neighbor size and fading, turn speed, stagger, acceleration, blur, and the time and position of the final bounce.

Async buttons and confirmation sliders start one operation at a time. Throwing restores the ability to retry. A zero reset interval keeps success visible. A positive interval is in seconds. Pass a `GlassActionController` to inspect progress or reset it explicitly. `GlassActionButton` also accepts an icon, a state-dependent label and an error callback. `GlassSlideToConfirm` exposes the threshold, hint, fill, text color, mirror and shimmer. The optional `.glassSlideFill` builder receives progress from zero to one. Its content is refracted under the thumb. The success tint still uses `fillColor`. Both can coordinate with a page sweep.

## Forms, tabs and date reels

```swift
struct ControlsExample: View {
    @State private var email = ""
    @State private var notifications = true
    @State private var remember = false
    @State private var volume = 40.0
    @State private var plan: String?
    @State private var section = "daily"
    @State private var date = Date()
    @State private var fields = GlassFormValues()
    @State private var attempt = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GlassInput("Email", text: $email, name: "email",
                           clearable: true, invalid: attempt > 0 && email.isEmpty,
                           attempt: attempt)
                GlassInputError("Enter your email",
                                match: attempt > 0 && email.isEmpty, attempt: attempt)
                GlassSwitch(checked: $notifications, label: "Notifications",
                            description: "Banners and sounds", name: "alerts")
                GlassCheckbox(checked: $remember, label: "Remember this device",
                              name: "remember", shape: .circle)
                GlassRangeSlider(value: $volume, in: 0...100, step: 5,
                                 label: "Volume", name: "volume",
                                 startIcon: "speaker.fill", endIcon: "speaker.wave.3.fill")
                GlassSelect("Plan", options: [.init("s", "Standard"), .init("p", "Pro")],
                            value: $plan, placeholder: "Choose a plan", name: "plan")
                GlassTabs(options: [.init("daily", "Daily"), .init("weekly", "Weekly")],
                          value: $section, label: "Frequency", name: "frequency")
                GlassDateReel(date: $date, minuteStep: 5, label: "Send at", name: "send")
                GlassButton("Check form") { attempt += 1 }
                Text("Included fields: \(fields.fields.count)")
            }
            .padding(24)
            .glassForm("preferences")
        }
        .glassFormValues($fields, for: "preferences")
        .glassPresentationHost()
    }
}
```

- `GlassInput` uses a native text or secure field. You can supply leading and trailing content, a focus binding, validation state, a clear action and a field-style closure. Increment `attempt` on resubmission to replay the shake and `GlassInputError`. Set `hideAfter` to `nil` to keep the error visible.
- `GlassSwitch`, `GlassCheckbox` and `GlassRangeSlider` are aliases for `Switch`, `Checkbox` and `RangeSlider`. Each supports color overrides, scheme, sizing and token overrides. Omit the binding to store the state locally. `defaultChecked` on a switch or checkbox and `defaultValue` on a slider choose the initial value. The `onChange` closure receives edits with either mode. Switches can put the caption on either side. Range sliders expose lens optics, stretch, smoothing, the press spring and editing notifications. A slider rounds to multiples of the step from zero, matching the web examples. Set `stepOrigin: .minimum` to count steps from the range’s lower bound. Omit an icon or pass `"none"` to remove it.
- Name controls for `GlassFormValues`. A field’s explicit `form` overrides the surrounding `.glassForm`. Attach the collector above all controls it should see. Disabled controls, unchecked boxes, off switches and nil choices are omitted. Repeated names retain their order through `values(for:)`. `queryItems` prepares URL query items without initiating any request.
- Use `GlassSelect` with a binding or a local default. `GlassTabOption` and `GlassSelectOption` can carry custom content. On `GlassSelect`, `.glassSelectLabel { Label("Plan", systemImage: "person") }` replaces the visible label and keeps the plain title as the accessible name of the trigger. `GlassTabs` takes an optional or nonoptional selection, supports vertical layout and skips disabled choices. For a freeform selection layout, wrap views in `GlassLens(value:)` and mark each child with `.glassLensItem(value)`.
- `GlassDateReel` accepts `date:`, optional `value:` or local ISO `isoValue:`. Use `createDateInputController()` or `createTimeInputController()` with its `binding` for programmatic selection. Set mode, locale, time zone, hour cycle, bounds, minute step, required and unavailable dates. `GlassDateReelOptions` exposes drum geometry, wheel sensitivity, intro staggering and springs. `GlassCounter` separately supports a locale, a number format or a formatter closure, follow mode and `GlassReelStyle`. Add `.glassCounterMetrics(lineHeight: 20, tracking: -0.25)` for fixed line metrics and fractional digit spacing during both rolling and settling.

### Programmatic editing and validation

```swift
struct AddressField: View {
    @State private var email = GlassInputController(rules: .init(required: true, format: .email))

    var body: some View {
        VStack(spacing: 0) {
            GlassInput("Email", controller: email, onValueChange: { next, change in
                if next.contains(where: \.isWhitespace) { change.cancel() }
            })
            GlassInputError("Enter an email", controller: email, match: .valueMissing)
            GlassInputError("Check your address", controller: email, match: .typeMismatch)
            GlassButton("Continue") {
                if !email.validate() { email.focus() }
            }
            .padding(.top, 48)
        }
    }
}
```

Use one `GlassInputController` per mounted field. Assign `value` or call `getValue()`, `setValue(_:)`, `clear()`, `reset()` and `focus()` from the owning view. With `text:` the binding owns the value. Omit both the binding and controller to use local state starting at `defaultValue`. The change handler receives the previous value and reason for typing, a clear-button press, a reset or a programmatic write. Calling `cancel()` rejects the proposed change. Writes made directly to the parent binding bypass this handler.

`GlassInputRules` checks required values, email or URL format, UTF-16 length, a whole-string Swift regex and a custom validator. Return triggers validation. Call `validate()` on submit from a button or `setIssue(.custom("Taken"))` to report a server error. Passing a controller to `GlassInputError` shows the matching issue and repeats the animation on each failed attempt. The pill draws in an overlay. Leave room beneath the field. `GlassTuning.input` controls the shake keyframes, easing curves, error spring, pill lifetime and clear-button timings. The `hideAfter` argument on an individual error overrides the inherited lifetime.

## Search

```swift
struct SearchExample: View {
    @State private var query = ""
    @State private var chosen = ""
    private let layers: [GlassSearchLayer] = [
        .init("library", label: "Library", systemImage: "books.vertical", items: [
            .init("notes", label: "Notes", keywords: ["writing"]),
            .init("images", label: "Images", keywords: ["photos"])
        ]),
        .init("recent", label: "Recent", systemImage: "clock", search: { text in
            guard !text.isEmpty else { return [] }
            return [.init("recent-\(text)", label: "Find \(text) in recent items")]
        })
    ]

    var body: some View {
        VStack(spacing: 16) {
            GlassSearch(layers: layers, label: "Search", placeholder: "Find an item",
                        query: $query, defaultLayer: "library", arrive: true,
                        onAction: { item, layer in
                chosen = "\(layer.label) / \(item.label)"
            })
            Text(chosen)
        }
        .frame(maxWidth: 480, maxHeight: .infinity)
        .glassPresentationHost()
    }
}
```

`GlassSearch` supports static items and async search providers, a controlled layer or default layer, query and layer callbacks, keyword ranking, keyboard selection, a custom empty view, a result limit and async activation. Use stable identifiers for layers and items. `GlassSearchOptions` contains the springs, label timings, group geometry, scrolling text and bud transitions.

### Adjusting the field and card surfaces

`GlassSearchAppearance` mirrors the Search lab. Set `options.appearance` to apply its tint, blur, outlines and highlights together. Any individual tint, blur or optics passed to the field take precedence. `GlassCardAppearance` supports independent light and dark colors and opacity for the card, inner border and outer outline. Its colors use 24-bit RGB.

```swift
struct LibraryPanel: View {
    var layers: [GlassSearchLayer]

    private var search: GlassSearchOptions {
        var appearance = GlassSearchAppearance()
        appearance.tint = 0.48
        appearance.mirror = 0.45
        appearance.outlineAlphaDark = 0.2
        var options = GlassSearchOptions()
        options.appearance = appearance
        return options
    }

    private var card: GlassCardAppearance {
        var appearance = GlassCardAppearance()
        appearance.light.borderAlpha = 0.14
        appearance.dark.tintColor = 0x191c26
        appearance.dark.outlineColor = 0x8e96b2
        appearance.dark.outlineAlpha = 0.34
        return appearance
    }

    var body: some View {
        GlassCard(appearance: card) {
            GlassSearch(layers: layers, label: "Library", arrive: true, options: search)
                .padding(22)
        }
    }
}
```

## Cards, badges, accordions and carousels

```swift
struct CollectionExample: View {
    @State private var expanded: Set<String> = []
    @State private var page = 1
    private let colors: [Color] = [.orange, .blue, .mint, .purple]

    var body: some View {
        VStack(spacing: 30) {
            GlassCard(tint: 0.42, blur: 8, corners: .init(26)) {
                Text("Saved colors").glassFont(size: 20, weight: .semibold)
                    .padding(30)
            }
            .overlay(alignment: .topTrailing) {
                GlassBadge("New", color: .orange).offset(x: 8, y: -8)
            }
            .glassBadgeHost()

            GlassCarousel(count: colors.count, slideSize: 186, height: 210,
                          page: $page, interval: 4, loop: true,
                          bend: .init(), label: "Colors") { item in
                RoundedRectangle(cornerRadius: 24)
                    .fill(colors[item.index])
                    .overlay { Text("Color \(item.page)") }
            }

            GlassAccordion(variant: .tiles, value: $expanded) {
                GlassAccordionItem("mix", title: "Mixing colors") {
                    Text("Combine adjacent swatches.")
                    GlassAccordionNext()
                }
                GlassAccordionItem("save", title: "Saving colors") {
                    Text("Keep your favorites together.")
                    GlassAccordionClose()
                }
            }
        }
        .frame(maxWidth: 480)
    }
}
```

`GlassCard` takes any view builder. Apply your own padding and clip content that should stay within the face. A badge has separate text, separator dot, fill, tint, speed and hover settings. Put `.glassBadgeHost()` after the badge overlay to accelerate it when the parent is hovered.

`GlassAccordion` supports pills and tiles, controlled or default open IDs and a `GlassAccordionController`. Set `multiple`, `collapsible`, `bounce` and `tempo` as needed. A trigger builder replaces the standard title. Pass `showsDisclosureIcon: false` if it already contains your own icon. `GlassAccordionList` lays out content, while previous, next and close controls operate on the current section.

`GlassBadge` draws text and its dot through the lens. Use `speed` in repetitions per second, `width`, `height`, `fontSize`, `color`, `ink`, `tint` and `dotColor` for individual badges. Use `GlassBadgeMotion` for acceleration and spacing. Add `.glassBadgeHost()` to the parent whose hover speeds up the text. For tinted badges straddling a tile, supply that tile with `.glassBackdrop` so the color changes across the edge.

Carousel pages are **one-based**. `item.index` is zero-based for array lookup. A slide receives page, count, visibility, selection and distance. Set `orientation` to `.vertical` for a vertical track. Use `GlassCarouselOptions` for geometry, blur and motion, `GlassCarouselBend` for distortion, or omit the bend to keep flat slides. Change `revision` when a slide’s artwork changes without changing the item count or size. Use a controller or bindings to read and set the page and playback. Step and play controls can be replaced using the controls builder. The gallery’s carousel examples use the same vector fruit artwork in the native and refracted layers.

## Menus, popovers and dialogs

Place `.glassPresentationHost()` on a container large enough for the open content. The host moves panels above clipping and scrolling views. Inner dialogs and submenus get their own presentation layers.

```swift
struct PresentationExample: View {
    @State private var showDetails = false
    @State private var preview = true
    @State private var order = "name"
    @State private var answer = ""
    @State private var confirmation = createConfirm()

    var body: some View {
        VStack(spacing: 24) {
            GlassMenu("View", items: [
                .checkbox("Preview", checked: $preview),
                .group("Sort by", items: [
                    .radio("Name", value: "name", selection: $order),
                    .radio("Date", value: "date", selection: $order)
                ]),
                .separator,
                .asyncAction("Refresh", shortcut: "Mod+R") {
                    try await Task.sleep(for: .seconds(1))
                    answer = "Refreshed"
                }
            ], width: 220)
            .glassMenuOptions(.init(loop: false, pendingAnnouncement: "Refreshing"))

            GlassPopover(isPresented: $showDetails) {
                GlassPopoverTrigger("Details", systemImage: "info.circle",
                                    isPresented: $showDetails)
            } content: {
                GlassPopoverTitle("Current order")
                GlassPopoverDescription("Sorted by \(order)")
                GlassPopoverClose("Done")
            }

            GlassDialog(controller: confirmation, alert: true) {
                GlassButton("Clear selection") {
                    Task {
                        if await confirmation.confirm() { answer = "Cleared" }
                    }
                }
            } content: {
                GlassDialogTitle("Clear the selection?")
                GlassDialogDescription("The saved files will stay in your library.")
                GlassDialogFooter {
                    GlassDialogClose("Cancel", result: false)
                    GlassDialogClose("Clear", variant: .destructive, result: true)
                }
            }
            Text(answer)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .glassPresentationHost()
    }
}
```

- `GlassMenu` grows from its trigger. `GlassDropdownMenu` stretches by default and morphs over the anchor when `over` is supplied. Both accept sides, alignment, offsets, a width and an optional open binding. A trigger closure receives that binding. Put an entire `GlassButtonGroup` in the trigger when a menu should emerge from the group.
- Menu item cases include actions, checkboxes, radio choices, submenus, groups, labels, separators and custom views. An action dismisses by default and choices stay open by default. Each submenu can take a `GlassSubmenuStyle` for its width, height limit, offsets, side, alignment, corner radius, optics and transition. Use `closeOnSelect` to override either. `GlassMenuOptions` adds looping, submenu delay, shortcuts and data callbacks. `submenuGrace` allows time to cross a neighboring row on the way into a submenu. Set it to zero for immediate switching. `itemShortcuts: false` keeps hints visible and disables activation by shortcut, including when a menu is closed. Async work shows progress, prevents duplicate invocation, and leaves the row available for retry if the operation throws. Assign distinct `value` strings to async actions that share a title. Shortcuts accept forms such as `Mod+R` and `⌘R`.
- A menu opens when you release the button over its trigger. Pull away and release to cancel. On Mac, `.glassMenuOptions(.init(pressDrag: true))` enables an alternate gesture. Press the trigger, move to an item, then release to choose it. `GlassButtonStyle` supports this automatically. For a group, add `.glassMenuTrigger()` to the individual item that opens the menu. You can use the same modifier on another custom trigger.
- `GlassSelect` shows no initial highlight when opened by touch. Set `highlightOnTouch: true` in `GlassMenuOptions` for a highlight. On a keyboard, typing a name while the picker is closed selects an available item, and repeating a letter cycles through matches. Home and End open at the first and last available items.
- `GlassPopupController<Payload>` lets triggers pass typed data to a shared menu or popover through `present(_:)` and `binding`. With no payload, use `createMenuController()` or `createPopoverController()`. For fully custom presentations, compose `GlassPopup`, `GlassPopupLayout`, `GlassPopupAnchor`, `GlassPopupSurface` and `GlassPopupText`.
- `GlassPresentationOptions` configures dismissal, hover delays, focus, collision margins, interactive rectangles, an optional sheet and open or close completion. Apply it with `.glassPresentationOptions(...)`. Use `initialFocus: false` to leave focus at the trigger or supply a custom focus binding inside the presentation. Escape still respects `dismissible`, `closeOnEscape` and `onDismissAttempt`. The default style is `.glass`. Choose `.sheet` for a system sheet or `.automatic` to switch to a sheet only at compact horizontal sizes. The sheet uses platform presentation and system swipe behavior. Pass `inline: true` on a dialog to constrain the glass pane to its trigger’s bounds. Use `keepMounted: true` on a glass presentation to retain the pane’s SwiftUI state between openings. A system sheet follows the operating system’s presentation lifecycle.
- For a complex glass menu or alert, try `.glassPresentationOptions(.init(focusAfterReveal: true, keepMounted: true))`. This prepares the pane with the trigger and defers the keyboard focus request until the pane is visible. Escape still works during entry. If a form requests focus in `onAppear`, leave `keepMounted` off so the request runs when the form opens.
- A dialog can use a Boolean binding, a controller or the `.glassDialog` view modifier. An unanswered confirmation resolves to false on cancellation, dismissal or replacement. An alert ignores background taps. `GlassDialogClose` can set the result explicitly. A custom control can use `@Environment(\.answerGlassDialog)` and `@Environment(\.dismissGlass)`.

### Returning a value after asynchronous work

A dialog can wait for a submission and keep editing possible if it fails. In this example `validate` rejects empty titles before any work starts. The controller receives a named result when the action completes.

```swift
struct PublishExample: View {
    @State private var dialog = GlassDialogController()
    @State private var title = ""
    @State private var outcome = "Publish draft"
    @State private var issue: String?
    let publish: @MainActor (String) async throws -> Void

    var body: some View {
        GlassDialog(controller: dialog) {
            GlassButton(outcome, asyncAction: {
                issue = nil
                let result = await dialog.open(payload: title)
                if result.value == "publish" { outcome = "Published" }
            })
        } content: {
            GlassDialogTitle("Publish this draft?")
            TextField("Title", text: $title)
                .disabled(dialog.isPending)
            if let issue { Text(issue).foregroundStyle(.red) }
            GlassDialogFooter {
                GlassDialogClose("Cancel")
                GlassDialogClose(
                    dialog.isPending ? "Publishing…" : "Publish",
                    variant: .solid,
                    result: true,
                    value: "publish",
                    validate: {
                        guard title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                            return true
                        }
                        issue = "Enter a title."
                        return false
                    },
                    onError: { issue = $0.localizedDescription },
                    asyncAction: {
                        issue = nil
                        try await publish(title)
                    }
                )
            }
        }
        .glassDialogOptions(.init(pendingAnnouncement: "Publishing the draft"))
    }
}
```

`GlassDialogController.open(payload:)` returns the accepted flag, optional string value and reason. Use `confirm()` for a Boolean result. A named value of `"confirm"` is affirmative by default. An explicit `result:` takes precedence. With no named value, quiet buttons cancel and solid or destructive buttons accept by default.

In custom content, read `@Environment(\.isGlassDialogPending)` or send a `GlassDialogResult` through `@Environment(\.finishGlassDialog)`. A close action holds the pane open and blocks additional submissions until it finishes. A thrown error allows a retry. Calling `controller.close()` cancels outstanding work and dismisses the pane. `GlassDialogOptions.shouldClose` can veto a proposed answer and `onResult` observes accepted changes from the pane. The controller’s `lastResult` also covers programmatic closure, cancellation, replacement and removal of the host.

## Toasts and page effects

```swift
struct EffectsExample: View {
    @State private var notices = GlassToastCenter()
    @State private var page = GlassSweepController()
    @State private var published = false

    var body: some View {
        GlassScene(surface: .white) {
            LinearGradient(colors: published ? [.mint, .cyan] : [.orange, .pink],
                           startPoint: .top, endPoint: .bottom)
        } content: {
            VStack(spacing: 24) {
                GlassActionButton(
                    published ? "Unpublish" : "Publish",
                    pendingLabel: "Working", successLabel: "Done",
                    errorLabel: "Retry", resetAfter: 2,
                    sweep: .init(from: .center,
                                 colors: [.blue, .cyan, .mint, .white],
                                 change: { published.toggle() })
                ) {
                    try await Task.sleep(for: .milliseconds(600))
                }
                GlassButton("Notify") {
                    notices("Changes saved", description: "The draft is up to date.",
                            action: .init("Undo") { published.toggle() })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassSweeps(page)
            .overlay {
                GlassToaster(toaster: notices, side: .bottom, align: .center)
            }
        }
    }
}
```

Keep a `GlassToastCenter` per scene to isolate windows. A posted message returns an ID. Use it to update, dismiss or replace a notification. A loading toast waits for resolution. `promise(loading:success:error:operation:)` maps work to messages without bringing back a toast the user already dismissed. A custom toaster builder can compose `GlassToastTitle`, `GlassToastDescription`, `GlassToastActionButton` and `GlassToastClose` or supply a different layout. Use `GlassToastData` for actions, cancellation, priority, custom data and dismissal rules. Configure gathering, position, title, width, visible count, expansion, shortcut, announcement and motion on `GlassToaster`.

Give `.glassSweeps()` the full area the wave should cover. Supply a controller for programmatic sweeps. Pass the initiating control’s global rectangle to `sweepPage(controller:at:options:work:change:)`. The work closure can throw. A failed operation cancels the transition and skips the change. If the effect cannot start, the work and successful state change still run.

- `SweepOptions(from: .center)` loads the center wave preset. Top, bottom, left and right use a traveling front. Set `look: .band` for the band renderer. Palette order runs from back to front. `nil` selects the kit’s palette.
- `SweepWave` controls travel, distortion, blur, hairline, particles and rim, including the additional `cornerRadius` option. `GlassGatherOptions` tunes the pull and ripple. For direct manipulation use `begin`, `pullPage` or `gather`, then end the matching token with `finish` or `cancel`. `warmSweep` prepares the renderer.
- `canGather` checks for a capture host and Metal support with motion enabled. `gatherPage(at:)` plays one ripple at a global point. For a custom gesture, retain the handle returned by `leanPage(at:options:refreshInterval:)`. Call `lean(_:haze:)` with a pull from zero to two and optional haze from zero to one. Call `ripple(_:strength:)` with a fraction of the reach and strength from zero to two. `still()` freezes the sampled picture before a page update and `end()` removes the effect. Use a zero refresh interval for static artwork or call `refresh()` manually. For manual compositing, add `automaticOverlay: false` and place the handle’s `canvas` over the same rectangle as the host. See [RippleExample](../Sources/GlassGallery/Effects.swift).
- `.glassSweepExcluded()` keeps a view’s region live. A registered backdrop supplies the pixels under excluded controls. `skip`, `keep`, `under` and `focus` use global SwiftUI coordinates. The effect only captures the host rectangle. It never requests system screen-recording access.
- Swift time intervals, including action resets, hover delays, carousel intervals and `SweepWave` durations, are seconds. The lower-level band and gather tuning fields preserve the source’s millisecond convention for values such as `run`, `warm`, `ramp` and `release`. Geometry is in points unless a field is a ratio or a design-space multiplier.

### Waves inside a view

Use ``GlassWave`` to animate two local images independently of a page transition. Provide opaque, square-cornered images with the same aspect ratio as the view. ``source`` and ``focus`` are in local points. Apply any overlay that should stay sharp above the effect.

```swift
struct WaveExample: View {
    let before: CGImage
    let after: CGImage
    @State private var player = GlassWavePlayer()
    @Environment(\.glassReducedMotion) private var still

    private var style: SweepWave {
        var wave = SweepWave.lab(from: .center)
        wave.palette = .ocean
        wave.particleCount = 80
        wave.rendering.gain = 1.1
        return wave
    }

    var body: some View {
        VStack {
            GlassWave(before: before, after: after, progress: player.progress,
                      source: CGRect(x: 55, y: 254, width: 210, height: 48),
                      style: style, cornerRadius: 32)
                .frame(width: 320, height: 320)
            Slider(value: Binding(get: { player.progress }, set: { player.scrub($0) }))
            Button(player.isPlaying ? "Pause" : "Play") {
                if player.isPlaying {
                    player.pause()
                } else {
                    player.play(style: style,
                                startingAt: player.progress == 1 ? 0 : player.progress,
                                reducedMotion: still)
                }
            }
        }
        .onDisappear { player.reset() }
    }
}
```

- ``GlassWavePlayer`` and ``GlassWave`` use progress from zero to one. Pausing, scrubbing or replacing playback cancels the previous completion handler. Set ``speed: 0.25`` for quarter speed. Pass the environment’s motion preference to the player to match the view’s short fade. [Wave Lab](../Sources/GlassGallery/WaveLab.swift) shows the complete interactive card, including snapshot generation.
- ``SweepWave.lab(from:)`` selects the standalone wave’s anticipation, gather and palette settings. ``SweepOptions.landing`` lets the wave cross the slider and the check appear before the wave. The slider’s `fallbackBeat` holds the check for 520 ms if the transition is unavailable. This preset reproduces the landing page transition. ``SweepColorSet`` contains the seven page presets. Set ``wave.palette`` to a ``GlassWavePalette`` preset, ``.single(.indigo)`` or your own set of up to nine colors with separate ``ahead`` and ``behind`` colors. Setting it back to ``nil`` uses the page colors or the original cosine palette.
- ``GlassWaveRendering`` exposes ``alpha``, ``floor``, ``gain``, ``round``, ``same`` and ``release``. For your own drawing, construct a ``GlassWaveFront`` from normalized progress. Use ``GlassWaveParticle(index:style:)`` with a one-based index and ``spot(at:source:style:)`` to find the dot’s position and opacity in the same design coordinates.

### Rendering a wave into an image

Use `GlassWaveRenderer` when another view supplies changing images, or when you need to render one frame at a time in an AppKit or UIKit view. The renderer owns two picture slots and keeps their filtered copies between frames. The example assumes the images are 520 × 408 pixels at 2×.

```swift
@MainActor
func renderWave(before: CGImage, after: CGImage, progress: Double) -> CGImage? {
    let size = CGSize(width: 260, height: 204)
    let box = CGRect(x: 61, y: 70, width: 84, height: 36)
    let style = SweepWave.lab(from: .center)
    let player = GlassWaveRenderer(size: size, scale: 2)
    guard player.setScreen(before, blur: style.blur),
          player.setScreen(after, for: .revealed, blur: style.blur) else { return nil }
    let front = GlassWaveFront(progress: progress, source: box,
                               size: size, style: style)
    return player.render(front: front, style: style,
                         dots: style.dots(at: front, source: box))
}
```

For playback, create the renderer once. Call `prime` with a sample front to warm it up, then call `render` whenever the progress changes. Each call returns a completed image and updates `image`. The shared clock and SwiftUI transitions are optional here.

- To revise part of an input image, use `patchScreen(.content, source: patch, x: 40, y: 60)`. Coordinates start at the top left in source pixels. Call `reblur(.content)` after the last patch. Call `setBlur` when the desired radius changes. The radius and the size passed to `setSize` are in design points.
- For a transparent overlay, initialize with `options: .init(alpha: true, round: false)`. You can draw the color field and particles without a screen. The opaque default requires content. Pass `options` to `render` to override the renderer’s defaults for one frame.
- To author an individual frame, edit a `GlassWaveFront`. Pass the seven triples from `style.rimLumps(time:size:)` or supply your own center, length and strength for each region of the rim. `GlassWaveSpot.packed(size:)` produces the corresponding dot triples.
- `has` tells you which screens are loaded. `clearScreen` releases one picture. `clear` removes the presented image. `dispose` releases both screens permanently. Releasing a renderer also releases its resources.

## Tuning an app

```swift
struct TunedExample: View {
    private var tuning: GlassTuning {
        var values = GlassTuning()
        values.swell.pressScale = 1.12
        values.glow.wide.amount = 2.8
        values.glow.small.reach = 0.95
        values.glow.morph.hold = 0.36
        values.glow.morphSmall.halo = 0.42
        values.pull.reachMax = 16
        values.mirror.fade = 350
        return values
    }

    var body: some View {
        OpticsExample()
            .glassTuning(tuning)
            .glassTempo(.quick)
    }
}
```

Settings inherit through SwiftUI. An inner key-path override such as `.glassTuning(\.pull.reachMax, 14)` wins over that field in the outer settings. `setGlassTempo` sets the app default and `glassTempo()` reads it. Use the view modifier for per-window tempo and the component initializer for a single control. The system Reduce Motion setting takes priority.

Each `GlassGlowProfile` controls the reach, timing, intensity and halo of a press. A lens up to twice as wide as its height uses `small`. Starting at 2.4 times its height it uses `wide`. The intermediate sizes blend all 16 values. Popups have their own pair in `morphSmall` and `morph`. A brief press uses the same colors and widths with separate hold, rise, fade and spread timing. Use `glow.resolved(for:morphing:brief:choice:)` to inspect the result for a given size.

Use `GlassTuning.popupLab` for the alternate motion demo in the original repository, or call `applyPopupLab()` on an existing configuration to keep your unrelated changes. The gallery’s **Presets** menu lets you save, restore and delete named settings locally. Its **Preview speed** changes popup, dialog, toast, search and page effect timing. Your async work keeps its usual duration.

The gallery exports changed values as Swift. Apply `GlassTuning`, `GlassReelStyle` and `GlassBadgeMotion` with `.glassTuning`, `.glassReelStyle` and `.glassBadgeMotion`. Pass the other exported option records directly to their components. The public records also support values and combinations beyond the ranges offered by the sliders.

