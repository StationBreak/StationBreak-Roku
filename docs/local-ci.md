# Local CI

To avoid wasted GitHub Actions runs:

- GitHub CI (`.github/workflows/ci.yml`) runs on PRs whose base is `main` that are not drafts (marking a
  draft ready runs it), and by hand (`workflow_dispatch`). There is no run on the push to `main`: a PR is
  updated from `main` before it is merged, so its run already tested what `main` gets. A newer push to the
  same PR cancels the older run. It is one job, because every job would repeat its own setup; inside it
  the test shards run in parallel, one per CPU (`scripts/parallel-test.sh`).
- Stacked PRs (base is another branch) get no GitHub CI. Before review or merge, run the same checks
  locally and post the result on the PR:

  ```sh
  scripts/local-ci.sh <pr-number> --post
  ```

  The script checks out the PR's head commit in a temporary worktree, runs the secret scan, the hook tests, format, lint, build, the
  shard-plan check and the full test suite, prints the result, and with `--post` adds a comment
  with the commit, each step's result and the test totals. It posts no logs. It does not run the
  `workflows` job (actionlint, zizmor), which needs GitHub CI.

- A stack still gets GitHub CI when its last PR targets `main`. Merging into `main` still waits for
  that run and any automated reviewers.

The test runner can still run in shards (`SB_SHARD_INDEX` / `SB_SHARD_TOTAL`) when wall-clock time
matters more than minutes.

The script runs inside a memory-capped systemd user scope pinned to a few CPUs (`SB_CI_MEMORY`, default 12G;
`SB_CI_CPUS`, default 4) when `systemd-run` is available, so a runaway run is killed rather than exhausting the
machine. Run one local CI at a time.

## Reference drift

`scripts/reference-drift.sh` prints how far the reference has moved past `REFERENCE_COMMIT`, grouped by what the port
must follow (rules format and engine first). The weekly `reference-drift` workflow runs it with `--issue`, which keeps
one "Reference drift" issue up to date (and closes it when the pin catches up).
