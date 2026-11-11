Implement a byte-based strict JSON reader for issue #4 in BrightScript (BrighterScript .bs, plain BrightScript syntax inside; follow CONVENTIONS.md). Write each file in full; do not explain first.

Create exactly one file: src/source/core/StrictJsonBytes.bs. It is a replacement for the character-based reader in StrictJson.bs (read-only, given), which is O(n^2) on a Roku because `mid(text, i, 1)` is O(i). Keep the same result shape ({ ok, value } / { ok: false, reason }), the same reason texts, the same limits (call StrictJsonMaxBytes(), StrictJsonMaxDepth(), StrictJsonMaxValues(), StrictJsonMaxNameChars(), StrictJsonMaxStringPieces(), StrictJsonFail, StrictJsonOk from StrictJson.bs; do not redefine them), and the same value representation for objects, arrays, numbers, strings, booleans and null as StrictJson.bs produces (read how it stores object members and numbers and do exactly the same, so callers and existing helpers such as StrictJsonGet and StrictJsonIsWholeNumber keep working).

Public function: `function StrictJsonParseBytes(bytes as object) as object` where `bytes` is an roByteArray holding the file.

Device facts that drive the design (measured on a real Roku):
- Index the roByteArray directly (`bytes[i]`, 0-based, O(1)). Never use `mid` on the whole text.
- `ToAsciiString()` on a byte array decodes valid UTF-8 correctly, but is lossy on invalid input (a truncated sequence becomes `?`, a lone continuation byte is dropped, an encoded surrogate is accepted, a NUL truncates). So the reader validates UTF-8 itself and refuses NUL (a 0x00 byte is a failure; JSON forbids raw control characters in strings anyway) BEFORE decoding anything.
- To get a string token: copy the byte range into a new roByteArray (or use a slice) and call `ToAsciiString()` once per plain run, never once per character. Escapes (`\n`, `\uXXXX`, surrogate pairs) are decoded by the reader and appended as `Chr(codePoint)`; a `\u` pair that forms a code point above U+FFFF must become one `Chr` of the whole code point.

Checks, in this order of precedence:
1. More than StrictJsonMaxBytes() bytes: fail "The file is over 256 KiB".
2. Starts with EF BB BF: fail "The file starts with a byte-order mark".
3. Not well-formed UTF-8 (no overlong form, no surrogate ED A0..BF, nothing above U+10FFFF, nothing cut short; same table as isValidUtf8 in strictJson.ts, given): fail "The file is not valid UTF-8". Do this as one pass over the bytes before parsing.
4. Then parse exactly like StrictJson.bs: whitespace is space, tab, LF, CR only; duplicate member names fail; numbers keep their exact spelling; unpaired surrogates and Unicode noncharacters (U+FDD0..U+FDEF, U+xxFFFE, U+xxFFFF) in strings or names fail; depth and value limits as in StrictJson.bs.

BrightScript rules that matter here:
- `rem` and `pos` are reserved words; do not use them as names. There is no XOR operator and no `ubound` (use `.count()`). `then` after `if` is a lint error in this repo (write `if x` on its own line). Use `sub` for procedures with no return value.
- String `=` and associative-array keys are case-insensitive: when comparing or keying by text, follow what StrictJson.bs does (it hex-encodes names), do not invent a different scheme.
- Integers are 32-bit; byte values and indexes fit.

Do not touch any other file. Tests are wired by the caller.
