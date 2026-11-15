#!/usr/bin/env bash
# Builds out/break-timing.zip: the spike channel with the current src/source/core/Breaks.bs copied in as Breaks.brs.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
work="$root/out/break-timing"
rm -rf "$work" "$root/out/break-timing.zip"
mkdir -p "$work/source"
cp "$root/spike/break-timing/manifest" "$work/"
cp "$root/spike/break-timing/source/main.brs" "$work/source/"
cp "$root/src/source/core/Breaks.bs" "$work/source/Breaks.brs"
(cd "$work" && zip -qr "$root/out/break-timing.zip" manifest source)
echo "$root/out/break-timing.zip"
