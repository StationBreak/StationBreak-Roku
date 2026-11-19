# The Subtitles chip on the actions banner

Status: plan, revised after three crew:architecture plan reviews and one crew:security plan review (all CONCERN, nothing structural by the third; see
"Decisions from the third reviews" at the end for the last round). Reference read-only at `REFERENCE_COMMIT` (ea9c698): `docs/design/live-banner-and-tracks.md` (Part A "Select
banner", B2, B3, B4), `core/domain/.../tracks/TrackChoiceStore.kt`, `TrackCarry.kt`, `LanguageCodes.kt`, `data/settings/.../FileTrackChoiceStore.kt`. Phil's
decisions: `*` stays the guide; the picker is a banner chip like the reference's BannerActions `subtitles`, a PickerRow list of Off / each track /
Server default. Builds on captions slices 1 and 2 (`PlaybackSubtitles.bs`, `PlaybackInfoCache.bs`, `LiveScene.piTracksFor`).

## What exists, what does not
- Roku has only the passive `ChannelBanner` (OK shows it, hides itself after 4 s, nothing focusable). **There is no actions banner**: this adds its first
  row. Owner direction (Phil, 2026-11-19): the chips work the same on any device as on Fire OS, so the target is the reference's BannerActions **Audio,
  Subtitles and Version** chips, each behaving as on Fire OS (see "Parity with Fire OS" below). The row starts with the Subtitles chip alone (slice 1);
  Info / Last / Live are not part of this direction.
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
   `bannerOpen` state, see "Decisions from the third reviews": the banner machine owns Back while the row is open). The banner reports its own hide to the scene (a `closed` field) so a hidden banner never keeps focus.
   The linger is suspended while the picker is open. No Roku key for captions exists, so OK is the only way in. **The picker is bound to the item it
   was opened for**: every `playItem`, `stopStream` and `endSession` (the block timer, a sign-out, a stream error) closes it, and so does the banner closing by any route (below), so a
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
  `JfReadStream` is strict and shared with the library snapshot parse, so a strict read would add a new way for every Items/PlaybackInfo answer to fail. **Owner direction (via the orchestrator, 2026-11-19): port the reference's `TrackFlags`, do not invent a Roku rule.** The reference's flags are the
  server's own forced / hearing-impaired booleans plus case-insensitive word matches on the stream's `Title` and `DisplayTitle` (`commentar`; `\bsdh\b`,
  `hearing[\s-]+impaired`, `deaf`; `\bforced\b`; `audio[\s-]+descri`, `\bdescriptive\b`, `\bvisually[\s-]+impaired\b`). The match runs **in the task on the
  title text, and only the four booleans (`commentary`, `sdh`, `forced`, `description`) cross to the render thread**: the title stays in the task and is
  never logged. Which Jellyfin versions set `IsHearingImpaired` is unchecked; without it the title match still applies.
- **Vectors.** `TrackCarryTest`'s vectors are ported with the same inputs and expected values, (the title-dependent ones included, since `TrackFlags` is ported),
  except (a) none dropped, and (b) **Off over a forced default, whose expected value changes** from the reference's `ServerDefault` to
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
- The chip shows the offered track even while Roku's caption setting is Off (the reference's "chips show what is actually playing").

## Device checks this adds (to #123, none now)
- Up-front fetch of several `SubtitleTracks` and `Video.subtitleTrack` picking among them (an optimisation, not a prerequisite), and whether a
  `subtitleTrack` value turns rendering off.
- With `options` (`*`) opening the guide, how a viewer turns captions on or off: Roku Settings only? Does anything on the picture reach the system menu?
- A track chosen while the system caption setting is Off: nothing shows, and turning it On shows it without a re-play.
- With one track offered and Roku's caption language set to something else, does the platform still show it?
- The row and the picker at FHD and HD, inside the safe zone, readable over video.

## Not here
Info / Last / Live chips, a Roku captions key (none exists), a wider track cap and next-item prefetch (other captions slices).

## Decisions from the third reviews (architecture: CONCERN, "nothing here is structural"; security: CONCERN)
**Banner and Back (slice 1 and 2).**
- Closing the banner is ONE scene routine that clears the chip and picker state. It is called from the banner's own hide, from `openGuide` (which keeps
  the stream playing and sets `m.banner.visible = false` directly, `LiveScene.bs:825-838`) and from the Channels overlay (`LiveScene.bs:941`), so no
  route leaves the state stale. The `closed` field alone would not fire on those routes.
- The banner state machine owns **every key while the row is open** and returns "not mine" otherwise; `GuideSceneBack` stays unchanged and is consulted
  only when the machine passes. One tested table, not two that can drift.

**`retuneAt` (slice 2): the rules to write before building.**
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
  choice into a miss. Slice 2 names a builder that picks ONE track by index (`piTracksFor` returns only `all[0]`).

**Stored data (slice 3).**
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

**Slices.** The forced default (the default stream by index for no preference, `Server default` and no match) is its **own small slice**, before slice 2
or after it (it needs only `defaultSubtitleIndex`, already reduced), not part of persistence. Slice 3 is then the store, `isHearingImpaired`, the SDH
label, `isDefault` through the reduce and the carry at tune.

## Parity with Fire OS (owner direction, 2026-11-19)
Phil: the Subtitles chip should work the same on any device as on Fire OS, in the banner for the current stream, with an Audio chip and a Video (version)
chip for media with several versions. So the reference's behaviour (`live-banner-and-tracks.md` B2, B3, B4) is the default everywhere the platform
allows, and a Roku-specific choice is made only where it cannot. The first table maps each behaviour; the second lists what Roku cannot do the same way.

| Fire OS behaviour (reference) | Roku |
|---|---|
| Three chips on the Select banner: `Audio`, `Subtitles`, `Version`, each `Label  Value`; focus on open starts at Info | The same three, **Audio, Subtitles, Version**, in the row above the banner; the row's first focusable chip takes focus on open (no Info chip). **The Version chip is shown only when the item has more than one version** (Phil's wording; the reference shows it inert). One audio track: the Audio chip shows but is not focusable. No text subtitle: `Subtitles  None`, not focusable |
| OK on a chip opens its picker over it; Up/Down move; OK chooses; Back closes the picker, Back again the banner; linger suspended; Up/Down never flip while open | As planned above (explicit OK opens the row; bound to its item; the banner machine owns keys; one Back owner) |
| Subtitles rows: `Off` first, each track, last `Server default` | Same |
| Audio rows: language (or "Unknown"), flags, layout and codec | Language name from the table, flags from the ported `TrackFlags` (four booleans out of the task), layout and codec from fixed lists; **played** layout (below) |
| Version rows: resolution, codec, edition name | Resolution and codec from integers and fixed lists; the edition name ported from `versionRow`/`editionName`/`isFileName`, cleaned and capped (see below) |
| A choice re-tunes at the current position under snow with a label `SWITCHING AUDIO/SUBTITLES/VERSION` and a brief pause; the banner reopens on the chip; failure falls back with `Couldn't switch` | `retuneAt` and the retuning phase above, for all three; the label reads the same words on the banner during the phase |
| B3: audio and in-container text subtitle instant on direct play (a mid-play override); separate-file text subtitle, picture subtitle and version always re-tune; the label says which | Roku: **every choice re-plays** until a device shows an instant path (`Video.audioTrack` among HLS renditions, `Video.subtitleTrack` among offered tracks); a single `switchCost(...)` function decides, so the label and the behaviour cannot disagree, as in the reference. The device checks below set which rows become instant |
| Choices carry (B2.5/B2.6): audio and subtitle **language** (plus subtitles on/off and SDH) per account, kept across restarts, never written to Jellyfin; commentary, forced and audio-description tracks never carry; Off does not remove a forced default | Same rules, same store (`audio language`, `subtitles`, and the versions below), keyed `<kind>.<serverId>.<userId>` |
| **Version is remembered per item** (item id to source id, the most recent 200), applied whenever the item plays and **only while the item still offers that source**, otherwise the server's default version silently; choosing a version carries no track choice (the new version's audio and subtitles come from the carried languages); choosing the version that plays does nothing; failing to play it falls back to the previous one with `Couldn't switch` and remembers nothing | Same, in the same store, under the shared registry budget (the count is capped well below 200, see below). The default version stays the item's own id (today's master URL, unchanged); an alternate version plays with its source id as `mediaSourceId` |
| Interrupting choices carry a trailing "brief pause" label, or one heading when every row pauses | Same wording |
| `KEYCODE_CAPTIONS` / `KEYCODE_MEDIA_AUDIO_TRACK` open the pickers from the picture | **Roku's remote has no such keys and `*` is the guide (Phil)**: OK is the only way in |
| `Transcoding` shown while the route is a transcode | Not done until the route is known on the scene (the reduce does not keep it); a later addition if wanted |
| The banner always uses the dark token set; chips 28 dp, 2 dp radius, focused = accent fill | Roku draws its own row (black bar, label); the focused look is designed with the picker slice |

**What Roku cannot do the same way (flagged, with the default chosen):**
1. **Server text on screen: parity, with the cleaner and caps (owner direction, 2026-11-19).** CLAUDE.md and CONVENTIONS.md forbid *logging* titles;
   nothing forbids showing them (the banner already shows the programme title). The reduce's rule so far (`PlaybackInfoReduce.bs:12-15`) was that only
   validated codes and flags cross to the render thread. Phil's direction is "the same on any device as on Fire OS", and the reference's `versionRow`
   (`StreamLabels.kt`) reads `resolution · codec · name`. So this plan **ports `versionRow`, `editionName` and `isFileName` with the reference's vectors**:
   the name (the source's `Name`) is shown only when it says something more: not the resolution or codec words again, not the programme's or episode's
   title, and not a file name (an underscore, a `[tag]`, two or more dots inside words, a video file extension, or longer than 40 characters; "Director's
   Cut" and "Extended Edition" pass). **The name crosses to the render thread already cleaned and capped**: through the existing
   `JfSourceName`/`JfCleanName` (`JfItemsWire.bs:668-673`; no new sanitiser), at most the reference's 40 characters (a longer name is a file name and
   never crosses), shown as text only, **never in a URL, never logged**, never stored in the registry. The programme and episode titles `editionName`
   compares against are the scene's, so the verdict is the scene's, on the cleaned name. This **widens what crosses to the render thread** from validated
   codes and flags to one cleaned, length-capped string per source (at most 8 per item); the security review of the version slice covers it.
   Language rows likewise use the language table's names, flag words (`Commentary`, `SDH`, `Forced`, `Audio description`) and form words (`Text`,
   `Picture`); where twin rows read the same the reference tells them apart by a track's own title or a version's bitrate (`pickerTexts`, `informs`):
   ported with the same cleaner and cap, as a separate, last item of the picker slice, so it can be dropped on review if the track title is judged
   too much text from the server.
2. **Instant switching** depends on the device (checks below); until then every choice is a brief re-play.
3. **Commentary and audio-description tracks** are recognised as the reference does (above): the title match in the task, four booleans out. No
   Roku-specific rule.
4. **Remote keys** and **the `Transcoding` label**: as in the table.
5. **Roku's global caption setting** governs whether captions draw at all (certification 4.8); the chip states which track is offered. The reference's
   `CaptioningManager` rule has no Roku counterpart beyond that.

**What this changes in the data.** `PlaybackInfoReduce` keeps ONE source whose id equals the item id and drops everything else (captions slice 2's
deliberate rule: "no subtitles for versions whose ids differ" because the master URL did not choose a source). With a real version choice that rule is
gone: the reduce keeps **every source** (capped, ids validated as segment ids; resolution, codec and container as validated facts; the audio and
text subtitle streams of each, with their indices, languages, codecs and boolean flags), the cache stores them under the item, and the subtitle URLs
use the **chosen** version's source id (`JfSubtitleUrl` already takes a source id). The default version is still the item's own id, so a viewer who has
chosen nothing plays and captions exactly as today. This is a wider reduce and a bigger cache entry (the 32-stream cap becomes per source and a total
cap); it needs its own plan note in the data slice below and a security look (more server-shaped data kept: validated facts plus one cleaned, capped name per source).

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
  the problem card), and ids compare in canonical form. Slice 2's note "the 64 versus 128 question disappears" is reopened by this.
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
  (`PlaybackInfoReduce.bs:71-73`, `PlaybackInfoCache.bs:80-88`). Once Audio and Version exist, an item with no subtitles but two audio tracks or two
  versions must cache its sources, so the kinds change (`source` with its facts, and `none` = no usable source) and `Subtitles  None` versus `...` is
  derived from the source's text streams. Named in the slice where it first matters (the audio slice below).
- **Caps.** At most 8 sources kept per item; per source only the default indices and, per stream, index, kind, language, codec, layout and boolean flags
  (no `DisplayTitle`, path or name unless the owner chooses the cleaner above); at most 32 audio and 32 text streams per source and 128 streams in total
  (about 4,000 small arrays at 32 cache entries is the ceiling on what crosses to the render thread, so the per-stream field list stays minimal); the
  cache's 32 entries stay. A security review of the wider reduce is part of that slice.
- **Registry budget (channel-wide).** The channel's registry is about 16 KB, shared by the session, the viewer's channel choices (up to 4,096 characters
  **per account**, `ViewerChoices.bs:36-38`) and these stores, and sign-out keeps the choices, so the number of accounts is not bounded. A full registry
  makes `SessionStoreWrite` clear the session on a failed write or flush (`SessionStore.bs:63-70`), which would break sign-in. So the stores share ONE
  budget table: the subtitle, audio-language and version values are small fixed grammars with a character cap, the version memory is capped across all accounts in one value (200 entries of two ids per account would not fit, so the count is set from the
  table, with the version memory the first to give way), the number of accounts kept is capped, and these writes never run before or in place of a session write. The
  numbers are fixed when the store slice is planned, from the table, not now.
- **Deviations from the reference, written down.** Row labels follow the reference's (edition name through the cleaner and the 40-character cap; flags from `TrackFlags`), so there is NO
  deviation there; the version memory is capped well below 200 and shared
  across accounts; a remembered version and a carried audio language apply only on a cache hit; **the Version chip is hidden while the sources are
  unknown and with one version, and never inserted while the row has focus** (the reference shows it inert, B2.8); every choice is a re-play until a
  device shows otherwise (B3 has no proven Roku "instant" cell), so the B2.7 single "brief pause" heading is used now and a `switchCost(...)` function
  arrives with the first instant cell (until then it would be a constant).
- **Audio rows show what plays.** The master URL forces `AudioCodec=aac` and `MaxAudioChannels=2` (`PlaybackUrl.bs:362-364`), so a row reading
  "English 5.1 AC3" would describe the source, not the stream; the reference's rule is that the chips show what is actually playing. Audio rows therefore
  show language and the played layout. `PlaybackContent` has no `AudioStreamIndex` input (`PlaybackUrl.bs:295-298`): the audio slice names that contract
  change and its validation test.

## Slices, revised for the three chips (each live on its own; both guardians on each exact head; no device runs)
1. **The actions row and a read-only Subtitles chip.** In review (PR #133); unaffected by this direction: the row holds one chip, built so the other two
   are added beside it, nothing focusable.
2. **Picker and a Subtitles choice for the item on air**: focusable chip, the picker, the key table and `bannerOpen` ownership, `retuneAt`, the retuning
   phase, the Off-with-forced rule, `switchCost`. (As above.)
3. **The forced default** for viewers with no preference (its own behaviour change).
4. **Persistence and carry for subtitles**: the store, `LanguageCodes` (+ `LanguageSame`), SDH flag, carry at tune, the `Server default` row.
5. **Audio chip** (live on its own): the audio streams and `defaultAudioIndex` of the item-id source in the reduce (the parser already reads
   `DefaultAudioStreamIndex`, `JfItemsWire.bs:692`), the cache-kind change above, `PlaybackContent`'s `AudioStreamIndex` input, the picker, the re-play
   with the chosen audio stream, audio-language carry (hit only) in the shared store.
6. **Version chip** (live on its own): the wider reduce to every other source (capped), the four invariant sites changed together, the playable-source-id
   rule, subtitles from the PLAYING version, the chip hidden until known and with one version, the picker, the re-play with the chosen source, the
   per-item memory (hit only; the shared budget), the fallback. Plan note and a security review first.

The earlier slice that widened the reduce alone is gone: nothing would read it, and an alternate source never plays without a version choice.

## Device checks this adds (to #123, none now)
- Does `Video.audioTrack` switch among HLS audio renditions in the Jellyfin master (instant audio), or does the master carry only the chosen audio stream?
- Does a content re-play with `AudioStreamIndex` and `MediaSourceId` on the master URL keep the position within a second?
- Do two versions of one item play with each version's own `MediaSourceId` and its own subtitle URLs?
