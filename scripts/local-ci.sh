#!/usr/bin/env bash
# Runs checks from .github/workflows/ci.yml (not its `workflows` job, nor sync-contract.yml) on a PR's head commit, locally, and (with --post)
# posts a one-comment summary on the PR. Used for stacked PRs, which GitHub CI no longer runs
# (see docs/local-ci.md).
#
#   scripts/local-ci.sh <pr-number> [--post]
#
# Everything runs under a fresh temporary directory: the PR's worktree and the reference checkout that
# scripts/reference.sh puts next to it. Tests run as parallel shards with this checkout's
# scripts/parallel-test.sh (so older PR heads get it too). The current checkout is untouched.
# SB_LOCAL_SHARDS (default 4) sets how many shards run in parallel.
# The comment carries only the commit, each step's result and the test totals: no logs.
set -euo pipefail

# Run inside a memory-capped systemd scope pinned to a few CPUs, so a runaway run is killed instead of exhausting the
# machine's RAM. The CPU pin also sets the shard count (scripts/parallel-test.sh uses nproc, which honours it).
# SB_CI_MEMORY (default 12G) and SB_CI_CPUS (default 4) set the limits; SB_CI_SCOPED=1 skips both.
if [ -z "${SB_CI_SCOPED:-}" ] && command -v systemd-run >/dev/null 2>&1 && command -v taskset >/dev/null 2>&1; then
  export SB_CI_SCOPED=1
  cpus="${SB_CI_CPUS:-4}"
  [[ "$cpus" =~ ^[1-9][0-9]?$ ]] || { echo "SB_CI_CPUS must be 1..99" >&2; exit 2; }
  exec systemd-run --user --scope -q -p MemoryMax="${SB_CI_MEMORY:-12G}" -p MemorySwapMax=0 -- \
    taskset -c "0-$((cpus - 1))" "$0" "$@"
fi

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

base_sha="$(gh pr view "$pr" --json baseRefOid -q .baseRefOid)"
git -C "$repo_root" fetch -q origin "$base_sha"
step "Secret scan" bash "$repo_root/scripts/gitleaks-range.sh" "$base_sha" "$sha"
step "Hook tests" bash -c 'for t in scripts/pre-push-hook.test.sh scripts/pre-push-check.test.sh .claude/hooks/block-no-verify.test.sh scripts/gitleaks-range.test.sh; do bash "$t" || exit 1; done'
step "npm ci" npm ci --no-audit --no-fund
step "Format" npx prettier --check .
step "Lint" npm run lint
step "Build" npm run build
step "Shard plan" env SB_SHARD_PLAN=1 SB_SHARD_TOTAL="$shards" node scripts/test-runner.js
step "Reference" bash scripts/reference.sh
step "Test ($shards shards)" env SB_PARALLEL="$shards" bash "$repo_root/scripts/parallel-test.sh"

totals="$(grep -E '^[0-9]+ passed, [0-9]+ failed \([0-9]+ shards\)$' "$log" | tail -1 || true)"
verdict=$([ "$failed" = 0 ] && echo "PASS" || echo "FAIL")

body="$(
  printf 'Local CI: **%s** on `%s`\n\n' "$verdict" "$sha"
  printf 'Steps from `.github/workflows/ci.yml` (not its `workflows` job, nor sync-contract.yml), run with `scripts/local-ci.sh` (GitHub CI runs only on PRs into main; see `docs/local-ci.md`).\n\n'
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
