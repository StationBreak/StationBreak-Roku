# The Subtitles chip on the actions banner

Status: plan, for review before any code. Reference read-only at `REFERENCE_COMMIT` (ea9c698): `docs/design/live-banner-and-tracks.md` (Part A "Select
banner", B2 answers 1 to 10, B3), `core/domain/.../tracks/TrackChoiceStore.kt`, `TrackCarry.kt`, `data/settings/.../FileTrackChoiceStore.kt`. Phil's
decisions: `*` stays the guide; the picker is a banner chip like the reference's BannerActions `subtitles`, a PickerRow list of Off / each track /
Server default. Builds on captions slices 1 and 2 (`PlaybackSubtitles.bs`, `PlaybackInfoCache.bs`, `LiveScene.piTracksFor`).

## What exists, what does not
- Roku today has only the passive `ChannelBanner` (OK shows it, 4 s linger, nothing focusable). **There is no actions banner**, so this adds its first
  row: a banner with focusable chips, of which this work builds exactly one (Subtitles). The reference's Info / Last / Audio / Version chips are out of
  scope; the row is built so they can be added, not with placeholders for them.
- Slice 2 offers ONE sidecar track, from the cache, on a hit only (the server's default first). That is the "Server default" row's behaviour and stays
  the behaviour when the viewer has chosen nothing.
- Roku draws the caption itself, under the viewer's global caption setting (certification 4.8: follow it; the Options menu's On / Off / instant replay
  stay Roku's). The chip chooses **which track is offered**, never whether captions are on.

## Behaviour ported (reference B2, with the Roku differences)
1. **Surface.** OK on the picture opens the banner as today and now adds an actions row under it; the chip takes focus on open (it is the only one).
   Left/Right do nothing yet. OK on the chip opens the picker beside it with focus on the playing row; Up/Down move in the picker and do not flip
   channels while it is open; OK chooses and closes; Back closes the picker to the chip, Back again closes the banner. The 4 s linger is suspended while
   the picker is open and re-arms when it closes. No Roku key for captions exists (`*` is the guide), so OK is the only way in.
2. **Rows.** `Off` always first; then each **text** track of the item (language name, or "Unknown"; "Forced" for a forced track; "SDH" for a
   hearing-impaired one); last **`Server default`**, the way back from a chosen track or Off to the server deciding again (it forgets the stored choice).
   The chip reads `Subtitles  <value>` with the value the row in use; `None` and not focusable when the item has no text track. Picture subtitles are
   never offered (burn-in, and slice 1's rule).
3. **A choice re-tunes.** A separate-file text subtitle is the reference's re-tune case. Choose a row: the scene re-plays the item at the current
   position with `SubtitleTracks` set to exactly the chosen track (or none, for Off) under the usual brief pause, labelled on the banner
   (`SWITCHING SUBTITLES`), then reopens the banner with the chip showing the new value. If the re-tune fails, fall back to the previous choice and show
   `Couldn't switch` on the chip for one linger. Offering one track at a time sidesteps the "up-front fetch of several tracks" device question.
4. **What carries (B2.5, B2.6).** The stored preference is a language plus on/off (and whether the chosen track was SDH), per signed-in account, on the
   device, kept across restarts, **never sent to the server**. The exact track applies to the item on air. On the next item the carried language picks
   its **text** track (the default-flagged one, else the first; commentary, forced tracks never carry); a plain track is preferred unless SDH was
   chosen, with the other kind as the fallback; no match leaves the server's default silently. **Off does not remove a forced track**: when the
   server's default subtitle is forced, the default stands (owner decision 2026-11-09 in the reference). No stored choice = today's behaviour.
5. **Edge states.** An item whose PlaybackInfo is not cached yet (a first air): the chip reads `Subtitles  …`, not focusable, and the scene asks for it
   at once (the scheduler's `immediate` want); a "none" or a failure reads `None`.

## Data and storage
- `source/playback/SubtitleChoice.bs`, pure: the preference value, the carry rule `SubtitleCarryFor(preference, source)` (a port of `TrackCarry` for
  subtitles only; audio and version carry stay out), the picker's rows `SubtitleRowsFor(source, chosen)` and its text encode/decode. Headless
  vectors ported from `TrackCarryTest` (same inputs and expected values).
- `source/platform/SubtitleChoiceStore.bs`, a `roRegistrySection` shell like `ViewerChoices.bs`: one registry value per account (the fingerprint of
  server and user, as the other stores key), plain text `s=off` / `s=on:<lang>` / `s=on:<lang>:sdh`, size capped, an unreadable value read as no
  choice, faults never thrown, nothing logged, no token in it. Sign-out leaves it (as the reference). Reading and writing stay out of `Task`
  threads' way: the scene reads it at sign-in and on a choice (a few bytes).
- **Source facts the picker needs.** The reduce (`PlaybackInfoReduce.bs`) keeps `{ kind, index, codec, language, isForced, delivery }` and no
  server text (a deliberate security rule: no title reaches a label). SDH therefore needs one more **boolean**, `isHearingImpaired`, from Jellyfin's
  `MediaStream.IsHearingImpaired`; the reference's title heuristic ("SDH" in the name) is NOT ported, because it would put server text into the
  decision. Language names come from a small fixed code-to-name table in the repo; an unknown code shows as `Unknown`.

## Slices (small PRs, both guardians on each exact head; none runs on a device)
1. **Pure model + store**: `SubtitleChoice.bs` (preference, carry, rows, encode/decode), the `isHearingImpaired` boolean through the parser and the
   reduce, `SubtitleChoiceStore.bs` with a stand-in section in the headless test. Accepted one PR ahead of its caller, as slice 2's pure PR was.
2. **Apply at tune**: `piTracksFor` uses the stored preference (the carried track instead of `all[0]`, nothing for Off); the scene reads the store at
   sign-in. Visible: a stored choice changes what is offered. Nothing yet sets one except the next slice.
3. **The row and the picker**: the actions row, the Subtitles chip, the picker, focus and Back, the linger suspension, the re-tune with fallback, writing
   the choice. Source-check records as in 6o; every rule seen failing when broken.

## Open for the owner (defaults chosen so work can start)
- **Off means "no track offered"**, so Roku's caption setting has nothing to show. Alternative: keep the track and drive `Video.subtitleTrack`/the
  global mode, which would fight criterion 4.8. Default: no track.
- Carry across restarts (the reference's choice) rather than the sitting only. Default: across restarts.
- **SDH from the server flag only**, not the title. A library whose files set no flag will not distinguish SDH tracks. Default: flag only.
- Whether the chip's pause label wording `SWITCHING SUBTITLES` is right for Roku's brief re-tune (the reference's snow is its own).

## Device checks this adds (to the batched list on #123, none now)
- Does a re-play with a different `SubtitleTracks` at the current position keep the picture position (the existing "back 10 s" re-play shows it can)?
- A track chosen while the system caption setting is Off: nothing shows, and turning it On shows the chosen track without a re-tune.
- The picker and the actions row at FHD and HD, inside the safe zone, readable over video.

## Not here
Info / Last / Audio / Version chips, a Roku remote key for captions (none exists), audio-language carry, the forced default via `Video.subtitleTrack`, a
wider track cap, next-item prefetch (all other captions slices).
