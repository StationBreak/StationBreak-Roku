# The Subtitles chip on the actions banner

Status: plan, revised after four crew:architecture and two crew:security plan reviews (all CONCERN, none structural; the document was consolidated after the
last pair, see "Slices" at the end for the one authoritative slice list). "Captions slice 1/2" below mean the earlier PlaybackSubtitles/PlaybackInfo work;
"chip slice N" means this plan's slices. Reference read-only at `REFERENCE_COMMIT` (ea9c698): `docs/design/live-banner-and-tracks.md` (Part A "Select
banner", B2, B3, B4), `core/domain/.../tracks/TrackChoiceStore.kt`, `TrackCarry.kt`, `LanguageCodes.kt`, `data/settings/.../FileTrackChoiceStore.kt`. Phil's
decisions: `*` stays the guide; the picker is a banner chip like the reference's BannerActions `subtitles`, a PickerRow list of Off / each track /
Server default. Builds on captions slices 1 and 2 (`PlaybackSubtitles.bs`, `PlaybackInfoCache.bs`, `LiveScene.piTracksFor`).

## What exists, what does not
- Roku has only the passive `ChannelBanner` (OK shows it, hides itself after 4 s, nothing focusable). **There is no actions banner**: this adds its first
  row. Owner direction (Phil, 2026-11-19): the chips work the same on any device as on Fire OS, so the target is the reference's BannerActions **Audio,
  Subtitles and Version** chips, each behaving as on Fire OS (see "Parity with Fire OS" below). The row starts with the Subtitles chip alone (slice 1);
  Info / Last / Live are not part of this direction.
- Captions slice 2 offers ONE sidecar track, from the cache, on a hit only: `piTracksFor` returns `all[0]`, and `PlaybackSubtitleTracks` sorts **forced tracks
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
   `bannerOpen` state, see "Decisions from the third reviews": the banner machine owns Back while the row is open). The banner reports its own hide to the scene (a `closed` field) so a hidden banner never keeps focus.
   The linger is suspended while the picker is open. No Roku key for captions exists, so OK is the only way in. **The picker is bound to the item it
   was opened for**: every `playItem`, `stopStream` and `endSession` (the block timer, a sign-out, a stream error) closes it, and so does the banner closing by any route (below), so a
   choice never applies to another item with the old item's indexes. The pure state machine in `source/ui/` carries the **full key table**: states
   (closed, banner with row, chip focused, picker open) times every key (arrows, OK, Back, `options`, the transport keys, flips), with what holds
   focus when the chip shows `None` or `…` and so cannot take it; tested headless like `GuideStateKey`.
2. **Rows.** `Off` first; each **text** track (language name, "Unknown" when none; "Forced"; "SDH", "Commentary", "Audio description" from the ported `TrackFlags`); last **`Server default`**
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
   this as a later slice). The forced-default slice resolves `serverDefault` to the default stream by index, forced or not. A forced PICTURE default is invisible (the
   reduce keeps text tracks only): accepted, noted.
5. **Language.** `TrackCarry` needs `LanguageCodes.same` / `canonical` (ISO 639-2 B vs T, 2 vs 3 letters, region stripped): ported from the reference as
   ONE table that also gives the display names, so there is no second table. The stored form is the canonical code.

## The choice: the re-play is needed whatever the device says
- **Switching between offered tracks** could use `Video.subtitleTrack` with every text track in `SubtitleTracks` (it picks among offered tracks;
  `globalCaptionMode` stays Roku's). That needs #123's "does Roku fetch every `SubtitleTracks` URL up front?" (an extraction cost per embedded track).
- **A re-play is needed in any case**: content played on a cache miss has no `SubtitleTracks` (`LiveScene.bs:783-785`), and choosing `Off` over offered
  tracks needs either a re-play or an unverified `subtitleTrack` value that turns rendering off. So chip slice 4 builds `retuneAt(positionMs)`: a one-entry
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
- **Source facts and `TrackFlags`.** The reduce kept `{ kind, index, codec, language, isForced, delivery }` before the flags slice and keeps `{ kind, index, codec, language, isForced, delivery, isDefault, commentary, sdh, description }` after it. **Owner direction (2026-11-19): port the
  reference's `TrackFlags`, do not invent a Roku rule.** Its flags are the server's forced / hearing-impaired booleans plus case-insensitive word matches on
  the stream's `Title` and `DisplayTitle` (`commentar`; `\bsdh\b`, `hearing[\s-]+impaired`, `deaf`; `\bforced\b`; `audio[\s-]+descri`, `\bdescriptive\b`,
  `\bvisually[\s-]+impaired\b`). Where it runs: `JfReadStream` (reached only through `JfParsePlaybackInfo`, so not the library snapshot) reads `Title`,
  `DisplayTitle` and `IsHearingImpaired` **leniently** (a wrong type gives no title or false, never a failed parse; a title of more than 256 characters is DROPPED, not cut, so a long
  title loses its flags: a deviation from the reference, which matches the full text; the parser keeps these for subtitle tracks only until the audio slice reads
  audio ones); the four matches run in `PlaybackInfoReduce` on the kept text subtitle streams only (at most 32: a stream past the cap is not matched), the four `roRegex` objects **compiled once
  per reduce**, never built from server text; then the titles are discarded and **only four booleans (`commentary`, `sdh`, `forced`, `description`) are
  in the reduced stream**. The title never reaches the scene (until the separable twin-title slice, below), is never logged, never put in an error
  string or a `reason`, and stays in task-local variables. `isDefault` passes through the reduce as the parser already reads it (`JfItemsWire.bs`, `isDefault = JfFBool(raw, "IsDefault")`).
  Note for the vectors: the reference's `\b` is Unicode-aware (Android ICU) and PCRE's is ASCII; they differ only next to non-ASCII letters, noted with the
  ported vectors. Which Jellyfin versions set `IsHearingImpaired` is unchecked; without it the title match still applies.
- **Vectors.** `TrackCarryTest`'s vectors are ported with the same inputs and expected values (the title-dependent ones included, since `TrackFlags` is
  ported), except **Off over a forced default, whose expected value changes** from the reference's `ServerDefault` to `track(index)` of that forced
  stream (and the no-preference and no-match cases likewise resolve to the default stream). The PR lists every ported and changed vector and why, so none
  is loosened quietly. A language with a region (`en-US`) can be canonicalised in the task with the ported `LanguageCodes.canonical`, so the earlier
  deviation (the reduce keeps 2 or 3 letters only) is avoidable and is removed in chip slice 5 (persistence and carry), where it is first read.

## Open for the owner (defaults chosen so work can start)
- **Off = no track offered**, except a forced server default stays (the reference's 2026-11-09 rule); Roku's caption setting is never touched.
- Carry across restarts (the reference's choice), not the sitting only.
- Commentary / SDH / forced / audio-description are recognised as the reference does (server booleans plus title matches in the task); decided by the owner's parity direction.
- The chip shows the offered track even while Roku's caption setting is Off (the reference's "chips show what is actually playing").

## Device checks this adds (to #123, none now)
- Up-front fetch of several `SubtitleTracks` and `Video.subtitleTrack` picking among them (an optimisation, not a prerequisite), and whether a
  `subtitleTrack` value turns rendering off.
- With `options` (`*`) opening the guide, how a viewer turns captions on or off: Roku Settings only? Does anything on the picture reach the system menu?
- A track chosen while the system caption setting is Off: nothing shows, and turning it On shows it without a re-play.
- With one track offered and Roku's caption language set to something else, does the platform still show it?
- The row and the picker at FHD and HD, inside the safe zone, readable over video.

## Not here
Info / Last / Live chips, a Roku captions key (none exists) and next-item prefetch (other work); the track and source caps widen only in the audio and version slices below.

## Decisions from the third reviews (architecture: CONCERN, "nothing here is structural"; security: CONCERN)
**Banner and Back (chip slices 1 and 4).**
- Closing the banner is ONE scene routine that clears the chip and picker state. It is called from the banner's own hide, from `openGuide` (which keeps
  the stream playing and sets `m.banner.visible = false` directly, `LiveScene.bs:825-838`) and from the Channels overlay (`LiveScene.bs:941`), so no
  route leaves the state stale. The `closed` field alone would not fire on those routes.
- The banner state machine owns **every key while the row is open** and returns "not mine" otherwise; `GuideSceneBack` stays unchanged and is consulted
  only when the machine passes. One tested table, not two that can drift.

**`retuneAt` (chip slice 4): the rules to write before building.**
- A **retuning phase** lasts from setting the content until the first `playing`. An error in that phase takes a fallback branch that runs BEFORE the
  generic error path (`onVideoState` would otherwise `stopStream()`, show the problem card and start a session check, `LiveScene.bs:525-536`, losing
  the visit and the transport). The fallback is **exactly one** re-play of the previous choice, allowed past the start gap, never retried; if it fails,
  the normal error path runs, and a 401-style failure still reaches `startSessionCheck`, never a restore loop. `m.lastStartMs` is updated on both.
  The phase rule is tested.
- **Reporting.** The visit stays open. `Seeking` (the position before the swap) and `Seeked` (the target) are sent, and `Stall` / `Resumed` are
  **suppressed during the retuning phase** (mid-swap `m.video.position` belongs to unloaded content, `LiveScene.bs:1250,1262`).
- **Transport.** The position is read when the debounce fires, not when the viewer chose. A pending settle is folded into the retune position. A paused
  transport is re-paused at the first `playing` with no `Unpaused` sent (the plain `control = "play"` would resume it silently, `LiveScene.bs:789`).
  `playStart` is whole seconds, so the picture may step back by up to 1 s: accepted. The position rule is tested for a paused, a behind-live and a
  settle-pending transport.
- **Timer ownership.** The debounce/gap timer is dropped in `playItem`, `stopStream` and `endSession`, and it re-checks at fire time that `m.air.itemId`
  still equals the item the picker was bound to and reads `activeSession()` fresh (invalid: `endSession`, no stream from a captured session). While a
  choice waits for the gap the old stream keeps playing and the chip reads `…`. A retune moves `m.lastStartMs`, so a block boundary within 5 s takes the
  "One moment" path (`LiveScene.bs:719-728`): accepted, noted. The picker keeps the source it was opened with, so an expiring cache entry cannot turn a
  choice into a miss. Chip slice 4 names a builder that picks ONE track by index (`piTracksFor` returns only `all[0]`).

**Stored data (the persistence slice).**
- **Account scoping.** `m.lineupAccount` is set only in `onLineup` (`LiveScene.bs:181`) and is not cleared by `dropLineup` or `endSession`, so a read at
  session-change time would load the previous account's choice. So: `dropLineup` sets `m.lineupAccount = invalid`; the choice is read in `onLineup`
  right after the account is set from that lineup's own result; the in-memory copy is cleared in `endSession` (sign-out and account switch alike). The
  write is asynchronous (it waits for `playing`), so the choice captures `{ serverId, userId }` and the sign-in fingerprint when made, the write is
  dropped when `ResultGateSameSignIn` no longer matches, and `endSession` cancels a pending write. A headless test: account A chooses, switch to B with no
  sign-out between, B's first tune gets the server default.
- **Grammar.** The whole value is exactly `s=off`, `s=on:<c>` or `s=on:<c>:sdh`, `<c>` 2 or 3 lower-case letters and a canonical entry of the
  `LanguageCodes` table; at most 16 characters; anything else is rejected whole; encode validates too. A code that is not in the table shows as
  `Unknown` (never server text). Raw ids in the registry key follow `ViewerChoicesKey` (the registry is private to the channel): a deliberate deviation
  from the reference's hashed file name, recorded in the PR's port notes. `IsHearingImpaired` counts only as a JSON Boolean true; a wrong type never
  fails a whole Items/snapshot parse (tested on `JfReadStream`). Any `JfDebugTrace` for the chip, the carry or `retuneAt` uses fixed tags and counts only.

## Parity with Fire OS (owner direction, 2026-11-19)
Phil: the Subtitles chip should work the same on any device as on Fire OS, in the banner for the current stream, with an Audio chip and a Video (version)
chip for media with several versions. So the reference's behaviour (`live-banner-and-tracks.md` B2, B3, B4) is the default everywhere the platform
allows, and a Roku-specific choice is made only where it cannot. The first table maps each behaviour; the second lists what Roku cannot do the same way.

| Fire OS behaviour (reference) | Roku |
|---|---|
| Three chips on the Select banner: `Audio`, `Subtitles`, `Version`, each `Label  Value`; focus on open starts at Info | The same three, **Audio, Subtitles, Version**, in the row above the banner; the row's first focusable chip takes focus on open (no Info chip). **The Version chip is shown only when the item has more than one version** (Phil's wording; the reference shows it inert). One audio track: the Audio chip shows but is not focusable. No text subtitle: `Subtitles  None`, not focusable |
| OK on a chip opens its picker over it; Up/Down move; OK chooses; Back closes the picker, Back again the banner; linger suspended; Up/Down never flip while open | As planned above (explicit OK opens the row; bound to its item; the banner machine owns keys; one Back owner) |
| Subtitles rows: `Off` first, each track, last `Server default` | Same |
| Audio rows: language (or "Unknown"), flags, layout and codec | Language name from the table, flags from the ported `TrackFlags` (four booleans out of the task), the **played** layout (the master forces stereo AAC, so no source codec is shown; below) |
| Version rows: resolution, codec, edition name | Resolution and codec from integers and fixed lists; the edition name ported from `versionRow`/`editionName`/`isFileName`, cleaned and capped (see below) |
| A choice re-tunes at the current position under snow with a label `SWITCHING AUDIO/SUBTITLES/VERSION` and a brief pause; the banner reopens on the chip; failure falls back with `Couldn't switch` | `retuneAt` and the retuning phase above, for all three; the label reads the same words on the banner during the phase |
| B3: audio and in-container text subtitle instant on direct play (a mid-play override); separate-file text subtitle, picture subtitle and version always re-tune; the label says which | Roku: **every choice re-plays** until a device shows an instant path (`Video.audioTrack` among HLS renditions, `Video.subtitleTrack` among offered tracks); the single "brief pause" heading (B2.7) is used now, and a `switchCost(...)` function (as in the reference, so the label and the behaviour cannot disagree) arrives with the first proven instant cell, since until then it would be a constant. The device checks below set which rows become instant |
| Choices carry (B2.5/B2.6): audio and subtitle **language** (plus subtitles on/off and SDH) per account, kept across restarts, never written to Jellyfin; commentary, forced and audio-description tracks never carry; Off does not remove a forced default | Same rules, same store (`audio language`, `subtitles`, and the versions below), keyed `<kind>.<serverId>.<userId>` |
| **Version is remembered per item** (item id to source id, the most recent 200), applied whenever the item plays and **only while the item still offers that source**, otherwise the server's default version silently; choosing a version carries no track choice (the new version's audio and subtitles come from the carried languages); choosing the version that plays does nothing; failing to play it falls back to the previous one with `Couldn't switch` and remembers nothing | Same, in the same store, under the shared registry budget, **keyed per account** (the count is capped well below 200, see below). The default version stays the item's own id (today's master URL, unchanged); an alternate version plays with its source id as `mediaSourceId` |
| Interrupting choices carry a trailing "brief pause" label, or one heading when every row pauses | Same wording |
| `KEYCODE_CAPTIONS` / `KEYCODE_MEDIA_AUDIO_TRACK` open the pickers from the picture | **Roku's remote has no such keys and `*` is the guide (Phil)**: OK is the only way in |
| `Transcoding` shown while the route is a transcode | Not done until the route is known on the scene (the reduce does not keep it); a later addition if wanted |
| The banner always uses the dark token set; chips 28 dp, 2 dp radius, focused = accent fill | Roku draws its own row (black bar, label); the focused look is designed with the picker slice |

**What Roku cannot do the same way (flagged, with the default chosen):**
1. **Server text on screen: parity, with the cleaner and caps (owner direction, 2026-11-19).** CLAUDE.md and CONVENTIONS.md forbid *logging* titles;
   nothing forbids showing them (the banner already shows the programme title). The reduce's earlier rule (`PlaybackInfoReduce.bs:12-15`) that only validated
   codes and flags cross to the render thread is **lifted, deliberately, for exactly one cleaned string per source** (and, in the separable twin slice,
   a track title). Phil's direction is "the same on any device as on Fire OS", and the reference's `versionRow` reads `resolution · codec · name`. So
   this plan **ports `versionRow`, `editionName` and `isFileName` with the reference's vectors**: the name (the source's `Name`) is shown only when it
   says something more: not the resolution or codec words again, not the programme's or episode's title, and not a file name (an underscore, a
   `[tag]`, two or more dots inside words, a video file extension, or longer than 40 characters; "Director's Cut" and "Extended Edition" pass).
   - **Order, in the task:** `JfSourceName` (`JfItemsWire.bs:668-673`: control, bidi, zero-width and tag characters removed, space-like characters
     turned to spaces, trimmed; capped at 128 by `JfCleanName`, `JfWire.bs:426-443`), THEN `isFileName` on the cleaned text (so a bidi override cannot
     hide an extension), THEN the "repeats the resolution or codec words" test, THEN the 40-character drop (a name over 40 is a file name and is dropped,
     not cut). Only a name that passes crosses; the scene does only the comparison with the programme's and episode's titles. This deliberately
     differs from the Kotlin, which counts UTF-16 units on the raw text; vectors with astral or format characters are marked changed.
   - **`squeeze` and `isLetterOrDigit`** are Unicode-aware in the reference; BrightScript has no direct equivalent and brs (JS) and the device (PCRE) may
     differ on `\p{L}`. Rule: drop ASCII punctuation and spaces and keep every other character, lower-cased with `LCase` (ASCII-only), tested on a
     non-ASCII title and declared a deviation. A name with no visible letter or digit is no name (it covers blank-looking letters U+3164, U+115F, U+2800,
     which the cleaner keeps). Title comparisons and `informs()` use `Instr`/`LCase`, **never a pattern built from server text**.
   - **What the cleaner does not do** (accepted as parity): ZWJ/ZWNJ, combining marks (the 40-character cap counts them), private-use characters and
     look-alike characters from other scripts survive. The chip's Label is `wrap=false`, `maxLines=1`, fixed width with an ellipsis, so layout abuse
     stays inside the chip, and the name is shown only after the fixed `resolution · codec` prefix, never on its own line or in the `SWITCHING ...` label.
   - **Never in a URL, never logged, never stored in the registry**, never in an error string or `reason`; kept in task-local variables and (for the name) one
     field per source; it can appear in the dev SceneGraph inspector and in crash dumps of locals, which is accepted for a viewer's own server.
   - **Which names:** the item-id source always, then the first 7 others in the server's order (at most 8).
   - **Twin rows.** Rows that read the same are told apart in the reference by a track's own title or a version's bitrate, then by " · 2", " · 3"
     (`pickerTexts`, `informs`). The numbering fallback ships with the first picker (with the stereo downmix every English audio track reads "English
     2.0", so without it two rows would read the same). A **version's bitrate** (an integer) ships with the version slice. A **track's own title** is its
     own last slice, which lifts the "title stays in the task" rule for that one field: cleaned, **dropped (not cut) when over 40 characters after
     cleaning**, sent only for a track whose base row collides within its source and where `informs` holds. It can be dropped on review.
   Language rows use the language table's names, flag words (`Commentary`, `SDH`, `Forced`, `Audio description`) and form words (`Text`, `Picture`).
2. **Instant switching** depends on the device (checks below); until then every choice is a brief re-play.
3. **Commentary and audio-description tracks** are recognised as the reference does (above): the title match in the task, four booleans out. No
   Roku-specific rule.
4. **Remote keys** and **the `Transcoding` label**: as in the table.
5. **Roku's global caption setting** governs whether captions draw at all (certification 4.8); the chip states which track is offered. The reference's
   `CaptioningManager` rule has no Roku counterpart beyond that.

**What this changes in the data.** `PlaybackInfoReduce` keeps ONE source whose id equals the item id and drops everything else (captions slice 2's
deliberate rule: "no subtitles for versions whose ids differ" because the master URL did not choose a source). With a real version choice that rule is
gone: the reduce keeps **every source** (capped, ids passing the playable-source-id rule below; per source the video width, height, codec and bitrate as validated facts, one cleaned and capped name,
and the audio and text subtitle streams with their indices, languages, codecs and the four booleans), the cache stores them under the item, and the subtitle URLs
use the **chosen** version's source id (`JfSubtitleUrl` already takes a source id). The default version is still the item's own id, so a viewer who has
chosen nothing plays and captions exactly as today. This is a wider reduce and a bigger cache entry (the 32-stream cap becomes per source and a total
cap); it needs its own plan note in the data slice below and a security look (more server-shaped data kept: validated facts plus one cleaned, capped name per source).
**Version rows describe the SOURCE on purpose** (they identify a cut), not what plays: the master forces `VideoCodec=h264`, `MaxWidth=1920` and
`MaxHeight=1080` (`PlaybackUrl.bs:361-366`), so a "4K HEVC" row plays as 1080p H.264. Declared deviation from the "chips show what is playing" rule,
because the row is the way to name which version to play.

**Version: what must change together, and the schedule.** (From the plan reviews' checks of the code.)
- **Four** places hold today's invariant "the master URL's `mediaSourceId` is the item id, and a hit and a miss play the same version": the reduce keeps
  only the source whose id equals the item id (`PlaybackInfoReduce.bs:11-12,51`), the cache refuses a source whose id is not the key
  (`PlaybackInfoCache.bs:95-102`), `playItem` hard-codes `mediaSourceId: what.itemId` (`LiveScene.bs:757`), and **reporting** hard-codes
  `sourceId: itemId` (`ReportVisit.bs:26`) with the lineup's runtime (`LiveScene.bs:762`, `itemRuntimeMs`), which is sent to Jellyfin
  (`JfReportWire.bs:29`). The version slice changes **all four together**: `ReportVisitNew` takes the playing source id and that source's runtime
  (headless-tested). The item's own id stays the default version, so a viewer who chose nothing plays byte-identical URLs and reports as today.
- **One playable-source-id rule** for the reduce, the cache, the memory, the URL and the report: the reduce/cache use `JfIdOf`/`NormaliseId` (at most 64
  characters, normalised), `PlaybackContent` accepts `mediaSourceId` only as 64 characters of `[A-Za-z0-9_-]` (`PlaybackUrl.bs:336-340,400-407`), while
  `JfIsSegmentId` allows 128 (`JfDevice.bs:472-479`). A source whose id fails the playable rule is not kept (so a version is never offered that would show
  the problem card), and ids compare in canonical form. The captions slice 2 note "the 64 versus 128 question disappears" is reopened by this.
- **A remembered version on a cache miss.** The reference applies a remembered version only while the item still offers it, which needs PlaybackInfo
  before play; Roku plays at D = 0. The rule: **a remembered version applies only on a cache hit; a miss plays the default and queues the fetch**, so a
  cold tune and a revisit can play different cuts. This is a declared deviation (the alternative, playing the remembered id blind, ends in a stream error
  and the problem card when that version is gone), and it also makes the memory rarely apply until next-item prefetch exists. The same rule holds for the
  carried audio language: the server default plays on a miss.
- **The schedule stays on the item's runtime** (`RunTimeTicks`; parity with the Fire TV lineup, CONVENTIONS.md). A version choice never feeds back into
  `src/source/core/`. Another cut has another length and the same millisecond is not the same scene, so: the re-play position is the schedule offset
  clamped to the chosen source's runtime. A shorter source ends early: the stream-ended path holds until the block ends (`LiveScene.bs:550-553`, then
  `airNow`). A longer one is cut at the block boundary **except while the transport is behind live**, where `onBlockTimer` returns early and the item
  plays on past its slot (`LiveScene.bs:806-809`): a longer cut extends that overrun. Accepted and noted; the clamp is tested for the behind-live case.
- **What the cache holds.** Today `none` means "no usable source or no text subtitle", and a source with no text streams becomes `none`
  (`PlaybackInfoReduce.bs`, `PlaybackInfoOfSource`: `streams.count() = 0` returns none; `PlaybackInfoCache.bs:80-88`). Once Audio and Version exist, an item with no subtitles but two audio tracks or two
  versions must cache its sources, so the kinds change (`source` with its facts, and `none` = no usable source) and `Subtitles  None` versus `...` is
  derived from the source's text streams. Named in the slice where it first matters (the audio slice below).
- **Caps.** At most 8 sources kept per item (the item-id source always, then the first 7 others in the server's order); per source the default indices
  and, per stream, index, kind, language, codec, layout and the four booleans; at most 32 audio and 32 text streams per source and 128 streams in total
  (about 4,000 small arrays at 32 cache entries is the ceiling on what crosses to the render thread, so the per-stream field list stays minimal); the
  cache's 32 entries stay. A security review of the wider reduce is part of that slice.
- **Registry budget (channel-wide).** The channel's registry is 32 KB after compression, shared by the session, the viewer's channel choices (up to 4,096 characters
  **per account**, `ViewerChoices.bs:36-38`, kept after sign-out, `:293`) and these stores, and the number of accounts is not bounded (about four
  accounts of channel choices alone can fill it). A full registry makes `SessionStoreWrite` clear the session on a failed write or flush
  (`SessionStore.bs:63-70`), which would stop the viewer staying signed in. A per-store character budget alone does not prevent that (earlier choices still
  take the space when a later session write runs), so: (1) before any non-session write, `roRegistry.GetSpaceAvailable()` must leave at least a fixed
  **reserve** (the largest session, with the 1024-character token cap `JfMaxSecretChars`, plus margin) or the write is refused; (2) the number of
  accounts kept per store is capped and the oldest evicted (`GetKeyList()`); (3) on a failed `SessionStoreWrite`, these stores are evicted and the write
  retried once before the session is cleared; (4) `ViewerChoices` is in the same budget table; (5) the subtitle, audio-language and version values are
  small fixed grammars with a character cap. The numbers come from the table when the store slice is planned. **The version memory is per account**: entries
  are keyed `serverId.userId` (the shared account-key helper) even inside one value and only the current account's are applied (otherwise account B on the
  same server would take A's remembered cut, and A's item ids would steer B's playback). `docs/session-storage.md` is updated: item ids are now kept
  after sign-out. Headless test: A remembers a version, B on the same server plays the default; the same A-then-B test for the audio store.
- **Deviations from the reference, written down.** The version memory is capped well below 200 and keyed per account in a shared budget; a remembered
  version and a carried audio language apply only on a cache hit; the Version chip is hidden while the sources are unknown and with one version, and never
  inserted while the row has focus (the reference shows it inert, B2.8); version rows describe the source, not the played stream; every choice is a
  re-play until a device shows otherwise (no proven Roku "instant" cell); `squeeze` is ASCII-aware and the 40-character rule counts cleaned characters;
  the track-title twin separation is its own late slice. Row labels, the edition name and the flags otherwise follow the reference.
- **Audio rows show what plays.** The master URL forces `AudioCodec=aac` and `MaxAudioChannels=2` (`PlaybackUrl.bs:362-364`), so a row reading
  "English 5.1 AC3" would describe the source, not the stream; the reference's rule is that the chips show what is actually playing. Audio rows therefore
  show language and the played layout. `PlaybackContent` has no `AudioStreamIndex` input (`PlaybackUrl.bs:295-298`): the audio slice adds it, accepted only as an Integer in 0..2^31-1
  formatted with `JfDigits`, the scene passing only an index among the chosen source's kept audio streams, absent meaning the parameter is left out (so
  default playback stays byte-identical); headless tests for a float, a string, a negative number, an index not in the list and a missing value. The
  same playable-id check applies where `ReportVisitNew` takes the source id and where `JfSubtitleUrl` gets it, and the source runtime used in reports and the
  position clamp is bounded to its validated range.

## Slices (the one authoritative list; each live on its own; both guardians on each exact head; no device runs)
1. **The actions row and a read-only Subtitles chip.** PR #133; the row holds one chip, nothing focusable.
2. **Stream flags**: `JfReadStream` reads `Title`, `DisplayTitle` and `IsHearingImpaired` leniently; the ported `TrackFlags` in the reduce (four booleans, the
   regexes compiled once); `isDefault` through the reduce; (`LanguageCodes.canonical` / `LanguageSame` in the task is NOT part of this slice as built: nothing reads a canonical language yet, so it comes back with chip slice 5, the persistence and carry slice that reads it, and `en-US` stays dropped until then); the forced-last
   sort uses the flags (the Off-with-forced rule is chip slices 4 and 5 work and does not exist yet). Visible: forced marking follows the reference. It comes before the picker so the forced semantics
   do not change after the picker ships.
3. **The forced default** for viewers with no preference, `Server default` and no carry match (its own behaviour change, needs `defaultSubtitleIndex`).
4. **Picker and a Subtitles choice for the item on air**: the focusable chip, the picker, the key table and `bannerOpen` ownership, the numbering
   fallback for twin rows, `retuneAt`, the retuning phase, the Off-with-forced rule, one builder that picks a track by index.
5. **Persistence and carry for subtitles**: the store and the registry budget (reserve, eviction), the carry at tune, the `Server default` row.
6. **Audio chip**: audio streams and `defaultAudioIndex` of the item-id source in the reduce, the cache-kind change, `AudioStreamIndex` on the master URL,
   the picker, the re-play, audio-language carry (hit only). Depends on slices 2, 4 and 5.
7. **Version chip**: the wider reduce (every other source, capped), the four invariant sites changed together, the playable-source-id rule, the edition
   name ported and cleaned, a version's bitrate for twins, subtitles from the PLAYING version, the chip hidden until known and with one version, the
   picker, the re-play with the chosen source, the per-account version memory (hit only), the fallback. **Depends on slice 6's cache-kind change**, so the
   order cannot be swapped. Plan note and a security review first.
8. **Track-title twin separation** (separable, droppable on review): lifts "the title stays in the task" for one cleaned field, as above.

## Device checks this adds (to #123, none now)
- Does `Video.audioTrack` switch among HLS audio renditions in the Jellyfin master (instant audio), or does the master carry only the chosen audio stream?
- Does a content re-play with `AudioStreamIndex` and `MediaSourceId` on the master URL keep the position within a second?
- Do two versions of one item play with each version's own `MediaSourceId` and its own subtitle URLs?
