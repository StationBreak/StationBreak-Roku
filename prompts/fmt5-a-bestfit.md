Port the best-fit selection of rules format 5 (the spread day end) to this Roku port (BrighterScript `.bs`), plus a headless
test. Two NEW files and one addition to `scripts/test-runner.js`. Do not edit any other file.

Source (read-only): `breaks.ts` (the Vega OS port, itself ported one to one from the reference's Breaks.kt) and its test
`bestFit.test.ts`. Port them one to one, keeping every comment.

## 1. NEW `src/source/core/Breaks.bs`
BrightScript has no closures, so the weight and group FUNCTIONS of the TypeScript become parallel ARRAYS the caller fills:
- `SchedMaxFitCandidates() as integer` returns 64.
- `SchedBestFit(weightsMs as object, budgetMs as double) as object`: `weightsMs[i]` is the weight in ms of candidate i (a double);
  returns the roArray of chosen positions (integers, ascending), exactly as `bestFit` returns them.
- `SchedBestGroupedFit(groupKeys as object, weightsMs as object, budgetMs as double) as object`: `groupKeys[i]` is the group of
  candidate i (a string); as `bestGroupedFit`.
- The private helpers with a `SchedBreaks` prefix (`SchedBreaksBudgetSeconds`, `SchedBreaksSeconds`, `SchedBreaksLastSet`,
  `SchedBreaksGroupedPool`).
- Errors: the TypeScript throws a RangeError for a weight under one second. BrightScript cannot throw portably: return
  `invalid` from both functions in that case, and say so in the comment (callers treat invalid as "refused").
- Arithmetic on doubles must give the same integers: seconds are `int()`-safe values here (at most 86,401), so use `Int(x)` for
  floor of a non-negative double and the TypeScript's own ceil logic (write ceil as `-Int(-x)` for doubles).
- Group order: a TypeScript `Map` keeps insertion order. An associative array does NOT keep order and its keys ignore case, so keep
  an roArray of the group keys in first-seen order and an associative array from key to index (group keys are canonical IDs,
  lower-case hex, so case folding cannot merge two of them; say so in a comment).
- Arrays sized budget + 1 (at most 86,401): build them with a loop of `push`, never `String()`.

## 2. NEW `tests/bestfit.test.brs`
Port `bestFit.test.ts` (read-only): each `test(...)` is a `sub` named for it, called from `main()`; same data and expectations, the
weights given as arrays of ms (the TS builds items with runtimes in minutes or seconds; compute the ms values). A RangeError
expectation becomes "the result is invalid". Copy the `check` helper and DONE line of `tests/day.test.brs`; print
`TESTS BestFitTest <n>` before DONE (count the subs run). Integer list equality with a small `sameInts(a, b)` helper.

## 3. `scripts/test-runner.js`
A section `section("4o2 best fit", ...)` just before the "4o key order vectors" section, copying the shape of the "4d name fold"
section: run brs over the staging `Breaks.brs` and `tests/bestfit.test.brs`; ok when DONE shows 0 failed, no "FAIL", and
`TESTS BestFitTest 12`. Add `"4o2 best fit": 2` to `sectionWeights`.

BrightScript rules: no `then` on `if` lines; never use box, pos, tab, run, eval, type, stop, next, step, exit, left, rem, string,
mod as variable names; identifiers are case-insensitive (never name a local like a function); `sub` for functions that return
nothing; `x = invalid` to test invalid; `\` is integer division of integers only (use Int() on doubles).
