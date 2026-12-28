#!/usr/bin/env bash
# Renders the setup screens' Stan (StanArtHost) into src/images/art: the four moods he shows and the sleeping one, at the size they are drawn (440x381, viewBox 600x520), and his speech bubble
# (a 9-patch: the black marks give the stretch area) with its tail. Also the live scene's two transport strip images, into src/images/live, and the guide's station bug. Needs rsvg-convert and ImageMagick.
# Usage: scripts/render-art.sh [stationbreaktv checkout]   (default: the one scripts/reference.sh makes, at REFERENCE_COMMIT)
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
src="${1:-$root/../stationbreaktv}/art/brand"
out="$root/src/images/art"
mkdir -p "$out"
# The shrug's question mark is text: render with the channel's own fonts, not whatever this machine falls back to.
fonts="$(mktemp -d)"
trap 'rm -rf "$fonts"' EXIT
printf '<fontconfig><dir>%s</dir><cachedir>%s</cachedir></fontconfig>\n' "$root/src/fonts" "$fonts" >"$fonts/fonts.conf"
export FONTCONFIG_FILE="$fonts/fonts.conf"
for mood in awake tuning content lost; do
  rsvg-convert -w 440 -h 381 "$src/stan-$mood.svg" -o "$out/stan-$mood.png"
done
# The blink (Fire's idle pose, open = .1): the awake eyes squashed, with no pupils. StanArtHost lays it over him for a moment.
sed -e 's|rx="12" ry="16" fill="#F3EEE3"/>|rx="12" ry="1.6" fill="#F3EEE3"/>|g' -e 's|<circle cx="[-0-9]*" cy="-13" r="6" fill="#1C1B19"/>||g' "$src/stan-awake.svg" >"$fonts/blink.svg"
[ "$(grep -o 'ry="1.6"' "$fonts/blink.svg" | wc -l)" = 2 ] && ! grep -q 'cy="-13"' "$fonts/blink.svg" || { echo "stan-awake.svg changed: the eyes were not found" >&2; exit 1; }
rsvg-convert -w 440 -h 381 "$fonts/blink.svg" -o "$out/stan-blink.png"
# Lost, he looks from side to side (StanPoses.kt shrugging): just his eyes, at five places, cut from the picture's own 440x381 at 156, 208.
for i in 0 1 2 3 4; do
  px=$((i * 3 - 6))
  eyes=""
  for x in -58 2; do eyes="$eyes<ellipse cx=\"$x\" cy=\"-14\" rx=\"12\" ry=\"16\" fill=\"#F3EEE3\"/><circle cx=\"$((x + px))\" cy=\"-14\" r=\"6\" fill=\"#1C1B19\"/>"; done
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-290 -320 600 520"><rect x="-90" y="-44" width="124" height="60" fill="#1C1B19"/>%s</svg>' "$eyes" >"$fonts/eyes.svg"
  rsvg-convert -w 440 -h 381 "$fonts/eyes.svg" -o "$fonts/eyes.png"
  convert "$fonts/eyes.png" -crop 72x32+156+208 +repage -strip "PNG32:$out/stan-lost-eyes$i.png"
done
# The cheer (Fire's Arms.Cheer): the content picture with both arms up, and without the marks beside its waving hand.
up='<path d="M-116 0 Q-156 -36 -150 -98" fill="none" stroke="#F3EEE3" stroke-width="10" stroke-linecap="round" stroke-linejoin="round" /><circle cx="-150" cy="-102" r="12" fill="#F3EEE3"/><path d="M116 0 Q156 -36 150 -98" fill="none" stroke="#F3EEE3" stroke-width="10" stroke-linecap="round" stroke-linejoin="round" /><circle cx="150" cy="-102" r="12" fill="#F3EEE3"/>'
sed -E -e "s@<path d=\"M-116 10 Q-160 30 -150 70\"[^>]*/><circle [^>]*/>@$up@" -e 's@<path d="M116 0 Q165 -20 170 -70"[^>]*/><circle [^>]*/>@@' -e 's@<path d="M(190 -104|148 -108) [^>]*/>@@g' "$src/stan-content.svg" >"$fonts/cheer.svg"
[ "$(grep -o 'cy="-102"' "$fonts/cheer.svg" | wc -l)" = 2 ] && ! grep -q 'cy="-74"\|cy="72"' "$fonts/cheer.svg" || { echo "stan-content.svg changed: the arms were not found" >&2; exit 1; }
rsvg-convert -w 440 -h 381 "$fonts/cheer.svg" -o "$out/stan-cheer.png"
# His arms wave as he cheers (StanMoods.kt: 6 units down and up, the ears leaning 4 degrees with them): two more pictures, one at each end, laid over the first.
i=0
for pose in "-108 -104 -67.5 -173.9 64.2 -182.2" "-96 -92 -56.1 -181.7 51.6 -189.5"; do
  read -r hand end lx ly rx ry <<<"$pose"
  sed -e "s/cy=\"-102\"/cy=\"$hand\"/g" -e "s/ -150 -98\"/ -150 $end\"/; s/ 150 -98\"/ 150 $end\"/" \
    -e "s/L-62 -178\"/L$lx $ly\"/; s/L58 -186\"/L$rx $ry\"/" -e "s/cx=\"-62\" cy=\"-178\"/cx=\"$lx\" cy=\"$ly\"/; s/cx=\"58\" cy=\"-186\"/cx=\"$rx\" cy=\"$ry\"/" "$fonts/cheer.svg" >"$fonts/wave.svg"
  [ "$(grep -o -e "$ly" -e "$ry" -e "cy=\"$hand\"" "$fonts/wave.svg" | wc -l)" = 6 ] || { echo "stan-content.svg changed: the ears or hands were not found" >&2; exit 1; }
  rsvg-convert -w 440 -h 381 "$fonts/wave.svg" -o "$out/stan-cheer-wave$i.png"
  i=$((i + 1))
done
# Lost, his arms rise and fall as he shrugs (StanPoses.kt shrugging, 5 units either way): two more pictures, one at each end.
i=0
for b in -5 5; do
  sed -e "s/ -176 -46\"/ -176 $((-46 + b))\"/; s/ 176 -46\"/ 176 $((-46 + b))\"/" -e "s/cy=\"-50\"/cy=\"$((-50 + b))\"/g" "$src/stan-lost.svg" >"$fonts/shrug.svg"
  [ "$(grep -o -e "cy=\"$((-50 + b))\"" -e " $((-46 + b))\"" "$fonts/shrug.svg" | wc -l)" = 4 ] || { echo "stan-lost.svg changed: the arms were not found" >&2; exit 1; }
  rsvg-convert -w 440 -h 381 "$fonts/shrug.svg" -o "$out/stan-lost-shrug$i.png"
  i=$((i + 1))
done
# Talking (Fire's host flips the smile to an O while a new line is up): the moods that talk, each with the O in place of its mouth.
o='<circle cx="-28" cy="28" r="9" fill="none" stroke="#F3EEE3" stroke-width="6"/>'
for mood in awake content lost cheer; do
  svg="$src/stan-$mood.svg"
  [ "$mood" != cheer ] || svg="$fonts/cheer.svg"
  sed -E "s@<path d=\"(M-48 22 Q-28 40 -8 22|M-52 18 Q-28 44 -4 18|M-46 32 L-12 26)\"[^>]*/>@$o@" "$svg" >"$fonts/talk.svg"
  grep -q 'cx="-28" cy="28" r="9"' "$fonts/talk.svg" || { echo "stan-$mood.svg changed: the mouth was not found" >&2; exit 1; }
  rsvg-convert -w 440 -h 381 "$fonts/talk.svg" -o "$fonts/talk.png"
  # Only the mouth, at 170, 243, so it lies over him whatever his arms are doing.
  convert "$fonts/talk.png" -crop 44x28+170+243 +repage -strip "PNG32:$out/stan-$mood-talk.png"
done
# Asleep: the study's picture hugs a teddy bear, which Fire's host does not (StanMoods.kt, bear = false), so the bear and the arm around it become a second resting arm.
arm='<path d="M116 10 Q150 40 128 76" fill="none" stroke="#F3EEE3" stroke-width="10" stroke-linecap="round" stroke-linejoin="round" /><circle cx="126" cy="78" r="12" fill="#F3EEE3"/>'
sed "s|<circle cx=\"127\" cy=\"36\".*<circle cx=\"158\" cy=\"104\" r=\"12\" fill=\"#F3EEE3\"/>|$arm|" "$src/stan-asleep.svg" >"$fonts/asleep.svg"
! grep -q '#CFCBC2' "$fonts/asleep.svg" || { echo "stan-asleep.svg changed: the bear is still there" >&2; exit 1; }
# His Zs drift up (StanArtHost draws them), so they come out of the picture.
sed -i 's|<text[^>]*>Z</text>||g' "$fonts/asleep.svg"
! grep -q '<text' "$fonts/asleep.svg" || { echo "stan-asleep.svg changed: a Z is still there" >&2; exit 1; }
# One Z at the drift's largest size (84 of the picture's units), its baseline 47 px down, shrunk as it is drawn.
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 -64 56 68"><text x="0" y="0" font-family="Ranchers" font-size="84" fill="#E8642C">Z</text></svg>' >"$fonts/z.svg"
rsvg-convert -w 41 -h 50 "$fonts/z.svg" -o "$out/stan-z.png"
rsvg-convert -w 440 -h 381 "$fonts/asleep.svg" -o "$out/stan-asleep.png"
convert -size 66x66 xc:none -fill '#F3EEE3' -draw 'roundrectangle 1,1 64,64 24,24' -fill black -draw 'line 30,0 35,0' -draw 'line 0,30 0,35' -draw 'line 30,65 35,65' -draw 'line 65,30 65,35' "PNG32:$out/bubble.9.png"
convert -size 40x20 xc:none -fill '#F3EEE3' -draw 'polygon 0,0 39,0 19.5,19' "PNG32:$out/bubble-tail.png"
# The guide's station bug (Fire's GuideStationBug): the brand's icon on ink and on paper, at the size it is drawn.
guide="$root/src/images/guide"
for ground in ink paper; do
  rsvg-convert -w 32 -h 32 "$src/icon-on-$ground.svg" -o "$guide/bug-$ground.png"
done
# The live scene's transport strip (TransportStrip.xml): its chrome surface (Ink at 92%, a 2 px Line border, 4 px corners) as a 9-patch, and the seek spinner's 270 degree arc (22 dp, 3 dp wide, the accent).
live="$root/src/images/live"
mkdir -p "$live"
convert -size 22x22 xc:none -fill '#1C1B19EB' -stroke '#3D3832' -strokewidth 2 -draw 'roundrectangle 2,2 19,19 3,3' -stroke none -fill black -draw 'line 9,0 12,0' -draw 'line 0,9 0,12' -draw 'line 9,21 12,21' -draw 'line 21,9 21,12' "PNG32:$live/chip.9.png"
convert -size 44x44 xc:none -fill none -stroke '#E8642C' -strokewidth 6 -draw 'ellipse 21.5,21.5 19,19 0,270' "PNG32:$live/spinner.png"
