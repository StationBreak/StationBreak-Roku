#!/usr/bin/env bash
# Render Fire's Stan character SVGs to Roku PNGs (src/images/art/{fhd,hd}).
# Usage: scripts/render-art.sh <stationbreaktv checkout>   (needs rsvg-convert)
# Size: 720x624 (FHD) / 480x416 (HD), viewBox 600x520.
# Fonts: put src/fonts/Ranchers-Regular.ttf and SpaceMono-Bold.ttf on fontconfig first.
set -euo pipefail
src="${1:?path to stationbreaktv checkout}/art/brand"
out="$(dirname "$0")/../src/images/art"
mkdir -p "$out/fhd" "$out/hd"
for f in "$src"/stan-*.svg; do
  n=$(basename "$f" .svg)
  [ "$n" = stan-anatomy ] && continue
  rsvg-convert -w 720 -h 624 "$f" -o "$out/fhd/$n.png"
  rsvg-convert -w 480 -h 416 "$f" -o "$out/hd/$n.png"
done
