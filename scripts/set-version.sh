#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Writes a version into the channel's copies of the version (src/manifest's three lines, package.json and the
# lockfile's two, and PlaybackClientVersion), which `set-version.sh --check` (CI) keeps equal. release.yml runs it with the tag's
# version before it builds, so the source never needs a bump.
#
# Usage: scripts/set-version.sh MAJOR.MINOR.PATCH | --check     (from the repository root)
set -euo pipefail

current="$(node -p "require('./package.json').version")"
if [ "${1:-}" = --check ]; then
  # CI: src/manifest, package.json and the lockfile say one version.
  manifest="$(sed -n 's/^major_version=//p;s/^minor_version=//p;s/^build_version=//p' src/manifest | paste -sd. -)"
  lock="$(node -p "require('./package-lock.json').version")"
  if [ "$manifest" != "$current" ] || [ "$lock" != "$current" ] \
    || ! grep -q "return \"$current\"" src/source/playback/PlaybackUrl.bs; then
    echo "set-version.sh: package.json says $current, src/manifest $manifest, package-lock.json $lock (PlaybackUrl.bs must match too)" >&2
    exit 1
  fi
  exit 0
fi
new="${1:-}"
if ! [[ "$new" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]]; then
  echo "set-version.sh: give MAJOR.MINOR.PATCH" >&2
  exit 2
fi

# Each copy changes only the channel's own version: the first match in package.json, and in the lockfile the first two (the
# root's and packages[""]), so a dependency that has the same version is left alone.
replace() { # <file> <old regex> <new text> <times>
  [ -f "$1" ] || { echo "set-version.sh: no $1" >&2; exit 1; }
  grep -q "$2" "$1" || { echo "set-version.sh: $1 does not carry $current" >&2; exit 1; }
  local n
  for ((n = 0; n < $4; n++)); do
    sed -i "0,/$2/s//$3/" "$1"
  done
}
replace package.json "\"version\": \"$current\"" "\"version\": \"$new\"" 1
replace package-lock.json "\"version\": \"$current\"" "\"version\": \"$new\"" 2
IFS=. read -r major minor patch <<<"$new"
sed -i "s/^major_version=.*/major_version=$major/;s/^minor_version=.*/minor_version=$minor/;s/^build_version=.*/build_version=$patch/" src/manifest
replace src/source/playback/PlaybackUrl.bs "return \"$current\"" "return \"$new\"" 1
