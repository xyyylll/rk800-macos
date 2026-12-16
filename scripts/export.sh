#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="${1:?Pass the path to the built .app}"
out="${2:-build/RK800-Desktop.mp4}"
"$app/Contents/MacOS/RK800" --movie "${3:-}" | ffmpeg -nostdin -v error -n -f rawvideo -pix_fmt rgba -video_size 1512x982 -framerate 60 -i - \
    -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -c:v libx264 -threads 6 -preset veryfast -crf 14 -movflags +faststart "$out"
