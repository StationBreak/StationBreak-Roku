#!/usr/bin/env bash
# Runs the whole test suite as parallel shards, each in its own worktree of the current commit (each shard compiles
# into its own out/, so shards cannot share a directory). Prints every shard's output, then a total line in the
# runner's format, and fails if any shard fails.
#
#   bash scripts/parallel-test.sh        # from the root of a clean checkout, after npm ci and scripts/reference.sh
#
# SB_PARALLEL sets the number of shards (default: the CPU count, at most 4).
# Uses the reference checkout next to this checkout (../stationbreaktv, see scripts/reference.sh).
set -euo pipefail

root="$(git rev-parse --show-toplevel)"
cd "$root"
cpus="$(nproc 2>/dev/null || echo 2)"
shards="${SB_PARALLEL:-$((cpus < 4 ? cpus : 4))}"
[[ "$shards" =~ ^[1-9][0-9]?$ ]] || { echo "SB_PARALLEL must be 1..99" >&2; exit 2; }
[ -d node_modules ] || { echo "run npm ci first" >&2; exit 2; }
reference="$(cd .. && pwd)/stationbreaktv"
[ -d "$reference/.git" ] || { echo "run scripts/reference.sh first" >&2; exit 2; }
sha="$(git rev-parse HEAD)"

base="$(mktemp -d)"
cleanup() {
  for wt in "$base"/shard-*/repo; do
    [ -d "$wt" ] && git worktree remove --force "$wt" >/dev/null 2>&1 || true
  done
  rm -rf "$base"
}
trap cleanup EXIT

echo "running $shards shards in parallel on $sha"
pids=()
for ((i = 0; i < shards; i++)); do
  dir="$base/shard-$i"
  mkdir -p "$dir"
  git worktree add -q --detach "$dir/repo" "$sha"
  cp -al node_modules "$dir/repo/node_modules"
  ln -s "$reference" "$dir/stationbreaktv"
  (cd "$dir/repo" && SB_SHARD_INDEX=$i SB_SHARD_TOTAL=$shards node scripts/test-runner.js >"$dir/test.log" 2>&1) &
  pids+=($!)
done

rc=0
for i in "${!pids[@]}"; do
  wait "${pids[$i]}" || rc=1
  echo "===== shard $i/$shards ====="
  cat "$base/shard-$i/test.log"
done

grep -hE '^[0-9]+ passed, [0-9]+ failed' "$base"/shard-*/test.log |
  awk -v n="$shards" '{p += $1; f += $3} END {printf "%d passed, %d failed (%d shards)\n", p, f, n}'
exit $rc
