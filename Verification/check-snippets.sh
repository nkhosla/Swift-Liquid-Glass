#!/bin/sh
# Run after swift build and, for --ios, the example's simulator build.
set -eu
cd "$(dirname "$0")/.."
mkdir -p Verification/Output
targets=macOS
if [ "${1:-}" = "--ios" ]; then
    targets="macOS and iOS"
fi
check_file() {
    test -s "$1"
    xcrun swiftc -swift-version 6 -typecheck -I .build/debug "$1"
    if [ "$targets" = "macOS and iOS" ]; then
        xcrun swiftc -swift-version 6 -typecheck -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
            -target "$(uname -m)-apple-ios17.0-simulator" -I .build/Simulator/Build/Products/Debug-iphonesimulator "$1"
    fi
}
for doc in README.md Docs/Components.md; do
    file="Verification/Output/$(basename "$doc" .md)Snippets.swift"
    awk '/^```swift$/ { code = 1; next } /^```$/ { code = 0; next } code {print}' "$doc" > "$file"
    check_file "$file"
    echo "Verified $doc on $targets"
done
if [ -f Verification/Output/GallerySnippets.swift ]; then
    check_file Verification/Output/GallerySnippets.swift
    echo "Verified the gallery’s bundled Swift examples on $targets"
fi
for kind in All Lens Card Dialog; do
    settings="Verification/Output/${kind}Settings.swift"
    if [ -f "$settings" ]; then
        check_file "$settings"
        echo "Verified $kind settings on $targets"
    fi
done
