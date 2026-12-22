#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# The version bump that runs after merges to main (.github/workflows/version-bump.yml), as stationbreaktv's and VegaOS's. version.txt
# holds main's version, MAJOR.MINOR.PATCH. The commits after the last one that changed version.txt (merges skipped) set
# the bump, by Conventional Commit type:
#   - a breaking change (a `!` after the type or scope, or a `BREAKING CHANGE:` footer): MAJOR + 1, or MINOR + 1 while
#     MAJOR is 0 (SemVer 0.x),
#   - otherwise any `feat`: MINOR + 1, PATCH 0,
#   - otherwise any commit: PATCH + 1.
# It writes the new version to version.txt and to the channel's copies (src/manifest's major_version, minor_version and
# build_version, package.json, and the lockfile's two), which `version-bump.sh --check` (CI) keeps equal. Prints the new version; with no commits since the last bump
# it changes nothing and prints nothing.
#
# Usage: scripts/version-bump.sh [--check]     (from the repository root)
#
# Commit text is untrusted: only counts and the new version are printed.
set -euo pipefail

subject_re='^([A-Za-z]+)(\(([^)]*)\))?(!)?:[[:space:]]+(.+)$'
footer_re=$'(^|\n)BREAKING[ -]CHANGE:'

file=version.txt
[ -f "$file" ] || { echo "version-bump.sh: no $file" >&2; exit 1; }
current="$(tr -d '[:space:]' <"$file")"
if ! [[ "$current" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]{0,2})$ ]]; then
  echo "version-bump.sh: $file does not hold MAJOR.MINOR.PATCH" >&2
  exit 1
fi
if [ "${1:-}" = --check ]; then
  # CI: version.txt, src/manifest and package.json say one version. release.yml checks the manifest and package.json
  # against the tag the same way.
  manifest="$(sed -n 's/^major_version=//p;s/^minor_version=//p;s/^build_version=//p' src/manifest | paste -sd. -)"
  package="$(node -p "require('./package.json').version")"
  lock="$(node -p "require('./package-lock.json').version")"
  if [ "$manifest" != "$current" ] || [ "$package" != "$current" ] || [ "$lock" != "$current" ]; then
    echo "version-bump.sh: version.txt says $current, src/manifest $manifest, package.json $package, package-lock.json $lock" >&2
    exit 1
  fi
  exit 0
fi
major=$((BASH_REMATCH[1])) minor=$((BASH_REMATCH[2])) patch=$((BASH_REMATCH[3]))

if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  echo "version-bump.sh: this is a shallow clone; fetch the full history first" >&2
  exit 1
fi
last="$(git log -1 --format=%H -- "$file")"
shas="$(git rev-list --no-merges "$last..HEAD")"

breaking=0 features=0 others=0
while IFS= read -r full; do
  [ -n "$full" ] || continue
  subject="$(git log -1 --format=%s "$full")"
  body="$(git log -1 --format=%b "$full")"
  type="" bang=""
  if [[ "$subject" =~ $subject_re ]]; then
    type="${BASH_REMATCH[1],,}"
    bang="${BASH_REMATCH[4]}"
  fi
  if [ -n "$bang" ] || [[ "$body" =~ $footer_re ]]; then
    breaking=$((breaking + 1))
  elif [ "$type" = feat ]; then
    features=$((features + 1))
  else
    others=$((others + 1))
  fi
done <<<"$shas"

if [ "$breaking" -gt 0 ] && [ "$major" -gt 0 ]; then
  major=$((major + 1)) minor=0 patch=0
elif [ "$breaking" -gt 0 ] || [ "$features" -gt 0 ]; then
  minor=$((minor + 1)) patch=0
elif [ "$others" -gt 0 ]; then
  patch=$((patch + 1))
else
  exit 0
fi
# The build-number limits (docs/release.md): MINOR and PATCH 0 to 999, MAJOR 20 or below. Refuse rather than write a
# version no tag can have.
if [ "$major" -gt 20 ] || [ "$minor" -gt 999 ] || [ "$patch" -gt 999 ]; then
  echo "version-bump.sh: $major.$minor.$patch is above the version limits; decide the next MAJOR or MINOR by hand and edit version.txt in a PR" >&2
  exit 1
fi
new="$major.$minor.$patch"

# Each copy changes only the channel's own version: the first match in package.json, and in the lockfile the first two (the
# root's and packages[""]), so a dependency that has the same version is left alone.
replace() { # <file> <old regex> <new text> <times>
  [ -f "$1" ] || { echo "version-bump.sh: no $1" >&2; exit 1; }
  grep -q "$2" "$1" || { echo "version-bump.sh: $1 does not carry $current" >&2; exit 1; }
  local n
  for ((n = 0; n < $4; n++)); do
    sed -i "0,/$2/s//$3/" "$1"
  done
}
replace package.json "\"version\": \"$current\"" "\"version\": \"$new\"" 1
replace package-lock.json "\"version\": \"$current\"" "\"version\": \"$new\"" 2
sed -i "s/^major_version=.*/major_version=$major/;s/^minor_version=.*/minor_version=$minor/;s/^build_version=.*/build_version=$patch/" src/manifest
printf '%s\n' "$new" >"$file"
echo "$new"
