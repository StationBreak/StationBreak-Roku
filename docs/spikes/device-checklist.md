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

## Scheduler play orders (#6, part 1)

- [ ] **Speed of an order on a big pool.** `SchedShuffle`, `SchedChronological`, `SchedOrderingGroups` + `SchedRotationTurns`,
      `SchedCappedShuffle` and `SchedCuratedRuns` on a synthetic pool of 10,000 items (a few hundred series): time each on the
      lowest-end device. The hash keys (`SchedShuffleKey`, one `Fnv1a64` + `Splitmix64` per item or group) are the dominant cost;
      the sorts are a written merge sort (O(n log n)). Record the figures in issue #6.
- [ ] **Short-circuit.** The code never relies on `and`/`or` short-circuiting (an index is read only after its bound is known).
      Nothing to confirm; listed so a later edit keeps to it.
- [ ] **Doubles in the walk.** The curated clock, `last` and pass values are Doubles (exact to 2^53) and `NEVER` is `-2^63`;
      the capped shuffle's counts key is `(size - count) * 2^32 + group` as a Double. Confirm on a device that
      `Int(key / 4294967296#)` and `CInt(key)` give the same numbers as the interpreter (the vectors cover this headlessly).

## Scheduler whole days (#6, part 2)

- [ ] **Time to build one whole day of a 10,000-item synthetic pool.** The issue's "Done when" asks for this on a real device.
      `tests/daytiming.test.brs` builds the pool (300 series of 30 episodes and 1,000 films, synthetic) and times
      `SchedBuildDay` with `roTimespan`, one mode a run, for `shuffle`, `shuffle` with caps, `chronological`, `randomInOrder`,
      `rotation`, `inOrder` and `curated` (a `TIMING` line each). The headless interpreter's figures (in the PR) are only a sanity
      check; measure on the lowest-end device (CONVENTIONS.md, Roku specifics) and record the seven figures in issue #6. The cost
      is the cycle of the whole pool (one `Fnv1a64` + `Splitmix64` per item or group, the merge sort, the capped walk's heaps);
      the layout of the day itself touches only the blocks of one epoch.
- [ ] **Floor division of times.** `SchedFloorDiv` rounds with the 2^52 trick instead of `Int()` (which is 32-bit on a device), and
      corrects the estimate with an exact multiply. Confirm on a device that `SchedFloorMod(-1000000000000001#, 1800000#)` is 799999 and
      that the start of the day at `n = -1, 0, 20760` is where the interpreter puts it (the vectors cover this headlessly).
- [ ] **`roTimespan` and string building.** The day's `SchedWholeText` builds the epoch number text for the seed; confirm it
      gives `-1`, `0` and `20760` on a device (`Str()` writes a leading space, `toStr()` of a large Double may use an exponent).
