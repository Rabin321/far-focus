#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
scratch=$(mktemp -d)
app="$scratch/Far Focus.app"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -X Info.plist "$app/Contents/Info.plist"
cp -X AppIcon.icns "$app/Contents/Resources/"

for arch in arm64 x86_64; do
    swiftc -target "$arch-apple-macos12.0" -module-cache-path "$scratch/cache" \
        FarFocus.swift -o "$scratch/FarFocus-$arch"
done
lipo -create "$scratch/FarFocus-arm64" "$scratch/FarFocus-x86_64" \
    -output "$app/Contents/MacOS/FarFocus"

xattr -r -d com.apple.FinderInfo "$app" 2>/dev/null || true
codesign --force --sign - "$app"
codesign --verify --strict "$app"
ditto --noextattr "$app" "Far Focus.app"
