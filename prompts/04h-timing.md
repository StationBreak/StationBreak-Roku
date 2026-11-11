Implement the timing decoder of issue #4 in BrightScript (BrighterScript .bs, plain BrightScript syntax inside; follow CONVENTIONS.md). Write each file in full; do not explain first.

Create exactly one file: src/source/core/RulesTiming.bs. Port, one-to-one, `timingOf`, `broadcastDayOf` (decode.ts, read-only, given, section "TimingDecoder.kt"), and the pieces of types.ts (read-only, given) they call: the `BroadcastDay` and `Timing` shapes, `effectiveStart`, `checkBroadcastDay`, `checkTiming`. Read types.ts for their exact rules and messages; port them so that every message the TypeScript would throw is the failure reason here.

BrightScript has no exceptions: every function returns `{ ok: true, value: ... }` or `{ ok: false, reason: "..." }`, built with `RulesFieldOk` / `RulesFieldBad` from RulesFields.bs (read-only, given, which ports the helpers `required`, `string`, `int`, `ranged`, `boolean`, `extras`, `asObject`: call them, do not redefine them; remember every one returns a result object and a failure must be returned at once). RulesVocabulary.bs (read-only, given) has the vocabulary: `RulesConstants()` (keys such as maxBlockLength, maxGraceHours, maxMinRuntimeSeconds, hourlyGrid, minOffset, maxOffset, offsetStep), `RulesEpochHours()`, `RulesGridMinutes()`, `RulesTimingNames()`, `RulesBroadcastDayNames()`, `RulesIsStartTime(text)`, `RulesNameIn`. Values come from the strict JSON reader (StrictJson.bs, read-only, given); a member that is absent is `StrictJsonGet(obj, name) = invalid`; a JSON null is `{ kind: "null" }` (NOT absent: it must fail the field's type check as the TypeScript's `obj.get` would, since null is a present value).

Public functions (exact names):
- `function RulesTimingOf(element as dynamic) as object` : the decoded timing as a result. The value is an associative array with the keys `blockLength`, `alignToGrid`, `epochHours`, `graceHours`, `gridMinutes`, `minRuntimeSeconds` (each an integer/boolean, or `invalid` when the file did not have it), `broadcastDay` (an associative array `{ utcOffsetMinutes: integer, start: string or invalid, extras: roArray }`) and `extras` (the roArray of `{ name, value }` pairs from RulesExtras). Keep the TypeScript's order of checks, so the FIRST problem a file has is the one reported, exactly as in the TypeScript.
- `function RulesEffectiveStart(day as object) as string` : as `effectiveStart`.
- `function RulesEffectiveBlockLength(timing as object) as integer` : as `effectiveBlockLength` (and any other `effective...` helper for timing that types.ts defines next to it: port those too, same naming `RulesEffective...`).

Rules that matter:
- Never compare text with `=` where case matters and never use an associative array to match a member name: use the helpers named above (they compare by code).
- Set membership of a number: write a small `RulesNumberIn(value as integer, list as object) as boolean` loop.
- `offset % 15` is `offset mod 15` in BrightScript; check the sign handling against the TypeScript for negative offsets (TypeScript `%` keeps the sign of the dividend, and `!== 0` is all that is tested, so `mod` behaves the same).
- `rem` and `pos` are reserved words; do not use them as names. There is no XOR operator and no `ubound` (use `.count()`). `then` after `if` is a lint error in this repo (write `if x` on its own line). Use `sub` for procedures with no return value.
- An absent value is `invalid`; assigning `invalid` into an associative-array literal key is fine.

Do not touch any other file. Tests are wired by the caller.
