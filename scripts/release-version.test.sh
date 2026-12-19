#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Tests scripts/release-version.sh on a throwaway repository: no final release yet, a patch, a feat, breaking changes by
# `!`, by `BREAKING CHANGE:` and by `BREAKING-CHANGE:`, the 0.x rule, an uppercase type, a skipped merge commit, a
# pre-release that doesn't move the base, a final tag that is the tag being checked, a subject that is not a Conventional
# Commit, commit text that looks like a workflow command, the end-commit argument, a bad tag and a shallow clone.
# Each checked tag exists only for its check, and the printed minimum is asserted, so a check can't pass for another
# reason.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

fail() {
  echo "FAIL $1"
  failures=$((failures + 1))
}

# check <description> <expected exit> <expected text in the output, or -> <tag> [end-commit]
# Tags HEAD with <tag> for this check only (unless it already exists), runs the script, then removes the tag.
check() {
  local description="$1" expected="$2" text="$3" tag="$4" actual=0 out made=""
  shift 3
  if ! git rev-parse --verify --quiet "refs/tags/$tag" >/dev/null; then
    git tag "$tag" 2>/dev/null && made=1
  fi
  out="$(bash "$here/release-version.sh" "$@" 2>&1)" || actual=$?
  if [ -n "$made" ]; then git tag -d "$tag" >/dev/null; fi
  if [ "$expected" != "$actual" ]; then
    fail "$description: exit $actual, expected $expected ($out)"
  elif [ "$text" != - ] && [[ "$out" != *"$text"* ]]; then
    fail "$description: output '$out' lacks '$text'"
  elif [[ "$out" == *"::"* ]]; then
    fail "$description: output carries a workflow command"
  else
    echo "ok   $description"
  fi
}

repo="$work/repo"
mkdir -p "$repo"
cd "$repo"
git init -q -b main .
git config user.email t@example.test
git config user.name t
git config commit.gpgsign false
git config tag.gpgsign false

n=0
commit() { # <subject> [body]
  n=$((n + 1))
  echo "$n" >"file-$n"
  git add "file-$n"
  if [ "$#" -ge 2 ]; then
    git commit -q -m "$1" -m "$2"
  else
    git commit -q -m "$1"
  fi
}
release() { git tag "$1"; } # a kept final release: the next base

# 0.x: no final release yet, so anything passes; then a breaking change is a MINOR bump.
commit "feat: first feature"
check "no final release before it: passes" 0 "no final release" v0.1.0-beta.1
release v0.1.0
commit "feat(guide)!: new guide"
check "0.x breaking: a patch tag fails" 1 "at least 0.2.0" v0.1.1
check "0.x breaking: a minor tag passes" 0 "at least 0.2.0" v0.2.0-beta.1
check "0.x breaking: a major tag passes" 0 "at least 0.2.0" v1.0.0
release v1.0.0

# 1.x from here. A fix alone is a patch.
commit "fix(player): stop the crash (#3)"
check "fix: a tag at the base version fails" 1 "at least 1.0.1" v1.0.0-rc.1
check "fix: a patch pre-release passes" 0 "at least 1.0.1" v1.0.1-beta.1

# A subject that is not a Conventional Commit, or one that looks like a workflow command, counts as a patch.
commit "Add a guide row"
commit "::error::not a command" "::warning::nor this"
check "not a Conventional Commit: a patch passes" 0 "at least 1.0.1" v1.0.1-beta.2

# A feat is a minor bump (any case), a merge commit is skipped, and the earlier pre-releases don't move the base.
git checkout -q -b side
commit "Feat(lineup): new lineup option (#4)"
git checkout -q main
git merge -q --no-ff -m "feat!: a merge subject that must not count" side
check "feat: a patch tag fails" 1 "at least 1.1.0" v1.0.1-beta.3
check "feat: a minor pre-release passes" 0 "at least 1.1.0" v1.1.0-beta.1
git tag v1.1.0-beta.1
commit "fix: after the beta"
check "a pre-release doesn't move the base: the next beta still needs 1.1.0" 0 "at least 1.1.0" v1.1.0-beta.2
check "a merge commit is skipped: no major" 0 "at least 1.1.0" v1.1.0
release v1.1.0
check "the final tag being checked is not its own base" 0 "since v1.0.0" v1.1.0

# Breaking changes by footer (both spellings) and by `!` are MAJOR past 1.0.0.
commit "refactor(settings): new settings file" "BREAKING CHANGE: settings start over"
check "breaking by footer: a minor tag fails" 1 "at least 2.0.0" v1.2.0
check "breaking by footer: a major pre-release passes" 0 "at least 2.0.0" v2.0.0-beta.1
release v2.0.0
commit "chore: tidy" "BREAKING-CHANGE: the hyphen spelling"
check "breaking by hyphen footer: a minor tag fails" 1 "at least 3.0.0" v2.1.0
release v3.0.0
before="$(git rev-parse HEAD)"
commit "perf(guide)!: faster paint"
breaking_commit="$(git rev-parse HEAD)"
check "breaking by bang: a minor tag fails" 1 "at least 4.0.0" v3.1.0
check "breaking by bang: a major tag passes" 0 "at least 4.0.0" v4.0.0

# The end commit, not the tag, ends the range.
check "end commit before the breaking change: a patch passes" 0 "no commits since v3.0.0" v3.0.1 "$before"
check "end commit at the breaking change: a patch fails" 1 "at least 4.0.0" v3.0.1 "$breaking_commit"

check "a tag that is not a release tag is refused" 2 - v3.0.1-beta1
check "a short end commit is refused" 2 - v3.0.1 "${before:0:12}"

git tag v4.0.0
git clone -q --depth 1 "file://$repo" "$work/shallow"
cd "$work/shallow"
git fetch -q --depth 1 origin tag v4.0.0
check "a shallow clone fails" 1 "shallow clone" v4.0.0

if [ "$failures" -gt 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
