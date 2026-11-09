# #1 Scaffold, toolchain, CI and the reference checkout

Mirror of GitHub issue #1 (the GitHub issue is the tracker; this copy is for tools without GitHub access).

**Goal:** an empty app that builds, a test command that runs, CI on every push.

- Add `CONVENTIONS.md` (the porting rules) and a `REFERENCE_COMMIT` file containing `bcf13faa`.
- `scripts/reference.sh` clones `StationBreak/stationbreaktv` to `../stationbreaktv` and checks out
  `REFERENCE_COMMIT`. CI runs it before tests (read-only use).
- BrighterScript project (`bsconfig.json`), `bslint`, Rooibos.
- A headless runner for `src/source/core/` tests so CI needs no device. Evaluate `@rokucommunity/brs` and
  `brs-engine`; pick the one that runs Rooibos (or a thin test harness) reliably, and record why in the README.
- A sideload build (zip) target and a `make`/`npm` script for deploying to a dev-mode Roku on the local network
  (device address from an untracked env file, never committed).
- CI (GitHub Actions, private repo): build + lint + core tests on every push and PR.
- A test that loads one file from `../stationbreaktv/docs/rules-format/vectors/` proves the path works.

**Done when:** CI is green on a PR that contains one trivial passing test and the vector-path test.

No LICENSE file yet: the licence of the port is the owner's decision.
