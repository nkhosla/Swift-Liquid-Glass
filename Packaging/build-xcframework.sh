#!/bin/bash
# Build with the committed Xcode project. No XcodeGen or package downloads required.
set -euo pipefail
cd "$(dirname "$0")/.."
derived="$PWD/.build/Binary"
products="$derived/Build/Products"
output="$PWD/Distribution/LiquidGlass.xcframework"
mkdir -p "$derived" "$PWD/Distribution"

build() {
    xcodebuild -project Packaging/GlassFramework.xcodeproj -scheme "$1" \
        -configuration Release -destination "generic/platform=$2" -derivedDataPath "$derived" \
        -jobs 3 build -quiet
}

case "$#" in
    0)
        build LiquidGlassMac macOS
        build LiquidGlassIOS iOS
        build LiquidGlassIOS "iOS Simulator"
        ;;
    1) [[ $1 == --assemble-only ]] || { echo "Expected --assemble-only" >&2; exit 2; } ;;
    *) echo "Usage: Packaging/build-xcframework.sh [--assemble-only]" >&2; exit 2 ;;
esac

# Create into a fresh path. A failed build leaves the previous distribution intact.
stage=$(mktemp -d "$derived/assemble.XXXXXXXX")
args=()
for configuration in Release Release-iphoneos Release-iphonesimulator; do
    framework="$products/$configuration/LiquidGlass.framework"
    test -d "$framework"
    args+=(-framework "$framework" -debug-symbols "$framework.dSYM")
done
xcodebuild -create-xcframework "${args[@]}" -output "$stage/LiquidGlass.xcframework"
if [[ -e "$output" ]]; then
    mv "$output" "$stage/previous.xcframework"
fi
mv "$stage/LiquidGlass.xcframework" "$output"
echo "Ready at $output"
