Implement the rules vocabulary of issue #4 in BrightScript (BrighterScript .bs, plain BrightScript syntax inside; follow CONVENTIONS.md). Write each file in full; do not explain first.

Create exactly one file: src/source/core/RulesVocabulary.bs. Port the TypeScript in vocabulary.ts (read-only, given) one-to-one, EXCEPT: there are no exceptions in BrightScript, so every `ensure`/`require`-style function returns a problem text instead of throwing: `""` when fine, otherwise the exact message the TypeScript would throw. Rating tiers are already in Rating.bs: do not port RATING_TIERS/RATINGS here. Do not touch Rating.bs.

Public functions (exact names):
- `function RulesLimits() as object` : an associative array with the RULES_LIMITS values under these keys: supportedFormatVersion, maxBytes, tooBig, maxDepth, maxListEntries, maxNameCodePoints, maxTextCodePoints.
- `function RulesConstants() as object` : an associative array with the numeric RULES_VOCABULARY values under camel-case keys: version2, version3, maxBlockLength, minCap, maxCap, maxRuntimeMinutes, maxRepeatGapMinutes, minPairUpMinutes, maxPairUpMinutes, defaultRepeatGapMinutes, defaultPairUpMinutes, capsEpochHours, maxGraceHours, maxMinRuntimeSeconds, hourlyGrid, maxEvery, minYear, maxYear, minOffset, maxOffset, offsetStep.
- `function RulesEpochHours() as object` and `function RulesGridMinutes() as object` : roArrays of integers.
- `function RulesNameIn(name as string, names as object) as boolean` : true when `name` equals one entry of the roArray `names`, comparing code points one by one with asc (BrightScript string `=` and associative-array keys ignore case, so NEVER use `=` or an associative array to match names, and never use `ucase`/`lcase`).
- Name lists as roArrays of strings, each returned by a function: `RulesTopLevelNames(version as integer)`, `RulesOrderingNames(version as integer)`, `RulesFilterNames(version as integer)`, `RulesFilterRuntimeNames(version as integer)` (version rules exactly as topLevel/ordering/filters/filterRuntime), and `RulesCapsNames()`, `RulesFilterYearsNames()`, `RulesTimingNames()`, `RulesBroadcastDayNames()`, `RulesFillerNames()`.
- `function RulesOrderingModeFromWireName(name as string) as dynamic` : the mode name (same spelling) when `name` is exactly one of the six ordering modes, else `invalid` (case-exact).
- `function RulesCodePoints(text as string) as integer` : the number of code points. On a Roku a string already holds whole code points, so this is `len(text)`.
- `function RulesHasUnpairedSurrogate(text as string) as boolean` : true when any character has an Asc code from 55296 to 57343 (a Roku string holds whole code points, so a surrogate can never be half of a pair).
- `function RulesIsStartTime(text as string) as boolean` : the regex `^([01][0-9]|2[0-3]):(00|30)$`, written out by hand with asc codes (no regex exists): exactly 5 characters, nothing before or after.
- `function RulesCheckText(text as string, max as integer, what as string) as string` : the problem text of requireText (length 1 to max code points, then the unpaired-surrogate check), `""` when fine.
- `function RulesFreeExtrasProblem(extraKeys as object, known as object) as string` : `extraKeys` is an roArray of strings, `known` an roArray of names; returns the problem text of requireFreeExtras for the first extra key that is in `known` (case-exact), else `""`.

BrightScript rules that matter here:
- `rem` and `pos` are reserved words; do not use them as names. There is no XOR operator and no `ubound` (use `.count()`). `then` after `if` is a lint error in this repo (write `if x` on its own line). Use `sub` for procedures with no return value.
- `mid(s, i, 1)` is 1-based and O(i); the strings here are short.
- Integers are 32-bit.

Do not touch any other file. Tests are wired by the caller.
