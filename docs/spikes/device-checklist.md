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

## Kid hold and grown-up hold (#7, slice 1)

- [ ] **Kotlin whitespace on a device.** `KotlinText.bs` makes Kotlin's blank and trim from `Replace(Chr(code), " ")` for each of
      its 27 non-space whitespace code points, then measures the runs of spaces with `RatingSpaceRun`. On a device strings are UTF-8
      and `Chr()` of a code point above 127 must give that one character. Confirm `KotlinIsBlank(Chr(160) + Chr(8199) + Chr(8239))`
      is true, `KotlinTrim(Chr(160) + "NR" + Chr(8239))` is `NR`, and that U+200B and U+FEFF are not whitespace (the headless run
      checks the same in UTF-16: `tests/kidhold.test.brs`, the `port:` cases and Vega's no-break-space cases).
- [ ] **Speed of a held pool.** `KidHoldIsMadeForKids` scans the folded name lists (8 genres, 59 studios) for each of an item's
      own names and its series', with no hash (a name is never an associative-array key). `PoolEvaluateUnder` with `kidsOnly` and
      `grownUp` on a snapshot of tens of thousands of items: measure on the lowest-end device and compare with `open`.
- [ ] **A long rating costs once.** A rating is server text with no length cap. `RatingFactsOf` (`RatingFacts.bs`) works out
      everything the holds and the ceiling ask of it (absent, Kotlin-blank, ladder name and rank, the unrated spelling) ONCE, when
      `PoolItemOf` or `PoolSeriesOf` builds the entry, and an episode reads its series' facts; no hold or ceiling check touches the
      text. A text that starts and ends with a printable ASCII character skips the 27 `Replace()` passes; any other text pays them
      once per item or series. Confirm on the lowest-end device that building a snapshot whose series rating is 100,000 characters
      of U+00A0 takes about the same whatever the number of episodes, and that `tests/kidhold.test.brs`'s "the cost does not grow"
      figures hold (the headless run is only a sanity check).

## Lineup leaves, Recipe and Theme (#7, slice 2)

- [ ] **`instr()` is case-sensitive.** `MatcherIndexOf` (`Theme.bs`) takes a candidate from `instr()` and verifies it with `RulesStrEq`, so
      the answer is right either way, but a case-insensitive `instr()` would cost extra candidates. Confirm
      `Instr(1, "xABCx", "abc")` is 0 on a device. The headless run's `=` on two strings is case-sensitive (checked); confirm the same on a
      device, because `Rating.bs` and `RulesVocabulary.bs` assume it folds case and never rely on either.
- [ ] **A capital hex id finds a lower-case key.** `HouseholdNameOf` (`HouseholdSources.bs`) refuses an id that is not canonical before it
      looks it up, because an associative array folds case. `tests/lineupleaves.test.brs` ("an id that only differs in case") asserts the
      trap exists (`doesExist` finds `...0A` for `...0a`); confirm it does on a device, so the guard is still needed.
- [ ] **Speed of the curation tables.** `CurationAnimeStudios()` builds 29 matchers (a studio clean and fold each) on every call. Time one
      call and a loop of 5,000 `MatcherMatches` over the table on the lowest-end device before the curation (a later slice) calls it per item.
- [ ] **Clean of a long collection name.** `NameCleanStudio` gives "" over 1,024 characters, so `HouseholdIsOnly` calls such a name
      household-only (the reference's Kotlin has no cap). Confirm no real collection name is that long, or lift the cap for this caller.

## Starter catalog 3 (#7, slice 3)

- [ ] **Time to build the catalog.** `StarterCatalog()` (`StarterCatalog.bs`) builds the 95 recipes and 2 leftovers recipes of
      `CatalogData.bs` through the checked constructors (about 600 sources and 160 name matchers, each checked, cleaned and folded)
      on the first call and keeps the result in `m`. The headless interpreter takes about 13 s (`tests/catalog.test.brs` prints a
      `TIMING catalog build` line; the figure is a sanity check only, the interpreter is far slower than a device). Time the first
      call with `roTimespan` on the lowest-end device and record it in issue #7. It must run in a `Task` node, never on the render
      thread; a second call in the same thread must cost nothing (the test prints `cached 0 ms`).
- [ ] **The cache lives in the caller's `m`.** `StarterCatalog()` reads and writes `m.starterCatalogBuilt`. Confirm that in a `Task`
      node `m` is the task's own and the cache survives between calls of one task run, and that two tasks each build their own
      (no shared `m.global` copy of the catalog: a field of that size would be copied across threads).
- [ ] **Memory of the built catalog.** Note the free memory (`roAppMemoryMonitor` or `roDeviceInfo`) before and after the build on
      the lowest-end device. The catalog is roughly 95 recipes with about 160 matchers and 600 source objects.
- [ ] **The generated file loads.** `CatalogData.bs` is generated (`node scripts/gen-catalog.js`) as one function per band, the
      largest with about 30 recipes of nested array and associative-array literals. Confirm the channel side-loads and
      `CatalogDataRecipes()` returns 95 entries on the lowest-end device (no "function too large" or parser error).
- [ ] **The fingerprint over UTF-8 on a device.** The frozen fingerprints (`CatalogManifestV3`) hash the UTF-8 bytes of text that
      includes the kids' genre "Children" + U+2019 + "s" (three bytes for the apostrophe). The headless check passes, but its strings
      are UTF-16. On a device, run the manifest check of `tests/catalog.test.brs` (or only `fingerprintOf` over the catalog) and
      confirm every fingerprint matches, in particular a grown-up recipe such as `laugh-track`. Confirm `Utf8Bytes(Chr(8217)).count()`
      is 3. (The fingerprint code is test support, not part of the channel.)
