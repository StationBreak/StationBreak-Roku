# Device-only checks

Things the headless runner (the `brs` interpreter) cannot settle and a Roku must. Tick each after a device run and note the
firmware.

## Channel pool (#5)

- [ ] **Emoji in a rules-file name.** `pool.json`, case "string matching: a tag with an emoji (a surrogate pair in the file)
      matches by its code points". The strict JSON reader decodes a surrogate-pair escape with one `Chr(codePoint)`; the
      interpreter's `Chr()` keeps 16 bits, so the headless run uses an override (`tests/poolInterpreterOverrides.js`, the pool is
      empty there). On a device the pool must be the reference's, items `...101` and `...102`: run the case with the override
      removed.
- [ ] **`CDbl()` precision.** The interpreter's `CDbl()` returns a single-precision Float, so `RuleSnapshot.bs` uses `0# + value`.
      Confirm on a device that a creation time near 1.7e12 survives `PoolItemOf` unchanged (`EpochPool` boundary checks, item 13).
- [ ] **Speed.** `RatingSpaceRun` (binary search over `left`/`right`) and `PoolEvaluate` on a snapshot of tens of thousands of
      items; measure on the lowest-end device (CONVENTIONS.md, Roku specifics).
