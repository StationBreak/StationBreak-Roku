#!/bin/bash
# Clone (or fetch) the reference repo next to this one and check out the pinned commit.
# Idempotent.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
REFERENCE_DIR="$ROOT_DIR/../stationbreaktv"
REFERENCE_COMMIT="$(cat "$ROOT_DIR/REFERENCE_COMMIT")"

if [ ! -d "$REFERENCE_DIR/.git" ]; then
    echo "Cloning reference repository..."
    git clone https://github.com/StationBreak/stationbreaktv.git "$REFERENCE_DIR"
else
    git -C "$REFERENCE_DIR" fetch --quiet origin
fi

git -C "$REFERENCE_DIR" checkout --quiet "$REFERENCE_COMMIT"
echo "Reference at $(git -C "$REFERENCE_DIR" rev-parse --short HEAD)"
