# Native Liquid Glass comparison

The [original project](https://github.com/bilalgursen/liquid-glass/tree/7780238992b64e7938f45a8273a42c84c7e68f1c) supplies the 56 demo scenes, WebGL shaders and TypeScript motion models. [Open the offline comparison](Evidence/index.html) in the workspace, or extract `LiquidGlass-Comparisons.zip` into the `Verification` folder next to this file to enable the links below. You can also run the viewer on its own by opening `Evidence/index.html` in a browser. The [verification guide](README.md) includes capture details and reproduction steps.

![Original, native macOS and highlighted differences for the widgets](../Docs/CardComparison.png)

*The web version is on the left. The native Mac rendering is in the middle. The right pane highlights pixel differences, with black for an exact match.*

## Whole controls

With network access disabled in Chrome, the viewer decoded all 700 comparison images. A playback test loaded each of the 142 videos and jumped to a frame 63% of the way through.

The eight rows cover all 56 documentation demos for a total of **448 scene pairs**. The comparison uses the original PNGs at the same resolution. It includes text, shadows and artwork. The measurements exclude the browser and gallery navigation. The gallery also has 16 extra examples outside these numbers.

For each foreground pixel, the error is the average of the absolute differences in red, green and blue on a 0–255 scale. The median gives each demo one vote. The weighted mean gives each foreground pixel one vote. The percentages below count foreground pixels. “Within 3” requires all three channels to be within three levels. “Over 60” counts a difference over 60 in any channel.

| Target | Appearance | Median | Weighted mean | Within 3 | Over 60 | Largest mean |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| Mac 2× | Light | 1.564 | 1.344 | 94.10% | 0.68% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/mac/light/map) 5.34 |
| Mac 2× | Dark | 1.833 | 1.565 | 93.10% | 0.79% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/mac/dark/map) 6.69 |
| iPhone 2× | Light | 2.738 | 2.267 | 89.67% | 0.99% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/ios/light/map) 10.23 |
| iPhone 2× | Dark | 3.128 | 2.464 | 88.11% | 1.10% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/ios/dark/map) 11.90 |
| iPhone 3× | Light | 1.993 | 1.776 | 94.10% | 1.01% | [switch](Evidence/index.html#scenes/switch/ios3/light/map) 4.66 |
| iPhone 3× | Dark | 2.490 | 1.963 | 93.04% | 1.16% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/ios3/dark/map) 7.13 |
| iPad 2× | Light | 1.648 | 1.451 | 94.72% | 0.76% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/ipad/light/map) 7.58 |
| iPad 2× | Dark | 1.777 | 1.528 | 93.90% | 0.78% | [badge basic](Evidence/index.html#scenes/glass-badge-basic/ipad/dark/map) 8.51 |

The iPhone uses a 3× screen. Its additional 2× pass compares the resampled output to a 2× web reference. Use the 3× row for the native resolution. The tablet uses an 820 × 1180 point layout.

The most visible differences occur in the [moving badge](Evidence/index.html#scenes/glass-badge-basic/ios3/dark/map), [date reel](Evidence/index.html#scenes/glass-date-reel-basic/mac/light/map) and [switch caption](Evidence/index.html#scenes/switch/ios3/light/map). A small phase difference can move the entire badge label. The reel and switch show narrower differences at text edges. The [inline dialog](Evidence/index.html#scenes/glass-dialog-inline/ios3/light/wipe) and [popover](Evidence/index.html#scenes/glass-popover-basic/mac/light/pair) illustrate the effect of the shared scene and background.

## Glass rendering

For the same textures and parameters, **9,834,395 of 9,836,245** visible pixels matched in every RGBA byte across **72 isolated shader cases** (99.9812%). One pixel differed by more than three levels. The maximum channel difference was four.

In **12 additional wave frames**, the Swift and original TypeScript drivers computed their own geometry, blur passes and shader inputs from identical images and times. **2,534,964 of 2,534,987** visible pixels matched in all four bytes (99.9991%). The other 23 differed by at most one level. These figures cover the renderer alone. The full views include font rasterization, layout and system compositing.

## Animation

The viewer includes **112 Mac interactions** and **30 iPhone touch replays**. Use the two-up view, drag the wipe or step through the amplified difference. Captures use elapsed time from each script’s start. The comparison retains animation and input delays on either side. The browser receives the recorded touch path for the phone scripts.

The movies use 19,838 captured frames, including 10,444 from Chrome and 9,394 from the native views. The movie files play at 24 frames per second. Actual capture cadence varies. Frames can be repeated when a capture takes longer. Inspect **Input timing and frame gaps** for the samples and events in an individual clip.

| Capture | Clips | Median captures per second | Clips with a gap above 200 ms | Longest gap |
| --- | ---: | ---: | ---: | --- |
| Mac in Chrome | 112 | 24.0 | 2 | 289 ms in [toast-clear](Evidence/index.html#motion/toast-clear/mac/light/pair) |
| Mac in AppKit | 112 | 22.5 | 22 | 516 ms in [toast-clear](Evidence/index.html#motion/toast-clear/mac/light/pair) |
| Touch in Chrome | 30 | 19.7 | 3 | 435 ms in [touch-menu](Evidence/index.html#motion/touch-menu/ios/light/pair) |
| iPhone Simulator | 30 | 21.4 | 18 | 599 ms in [touch-notify](Evidence/index.html#motion/touch-notify/ios/light/pair) |

These are recording rates. They include image readback and scheduling delays under load. They do not measure the app’s display refresh rate.

I reviewed time-matched frame sequences for all 142 scripts. I repeated captures with long gaps or incomplete interactions. Each retake used the same gesture script. For the [notification list](Evidence/index.html#motion/toast-clear/mac/light/pair), I kept the input timing and extended the observation on both sides to see dismissal finish. Some menu, toast and carousel recordings still skip intermediate frames or run late. No clip was shifted in time to improve its match.

The [confirmation drag](Evidence/index.html#motion/slide/mac/light/wipe), [held menu trigger](Evidence/index.html#motion/hold-menu/mac/light/pair) and [upload and retry](Evidence/index.html#motion/promise-retry/mac/light/pair) cover a drag to the end, leaving and reentering a control, and recovery after a failed operation. The [landing sweep](Evidence/index.html#motion/landing/mac/light/pair) uses colored panels in place of the website’s pages. It exercises the real slider and wave without the website router.

The [fast hour flick](Evidence/index.html#motion/touch-hours/ios/light/pair) settled one hour apart. Chrome selected 12 AM and the iPhone selected 1 AM. The last two move samples in the 60 ms velocity window were about 17.5 ms apart in the phone’s touch log and 33 ms apart at the browser listener, despite covering the same 3.67 points. The [slower drag and hold](Evidence/index.html#motion/touch-hour-snap/ios/light/wipe) ended at 11 AM on both sides. This is a visible interaction difference even though the physics traces match for identical input samples.

In the [cancelled confirmation drag](Evidence/index.html#motion/touch-cancel/ios/dark/pair), both sliders spring back without sending. The iPhone receives the release about 107 ms later than Chrome, and the recording misses 200 ms between two subsequent frames. At 0.96 seconds the captured native thumb is still returning while the web thumb has reached the start. The [full slide](Evidence/index.html#motion/touch-slide/ios/light/pair) reaches Sent on both platforms.

The tests also fed the native equations and upstream code identical inputs. The table shows the largest absolute numerical differences. The rendered clips can still differ when platforms deliver different samples or refresh at different times.

| Model | Coverage | Largest observed difference |
| --- | --- | --- |
| Wave | 2,169 fronts and 15,183 particles in nine cases | 8.45 × 10⁻¹⁰ or less |
| Moving badge | 3,600 frames at 30, 60, 90 and 120 Hz | Identical rate, offset, phase and activity |
| Optics tuner | Five presets and 120 interrupted magnifier steps | Identical parameters |
| Date reel | 15,040 samples across 40 drags | 3.38 × 10⁻¹⁴ or less |
| Counter | 7,200 steps with 34,943 visible digits | Position within 7.11 × 10⁻¹⁵. CSS rounding changes offsets and blur by up to 0.005 px. |
| Confirmation slider | 7,200 steps with 259,200 values | Within 9.10 × 10⁻¹³ before the reference rounds label opacity to three decimals |

## Integration and limits

- [API audit](../Docs/API.md) found Swift targets for all 54 named exports, 118 records and 764 directly declared property paths. The reference labs and tuner have 343 numeric controls. The native range check covered 473 corresponding settings. The Inspector has 748 settings in total. The audit checks symbols and ranges. It cannot prove all possible combinations behave alike.
- The Mac test run passed 155 tests. Four opt-in jobs were skipped in that run. The shader export, Mac scenes and Mac motion ran as separate stages. The remaining opt-in job regenerates the app icon.
- The simulator fixture suite passed eight iPhone checks and six iPad checks. The two 3× capture jobs are inapplicable on the 2× iPad. The final iPhone UI run passed all 42 interaction tests, including keyboard input, dragging, sheets, async retry, example source and presets. A separate run captured 30 touch paths. Six were recorded again to reduce frame gaps. Earlier runs exposed a slow backdrop snapshot loop. The updated version reserves time for input between captures. The final run passed the lens drag, zoom, scroll and recenter checks.
- The guides, 72 standalone examples and four Inspector exports compiled against the package and prebuilt module. The XCFramework checks covered both Mac architectures, arm64 iOS and both simulator architectures. An independent Mac client loaded the fonts, prepared Metal and drew a lens and wave.
- The native library and gallery also compiled in Swift 6 language mode. The universal Mac app passed local signature and resource checks. The arm64 iOS app was compiled without a signing team.
- The test environment used Apple silicon, Xcode 27.2, an iPhone 18 Pro simulator on iOS 27.2 and an iPad A16 simulator on iPadOS 26.2. Physical-device rendering, power use and refresh rates remain unmeasured. Some compositor effects can be absent in offscreen captures.
- SwiftUI modifiers, native input and accessibility APIs replace browser markup and events. Use [an app-owned backdrop](../Docs/Components.md#scrolling-and-native-backgrounds) for custom refraction. The app cannot sample other applications or protected content.

