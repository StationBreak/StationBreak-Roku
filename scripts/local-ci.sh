#!/usr/bin/env bash
# Runs the same checks as .github/workflows/ci.yml on a PR's head commit, locally, and (with --post)
# posts a one-comment summary on the PR. Used for stacked PRs, which GitHub CI no longer runs
# (see docs/local-ci.md).
#
#   scripts/local-ci.sh <pr-number> [--post]
#
# Everything runs under a fresh temporary directory: the PR's worktree, the reference checkout that
# scripts/reference.sh puts next to it, and one worktree per test shard (each shard compiles into its
# own out/, so shards cannot share a directory). The current checkout is untouched.
# SB_LOCAL_SHARDS (default 4) sets how many shards run in parallel.
# The comment carries only the commit, each step's result and the test totals: no logs.
set -euo pipefail

pr="${1:?usage: scripts/local-ci.sh <pr-number> [--post]}"
post="${2:-}"
[[ "$pr" =~ ^[0-9]+$ ]] || { echo "PR number must be digits" >&2; exit 2; }
shards="${SB_LOCAL_SHARDS:-4}"
[[ "$shards" =~ ^[1-9][0-9]?$ ]] || { echo "SB_LOCAL_SHARDS must be 1..99" >&2; exit 2; }

repo_root="$(git rev-parse --show-toplevel)"
sha="$(gh pr view "$pr" --json headRefOid -q .headRefOid)"
base="$(mktemp -d)"
work="$base/repo"
log="$base/ci.log"
cleanup() {
  for wt in "$base"/repo "$base"/shard-*/repo; do
    [ -d "$wt" ] && git -C "$repo_root" worktree remove --force "$wt" >/dev/null 2>&1 || true
  done
  rm -rf "$base"
}
trap cleanup EXIT

git -C "$repo_root" fetch -q origin "pull/$pr/head"
git -C "$repo_root" worktree add -q --detach "$work" "$sha"
cd "$work"

results=()
failed=0
step() {
  local name="$1"
  shift
  if "$@" >>"$log" 2>&1; then
    results+=("| $name | pass |")
  else
    results+=("| $name | **FAIL** |")
    failed=1
  fi
}

# Runs every shard in its own worktree, in parallel. Fails if any shard fails.
run_shards() {
  local i dir pids=() rc=0
  for ((i = 0; i < shards; i++)); do
    dir="$base/shard-$i"
    mkdir -p "$dir"
    git -C "$repo_root" worktree add -q --detach "$dir/repo" "$sha"
    cp -al "$work/node_modules" "$dir/repo/node_modules"
    ln -s "$base/stationbreaktv" "$dir/stationbreaktv"
    (cd "$dir/repo" && SB_SHARD_INDEX=$i SB_SHARD_TOTAL=$shards npm test >"$dir/test.log" 2>&1) &
    pids+=($!)
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}" || rc=1
    cat "$base/shard-$i/test.log"
  done
  return $rc
}

step "npm ci" npm ci --no-audit --no-fund
step "Format" npx prettier --check .
step "Lint" npm run lint
step "Build" npm run build
step "Shard plan" env SB_SHARD_PLAN=1 SB_SHARD_TOTAL="$shards" node scripts/test-runner.js
step "Reference" bash scripts/reference.sh
step "Test ($shards shards)" run_shards

totals="$(grep -E '^[0-9]+ passed, [0-9]+ failed' "$log" |
  awk '{p += $1; f += $3} END {if (NR) printf "%d passed, %d failed (%d shards)", p, f, NR}')"
verdict=$([ "$failed" = 0 ] && echo "PASS" || echo "FAIL")

body="$(
  printf 'Local CI: **%s** on `%s`\n\n' "$verdict" "$sha"
  printf 'Same steps as `.github/workflows/ci.yml`, run with `scripts/local-ci.sh` (GitHub CI runs only on PRs into main; see `docs/local-ci.md`).\n\n'
  printf '| Step | Result |\n|---|---|\n'
  printf '%s\n' "${results[@]}"
  [ -n "$totals" ] && printf '\nTests: %s\n' "$totals"
)"

echo "$body"
if [ "$failed" != 0 ]; then
  echo "--- FAIL lines and last 40 log lines ---"
  grep -E '^FAIL' "$log" | head -40 || true
  tail -40 "$log"
fi
if [ "$post" = "--post" ]; then
  gh pr comment "$pr" --body "$body"
fi
exit "$failed"
