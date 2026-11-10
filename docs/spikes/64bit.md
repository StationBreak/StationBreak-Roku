# Spike: 64-bit maths on Roku (issue #2)

**Status: decided for now, not yet measured on a device.** No Roku device was available when this was written, so the
device columns are blank and the decision below rests on what can be known without one.

## Decision

A 64-bit value is an `roArray` of **eight Integers, one byte each, least significant first** (`src/source/core/U64.bs`).
`LongInteger` is not used.

Why: the issue asks for a device experiment to decide between `LongInteger` and 32-bit halves. BrightScript has no
unsigned 64-bit type, `LongInteger` is signed, and the overflow, shift and comparison behaviour it would need is not
documented well enough to rely on, and cannot be confirmed without a device. Byte limbs use only arithmetic whose result
is well defined: every intermediate stays under 2^17 (a product of two bytes is at most 65025), far inside a 32-bit
Integer, and there is no use of `LongInteger`, of float rounding, or of a bit operator on a negative number. If a device
later shows that `LongInteger` passes every vector, it can be swapped in behind the same `U64*` functions.

## Correctness

`npm test` runs, headlessly in `@rokucommunity/brs`:
- every case in `splitmix64.json` (14), its 6-step chain, and every case in `fnv1a64.json` (11), through
  `Splitmix64` and `Fnv1a64`;
- hand-written edge cases for add, xor, shift right (across byte boundaries), wrapping multiply, unsigned compare;
- the specialised FNV prime multiply against the general multiply.

The vector data is generated from the reference files into `out/` at test time (`scripts/gen-vectors.js`) and never
committed. The test also checks that every vector in the generated file was actually run.

## Timing

| Measurement | Headless `brs` on a desktop | Roku device |
|---|---|---|
| `splitmix64`, per call | ~3.5 ms | _not measured_ |
| `fnv1a64` of 32 bytes, per call | ~6.6 ms (21 ms before the specialised multiply) | _not measured_ |
| 100,000 `splitmix64` calls | not run (about 6 minutes) | _not measured_ |
| Sort 10,000 items by a 64-bit key | not run | _not measured_ |

The desktop column is a tree-walking interpreter written in JavaScript. It says how many operations the code does, not
how fast a Roku runs them, so it must not be read as a device estimate.

**Flag for the owner (issue #2 asks for this if step 4 is slow):** hashing 10,000 items is about 10,000 `fnv1a64`
calls at roughly 250 BrightScript operations per input byte. If a low-end device runs a few million simple operations a
second, that is several seconds, which is over the issue's 5 s line. This needs the device number before anything else
is decided. Options if it is slow (the owner's choice, not mine): fewer days built ahead, building in a Task node over
time, or a companion server.

## Open questions that need a device

- **Characters beyond U+FFFF.** `Utf8Bytes` (genre names in automatic seeds) combines a UTF-16 surrogate pair if the
  runtime shows one and otherwise encodes whatever code point `Asc` returns. The headless runner is UTF-16 and its
  `Chr()` truncates to 16 bits, so the one vector with an emoji is built from a surrogate pair there. Whether a real Roku
  gives whole code points, surrogate pairs, or something else for a character like U+1F3AC from a JSON string is not
  known; a genre name with an emoji must be checked on a device before the automatic seeds can be trusted.
- **The speed of the epoch and seed functions** is measured by nothing yet; the table above has the same caveat.
- **Reading a rules file on a device (`StrictJson.bs`).** Three things the headless runner cannot show: (1) whether
  `Chr` and `Asc` round-trip a code point above U+FFFF and whether `len` counts it as one character (the interpreter
  truncates `Chr` to 16 bits, so a raw emoji and its escaped spelling are treated as different names there; the
  device-only checks are `Asc(Chr(&h1F600)) = &h1F600` and `len(Chr(&h1F600)) = 1`); (2) how long `mid(text, i, 1)` takes
  across a 256 KiB file of non-ASCII text, since a UTF-8 string may make that O(n) per call, in which case the reader
  should parse an `roByteArray` instead; (3) the memory a worst-case file uses. Nothing reads a rules file yet; these
  must be settled, and the byte-size and UTF-8 checks written, before a reader is wired up.
