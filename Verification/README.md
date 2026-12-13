# Verifying the native port

See [comparison results and known differences](Results.md) for the measured errors and test coverage.

Open [Evidence/index.html](Evidence/index.html) in a browser, or unzip the evidence archive and open `index.html` beside `metrics.js`. To enable the comparison links from the source archive, extract `LiquidGlass-Comparisons.zip` into `LiquidGlass/Verification`. Keep the media folders together. The viewer loads entirely from disk. Its URL fragment links to the selected demo, appearance, platform and comparison mode.

## What the comparisons measure

**Scenes.** All 56 demos in the [reference tree](https://github.com/bilalgursen/liquid-glass/tree/7780238992b64e7938f45a8273a42c84c7e68f1c/src/docs/demos) run in light and dark modes at 680 × 600 points on Mac and 402 × 874 on iOS Simulator. Chrome renders the corresponding CSS sizes at the same 2× scale. On iPhone a second set uses 3× for both Chrome and the native screenshot, matching the simulator’s screen scale. The 2× set offers a direct comparison with Mac. The iPad set runs on an 820 × 1180 point iPad A16 simulator with a native 2× display. There are 448 scene pairs with iPad included and 336 without. Only the demo stage is compared. The native app chrome is intentionally platform-specific. The reference harness builds the original TSX in production mode, supplies the bundled typefaces and sets a common local clock and locale. Offscreen hosts use an active scene phase so running components can advance. The app fixtures mount an AppKit or UIKit hosting view. They use the same demo data, surface, locale and clock. The native-only examples do not enter the comparisons.

[compare-scenes.cjs](compare-scenes.cjs) checks dimensions, then compares every original PNG pixel without alignment, tolerance shifts or text masks. For a pixel, RGB error is the mean of the absolute differences in its three 8-bit channels. The foreground set is the union of pixels where either image differs by more than five in any channel from the reference’s top-left color. This can include shadows and background artwork. The reported median is the median of the 56 per-demo foreground means. A weighted mean counts every foreground pixel equally. The within-three percentage requires all three channel errors to be at most three.

The heatmap encodes the largest channel difference `d` as RGB `(4d, 2d, d)`, clamped to 255. Black is a match. For display, all three panes use a shared crop around the more visible parts of either image with 35 points of padding. The crop has no effect on the numbers. Thin text, icon edges and continuing animations can cause large local errors even with small mean differences. Inspect the highest-error demos, plus the ones you plan to use.

**Motion.** [gestures.json](gestures.json) defines 112 timed scripts. The last four cover a changing play button, a sample upload that fails on the second attempt and offers Retry, and the landing-page slider with and without reduced motion. The play demo toggles its icon and title. The two landing scripts use the original slider, page pull, sweep and landing preset. Simple colored panels stand in for the website and its router. Nine start before mounting the date reel, both styles of carousel controls, the slider with its idle nudge and the optional search entrance. Four of these include reduced motion. Another script tests a held Space key on the slider. Two isolated runs update the rolling counter while its digits are still moving. For the search entrance the wrapper enables `arrive` on the original example. The main 82 cover all 56 reference demos, including holding a menu trigger, cancelling by dragging away and reopening a selection. Five additional scripts use the repository’s alternate popup lab via import substitutions in disposable demo wrappers. Four more exercise the card on the development Wave Lab route, including a reduced-motion run. The harness supplies the route context and renders the original card. Another five scripts use the original optics tuner’s scene functions directly. They show the magnifier with positive and negative bend, keyboard movement, a Glisse card preset and the inline dialog. The controls around each scene are native to their respective platforms and outside these crops. Chrome receives mouse and keyboard events through Playwright. The Mac test sends local events to its own AppKit window. The harness targets one screenshot every 41.67 ms, stores actual capture start times and skips missed intervals. Both sides run real animations and can lose frames during capture. Each drag event keeps its original sample time. If an AppKit readback delays several consecutive drags, the recorder can deliver them together before the next draw. The event log records each actual delivery time. Each movie uses the nearest available frame on each side at the same elapsed time, starting at zero. The encoder uses a common [crop](regions.json) and 24 fps H.264. It never estimates a visual offset or stretches a transition to match. Use pause, slow playback and frame stepping to inspect timing and trajectories. **Wipe** places the two halves of the same decoded movie at the same position with a draggable divider. **Difference** takes their absolute channel differences and multiplies them by four. Switching layouts preserves the playhead. Lossy video is for review. The PNGs supply the pixel measurements.

[filmstrip.cjs](filmstrip.cjs) also compares the change from each platform’s first frame on downsampled crops. A pixel counts when either platform changes by more than eight levels on any channel. For each browser capture, the script uses the nearest native timestamp. In `Output/motion-pairs/timeline.json`, `deltaMean` reports the mean absolute disagreement between the RGB changes for those pixels. `deltaRatio` divides the total disagreement by the combined absolute change on both sides. Each `samples` row gives the two elapsed times in milliseconds, affected pixel count, summed disagreement and the two total changes, with RGB averaged. These are diagnostics for missed interactions and timing differences. Moving text, different frame rates and tiny changes on a few pixels can produce large ratios.

The Mac harness uses a Release build. It records the gallery’s own `NSHostingView` with AppKit bitmap caching. It stores the bytes with lossless LZ4 compression and waits until the gesture ends to encode PNGs. This avoids screen recording and excludes other windows. It can omit compositor-only effects, especially a blur applied to arbitrary hosted content. In a control experiment, ordinary SwiftUI text blur disappeared in `cacheDisplay` and remained visible in `ImageRenderer`. The counter and letter animations composite their text together so that both paths retain the filtering. Test custom labels in a live window as well as in snapshots.

**iOS motion.** [touch.json](touch.json) defines 30 additional presses and drags. XCTest drives the native app on a portrait 402 × 874 point simulator. Only the debug simulator gallery, launched with the capture arguments, can record. A passive gesture recognizer records the points and sample times of contacts delivered to its own window. It records actual delivery separately, since the system can deliver several samples after a long frame. A display link samples the window’s presentation layer at up to 30 Hz with a short pre-roll. This records programmatic test touches, without capturing the device screen, the keyboard or other apps. The web runner sends the recorded points to Chrome as touch events. Use **Input timing and frame gaps** under a movie to see the sample or planned event times, the browser dispatch times and the native delivery times. A separate table shows the pointer and key events delivered to the web page. It uses a passive capture listener and the midpoint of the shortest of five clock readings. Chrome can combine or cancel input before it reaches the page. A flick can settle on a different entry when event batching changes the velocity over the last 60 ms. The hour gestures request a 20 ms release interval for the flick and a 160 ms pause for the slow drag. This keeps the final move distinct from the release. Real delivery varies. In a separate zero-interval test the browser sometimes delivered the last two moves and the release within 3 ms, even with capture turned off. Captures and event dispatch can lag on a busy machine. The paired video preserves the timing differences. System compositing, masks and text rasterization in a presentation-layer snapshot can differ from UIKit’s whole-view screenshots, which supply the iOS still-image measurements.

The separate iOS UI suite drives the running gallery with XCTest, including taps, text entry, drags, sheets and asynchronous actions. Its checks cover interaction and state. Simulator tests do not measure physical-device frame rate, latency, energy use or color rendering.

**Shaders.** [ParityTests.swift](../Tests/LiquidGlassTests/ParityTests.swift) exports textures, uniforms and raw Metal bytes for 72 isolated frames. [compare.cjs](compare.cjs) supplies the same inputs to the original GLSL in headless Chrome, with the texture coordinate and row-order conversion required by WebGL. The seven shader families cover control lenses and foreground layers, surfaces, wave fronts and particles, bands, bending, gathering and mirrors. A pixel enters the visible count when alpha on either side is nonzero. An exact match requires all four premultiplied RGBA bytes to match. The heatmap uses `(64d, 32d, 16d)` so even a one-level difference is visible. The shader check fails for a case with mean absolute error above one level or more than 5% of visible pixels differing by over three levels. It excludes text, platform compositing and gesture handling. Those appear in the scene and motion comparisons.

**Wave renderer.** [WaveDriverTrace.swift](../Tests/LiquidGlassTests/WaveDriverTrace.swift) and [compare-wave.cjs](compare-wave.cjs) exercise 12 additional frames. The reference runs the original TypeScript model and WebGL renderer from their source files. Both sides receive the same screen pixels, design rectangle, style adjustments and normalized progress. Each side independently computes the front, rim, particle positions, texture downsampling and two Gaussian blur passes. Cases cover a resting frame, two screens, one screen, a shared screen, a transparent overlay, no pictures, partial patching, a narrow and wide blur, particles and release. Three cases disable the color effect to reveal the picture under the glass. In the viewer, **Metal → Wave driver** shows the results separately from the isolated passes.

**Metal scheduling.** [ReadbackTests.swift](../Tests/LiquidGlassTests/ReadbackTests.swift) compares concurrent, out-of-order image reads with synchronous output. To time drawing and reading 16 surfaces, use `GLASS_TIMING=1 swift test -c release -Xswiftc -enable-testing --filter ReadbackTests`. The benchmark alternates immediate and deferred reads for 30 batches each, reporting median submission time and time through the last read. It excludes window compositing and input handling.

**Motion models.** [compare-model.cjs](compare-model.cjs) runs the original TypeScript model and compares it with the output of [WaveTrace.swift](../Tests/LiquidGlassTests/WaveTrace.swift). It checks front and particle properties at 241 progress values in each of nine scenarios. This isolates the numerical model from timer jitter, compositing and screen refresh. The same script extracts the original badge callback and its defaults, then checks rate, accumulated offset, phase and activity for 3,600 frames at 30, 60, 90 and 120 Hz. The traces cover entering and leaving the badge, offscreen and reduced-motion pauses, default speed, a faster loop and reverse motion. It also checks all five preset records and 120 steps of the original magnifier animation, including presses that reverse an in-progress return. The test compares the lift, diameter, center zoom and rim shine on each step. A separate test extracts the original date reel pointer handlers, spring, friction, edge resistance and settling code. It compares ten drags at four refresh rates, covering brief flicks, long holds, reversals, non-cyclic end stops and releases on both sides of the 60 ms velocity cutoff. It checks positions, velocities, targets and motion state over 15,040 samples.

[compare-counter.cjs](compare-counter.cjs) runs the original counter component with recorded time and a small in-memory DOM. The native counter receives the same 16 series of updates, which include a carry across a thousands separator, reversing, interruptions and sign changes. At 30, 60, 90 and 120 Hz, the test compares positions and completion per drum, plus all ten opacities, visible offsets, scale, blur and z-order. CSS string rounding is allowed up to half of the final displayed digit for each CSS property.

[compare-slide.cjs](compare-slide.cjs) executes the confirmation slider’s original spring step and the layout expressions used for drawing. Both renderers receive the same drag, status and reset inputs. Each of 7,200 steps checks position and velocity for 11 springs plus 14 drawing parameters, including the membrane bulge, lens squash, track, fill and label opacity. The reference rounds label opacity to three decimals.

**API.** [api-audit.cjs](api-audit.cjs) parses the TypeScript declarations and checks the [mapping](../Docs/API.md) against the compiled Swift module’s public symbol graph. It checks 54 named package exports, 118 component and option records and 764 directly declared property paths, including nested fields. It cannot infer behavior from a matching label or discover every attribute inherited from HTML. [check-snippets.sh](check-snippets.sh) type-checks the README and component guide on both platforms. The Swift tests also change every Inspector value and generate a Swift configuration to type-check. Extra checks decode the optics tuner’s JSON and compile its Swift exports for lens, card and dialog.

**Customization.** [lab-audit.cjs](lab-audit.cjs) reads the ranges and steps of 343 numeric controls in the development labs and tuner. It verifies that each can be reached through an equivalent or finer native range. The Inspector tests also edit, save, restore and export the individual Swift settings.

## Reproduce

Use a Mac with a Metal device, a 2× display, Xcode selected as the active developer directory, a compatible iOS simulator, Node.js 22 or newer, npm, Google Chrome, FFmpeg with libx264 and ffprobe. The original run used Apple silicon, Xcode 27.2, an iPhone 18 Pro simulator on iOS 27.2 and an iPad A16 simulator on iPadOS 26.2. XcodeGen is unnecessary with the included project. Use a disposable simulator that can install the sample app. The Swift package and gallery work without the verification dependencies.

Run these commands from the package root. The Git and npm steps require access to the upstream repository and the npm registry. The browser fixtures run offline.

```sh
npm ci --prefix Verification --ignore-scripts
export GLASS_UPSTREAM="$(mktemp -d)/liquid-glass"
git clone https://github.com/bilalgursen/liquid-glass.git "$GLASS_UPSTREAM"
git -C "$GLASS_UPSTREAM" checkout --detach 7780238992b64e7938f45a8273a42c84c7e68f1c
xcrun simctl list devices available
export GLASS_SIMULATOR="replace-with-a-402-by-874-point-iPhone-UDID"
# Optional. Omit to run only the Mac and phone comparisons.
export GLASS_IPAD="replace-with-an-820-by-1180-point-iPad-UDID"
Verification/verify.sh all
```

The wrapper stops at the first failing command. It keeps intermediate PNGs, raw shader outputs, manifests, comparison summaries and Xcode test results under `Verification/Output`. Simulator builds use `.build/Simulator` so a release build cannot remove an in-progress test log. Allow several GB for the native builds and raw captures. A complete run can take tens of minutes. Avoid parallel builds or other GPU-heavy work during timing captures. Repeating the report stage updates the files in `Verification/Evidence`.

| Stage | Work |
| --- | --- |
| `swift` | Run the package tests and Metal timing checks, render the Inspector and type-check the guide and exported settings. |
| `api` | Compare the upstream declarations with public Swift symbols and check the generated crosswalk. |
| `shaders` | Compare the Swift and TypeScript wave, badge, reel and magnifier timelines, produce the Metal and WebGL images and compare the raw buffers for the isolated passes and complete wave driver. |
| `reference` | Build the original TSX and take the six sets of reference stills. |
| `mac` | Render the AppKit stages and compare both sets with `reference`. |
| `phone` | Run the GlassFixtures scheme, export the attachments, compare them with `reference` and compile iOS snippets. |
| `ipad` | Record the tablet reference pair for each demo and compare it with light and dark native captures. This stage runs in `all` when `GLASS_IPAD` is set. |
| `ipad-native` | Run the tablet captures and compare with an existing tablet web reference. |
| `ui` | Run the GlassGallery UI tests on the selected simulator. |
| `web-motion`, `mac-motion` | Play the gesture library and capture each side. |
| `touch` | Record iPhone interactions, import the gallery’s test frames and replay the paths in Chrome. |
| `film` | Generate paired contact sheets and `motion-pairs/timeline.json` from both motion captures. |
| `report` | Check coverage and dimensions, encode the movies, assemble the report and exercise it offline in Chrome. |

Each stage can also run separately. For example, after a change to a component with existing reference captures, run `Verification/verify.sh swift api mac phone ui mac-motion touch film report`. The report includes tablet data when either tablet summary is present and checks both themes. After modifying the gesture scripts, recapture both motion sets. Use `node Verification/evidence.cjs --force` to force all videos to be encoded again. To prepare the Mac movies in advance, run `node Verification/evidence.cjs --mac-movies`. That step accepts the `GLASS_MOTION` filter and leaves the index and measurements untouched. The full report stage checks the inputs again and reuses up-to-date movies.

### Inspect one interaction

```sh
GLASS_MOTION=menu-sub node Verification/motion.cjs "$GLASS_UPSTREAM"
GLASS_MOTION=menu-sub swift test -j 3 -c release -Xswiftc -enable-testing -Xswiftc -strict-concurrency=complete --filter MotionCaptureTests.testRecordMotion
GLASS_MOTION=menu-sub GLASS_THUMBS=0 node Verification/filmstrip.cjs
```

The resulting `Verification/Output/motion-pairs/menu-sub-all.png` shows every recorded browser frame above the closest Mac frame. A nonzero `GLASS_THUMBS` selects that many samples. To sample more frequently, set `GLASS_INTERVAL` on both capture commands to a number of milliseconds of at least 16. Capture overhead still limits cadence.

### Check an example from the gallery

`GLASS_SNIPPETS=1 swift test --filter GalleryTests.testBundledSwiftExamples` checks that every gallery entry has one source file excerpt, that the type names are unique and that the colored text matches the copyable Swift in light and dark mode. It exports the exact examples from the app bundle. Run `Verification/check-snippets.sh` to type-check those together against the public module. Add `--ios` after building the simulator target. The binary checks use the same source files in the repository.

### Inspect one touch path

```sh
export GLASS_TOUCH=touch-slider
TEST_RUNNER_GLASS_TOUCH="$GLASS_TOUCH" xcodebuild -project Examples/GlassGallery.xcodeproj \
  -scheme GlassGallery -destination "platform=iOS Simulator,id=$GLASS_SIMULATOR" \
  -parallel-testing-enabled NO -testLanguage en -testRegion US -derivedDataPath .build/Xcode \
  -only-testing:GlassGalleryUITests/TouchMotion/testRecordTouches CODE_SIGNING_ALLOWED=NO test
container=$(xcrun simctl get_app_container "$GLASS_SIMULATOR" dev.liquidglass.sample data)
node Verification/touch.cjs "$container/Library/Application Support/TouchMotion"
node Verification/motion.cjs "$GLASS_UPSTREAM" --touch
GLASS_MOTION="$GLASS_TOUCH" GLASS_THUMBS=0 node Verification/filmstrip.cjs
unset GLASS_TOUCH
```

The output is `motion-pairs/touch-slider-all.png`. Replaying an older browser capture against a fresh iOS touch sequence can pair different trajectories. The report checks the input path and timing on both sides.

### Inspect one still

```sh
GLASS_FIXTURES=glass-card-widgets node Verification/reference.cjs "$GLASS_UPSTREAM" --dark
GLASS_DARK=1 GLASS_FIXTURES=glass-card-widgets swift test --filter GalleryTests.testDesktopFixtures
GLASS_FIXTURES=glass-card-widgets node Verification/compare-scenes.cjs --dark
```

This writes the triptych and `partial.json` in `Verification/Output/pairs-dark`. Rerun the comparison without `GLASS_FIXTURES` before publishing a full report. The report generator rejects incomplete inventories and a triptych newer than its summary.
