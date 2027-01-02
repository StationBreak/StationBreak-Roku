#!/usr/bin/env bash
# Renders the images of Fire's redesign "The set" into src/images/set (docs/set-art.md). Needs git, rsvg-convert and ImageMagick.
# Usage: scripts/render-set-art.sh <stationbreaktv checkout holding commit cf592f27>
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
fire="${1:?usage: scripts/render-set-art.sh <stationbreaktv checkout>}"
commit=cf592f27
assets=docs/design/the-set-r8/assets
out="$root/src/images/set"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out"
# take <path in the reference> <file>
take() { git -C "$fire" show "$commit:$1" >"$2"; }
png() { convert "$1" -strip -define png:exclude-chunks=date,time "PNG32:$2"; }

# The guide's tube, byte for byte: one overlay above the video (its opaque corners mask the picture; it is Fire's bezel and glass together).
for look in night day; do
  take "$assets/sources/tube/drawable-xhdpi/tube_guide_$look.png" "$out/tube-guide-$look.png"
done

# A full-screen slate is one opaque 1920x1080 picture: the chassis, the default backdrop (B1 Jade glow) inside the tube's pillow opening, and the tube
# (1760x910 at 80,46; its picture has 100 px of shadow round it, so it goes at -20,-54).
pillow='M224 89.2 Q960 75.7 1696 89.2 A91.8 91.8 0 0 1 1787.8 181 Q1804.9 496.5 1787.8 812 A91.8 91.8 0 0 1 1696 903.8 Q960 917.3 224 903.8 A91.8 91.8 0 0 1 132.2 812 Q115.1 496.5 132.2 181 A91.8 91.8 0 0 1 224 89.2 Z'
printf '<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080"><rect width="1920" height="1080" fill="#000"/><path d="%s" fill="#fff"/></svg>' "$pillow" >"$tmp/mask.svg"
rsvg-convert "$tmp/mask.svg" -o "$tmp/mask.png"
# The setup screens' dark wash over the backdrop (SetupScaffold.kt): radial #060E0C, 30% at the centre, 42% half way, 55% from half the opening's height out.
printf '<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080"><defs><radialGradient id="w" gradientUnits="userSpaceOnUse" cx="960" cy="496.5" r="407.3"><stop offset="0" stop-color="#060E0C" stop-opacity="0.30"/><stop offset="0.5" stop-color="#060E0C" stop-opacity="0.42"/><stop offset="1" stop-color="#060E0C" stop-opacity="0.55"/></radialGradient></defs><rect width="1920" height="1080" fill="url(#w)"/></svg>' >"$tmp/wash.svg"
rsvg-convert "$tmp/wash.svg" -o "$tmp/wash.png"
# slate <name> <look> <chassis> [wash]
slate() {
  take "$assets/backdrop/backdrop_b1_jade_glow_$2.png" "$tmp/backdrop.png"
  take "$assets/sources/tube/drawable-xhdpi/tube_slate_$2.png" "$tmp/tube.png"
  # Scale to fill the opening's 1655.6 x 814.6, cropped about its centre.
  convert "$tmp/backdrop.png" -resize '1656x815^' -gravity center -extent 1656x815 "$tmp/fill.png"
  convert -size 1920x1080 xc:none "$tmp/fill.png" -geometry +132+89 -composite ${4:+"$4" -composite} "$tmp/inside.png"
  convert "$tmp/inside.png" "$tmp/mask.png" -alpha off -compose CopyOpacity -composite "$tmp/clipped.png"
  convert -size 1920x1080 "xc:$3" "$tmp/clipped.png" -compose over -composite "$tmp/tube.png" -geometry -20-54 -composite -strip -interlace none -quality 92 "$out/$1.jpg"
}
slate slate-night night '#091411'
slate slate-day day '#D6E5DE'
slate slate-setup-night night '#091411' "$tmp/wash.png"

# The wordmarks, at the heights they are drawn: sign-off row 60, guide footer 40, splash and first sync 160.
for pair in night:on_ink day:on_cream; do
  look="${pair%:*}" on="${pair#*:}" ink="${pair#*:on_}"
  take "$assets/wordmark/wordmark-horizontal-on-$ink-s4b.svg" "$tmp/h.svg"
  take "$assets/wordmark/wordmark-stacked-on-$ink.svg" "$tmp/s.svg"
  rsvg-convert -h 60 "$tmp/h.svg" -o "$tmp/h.png" && png "$tmp/h.png" "$out/wordmark-$look.png"
  rsvg-convert -h 40 "$tmp/h.svg" -o "$tmp/h.png" && png "$tmp/h.png" "$out/wordmark-footer-$look.png"
  rsvg-convert -h 160 "$tmp/s.svg" -o "$tmp/s.png" && png "$tmp/s.png" "$out/wordmark-stacked-$look.png"
done

# Stan's bold jade bezel (S4b) alone, his screen cut out of it, to lie over the setup screens' 440x381 Stan pictures (viewBox -290 -320 600 520):
# cropped from that box at 130,174, where the channel places it.
take "$assets/stan/stan-awake-s4b.svg" "$tmp/stan.svg"
bezel="$(grep -o '<g aria-label="jade bezel s4b">.*</g><rect x="-100" y="-70"' "$tmp/stan.svg" | sed 's/<rect x="-100" y="-70"$//')"
[ -n "$bezel" ] || { echo "stan-awake-s4b.svg changed: the bezel was not found" >&2; exit 1; }
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-290 -320 600 520"><mask id="hole" maskUnits="userSpaceOnUse" x="-290" y="-320" width="600" height="520"><rect x="-290" y="-320" width="600" height="520" fill="#fff"/><rect x="-100" y="-70" width="144" height="136" rx="30" fill="#000"/></mask><g mask="url(#hole)">%s</g></svg>' "$bezel" >"$tmp/bezel.svg"
rsvg-convert -w 440 -h 381 "$tmp/bezel.svg" -o "$tmp/bezel.png"
convert "$tmp/bezel.png" -crop 124x121+130+174 +repage -strip -define png:exclude-chunks=date,time "PNG32:$out/stan-bezel.png"

# The key cap (SPEC 3.3): jade fill, jadeite rim, radius 9, 36 px tall. A 9-patch, stretched between the corners to the width of its key's name.
printf '<svg xmlns="http://www.w3.org/2000/svg" width="36" height="36"><defs><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#105A47"/><stop offset="1" stop-color="#08372B"/></linearGradient><linearGradient id="r" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#8DF3D8"/><stop offset="0.18" stop-color="#2BB592"/><stop offset="0.54" stop-color="#17876B"/><stop offset="0.88" stop-color="#0C5040"/><stop offset="1" stop-color="#073128"/></linearGradient></defs><rect x="1" y="1" width="34" height="34" rx="8" fill="url(#f)" stroke="url(#r)" stroke-width="2"/></svg>' >"$tmp/cap.svg"
rsvg-convert "$tmp/cap.svg" -o "$tmp/cap.png"
convert -size 38x38 xc:none "$tmp/cap.png" -geometry +1+1 -composite -fill black +antialias -draw 'line 12,0 25,0' -draw 'line 0,12 0,25' -draw 'line 12,37 25,37' -draw 'line 37,12 37,25' -strip -define png:exclude-chunks=date,time "PNG32:$out/key-cap.9.png"
