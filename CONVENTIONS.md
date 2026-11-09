# Conventions (read before every change)

This repo is a port of StationBreak, a "live TV channels from your Jellyfin library" app, from its
Android/Fire TV reference implementation. The reference is the public repo `StationBreak/stationbreaktv`, checked
out read-only next to this one at `../stationbreaktv`, pinned to the commit in `REFERENCE_COMMIT`. Never edit it.

## The one rule that matters most

The same account, the same library selection and the same recorded inputs must give **the same lineup on every
device** (reference `docs/adr/0002-determinism-scope.md`). A viewer with a Fire TV and this device must see the
same show on channel 5 at 8 pm. So:

- `../stationbreaktv/docs/rules-format.md` is the spec for rules files, the pool, ordering, epochs and building the
  schedule. When the spec and the Kotlin disagree, stop and say so in your reply; do not pick one.
- `../stationbreaktv/docs/rules-format/vectors/*.json` are golden vectors. Every value in them must be reproduced
  exactly. A vector test is never skipped, loosened, rounded, or "fixed" by editing the vector file.
- Never use the platform's random-number generator, default hash, locale-aware string functions, or floating
  point where the spec uses whole numbers. Time is milliseconds since the Unix epoch as a 64-bit whole number.
- Logic with no doc vector (the starter catalog, the planner, curation, the kid and grown-up holds, leftovers)
  is ported from the Kotlin in `../stationbreaktv/core/engine/src/commonMain` and proven by porting the matching
  tests from `core/engine/src/commonTest` with the same inputs and expected values.

## How to work

- Test first. Write or port the failing test, run it, then write the code. Run the full test command before you
  say you are done.
- Small steps: one function or one vector file at a time. Do not write code for a later milestone.
- Port behaviour, not structure. Match the reference's names for domain concepts (pool, epoch, seed_n, run, block,
  recipe, hold, leftovers) so the two codebases can be compared, but write idiomatic code for this platform.
- No dependency without a reason written in the commit message. No network access in tests.
- Commit messages: Conventional Commits (`feat(scheduler): ...`), with the reference file or doc section ported
  named in the body, and `Refs #<issue>`.

## Privacy (hard rules)

- No server addresses, tokens, user names, passwords, device IPs, library names, media titles, file names or
  item IDs from a real server in code, tests, fixtures, commits, issues or logs. Test data is synthetic only
  (the reference's `SyntheticLibrary` and the doc vectors are fine).
- Never log a playback URL: Jellyfin playlists can carry `api_key=` (reference ADR-0016).
- Tokens live only in the platform's secure storage.

## Jellyfin

Jellyfin 12 only (reference ADR-0006). The app signs in as a normal, non-admin user with username/password or
Quick Connect (ADR-0001). It reads what that user can see; it never asks for admin rights.

## Roku specifics

- Language: BrightScript with SceneGraph, written as BrighterScript (`.bs`) and built with the BrighterScript
  compiler. Lint with `bslint`.
- Layout: `src/source/core/` holds the platform-free logic (primitives, rules, pool, scheduler, engine). It never
  touches SceneGraph nodes, `roUrlTransfer`, the registry or the clock directly, so it can run headless.
  `src/components/` holds SceneGraph UI; `src/source/jellyfin/` the server client; heavy work runs in `Task` nodes,
  never on the render thread.
- Tests: Rooibos. Core tests must also run headless in CI (no device) through the runner chosen in the scaffold
  issue; device-only tests are tagged and listed separately.
- 64-bit arithmetic: use the representation the spike issue chose (LongInteger, or two 32-bit halves). Every
  64-bit helper is tested against the `hi`/`lo` fields of the vector files. Watch for: Integer (32-bit) promotion,
  signed comparison where the spec says unsigned, arithmetic vs logical right shift, and `Str()`/`ToStr()` of
  values above 2^63.
- Older and low-end Roku devices are the floor: keep allocations down in loops, avoid building large
  associative arrays per item when an array will do, and measure on a device before optimising.
