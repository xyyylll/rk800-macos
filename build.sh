#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/modules
stage=$(mktemp -d "$PWD/build/stage.XXXXXXXX")
app="$stage/RK800 B1.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/"
cp Resources/Connor.md Resources/B1.icns "$app/Contents/Resources/"
swiftc -j 4 -O -target arm64-apple-macos14.0 -module-cache-path "$PWD/build/modules" \
    Sources/*.swift -o "$app/Contents/MacOS/RK800"
plutil -lint "$app/Contents/Info.plist" >&2
codesign --sign - "$app"
codesign --verify --deep --strict "$app"
"$app/Contents/MacOS/RK800" --check >&2
printf '%s\n' "$app"
