#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=$(bash build.sh)
stage=$(dirname "$app")
name=RK800-B1-macOS-arm64.zip
ditto -c -k --norsrc --keepParent "$app" "$stage/$name"
ditto -x -k "$stage/$name" "$stage/check"
codesign --verify --deep --strict "$stage/check/RK800 B1.app"
"$stage/check/RK800 B1.app/Contents/MacOS/RK800" --check >&2
(cd "$stage" && shasum -a 256 "$name" > SHA256SUMS.txt)
printf '%s\n' "$stage"
