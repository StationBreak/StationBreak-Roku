#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Tests for set-version.sh, in a throwaway repository. Usage: bash scripts/set-version.test.sh
set -uo pipefail
script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/set-version.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; failures=$((failures + 1)); fi; }

mkdir -p "$work/src/source/playback" && cd "$work" || exit 1
printf 'title=X\nmajor_version=0\nminor_version=1\nbuild_version=0\n' >src/manifest
printf '{\n  "name": "app",\n  "version": "0.1.0",\n  "dependencies": {"dep": {"version": "0.1.0"}}\n}\n' >package.json
printf '{\n  "version": "0.1.0",\n  "packages": {\n    "": {\n      "version": "0.1.0"\n    },\n    "node_modules/dep": {\n      "version": "0.1.0"\n    }\n  }\n}\n' >package-lock.json
printf '    return "0.1.0"\n' >src/source/playback/PlaybackUrl.bs
check "--check passes when the copies agree" 'bash "$script" --check'
check "sets the version" 'bash "$script" 1.2.3'
check "manifest" '[ "$(sed -n "s/^major_version=//p;s/^minor_version=//p;s/^build_version=//p" src/manifest | paste -sd. -)" = 1.2.3 ]'
check "package.json, not its dependency" '[ "$(grep -c "\"version\": \"1.2.3\"" package.json)" -eq 1 ] && grep -q "\"version\": \"0.1.0\"" package.json'
check "lockfile, not its dependency" '[ "$(grep -c "\"version\": \"1.2.3\"" package-lock.json)" -eq 2 ] && grep -q "\"version\": \"0.1.0\"" package-lock.json'
check "the version sent to Jellyfin" 'grep -q "return \"1.2.3\"" src/source/playback/PlaybackUrl.bs'
sed -i 's/^minor_version=2/minor_version=7/' src/manifest
check "--check fails on a drifted copy" '! bash "$script" --check 2>/dev/null'
check "refuses a tag name" '! bash "$script" v1.2.3 2>/dev/null'

if [ "$failures" -gt 0 ]; then echo "$failures failed"; exit 1; fi
echo "all passed"
