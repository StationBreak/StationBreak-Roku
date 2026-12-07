# Channel marks

The 113 channel marks the guide and the Channels screen draw, copied from the Fire TV app (the reference): one colour PNG per channel at 64 dp (128 x 72 px, the size a 50 x 28 dp mark box needs at 2x, which is a 1080p Roku). `docs/channelmarks.sha256` lists their sha256 (`sha256sum` format, paths from the repo root); the test runner section "6r channel marks assets" fails when a file stops matching, is missing or extra (also in the STAGED package, by name and by hash), is not a plain file, or is not a well-formed 128 x 72 8-bit RGBA PNG under 16 KB: IHDR first, every chunk walked and its CRC read, only the chunks IHDR, PLTE, tRNS, IDAT and IEND (tRNS is allowed, as in the reference; an RGBA PNG carries its alpha in the pixels), IEND last and empty, no trailing data, compression, filter and interlace 0. The checker itself is tested on short, cut, extended and corrupt files and never throws.

## What they are

- 113 fictional in-app channels, one mark each: the catalog's recipes and its catch-all channels. Not the StationBreak company brand. Eleven are temporary placeholders (initials on a colour plate) until the real marks are drawn; see the reference's `core/ui/CHANNELMARKS.md`.
- Made for this project and owned by the project's owner. Licence: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore, the licence of this repository's sources and of the reference. A PNG cannot carry the header, so this file states it. This repository has no LICENSE file; the licence of its sources is the SPDX header each of them carries.
- REFERENCE: the Fire app's `core/ui/src/main/assets/channelmarks/` (`sl_<NNN>_<key>_64dp.png`) and `core/ui/channelmarks.sha256`. The hashes here are the reference's own for the same files (checked once, when the files were copied; the manifest here is what the test enforces).

## What is not copied, and why

- The 48 dp renders (96 x 54 px): `MarkPickBucket` (ui/ChannelMarks.bs) picks the smallest bucket whose pixels cover the box, so at 2x it is always 64 dp.
- The mono renders (every fill white): Fire tints them in its Light theme. Roku has no Light theme (no Appearance yet); they are a later addition with it.

## Rule

A mark loads only from the package (`pkg:/images/channelmarks/`). Never from the server, the network or the viewer's content, and a file name is built only from a key that MarkKeyOfFileName / MarkFileParts accepted (never from a catalog key, a title or any server text).

## Known drift

The port's catalog (`src/source/core/CatalogData.bs`, generated at the pinned REFERENCE_COMMIT) is behind the reference the marks come from: 6 of its keys have no mark (directors-chair, graveyard-shift, haunted-house, lights-out, tall-tales-club, tiny-chefs: they show their initials) and 22 marks are for keys the port's catalog does not have yet (harmless: nothing asks for them). It closes when the catalog port catches up with the reference (the reference-drift issue). Fire's own drift test fails both ways; here it would fail today, so it is not ported.

## Updating

Copy the new PNGs from the reference, regenerate the manifest (`sha256sum src/images/channelmarks/*.png | LC_ALL=C sort -k2 > docs/channelmarks.sha256`), and change the count in the test.
