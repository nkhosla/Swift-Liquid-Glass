#!/bin/bash
# Independent, opt-in checks. Run from any directory. See README.md.
set -euo pipefail

usage() {
    cat <<'TEXT'
Usage: Verification/verify.sh stage [stage ...]
  swift         Swift unit tests, Inspector export and Swift snippets
  api           Check the compiled module against upstream and Docs/API.md
  shaders       Render and compare the isolated Metal and WebGL passes
  reference     Record the web demos for Mac, iPhone 2× and iPhone 3× in both themes
  mac           Record macOS stills and compare with "reference"
  phone         Run UIKit fixture tests and compare with "reference"
  ipad          Record iPad reference and native stills and compare them
  ipad-native   Compare fresh iPad stills with a saved iPad reference
  ui            Exercise the gallery through XCTest on an iOS simulator
  web-motion    Capture the browser interactions
  mac-motion    Capture the macOS interactions
  touch         Capture simulator touches and replay them in the browser
  film          Pair motion frames by time for visual review
  report        Assemble and check the offline report
  all           Run every stage in order
Set GLASS_UPSTREAM to a pinned checkout and GLASS_SIMULATOR to an iPhone simulator UDID.
Set GLASS_IPAD to the UDID of an iPad simulator for the optional tablet stage.
TEXT
}

[[ $# -gt 0 ]] || { usage; exit 2; }
if [[ -n "${GLASS_UPSTREAM:-}" ]]; then
    upstream=$(cd "$GLASS_UPSTREAM" && pwd)
fi
cd "$(dirname "$0")/.."
revision=7780238992b64e7938f45a8273a42c84c7e68f1c
out=Verification/Output
mkdir -p "$out"
unset GLASS_TIMING GLASS_ICON GLASS_DARK GLASS_PARITY GLASS_INSPECTOR GLASS_SNIPPETS GLASS_FIXTURES GLASS_MOTION GLASS_TOUCH

check_upstream() {
    if [[ -z "${upstream:-}" ]] || [[ "$(git -C "$upstream" rev-parse HEAD)" != "$revision" ]]; then
        echo "Set GLASS_UPSTREAM to a checkout of bilalgursen/liquid-glass at $revision." >&2
        exit 1
    fi
    if [[ -n "$(git -C "$upstream" status --porcelain -- src)" ]]; then
        echo "Use an unmodified reference src directory." >&2
        exit 1
    fi
}

run_simulator_suite() {
    local scheme=$1
    local device=${2:-phone}
    local capture
    if [[ -z "${GLASS_SIMULATOR:-}" ]]; then
        echo 'Set GLASS_SIMULATOR to the UDID of the iOS simulator you want to test.' >&2
        exit 1
    fi
    capture=$(mktemp -d "$out/$scheme.XXXXXXXX")
    xcodebuild -project Examples/GlassGallery.xcodeproj -scheme "$scheme" \
        -destination "platform=iOS Simulator,id=$GLASS_SIMULATOR" -derivedDataPath .build/Simulator \
        -parallel-testing-enabled NO -jobs 3 -testLanguage en -testRegion US \
        -resultBundlePath "$capture/Test.xcresult" CODE_SIGNING_ALLOWED=NO test -quiet
    xcrun xcresulttool get test-results summary --path "$capture/Test.xcresult"
    xcrun xcresulttool export attachments --path "$capture/Test.xcresult" \
        --output-path "$capture/attachments"
    if [[ $scheme == GlassFixtures ]]; then
        node Verification/import-phone.cjs "$capture/attachments"
        if [[ $device == ipad ]]; then
            node Verification/compare-scenes.cjs --ipad
            node Verification/compare-scenes.cjs --ipad --dark
        else
            node Verification/compare-scenes.cjs --phone
            node Verification/compare-scenes.cjs --phone --dark
            node Verification/compare-scenes.cjs --phone-3x
            node Verification/compare-scenes.cjs --phone-3x --dark
        fi
        Verification/check-snippets.sh --ios
    fi
}

capture_touches() {
    : "${GLASS_SIMULATOR:?Choose a 402 by 874 point portrait simulator, such as iPhone 18 Pro}"
    local container capture
    capture=$(mktemp -d "$out/TouchMotion.XXXXXXXX")
    TEST_RUNNER_GLASS_TOUCH=all xcodebuild -project Examples/GlassGallery.xcodeproj -scheme GlassGallery \
        -destination "platform=iOS Simulator,id=$GLASS_SIMULATOR" -derivedDataPath .build/Simulator \
        -parallel-testing-enabled NO -jobs 3 -testLanguage en -testRegion US \
        -resultBundlePath "$capture/Test.xcresult" \
        -only-testing:GlassGalleryUITests/TouchMotion/testRecordTouches CODE_SIGNING_ALLOWED=NO test -quiet
    container=$(xcrun simctl get_app_container "$GLASS_SIMULATOR" dev.liquidglass.sample data)
    node Verification/touch.cjs "$container/Library/Application Support/TouchMotion"
    node Verification/motion.cjs "$upstream" --touch
}

verify_stage() {
    echo "==> $1"
    case "$1" in
        swift)
            cmp LICENSE Sources/LiquidGlass/Notices/LICENSE
            cmp ThirdPartyNotices.md Sources/LiquidGlass/Notices/ThirdPartyNotices.md
            GLASS_INSPECTOR=1 GLASS_SNIPPETS=1 GLASS_TIMING=1 swift test -j 3 -Xswiftc -strict-concurrency=complete
            Verification/check-snippets.sh
            ;;
        api)
            check_upstream
            GLASS_SNIPPETS=1 swift test -j 3 --filter TuningTests.testExportAndCenterPreset
            node Verification/lab-audit.cjs "$upstream"
            swift build --target LiquidGlass -j 3
            mkdir -p "$out/symbols"
            xcrun swift-symbolgraph-extract -sdk "$(xcrun --sdk macosx --show-sdk-path)" \
                -I .build/debug -module-name LiquidGlass -target "$(uname -m)-apple-macosx14.0" \
                -output-dir "$out/symbols" -skip-inherited-docs -skip-synthesized-members -minimum-access-level public
            node Verification/api-audit.cjs "$upstream" --check
            ;;
        shaders)
            check_upstream
            GLASS_PARITY=1 swift test -j 3 --filter ParityTests
            node Verification/compare-model.cjs "$upstream"
            node Verification/compare.cjs "$upstream"
            ;;
        reference)
            check_upstream
            node Verification/reference.cjs "$upstream"
            node Verification/reference.cjs "$upstream" --dark
            node Verification/reference.cjs "$upstream" --phone
            node Verification/reference.cjs "$upstream" --phone --dark
            node Verification/reference.cjs "$upstream" --phone-3x
            node Verification/reference.cjs "$upstream" --phone-3x --dark
            ;;
        mac)
            GLASS_FIXTURES=all swift test -j 3 --filter GalleryTests.testDesktopFixtures
            GLASS_DARK=1 GLASS_FIXTURES=all swift test -j 3 --filter GalleryTests.testDesktopFixtures
            node Verification/compare-scenes.cjs
            node Verification/compare-scenes.cjs --dark
            ;;
        phone)
            swift build --target LiquidGlass -j 3
            run_simulator_suite GlassFixtures
            ;;
        ipad)
            check_upstream
            : "${GLASS_IPAD:?Select a portrait iPad simulator using GLASS_IPAD}"
            node Verification/reference.cjs "$upstream" --ipad
            node Verification/reference.cjs "$upstream" --ipad --dark
            verify_stage ipad-native
            ;;
        ipad-native)
            : "${GLASS_IPAD:?Select a portrait iPad simulator using GLASS_IPAD}"
            test -d "$out/reference-ipad" && test -d "$out/reference-ipad-dark" || {
                echo 'Missing tablet references. Run Verification/verify.sh ipad first.' >&2
                exit 1
            }
            swift build --target LiquidGlass -j 3
            GLASS_SIMULATOR="$GLASS_IPAD" run_simulator_suite GlassFixtures ipad
            ;;
        ui) run_simulator_suite GlassGallery ;;
        web-motion)
            check_upstream
            GLASS_MOTION=all node Verification/motion.cjs "$upstream"
            ;;
        mac-motion)
            GLASS_MOTION=all swift test -j 3 -c release -Xswiftc -enable-testing -Xswiftc -strict-concurrency=complete --filter MotionCaptureTests.testRecordMotion
            ;;
        touch)
            check_upstream
            capture_touches
            ;;
        film) GLASS_MOTION=all node Verification/filmstrip.cjs ;;
        report)
            node Verification/evidence.cjs
            node Verification/check-report.cjs
            ;;
        all)
            check_upstream
            : "${GLASS_SIMULATOR:?Select a simulator as described in Verification/README.md}"
            for stage in swift api shaders reference mac phone ipad ui web-motion mac-motion touch film report; do
                if [[ $stage == ipad && -z "${GLASS_IPAD:-}" ]]; then continue; fi
                verify_stage "$stage"
            done
            ;;
        --help|-h) usage ;;
        *) usage; exit 2 ;;
    esac
}
for step in "$@"; do verify_stage "$step"; done
