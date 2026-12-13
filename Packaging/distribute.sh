#!/bin/bash
# Build the gallery for both platforms and archive the local deliverables.
# Requires Xcode, ditto, unzip and the existing evidence and binary products.
set -euo pipefail
cd "$(dirname "$0")/.."
out="$PWD/Distribution"
root="$PWD/.build/Delivery"
derived="$PWD/.build/Xcode"
mkdir -p "$out" "$root"
stage=$(mktemp -d "$root/work.XXXXXXXX")

build_gallery() {
    local project=Examples/GlassGallery.xcodeproj
    local source="$derived/Build/Products/Release/GlassGalleryMac.app"
    local device="$derived/Build/Products/Release-iphoneos/GlassGalleryIOS.app"
    local app="Glass Gallery.app"

    # Compile for hardware, without installing, provisioning or submitting an app.
    xcodebuild -project "$project" -scheme GlassGallery -configuration Release \
        -destination "generic/platform=iOS" -derivedDataPath "$derived" \
        CODE_SIGNING_ALLOWED=NO -jobs 3 build -quiet
    xcrun lipo "$device/GlassGalleryIOS" -verify_arch arm64

    xcodebuild -project "$project" -scheme GlassGalleryMac -configuration Release \
        -destination "generic/platform=macOS" -derivedDataPath "$derived" \
        CODE_SIGN_IDENTITY=- -jobs 3 build -quiet
    for arch in arm64 x86_64; do
        xcrun lipo "$source/Contents/MacOS/GlassGalleryMac" -verify_arch "$arch"
    done
    ditto "$source" "$stage/$app"
    codesign --verify --deep --strict "$stage/$app"
    diff -rq Sources/GlassGallery/Recipes "$stage/$app/Contents/Resources/Recipes"
    diff -rq Sources/GlassGallery/Recipes "$device/Recipes"
    test -s "$stage/$app/Contents/Resources/LICENSE"
    test -s "$stage/$app/Contents/Resources/ThirdPartyNotices.md"
    if [[ -e "$out/$app" ]]; then mv "$out/$app" "$stage/previous.app"; fi
    mv "$stage/$app" "$out/"
    echo "Verified universal Mac app and unsigned iOS build."
}

archive() {
    local path="$1" name="$2"
    ditto -c -k --norsrc --keepParent "$path" "$stage/$name"
    unzip -tq "$stage/$name"
    if [[ -e "$out/$name" ]]; then mv "$out/$name" "$stage/previous-$name"; fi
    mv "$stage/$name" "$out/"
}
archives() {
    test -s "Verification/Evidence/index.html"
    test -s "Verification/Evidence/metrics.js"
    test -s "$out/LiquidGlass.xcframework/Info.plist"
    codesign --verify --deep --strict "$out/Glass Gallery.app"

    local src="$stage/LiquidGlass"
    mkdir -p "$src"
    COPYFILE_DISABLE=1 tar -cf - \
        --exclude '.DS_Store' --exclude 'xcuserdata' --exclude '*.xcuserstate' \
        --exclude 'node_modules' --exclude 'Verification/Output' --exclude 'Verification/Evidence' \
        --exclude '.swiftpm' --exclude '.build' \
        .gitignore .swift-format README.md LICENSE ThirdPartyNotices.md Package.swift \
        Sources Tests Examples Docs Packaging Verification | tar -xf - -C "$src"
    archive "$src" LiquidGlass-Source.zip
    archive "$out/Glass Gallery.app" Glass-Gallery-macOS.zip
    archive "$out/LiquidGlass.xcframework" LiquidGlass-XCFramework.zip
    archive "Verification/Evidence" LiquidGlass-Comparisons.zip
    (
        cd "$out"
        shasum -a 256 Glass-Gallery-macOS.zip LiquidGlass-Source.zip LiquidGlass-XCFramework.zip \
            LiquidGlass-Comparisons.zip > SHA256SUMS
        shasum -a 256 -c SHA256SUMS
    )
    echo "Archives ready in $out"
}

case "$#" in
    0) build_gallery; archives ;;
    1)
        case "$1" in
            --gallery-only) build_gallery ;;
            --archives-only) archives ;;
            *) echo "Expected --gallery-only or --archives-only" >&2; exit 2 ;;
        esac ;;
    *) echo "Usage: Packaging/distribute.sh [--gallery-only|--archives-only]" >&2; exit 2 ;;
esac
