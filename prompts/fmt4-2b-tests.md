Port three reference test files to this Roku port's headless BrightScript tests. Two NEW test files, plus additions to
`scripts/gen-vectors.js` and `scripts/test-runner.js`. Do not edit any file under `src/`.

## Already in src/ (use exactly these names)
- `RulesReadText(text as string) as object`: `{ kind: "ok", rules }`, `{ kind: "updateRequired", version }` or `{ kind: "invalid", reason }`.
- `RulesWrite(rules as object) as object`: `{ ok: true, value: text }` (one stable form, ends in a newline) or `{ ok: false, reason }`.
- `StudioFold2Gate()` returns `{ formatVersion: 4, writesFormat4: true }`.
- `RulesUsesStudios(rules)`, `RulesMatchesStudiosByFold2(rules)`, `RulesWriteVersion(rules, previousVersion, gatePassed)` (previousVersion
  is an integer or invalid), `RulesNormalised(rules, gatePassed)`, `RulesUpgradedToStudioFold2(rules, gatePassed)`, `RulesRequiredVersion(rules)`.
- `RulesLimits().supportedFormatVersion` is 4.
- The pool: `PoolEvaluate(rules, snapshot)` returns `{ ok, value: pool }`, `pool.items` is the list of items in the pool (each has `.id`).
  `TestSnapshotOf(items, series, collections)` in `tests/pool.helpers.brs` builds a snapshot from raw item/series/collection arrays
  (look at tests/pool.test.brs for how raw items look and how `readRules` / `sortedIds` / `sameList` are written; copy those helpers).
- The matcher keeps no per-source counts (the reference's tally / matchedBySource is not ported).

## 1. NEW `tests/studiofold2format.test.brs`
Port `StudioFold2FormatTest.kt` (11 tests) and `UpgradeV4VectorsTest.kt` (3 tests), given read-only. Same test names, same data.
Style: copy the `check`, `begin(group, name)` and `TESTS <group> <n>` pattern of `tests/kidhold.test.brs` (given read-only): each
Kotlin test is a `sub` with the Kotlin name, called from `main()` after `begin(group, name)`; groups "StudioFold2FormatTest" and
"UpgradeV4VectorsTest"; print `TESTS` lines and `DONE <n> checks, <m> failed` at the end.
- Rules text in the tests: JSON with a backtick for each double quote, turned into JSON by a `jq(text)` helper as in
  tests/rulesreader.test.brs.
- `RulesWriter.write(x)` compared as JSON in Kotlin: compare the WRITTEN TEXT instead, case-exactly (a `same(a, b)` helper comparing
  `asc` per character: BrightScript `=` ignores case). To compare written output with an expected JSON object from a vector, read the
  expected text with RulesReadText and write it with RulesWrite, then compare the two written texts.
- UpgradeV4VectorsTest reads its cases from a generated `RefUpgradeV4Cases()` (section 3). "read" means `RulesUpgradedToStudioFold2(rules,
  gate)`, "save" means `RulesNormalised(rules, gate)`; check once against beforeGate (gate false) / afterGate (gate true), and that doing it
  twice gives the same text. `theAppDefaultIsAfterTheGate`: for read cases, `RulesUpgradedToStudioFold2(rules, StudioFold2Gate().writesFormat4)`
  written equals afterGate.

## 2. NEW `tests/studiofold2matching.test.brs`
Port `StudioFold2MatchingTest.kt` (6 tests), given read-only, in the same style, group "StudioFold2MatchingTest". Build snapshots with
`TestSnapshotOf` from raw items (see tests/pool.test.brs / tests/kidhold.test.brs `rawFilm`, `rawEpisode`, `rawSeries`), rules with
`RulesReadText`, pools with `PoolEvaluate`, and compare sorted IDs. `aStudioIsTalliedOncePerItemUnderFold2` checks per-source counts,
which this port does not keep: keep the test name, check only the pool it builds, and say so in a comment.

## 3. `scripts/gen-vectors.js`: `generateUpgradeV4()`, exported
Loads `upgrade-v4.json` with `load()`. Writes BrightScript `function RefUpgradeV4Cases() as object` returning an array of
`{ name, operation, input, beforeGate, afterGate }` where name and operation go through `bs()` and the three JSON objects are written as
JSON text with the existing `asciiJson()` and `lit()` (look at `rulesText` and `lit` for how JSON text is written into the generated file).
Throw if `operation` is not "read" or "save" or there are fewer than 10 cases. Return `{ text, count }`.

## 4. `scripts/test-runner.js`: two sections after the "4m pool vectors" section, copying its shape and its compiled file list
(the pool section loads every core file the pool needs, plus tests/pool.helpers.brs):
- `section("4m2 studio fold 2 format", ...)`: writes `out/tests/upgradev4.generated.brs` from generateUpgradeV4(), runs brs over the
  pool section's files, the generated file and tests/studiofold2format.test.brs; ok when DONE shows 0 failed, no "FAIL", and the TESTS
  lines say StudioFold2FormatTest 11 and UpgradeV4VectorsTest 3.
- `section("4m3 studio fold 2 matching", ...)`: the same files plus tests/pool.helpers.brs and tests/studiofold2matching.test.brs; ok
  when 0 failed and StudioFold2MatchingTest 6.
Add both names to the `sectionWeights` object with weight 4.

BrightScript rules: no `then` on `if` lines; never use box, pos, tab, run, eval, type, stop, next, step, exit, left, rem, string, mod as
variable names; identifiers are case-insensitive (never name a local like a function, e.g. not `rules` if a function Rules exists is
fine, but not `jq` as a variable); `sub` for functions that return nothing; `x = invalid` to test invalid. Synthetic data only.
