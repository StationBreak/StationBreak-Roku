Implement the rating ladder for issue #4 in BrightScript (BrighterScript .bs, plain BrightScript syntax inside; follow CONVENTIONS.md). Write each file in full; do not explain first.

Create exactly one file: src/source/core/Rating.bs. Port the TypeScript in rating.ts (read-only, given) one-to-one. Use these exact public functions:

- `function RatingNormalise(input as string) as dynamic` : the ladder spelling (e.g. "TV-PG") or `invalid` when the input has no rank.
- `function RatingRank(input as dynamic) as integer` : rank 0 to 7, or -1 when the input is `invalid`, not a string, or has no rank.
- `function RatingMovieEligible(rating as dynamic, maxRating as dynamic) as boolean` : as `isMovieEligible` (`invalid` means null).
- `function RatingEpisodeEligible(own as dynamic, seriesState as string, seriesRating as dynamic, maxRating as dynamic) as boolean` : as `isEpisodeEligible`; seriesState is "known", "unknown" or "none".

BrightScript rules that matter here:
- `rem` and `pos` are reserved words; do not use them as names. There is no XOR operator. `then` after `if` is a lint error in this repo (write `if x` on its own line). Use `sub` for procedures with no return value.
- Strings: `mid(s, i, 1)` is 1-based and O(i); inputs here are short. `asc(c)` gives a code point; `chr(n)` makes a character. Upper-case ASCII a-z only, character by character with asc/chr (do NOT use ucase(), it folds other letters).
- Trim only the space character (U+0020) from both ends; no other whitespace is trimmed.
- String `=` in BrightScript is case-insensitive, and associative-array keys ignore case. After upper-casing, compare strings with a helper that compares asc codes, so that nothing matches by case folding.
- Fail closed: anything unrecognised has no rank and is blocked under any ceiling.

Do not touch any other file. Tests are wired by the caller.
