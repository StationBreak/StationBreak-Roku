#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
#
# Tests for version-bump.sh, in a throwaway repository. Usage: bash scripts/version-bump.test.sh
set -uo pipefail
script="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/version-bump.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
failures=0

new_repo() { # <start version>
  rm -rf "$work/r" && mkdir "$work/r" && cd "$work/r" || exit 1
  git init -q -b main .
  git config user.email t@example.com && git config user.name t && git config commit.gpgsign false
  mkdir -p scripts src && cp "$script" scripts/
  echo "$1" >version.txt
  IFS=. read -r a b c <<<"$1"
  printf 'title=X\nmajor_version=%s\nminor_version=%s\nbuild_version=%s\n' "$a" "$b" "$c" >src/manifest
  printf '{\n  "name": "app",\n  "version": "%s",\n  "dependencies": {"dep": {"version": "%s"}}\n}\n' "$1" "$1" >package.json
  printf '{\n  "name": "app",\n  "version": "%s",\n  "packages": {\n    "": {\n      "version": "%s"\n    },\n    "node_modules/dep": {\n      "version": "%s"\n    }\n  }\n}\n' "$1" "$1" "$1" >package-lock.json
  git add -A && git commit -q -m "chore: start"
}
commit() { echo "$RANDOM$1" >>"f.txt" && git add -A && git commit -q -m "$1" ${2:+-m "$2"}; }
expect() { # <name> <want version, or - for none> <want file>
  local out got
  out="$(bash scripts/version-bump.sh 2>&1)"
  got=$?
  if [ "$out" = "${2/#-/}" ] && [ "$(cat version.txt)" = "$3" ] && [ "$got" -eq 0 ]; then echo "ok   $1"; else
    echo "FAIL $1: exit $got, out '$out', file '$(cat version.txt)'"
    failures=$((failures + 1))
  fi
}

new_repo 0.1.0; commit "fix: a"; expect "fix is PATCH" 0.1.1 0.1.1
new_repo 0.1.0; commit "Plain English title"; expect "an untyped commit is PATCH" 0.1.1 0.1.1
new_repo 0.1.5; commit "fix: a"; commit "feat(x): b"; expect "feat is MINOR, PATCH resets" 0.2.0 0.2.0
new_repo 0.1.5; commit "fix!: b"; expect "bang while MAJOR is 0 is MINOR" 0.2.0 0.2.0
new_repo 1.1.5; commit "fix: b" "BREAKING CHANGE: gone"; expect "footer is MAJOR" 2.0.0 2.0.0
new_repo 0.1.0; expect "no commits since the version: nothing" - 0.1.0
new_repo 0.1.0; commit "fix: a"; bash scripts/version-bump.sh >/dev/null; git add -A; git commit -q -m "chore(release): 0.1.1"; expect "nothing after a bump" - 0.1.1
new_repo 0.1.0; commit "fix: a"; bash scripts/version-bump.sh >/dev/null
# The copies: all move, and only the channel's own version lines.
if [ "$(sed -n 's/^minor_version=//p' src/manifest)" = 1 ] && [ "$(sed -n 's/^build_version=//p' src/manifest)" = 1 ] \
  && [ "$(grep -c '"version": "0.1.1"' package.json)" -eq 1 ] && [ "$(grep -c '"version": "0.1.1"' package-lock.json)" -eq 2 ] \
  && grep -q '"version": "0.1.0"' package.json && grep -q '"version": "0.1.0"' package-lock.json; then echo "ok   the copies move"; else
  echo "FAIL the copies"; failures=$((failures + 1)); fi
if bash scripts/version-bump.sh --check 2>/dev/null; then echo "ok   --check passes when the copies agree"; else echo "FAIL --check"; failures=$((failures + 1)); fi
sed -i 's/^minor_version=1/minor_version=7/' src/manifest
if bash scripts/version-bump.sh --check 2>/dev/null; then echo "FAIL --check passed on a drifted copy"; failures=$((failures + 1)); else echo "ok   --check fails on a drifted copy"; fi
new_repo 0.1.999; commit "fix: a"; out="$(bash scripts/version-bump.sh 2>&1)"; if [ $? -ne 0 ] && [ "$(cat version.txt)" = 0.1.999 ]; then echo "ok   refuses PATCH above 999"; else echo "FAIL PATCH limit"; failures=$((failures + 1)); fi
new_repo 20.5.0; commit "feat!: z"; out="$(bash scripts/version-bump.sh 2>&1)"; if [ $? -ne 0 ]; then echo "ok   refuses MAJOR above 20"; else echo "FAIL MAJOR limit"; failures=$((failures + 1)); fi

if [ "$failures" -gt 0 ]; then echo "$failures failed"; exit 1; fi
echo "all passed"
