#!/bin/bash
# Run from any directory after build-xcframework.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
product="$PWD/Distribution/LiquidGlass.xcframework"
work="$PWD/.build/Binary/Client"
mkdir -p "$work"
test -f "$product/Info.plist"
snippets=()
for doc in README.md Docs/Components.md; do
    file="$work/$(basename "$doc" .md)Snippets.swift"
    awk '/^```swift$/ { code = 1; next } /^```$/ { code = 0; next } code {print}' "$doc" > "$file"
    test -s "$file"
    snippets+=("$file")
done
cat Sources/GlassGallery/Recipes/*.swift > "$work/GallerySnippets.swift"
snippets+=("$work/GallerySnippets.swift")
# Also compile the Inspector exports when Verification/verify.sh swift has run.
for kind in All Lens Card Dialog; do
    file="Verification/Output/${kind}Settings.swift"
    if [[ -f "$file" ]]; then snippets+=("$file"); fi
done

check_slice() {
    local slice="$product/$1"
    local sdk
    sdk=$(xcrun --sdk "$2" --show-sdk-path)
    local framework="$slice/LiquidGlass.framework"
    local resources="$framework"
    if [[ $2 == macosx ]]; then resources="$framework/Resources"; fi
    xcrun lipo "$framework/LiquidGlass" -verify_arch "${3%%-*}"
    for folder in Notices Fonts Shaders; do
        diff -rq "Sources/LiquidGlass/$folder" "$resources/$folder"
    done
    for snippet in "${snippets[@]}"; do
        xcrun swiftc -swift-version 6 -typecheck -sdk "$sdk" -target "$3" -F "$slice" "$snippet"
    done
    echo "Verified ${#snippets[@]} public Swift examples on $3."
}

check_slice macos-arm64_x86_64 macosx arm64-apple-macosx14.0
check_slice macos-arm64_x86_64 macosx x86_64-apple-macosx14.0
check_slice ios-arm64 iphoneos arm64-apple-ios17.0
simulator=$(basename "$product"/ios-*-simulator)
check_slice "$simulator" iphonesimulator arm64-apple-ios17.0-simulator
if [[ $simulator == *x86_64* ]]; then
    check_slice "$simulator" iphonesimulator x86_64-apple-ios17.0-simulator
fi

# Sign a private copy for testing. Apps should use Embed & Sign in Xcode.
stage=$(mktemp -d "$work/smoke.XXXXXXXX")
ditto "$product/macos-arm64_x86_64/LiquidGlass.framework" "$stage/LiquidGlass.framework"
codesign --force --sign - "$stage/LiquidGlass.framework"
xcrun swiftc -parse-as-library -swift-version 6 -F "$stage" -framework LiquidGlass \
    -Xlinker -rpath -Xlinker "$stage" Packaging/BinarySmoke.swift -o "$stage/BinarySmoke"
"$stage/BinarySmoke"
