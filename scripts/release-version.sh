#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Checks that a release tag's version is at least what the Conventional Commits since the last final release call for
# (Semantic Versioning). release.yml runs it before anything is built; tests are in release-version.test.sh.
#
# Usage: scripts/release-version.sh <tag> [<end-commit>]
#
# <tag> is vMAJOR.MINOR.PATCH, optionally with a pre-release stage; <end-commit> is a full SHA (release.yml passes the tagged commit). The base is the highest FINAL release tag (vMAJOR.MINOR.PATCH, no
# pre-release) reachable from the end commit, <tag> itself excluded. The commits after it up to the end commit, merges
# skipped, set the bump:
#   - a breaking change (a `!` after the type or scope, or a `BREAKING CHANGE:` / `BREAKING-CHANGE:` footer): MAJOR, or
#     MINOR while MAJOR is 0 (SemVer 0.x),
#   - otherwise any `feat`: MINOR,
#   - otherwise any commit: PATCH.
# Pre-releases don't move the base: v1.1.0-beta.1 and v1.1.0-beta.2 both need what the commits since v1.0.0 call for.
# A tag above the minimum passes. The stage and N are not checked here (release.yml's versionCode check orders those).
# Prints one line; exits 1 if <tag> is below the minimum. With no final release before it, any tag passes.
#
# Commit text is untrusted: only counts are printed, never a subject.
set -euo pipefail

if [ "$#" -lt 1 ] || [ "$#" -gt 2 ]; then
  echo "usage: release-version.sh <tag> [<end-commit>]" >&2
  exit 2
fi
tag="$1"
# shellcheck source=scripts/release-common.sh
source "$(dirname "${BASH_SOURCE[0]}")/release-common.sh"
if ! [[ "$tag" =~ $release_tag_re ]]; then
  echo "release-version.sh: '$tag' is not a vMAJOR.MINOR.PATCH tag, optionally with -alpha.N, -beta.N or -rc.N" >&2
  exit 2
fi
tag_major=$((BASH_REMATCH[1])) tag_minor=$((BASH_REMATCH[2])) tag_patch=$((BASH_REMATCH[3]))
end_arg="${2:-}"
if [ "$#" -eq 2 ] && ! [[ "$end_arg" =~ ^[0-9a-f]{40}$ ]]; then
  echo "release-version.sh: the end commit must be a full 40-character SHA" >&2
  exit 2
fi

if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
  echo "release-version.sh: this is a shallow clone; fetch the full history first" >&2
  exit 1
fi
if [ "$#" -eq 2 ]; then
  end_ref="$end_arg"
else
  end_ref="refs/tags/$tag"
fi
if ! end_commit="$(git rev-parse --verify --quiet "$end_ref^{commit}")"; then
  echo "release-version.sh: no commit '$end_ref'" >&2
  exit 1
fi

# The base: the highest final release tag reachable from the end commit, other than <tag>.
# Captured first, so a failed git call stops the script (set -e) instead of failing open with no tags or no commits.
tags="$(git tag --merged "$end_commit")"
base="" best=""
while IFS= read -r candidate; do
  key="$(release_tag_key "$candidate")"
  if [ "$candidate" != "$tag" ] && [[ "$key" == *.3.00 ]] && [[ "$key" > "$best" ]]; then
    best="$key"
    base="$candidate"
  fi
done <<<"$tags"

if [ -z "$base" ]; then
  echo "$tag: no final release before it, any version passes"
  exit 0
fi
[[ "$base" =~ $release_tag_re ]]
major=$((BASH_REMATCH[1])) minor=$((BASH_REMATCH[2])) patch=$((BASH_REMATCH[3]))

shas="$(git rev-list --no-merges "refs/tags/$base..$end_commit")"
breaking=0 features=0 others=0
while IFS= read -r full; do
  if [ -z "$full" ]; then continue; fi
  if ! [[ "$full" =~ ^[0-9a-f]{40}$ ]]; then
    echo "release-version.sh: unexpected commit id from git" >&2
    exit 1
  fi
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
  major=$((major + 1)) minor=0 patch=0 why="$breaking breaking"
elif [ "$breaking" -gt 0 ] || [ "$features" -gt 0 ]; then
  minor=$((minor + 1)) patch=0
  if [ "$breaking" -gt 0 ]; then why="$breaking breaking (0.x)"; else why="$features feat"; fi
elif [ "$others" -gt 0 ]; then
  patch=$((patch + 1)) why="$others fix or other"
else
  why="no"
fi
need="$major.$minor.$patch"
summary="$why commits since $base call for at least $need"

if ((tag_major * 1000000 + tag_minor * 1000 + tag_patch < major * 1000000 + minor * 1000 + patch)); then
  echo "$tag understates the change: $summary; tag v$need or higher" >&2
  exit 1
fi
echo "$tag: $summary"
