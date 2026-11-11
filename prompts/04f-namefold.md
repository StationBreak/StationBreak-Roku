Implement the name fold and studio-name cleaning of issue #4 in BrightScript (BrighterScript .bs, plain BrightScript syntax inside; follow CONVENTIONS.md). Write each file in full; do not explain first.

Create exactly one file: src/source/core/NameFold.bs. Port the TypeScript in nameFold.ts (read-only, given) one-to-one: `foldNameAscii`, `foldNames`, `cleanStudioName`, `foldStudioNames`, and their tables. Do NOT port the `NameFolds` class.

Public functions (exact names):
- `function NameFoldAscii(text as string) as string` : folds the ASCII capitals A to Z (65 to 90) to a to z (add 32), and changes nothing else. NEVER use `lcase` or `ucase`.
- `function NameFoldNames(names as object) as object` : a new roArray of strings: each name through NameFoldAscii, in order.
- `function NameCleanStudio(text as string) as string` : as cleanStudioName. On a Roku a string holds WHOLE code points: `asc(mid(s, i, 1))` is the code point (up to 1114111), there are no surrogate pairs. So: a character whose code is in 55296 to 57343 (a lone surrogate half) is dropped; tab (9), CR (13), LF (10), U+2028 (8232), U+2029 (8233) become one space; a code in the STRIPPED table is dropped; everything else is kept; then the ends lose every code in the TRIMMED table. The tables are exactly STRIPPED_CODE_POINTS and TRIMMED_CODE_POINTS of the TypeScript (inclusive ranges, written as arrays of [low, high] integers; all values fit in a 32-bit integer). The ASCII printable range 32 to 126 is never stripped: test it first so most characters skip the tables.
- `function NameFoldStudioNames(names as object) as object` : each name cleaned then folded, in order; a name that is empty after cleaning is dropped.

Performance: build the output with ONE join at the end, not by repeated `+` on a growing string (use an roArray of single-character strings or runs and join them; there is a helper `StrictJsonJoin(parts as object) as string` in StrictJson.bs you may call: it joins an roArray of strings in O(n log n)). `mid(s, i, 1)` is O(i): inputs are short names (under 300 characters), so that is fine, but never call it on a whole file.

BrightScript rules that matter here:
- `rem` and `pos` are reserved words; do not use them as names. There is no XOR operator and no `ubound` (use `.count()`). `then` after `if` is a lint error in this repo (write `if x` on its own line). Use `sub` for procedures with no return value.
- String `=` and associative-array keys ignore case: never compare text with `=` where case matters; compare asc codes.
- Integers are 32-bit; Chr(n) accepts a code point up to 1114111.

Do not touch any other file. Tests are wired by the caller.
