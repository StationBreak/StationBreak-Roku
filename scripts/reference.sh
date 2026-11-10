#!/bin/bash
# Clone and checkout the reference repository

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
REFERENCE_DIR="$ROOT_DIR/../stationbreaktv"

# Clone if not present
if [ ! -d "$REFERENCE_DIR" ]; then
    echo "Cloning reference repository..."
    git clone https://github.com/StationBreak/stationbreaktv.git "$REFERENCE_DIR"
fi

# Checkout the reference commit
cd "$REFERENCE_DIR"
REFERENCE_COMMIT=$(cat "$ROOT_DIR/REFERENCE_COMMIT")
echo "Checking out reference commit: $REFERENCE_COMMIT"
git checkout "$REFERENCE_COMMIT"
