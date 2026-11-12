# Spike: 64-bit maths on Roku (issue #2)

**Status: byte limbs kept; measured on a device (Roku Streaming Stick 3840R, OS 15.3.4 build 116).** The device results
are below. The speed budget for hashing is over the issue's line; the owner has accepted it (see Decision on speed).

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

| Measurement | Headless `brs` on a desktop | Roku Streaming Stick (3840R, OS 15.3.4) |
|---|---|---|
| `splitmix64`, per call | ~3.5 ms | 0.48 ms |
| `fnv1a64` of 32 bytes, per call | ~6.6 ms (21 ms before the specialised multiply) | 0.92 ms |
| 100,000 `splitmix64` calls | not run (about 6 minutes) | 47.7 s |
| Sort 10,000 items by a 64-bit key | not run | 1.07 s via hex keys and `SortBy` (0.84 s to make the hex, 0.23 s to sort); 1.29 s via a merge sort on `U64Compare`; order verified for both |
| Making 10,000 keys with `splitmix64` | not run | 4.8 s |

Device correctness: `splitmix64(0)`, `fnv1a64("")` and `fnv1a64("a")` match the vectors. The 100,000-step chain from 0
ends at `b598ecdec6834a59`, which matches a BigInt computation of the same chain.

The desktop column is a tree-walking interpreter written in JavaScript. It says how many operations the code does, not
how fast a Roku runs them, so it must not be read as a device estimate. The device column is one low-end stick; other
models will differ.

**Flag for the owner (issue #2 asks for this if step 4 is slow):** **confirmed on a device.** Hashing 10,000 items of about 32 bytes is about 9.2 s at 0.92 ms per call, over the issue's 5 s
line. It is about 10,000 `fnv1a64`
calls at roughly 250 BrightScript operations per input byte. If a low-end device runs a few million simple operations a
second, that is several seconds, which is over the issue's 5 s line. This needs the device number before anything else
is decided. Options if it is slow (the owner's choice, not mine): fewer days built ahead, building in a Task node over
time, or a companion server.

## Decision on speed

The owner accepts the measured hashing time (about 9 s for 10,000 items on a low-end stick) and chooses the first option
above: if it proves too slow in use, build fewer days ahead. A Task node and a companion server are not needed now.

## Device results for the open questions

- **Characters beyond U+FFFF: resolved.** The device holds whole code points. `Asc(Chr(&h1F600))` is 128512 and
  `len(Chr(&h1F600))` is 1. A JSON-escaped surrogate pair for U+1F3AC through `ParseJson` gives `len` 1 and `Asc` 127916.
  `Utf8Bytes` gives `f0 9f 8e ac` for it, the same as `Chr(&h1F3AC)`. So the device path of `Utf8Bytes` encodes a code
  point and never sees a surrogate pair.
- **`mid(text, i, 1)` is O(i), for ASCII too.** On a 131072-character string of U+00E9 (256 KiB as UTF-8), 1000 calls take
  3 ms at position 1, 719 ms at 65536 and 1522 ms at 131000; a full scan takes 93.6 s. An ASCII string of the same length
  is also O(i) (930 ms per 1000 calls at 131000). **A rules file must be read from an `roByteArray` (or in chunks), never
  with `mid` per character.** This settles how `StrictJson.bs` is built.
- **Decoding UTF-8 bytes (`roByteArray.ToAsciiString`) is correct for valid input.** Bytes `63 61 66 c3 a9 20 f0 9f 8e ac`
  give `len` 6 and `Asc` 99, 97, 102, 233, 32, 127916. `ParseJson` of the quoted text and a file written then read back
  agree, and `FromAsciiString` round-trips to the same bytes. It is **lenient and lossy on bad input and reports nothing**:
  a truncated 4-byte sequence becomes `?`, a lone continuation byte is dropped, an overlong form or byte `ff` becomes
  `?`, an encoded surrogate (`ed a0 80`) is accepted as U+D800, and a NUL byte cuts the string at that point. The reader
  must therefore check UTF-8 and refuse NUL on the bytes itself, before decoding.
- **Byte-array speed (262144 bytes, valid UTF-8).** Indexing is O(1): 262144 reads take 144 ms (about 0.55 us each).
  Copying a 100000-byte range with `push` takes 107 ms and `ToAsciiString` on it about 0 ms; on the whole array about
  1 ms. Appending one `Chr` at a time to a string is the slow path (10000 appends 68 ms and growing). So scan the bytes,
  and build each string token by slicing bytes and calling `ToAsciiString` once.
- **Memory for a worst-case file: not measured.**

## Device results, rules decoder (2026-11-11)

Roku 3840X, OS 15.3.4 build 116, idle on home. Bench from a local-only branch off main `f449e40`; `roTimespan` around the
call only (building the byte arrays is timed apart).

| Case | Bytes | Result | Time |
| --- | --- | --- | --- |
| `StrictJsonParseBytes`: one string of `a` filling the file exactly | 262,144 | ok | 1,651 ms (repeat 1,656) |
| an object of 2,000 members with 120-character values | 260,891 | ok | 2,136 ms |
| an array of 20,000 zeros | 40,001 | refused, "The file has too many values" | 928 ms |
| a string of 20,000 `\n` escapes | 40,002 | ok, 20,000 characters | 337 ms |
| one byte over the size limit | 262,145 | refused, "The file is over 256 KiB" | 0 ms |
| `NameCleanStudio` of 1,024 characters | | 1,024 kept | 17 ms |
| `NameFoldAscii` of 1,024 capitals | | 1,024 folded | 14 ms |

- A worst-case 256 KiB rules file reads in about 2 s on this stick. A real rules file is a few kilobytes.
- The array of 20,000 zeros is refused because the array itself counts as a value (20,001 values); 19,999 zeros is the
  exact cap, as `tests/strictjson.test.brs` already pins. The expectation in the request was wrong, not the reader.
- `ParseJson` (the built-in parser the Jellyfin client will use) decodes an escaped surrogate pair to one code point
  (`asc` 127916 for U+1F3AC) and passes a lone escaped surrogate through as a code point (U+D83C, U+DC00) instead of
  refusing or replacing it. So studio names from the server reach `NameFold.bs` with pairs combined, which is the
  precondition it states, and a lone half is dropped by the fold, as in the other ports.
