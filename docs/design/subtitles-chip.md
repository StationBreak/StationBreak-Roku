# The Subtitles chip on the actions banner

Status: plan, revised after crew:architecture's plan review (CONCERN on the first draft: the Off/forced rule, the re-tune premise, the storage key and the
slicing were wrong; all four are changed below). Reference read-only at `REFERENCE_COMMIT` (ea9c698): `docs/design/live-banner-and-tracks.md` (Part A "Select
banner", B2, B3, B4), `core/domain/.../tracks/TrackChoiceStore.kt`, `TrackCarry.kt`, `LanguageCodes.kt`, `data/settings/.../FileTrackChoiceStore.kt`. Phil's
decisions: `*` stays the guide; the picker is a banner chip like the reference's BannerActions `subtitles`, a PickerRow list of Off / each track /
Server default. Builds on captions slices 1 and 2 (`PlaybackSubtitles.bs`, `PlaybackInfoCache.bs`, `LiveScene.piTracksFor`).

## What exists, what does not
- Roku has only the passive `ChannelBanner` (OK shows it, hides itself after 4 s, nothing focusable). **There is no actions banner**: this adds its first
  row with exactly one chip (Subtitles). Info / Last / Audio / Version are out of scope; the row is built so they can be added, with no placeholders.
- Slice 2 offers ONE sidecar track, from the cache, on a hit only: `piTracksFor` returns `all[0]`, and `PlaybackSubtitleTracks` sorts **forced tracks
  last even when the server's default is a forced one** (`PlaybackSubtitles.bs:58-68`). So today "the server's default" on Roku is the first FULL track.
- Roku draws the caption under the viewer's global caption setting (certification 4.8 as summarised: follow it). The chip chooses **which track is
  offered**; it never turns captions on or off. Note that `options` (`*`) opens the guide and the app returns true (`LiveScene.bs:1024`), so the
  system's own caption controls are not reachable from the picture through that key; the only on/off control the viewer has is Roku's Settings,
  Accessibility (a device check below, and a point for the owner).
- "Back 10 s" is `m.video.seek` (`LiveScene.bs:1332`), not a re-play. `playItem` calls `stopStream()`, which runs `reportLeave()` and `dropTransport()`, then
  opens a new report visit, and its offset comes from the schedule clock. **There is no re-play-at-position path on Roku**, and the obvious one (call
  `playItem`) would send a Leave and a new visit to the server, drop a paused or behind-live transport, and jump the picture back to live.

## Behaviour ported (reference B2), and how Roku differs
1. **Surface.** An **explicit OK** on the picture opens the banner with the actions row (flip, deep link and guide tunes show the banner without the
   row and without focus, so an OK pressed to refresh it cannot open a picker). The chip takes focus on open; OK opens the picker; Up/Down move in it and
   never flip channels; OK chooses and closes; Back closes the picker, Back again closes the banner (this extends the guide's Back ladder with a
   `bannerOpen` state in `GuideSceneBack`, tested). The banner reports its own hide to the scene (a `closed` field) so a hidden banner never keeps focus.
   The linger is suspended while the picker is open. No Roku key for captions exists, so OK is the only way in. **The picker is bound to the item it
   was opened for**: every `playItem`, `stopStream` and `endSession` (the block timer, a sign-out, the guide opening, a stream error) closes it, so a
   choice never applies to another item with the old item's indexes. The pure state machine in `source/ui/` carries the **full key table**: states
   (closed, banner with row, chip focused, picker open) times every key (arrows, OK, Back, `options`, the transport keys, flips), with what holds
   focus when the chip shows `None` or `…` and so cannot take it; tested headless like `GuideStateKey`.
2. **Rows.** `Off` first; each **text** track (language name, "Unknown" when none; "Forced"; "SDH" from the server's flag only); last **`Server default`**
   (forgets the stored choice). The chip reads `Subtitles  <value>`, and **what `playItem` actually offered** (recorded at play time as
   `m.offeredSubtitle`, not read from the cache: a miss plays with no track while the cache fills later). `None`, not focusable, when the item has no text
   track; `…`, not focusable, while its PlaybackInfo is unknown (the scene asks at once). Picture subtitles are never offered.
3. **Carry (B2.5 and B2.6).** A stored preference is `off`, or `on` with a **canonical** language and whether the track was SDH; per account, kept across
   restarts, never sent to the server. The exact track applies to the item on air (kept as `{ itemId, index }`; it ends when the item changes). On the
   next item the carried language picks its text track (default-flagged else first; forced tracks never carry); a plain track unless SDH was chosen,
   with the other kind as the fallback; no match leaves the server's default silently.
4. **The carry result keeps three kinds, as the reference does**: `SubtitleCarry = off | serverDefault | track(index)`. **Off does not remove a forced
   track**: when the source's default subtitle is forced, the answer is that exact stream by index, and the chip reads it. (The first draft returned
   "server default", which on Roku offers the first full track: a viewer who chose Off would have got full captions.) Which stream the server default
   is comes from `defaultSubtitleIndex`, as in the reference (`TrackCarry.kt:99-100`); the per-stream `isDefault` is used only for "the default-flagged
   track else the first" inside a language. **The forced default also applies to `Server default`, to a carry with no match and to a viewer with no
   preference**: the reference plays that forced stream, while `PlaybackSubtitleTracks` sorts forced tracks last (`PlaybackSubtitles.bs:19` already names
   this as a later slice). Slice 3 resolves `serverDefault` to the default stream by index, forced or not. A forced PICTURE default is invisible (the
   reduce keeps text tracks only): accepted, noted.
5. **Language.** `TrackCarry` needs `LanguageCodes.same` / `canonical` (ISO 639-2 B vs T, 2 vs 3 letters, region stripped): ported from the reference as
   ONE table that also gives the display names, so there is no second table. The stored form is the canonical code.

## The choice: the re-play is needed whatever the device says
- **Switching between offered tracks** could use `Video.subtitleTrack` with every text track in `SubtitleTracks` (it picks among offered tracks;
  `globalCaptionMode` stays Roku's). That needs #123's "does Roku fetch every `SubtitleTracks` URL up front?" (an extraction cost per embedded track).
- **A re-play is needed in any case**: content played on a cache miss has no `SubtitleTracks` (`LiveScene.bs:783-785`), and choosing `Off` over offered
  tracks needs either a re-play or an unverified `subtitleTrack` value that turns rendering off. So slice 2 builds `retuneAt(positionMs)`: a one-entry
  re-play at the current position that keeps `m.reportVisit` (or sends Seeking/Seeked, never Leave and a new visit), keeps `m.transport`, goes through the
  **same start-gap rule** (`m.lastStartMs`, `PlaybackStartDelayMs`, `LiveScene.bs:719-728`; each choice is a new server stream and so possibly a
  transcode, so quick choices are debounced to the last one) and updates `m.lastStartMs`, with its position rule headless-tested. On failure it returns
  to the previous choice and the chip reads `Couldn't switch` for one linger.
- The multi-track platform route is an optimisation for later, after the device answer; nothing here depends on it.

## Data and storage
- `source/playback/SubtitleChoice.bs` (pure): the preference, `SubtitleCarryFor(preference, source)`, language folding. `source/ui/SubtitleRows.bs`
  (pure screen model): the picker rows and the chip text. `source/ui/` also holds the chip/picker/Back/linger state machine, tested headless like
  `GuideStateKey` (not only source checks).
- `source/platform/SubtitleChoiceStore.bs`: a `roRegistrySection` shell (not copied from `ViewerChoices.bs`, which sits in `source/app/` and opens the
  section there; CLAUDE.md puts the registry in `source/platform/`). Its text parsing is pure and takes the section as an argument, so it is tested
  headless. **Key: `subtitles.<serverId>.<userId>`**, from one shared account-key helper with a prefix (also used by `ViewerChoicesKey`, not a second
  copy of its `StrictId` loop), in its own named section; the account ids come from `m.lineupAccount` (the session has no `serverId`). `LanguageCodes`
  (folding and display names) lives in `source/playback/`. It is NOT `ResultGateFingerprint` (that holds the device id and a per-sign-in serial and has no user id: the preference would be lost at
  each sign-in and shared between users). Plain text `s=off` / `s=on:<lang>` / `s=on:<lang>:sdh`; size capped; an unreadable value is no choice;
  faults never thrown; nothing logged; no token in it. Sign-out keeps it. It is read again on every session change (not only at sign-in) and the
  in-memory copy is cleared at sign-out. It is written only after a choice took effect (a failed re-play remembers nothing).
- **Source facts.** The reduce keeps `{ kind, index, codec, language, isForced, delivery }` and no server text (a deliberate security rule). Added: `isDefault` passes through the reduce as the parser already reads it (strictly, `JfItemsWire.bs:552`, kept by `JfStreamsOf`; no parser
  change), and `isHearingImpaired` is the only NEW wire read, **lenient** (false on a wrong type, like `Level` and `BitDepth`, `JfItemsWire.bs:572`):
  `JfReadStream` is strict and shared with the library snapshot parse, so a strict read would add a new way for every Items/PlaybackInfo answer to fail. The reference's title heuristics (SDH, commentary, description in the name) are **not** ported: they would put
  server text into the decision. Which Jellyfin versions set `IsHearingImpaired` is unchecked; without it the flag reads false.
- **Vectors.** `TrackCarryTest`'s vectors are ported with the same inputs and expected values, except (a) those that depend on a title (commentary,
  audio-description, SDH by name), dropped, and (b) **Off over a forced default, whose expected value changes** from the reference's `ServerDefault` to
  `track(index)` of that forced stream (and the no-preference and no-match cases likewise resolve to the default stream). The PR lists every ported,
  dropped and changed vector and why, so none is loosened quietly. A language such as `en-US`
  is dropped by the reduce (longer than 3), so it never carries; noted, accepted.

## Slices (each PR live on its own; both guardians on each exact head; no device runs)
1. **The actions row and a read-only chip.** Explicit OK opens the banner with the row; the chip shows what was actually offered (`m.offeredSubtitle`),
   `None` / `…`, language names from `LanguageCodes` (so it reads "English", not `eng`), forced marked. **The chip is not focusable yet** (OK does what
   it does today, refresh the banner), so nothing traps focus; the banner's `closed` field and the row's layout ship.
2. **The picker and a choice for the item on air**: the chip becomes focusable; the picker, the key table and the Back ladder with `bannerOpen`, the
   linger suspension, `retuneAt` with the start-gap rule and the fallback; the exact track, no persistence; the Off-with-forced rule.
3. **Persistence and carry**: the store, `isHearingImpaired` (and the SDH label), `isDefault` through the reduce, the carry at tune, the `Server default`
   row and the forced default.

## Open for the owner (defaults chosen so work can start)
- **Off = no track offered**, except a forced server default stays (the reference's 2026-11-09 rule); Roku's caption setting is never touched.
- Carry across restarts (the reference's choice), not the sitting only.
- SDH from the server flag only, not the name.
- The wording of the pause label, only if the fallback re-play route is used.
- The chip shows the offered track even while Roku's caption setting is Off (the reference's "chips show what is actually playing").

## Device checks this adds (to #123, none now)
- Up-front fetch of several `SubtitleTracks` and `Video.subtitleTrack` picking among them (an optimisation, not a prerequisite), and whether a
  `subtitleTrack` value turns rendering off.
- With `options` (`*`) opening the guide, how a viewer turns captions on or off: Roku Settings only? Does anything on the picture reach the system menu?
- A track chosen while the system caption setting is Off: nothing shows, and turning it On shows it without a re-play.
- With one track offered and Roku's caption language set to something else, does the platform still show it?
- The row and the picker at FHD and HD, inside the safe zone, readable over video.

## Not here
Info / Last / Audio / Version chips, a Roku captions key, audio carry, a wider track cap, next-item prefetch (other captions slices).
