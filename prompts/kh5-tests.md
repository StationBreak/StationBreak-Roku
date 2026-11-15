Port the reference's kid-hold-5 test changes to this Roku port's headless BrightScript tests. The source change is made:
`KidHoldVersionName()` is "kid-hold-5", `GrownUpHoldVersionName()` is "grown-up-hold-4", `KidHoldDecisiveFacts(own, seriesFacts)` picks
the series' rating facts unless the series has no rating (or only U+0020 spaces), and rating facts carry `spaces`. Do not edit `src/`.

## 1. `tests/kidhold.test.brs`
`kh5-tests.diff` (read-only) is the reference's change to KidHoldTest.kt, PoolEvaluatorTest.kt and PoolEvaluatorGrownUpHoldTest.kt (and
KidHold4Test.kt, LineupPlannerMigrationTest.kt, which have no twin here: skip those two). Every Kotlin test has a `sub` of the same
name in tests/kidhold.test.brs, called from `main()` after `begin(group, name)`. Make the same change there: renamed tests renamed (sub
and begin line), changed expectations changed, added tests added as new subs with begin lines (same names, same data), every
"kid-hold-4" / "grown-up-hold-3" in an expectation becomes "kid-hold-5" / "grown-up-hold-4". Then update the per-group test counts
in `scripts/test-runner.js`'s "4n2 kid hold and grown-up hold" section (`expected` object) to the new numbers, and its version
checks (`hold.facts.kidVersion !== "kid-hold-4"` and `grownVersion !== "grown-up-hold-3"`) to the new names.

The port's own animated-family no-break-space tests (group AnimatedFamilySignalTest, and "port:" cases) say a rating of only no-break
spaces passes as no rating. Under kid-hold-5 a rating is absent only when it has none or is only U+0020 spaces: a no-break space,
tab or ideographic space makes it present, off the ladder, so it fails the signal. Change those expectations and their comments. The
port case "a megabyte of no-break spaces is still Kotlin-blank" keeps checking the facts' `blank` (unchanged) but the signal now
fails for it.

## 2. kid-hold-5.json vectors
In `scripts/gen-vectors.js` `generateKidHold()`, after the kid-hold-4 block, load `kid-hold-5.json` and write
`RefKidHold5Cases()` the same way (look at the file's case shape in `KidHold5VectorCheck.kt`, read-only, and write every field the
check needs through `bs()` / `nullable()`; throw on an unexpected shape). Add a sub `kidHold5Vectors()` to tests/kidhold.test.brs
that checks every case as `KidHold5VectorCheck.kt` does (build items with the file's existing `film` / `episodeOf` / `show`
helpers), called from main() as `begin(vectors5, "kid-hold-5.json")` in a new group "KidHold5Vectors" printed with the other
TESTS lines; add `KidHold5Vectors: 1` to the runner's expected counts.

BrightScript rules: no `then` on `if` lines; never use box, pos, tab, run, eval, type, stop, next, step, exit, left, rem, string, mod
as variable names; identifiers are case-insensitive (never name a local like a function); `sub` for functions that return nothing;
`x = invalid` to test invalid. Synthetic data only.
