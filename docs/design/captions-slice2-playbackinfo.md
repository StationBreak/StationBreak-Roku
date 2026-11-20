# Captions slice 2: PlaybackInfo around a tune (design note, for review before code)

Status: proposal, revised twice after crew:architecture and crew:security plan reviews (CONCERN both rounds; their findings are settled below)
and after the device spike (the sidecar route works; see "Evidence"). Slice 1 (#121) is the pure `PlaybackSubtitleTracks(address, itemId, source)`;
it needs a parsed PlaybackInfo source. This note decides how that source reaches a tune. Roku and Jellyfin points not marked as measured are from
search summaries and the repo's code.

## Evidence: the sidecar route works on a Roku (spike)
A throwaway synthetic channel (branch `spike/subtitle-headers`, never merged; fake-literal headers, no Jellyfin, no token) played an HLS clip with
`content.HttpHeaders = ["X-SB-Spike: 1", "Authorization: ..."]` and one WebVTT `SubtitleTracks` sidecar. The server noted only yes/no per header.
Result on that Roku, across two runs of each route: **every** request carried both headers on every kind (master, segment, sidecar `.vtt`, HLS
master, HLS variant, HLS segment, HLS subtitle playlist, HLS subtitle segment). With the system caption setting On, the **sidecar route rendered the
caption** (a cue was visible) and the **HLS-rendition route did not** (the playlists and segments were fetched with the headers, no cue appeared in six
screenshots, no error was shown). So `ContentNode.HttpHeaders` reaches the `SubtitleTracks` fetch and a sidecar authenticated by the header (no
token in the URL, ADR-0016) works; subtitles inside the HLS playlist, which would also have needed a change to the master URL, did not render here.
Slice 2 is designed on the sidecar route, the reference's own, with **no change to the master URL or its golden vectors**. The record is
`docs/spikes/roku-subtitle-headers.md`. One firmware, one synthetic clip: the device checklist keeps what it did not settle.

## What happens today
- A flip sets `m.channel`, then waits the settle timer (0.4 s, `LiveScene.xml`). Guide tunes, Channels tunes, the launch and a transport
  go-live/catch-up call `emitTuned` -> `airNow(.., tuning=true)` directly; a block change or an item's end calls `airNow(.., false)`.
- `playItem` builds the master URL **from the item id alone** (`mediaSourceId = itemId`: "the reference takes it from PlaybackInfo, which also
  covers items with several versions (follow-up)"), sets the ContentNode and plays, in one call. **No network call before the picture's own
  request.** A tune skips the 5 s minimum start gap (`PlaybackMinStartGapMs`) by design.
- A Task's function is not interrupted by `control = "STOP"`: replacing a node does not stop its request. `ResultGate` checks a result against what
  the scene is doing now; `newAttempt` unobserves a node before dropping it (CLAUDE.md).
- `JfReqPlaybackInfo` (POST `Items/{id}/PlaybackInfo`, device profile as body, token only in the Authorization header), `JfParsePlaybackInfo`
  (type-strict; 32 sources, 256 streams per source, 1 MiB body) and the `"playbackInfo"` parser exist and are headless-tested. A request may ask
  for a 1 to 30 s wait (`timeoutMs`); the default is 30 s.
- Tasks launched by the scene read the **stored session themselves** (`ReportTask`, `SnapshotTask`): no token on a node field, and they re-check
  `JfSessionSame` against the store before each call. `JellyfinTask` instead takes the session on a field and does no such check.

## What the reference does (`PlaybackResolver.resolve`)
One `PlaybackInfo` call per play, **before** the URL: send the device capabilities, the start and an audio/subtitle override; choose one source
(a version the caller chose if the answer has it; otherwise `choose()` picks the largest direct-play source that fits, else the first direct-play one, else the first); choose the route; on an HLS route an embedded text subtitle is fetched as a WebVTT
sidecar (ADR-0016, update 2026-10-22). A second call only applies carried language preferences (not ported: no stored track preferences here).
The code read for this note asks the server on every play and keeps no per-item cache (callers not read); an app with an in-app spinner can afford it.

## The cost, and why this port cannot copy the order
A live channel's tune is "flip and see a picture": a round trip before the picture is flip time. PlaybackInfo is a POST with a device profile of
several KB, and on a cold library it may take seconds (to be measured). The reference's order adds one round trip to every tune, and up to the
timeout on a hung server.

## Options
| | what | added time to a tune | captions on a tune |
|---|---|---|---|
| A | fetch, then play (the reference's order) | one round trip every tune; up to the wait on a failure | always |
| B | play now; fetch in parallel; attach tracks when the answer lands | none | only if a playing content can gain `SubtitleTracks` (unverified; may restart the picture) |
| C | **cache + early fetch (recommended)** | none on a hit; on a miss, at most D (and D may be 0) | on a hit, and on a miss that answers within D |
| D | skip PlaybackInfo: `GET Items/{id}?Fields=MediaSources`, every text stream a sidecar | one lighter call | needs a new parser; loses the server's delivery facts; diverges from the reference |

**C**: the settle window hides most of the round trip. A flip already waits 0.4 s; a fetch started after a short quiet period inside that window
usually answers before the picture would start. Misses are guide jumps, a cold launch, a slow or down server, and a block change not prefetched.

## Design (C)

### 1. The cache (pure, `src/source/playback/PlaybackInfoCache.bs`, headless)
- Keyed by **the item id the client asked for** (the answer carries none), never by anything from the answer. The guarantee that nothing crosses
  accounts is carried by two things together: the clear at the top of `endSession`, and the scene-side answer gate (`ResultGateSameSignIn`); the
  cache also stores the session fingerprint (`ResultGateFingerprint`) and treats another fingerprint as a miss and clears itself, as defence in
  depth. Tests: account A stores, account B looks up: a miss.
- Holds a **reduced** entry only: for a usable source its `id` and its subtitle streams (`kind`, `index`, `codec`, `language`, `isForced`,
  `delivery`, and since the chip's stream-flags slice `isDefault`, `commentary`, `sdh`, `description`: `docs/design/subtitles-chip.md`) with `defaultSubtitleIndex`. `kind` stays (`JfSubtitleUrl` needs it). `language` is kept only as a 2 or 3 letter code, else invalid (the
  server's text never reaches a track field). Never `name`, `transcodeReasons`, a path, a URL, a token or the answer's `playSessionId` (dropped on
  purpose: the master URL contract does not change). At most 32 entries (oldest out), 10 minute lifetime.
- **Three kinds of entry:** a source with subtitles; **"no subtitles"** (an answer with no usable source, or whose source id is not the item id, or
  no text subtitle) stored for the full lifetime, so an item without subtitles is not asked again every minute; and a **failure** (timeout, error)
  remembered for about 1 minute so an item that keeps failing is not waited on at every tune.
- All lifetimes and gaps use one monotonic millisecond clock passed in by the caller (`m.checkClock.TotalMilliseconds()`, the `roTimespan` the
  session check uses); `clockNowMs` is wall-clock whole seconds and is not used for them. `TotalMilliseconds()` is a 32-bit integer and goes negative after about 24.8 days of uptime (the session check shares this limit), so the cache treats `now < storedAt` as expired.
- Cleared at the **top** of `endSession` (before its mode branches, next to `stopReporting`); that also covers a sign-in replaced by another
  (`onSessionChanged` calls `endSession`).

### 2. The fetch: a thin `PlaybackInfoTask`
- It **reads the stored session itself** with the **read-only** reader `taskStoredSession`/`taskSessionStill` (first `ReportTask.reportSession`/`reportSessionStill`; now `source/platform/TaskSession.bs`) (not `SnapshotTask.storedSession`, which calls `SessionStoreDeviceId` and can write and flush the registry: a background fetch must never write the store). Slice 1 moves those two into one shared task-side script used by `ReportTask` and `PlaybackInfoTask` (no third copy). No token on a field and the scene never builds a `bound` session. Before **every send** it requires both
  `JfSessionSame(started, storedNow)` and `TaskSceneSignedIn(started)` (first `ReportServerSignedIn`) (the token in `m.global.session` equals the stored one: sign-out sets the
  global to `{}` even when the registry clear fails, so a store-only comparison is not enough), and it checks a `cancel` field that `endSession` sets
  (the `SnapshotTask.cancel` pattern). A node queued before a sign-out sends nothing. It builds `JfReqPlaybackInfo` from `{ itemId }` and reuses
  `JfRunCall`. `timeoutMs` 3000.
- **Concurrency bound (Task threads cannot be stopped):** at most **one running node, app-wide**, with the **latest wanted item** pending (fetched
  unconditionally when the node ends, unless it is by then a hit or a remembered failure) and a **1 s minimum gap** between starts. A landing on
  the item already being fetched keeps that fetch. The scene **keeps the node reference after teardown**: the slot is busy while `held <> invalid and held.state = "run"`, tested lazily whenever a start is wanted (a node that has ended is released then). Only the current node is observed, to dispatch the pending item; a dropped node is unobserved and its result ignored. So it is **one running node at a time, app-wide** (not "per session"), even across a sign-out. The pure scheduler's tests include: a dropped node still running means no start. An outsider flooding flips or deep links cannot cause more than about one
  authenticated PlaybackInfo POST per second.
- **The answer is reduced in the task**, by a pure, headless-tested `PlaybackInfoReduce(askedItemId, parsed)`: the task's `result` field carries only `{ entry kind, reduced source }` or a failure reason, never the full parse (up to 32 sources x 256 streams, `name`, `transcodeReasons`, `playSessionId`), which would be an expensive copy onto the render thread and data this plan promises not to keep. The scene keys the entry by its own record of the item it asked for. `PlaybackInfoReduce` picks the source whose id equals the asked item id, compared with the canonical id function (`CanonicalId`/`JfSame`), not raw `=`; passes the stream `delivery` of an embedded text track so slice 1's `PlaybackSubtitleTracks` can treat `IN_STREAM` as a sidecar (`JfSubtitleUrl` accepts only `SEPARATE`; the test covers an `IN_STREAM` text track); and validates `language`.
- A **late answer from a replaced or stale sender is dropped** (unobserved, as `newAttempt` does). Not stored.
- The request asks for: the item's `userId` (from the session), `startMs` 0, `forceTranscode` false, **no audio or subtitle index** (so the server
  applies the user's own preferences and reports `DefaultSubtitleStreamIndex`). This channel always plays HLS, so slice 1 treats an embedded text
  subtitle as a sidecar whatever delivery the server computed for a possible direct play.
- Alternative considered: a long-lived worker task (`ReportTask`'s port loop) would make "one thread" structural. Not chosen: the pure scene-side
  scheduler keeps the pending/gap state testable headless; the choice can be revisited in review.
- It runs **only in session mode with a ready lineup**: synthetic, stand-in and demo modes never start it.

### 3. When it starts
- After a **150 ms quiet period** following a landing on a channel (inside the 0.4 s settle window), for the item on air there.
- On **any `playItem` miss** (a block change or an item's end, a transport go-live or catch-up, a guide, Channels or launch tune): the fetch is queued
  so a revisit within the block hits. Guide, Channels and launch tunes call `playItem` synchronously, so while D = 0 a fetch started by them can only
  serve a **later** visit; the viewer sees captions from the second visit of an item.
- A later slice adds **once per block, for the tuned channel only**, 30 s before the block ends, the next scheduled item (a one-shot Timer armed when
  the block starts), under the same one-running rule; a landing fetch wins the slot.
- All starts go through the same slot and gap.

### 4. Tune (`playItem`): a hit, and (later) a bounded wait
- **First behaviour:** look up the cache; a **hit** builds the tracks and plays at once; a **miss** plays exactly as today (D = 0) and queues the fetch.
- **The bounded wait (a later slice, after the device measurement)** is a pending-tune state and must be designed as one: a pure decision
  `PlaybackInfoWait` (hit / wait / play now) with explicit inputs. Captured: the session fingerprint, the item, the block. When the wait ends
  (answer or a Timer of D): re-run `activeSession()`, the channel and `PlaybackWhatNow` (the block may have changed), never reuse the captured
  `what`. Cancelled by: another flip or `onSettled`, `onBlockTimer`, `onGuideAction`, `onChannelsEffect`, a transport go-live/catch-up,
  `endSession`, `dropLineup`, `stopStream` and the video's `finished`. `m.lastStartMs` and `m.air` are set when the picture starts, not at the wait.
  Only a **tune** (`tuning=true`) waits; a block change or item end uses the cache only. Worst case with a landing fetch and D, a cold flip is about
  0.15 + 0.4 + D. D is chosen after the measurement and may depend on the device's caption setting being on (unverified).
- **Any failure, refusal, timeout or an answer with no usable source: play without subtitles, the master URL exactly as today.** Never an error card.

### 5. One address, one source, one builder: the master URL does not change
- **A cached source is used only when its id equals `itemId`.** Otherwise the entry is "no subtitles". So `PlaybackContent` keeps
  `mediaSourceId: what.itemId` and the master URL stays **byte-identical to today on every path**; hit and miss always play the same version
  (runtime and the schedule's maths depend on it); the 64 versus 128 source-id length question disappears (`itemId` is 32 hex). Items with several
  versions whose ids differ from the item id get no subtitles for now. **This is a deliberate difference from the reference**, which chooses a source;
  a version picker would lift it. **Superseded (2026-11-19, owner direction):** the chips follow Fire OS, so a real version choice is planned (docs/design/subtitles-chip.md, "Parity with Fire OS"); the reduce then keeps every other source, changing the four id sites together (the reduce, the cache, `playItem` and reporting), and this rule goes away in that slice; the 64-versus-128 source-id question is reopened there. Until that slice ships it stays as written.
- The subtitle URLs use `JfSubtitleUrl` with the address parsed from the **same** `session.baseUrl`. Slice 1 of the list adds the test that
  `JfParseAddress(session.baseUrl)` and `PlaybackBaseUrl(session.baseUrl)` agree on the origin and path, on the inputs `PlaybackBaseUrl` accepts and
  `JfParseAddress` repairs (default port, trailing slash, subpath).

### 6. Tracks
- `PlaybackSubtitleTracks` takes a **cap**, and duplicate indices are dropped. **Slice 1 of the list ships ONE track** (the first in its order: the
  full default, else the first full track, forced last), because whether the platform fetches **all** `SubtitleTracks` URLs up front (one server
  extraction each for embedded text) is unmeasured. This differs from the reference, which sends the server's chosen subtitle; widening the cap (to
  4, then 16) waits for that device check.
- A default subtitle that is a **picture** codec gives no track. When the server's default is a forced text track, set `Video.subtitleTrack` to it
  after play (a later slice).

## Failure and cancellation
- Timeout, HTTP error: play without subtitles; remembered for a minute; never retried on a tune.
- **`SessionExpired` from this task** is a background call the viewer did not ask for: it goes to `startSessionCheck` (the player-error path), never
  signs anyone out directly. The scene-side answer gate decides whether it counts at all: sender current, `ResultGateSameSignIn` (the fingerprint at
  the ask equals the one now) and `sessionActive`; tested A then B (a late 401 for account A must not touch account B). The task's own "not sent" outcome (the store changed, or `cancel`) has its **own reason**, distinct from a 401: `SnapshotTask` reports both as `SessionExpired`, which must not be copied; the gate test covers it.
- **Teardown** (`stopPlaybackInfo()`, called from `endSession` next to `stopReporting`/`stopSessionCheck`, and from `dropLineup`): unobserve the running
  node, set its `cancel`, clear the pending item (the **min-gap state is kept**: clearing it weakens the one-per-second bound for nothing, since the held node already blocks), stop the 150 ms quiet timer and (later) the prefetch timer. `endSession` also
  clears the cache; `dropLineup` does not.
- Fast flips: the pending item is replaced; the running node finishes (one request); its answer is gated.
- Nothing is logged (CONVENTIONS.md): no request, answer, id, URL or title; only fixed words and counts through `JfDebugTrace`.

## Security
An authenticated POST whose answer is server-parsed. Token only in the Authorization header, read by the task from the store, checked against the
store and the global session and a `cancel` flag before every send; body = the device profile (no credential), to the session's own origin. The
answer passes `JfParsePlaybackInfo` and `JfSourceOf` (type-strict; source and stream counts capped) and only validated ids, indices, a 2 or 3 letter
language, codec and delivery names reach a URL or a track field. The server never supplies a URL we use (`DeliveryUrl` and `Path` are never read).
**Never** a token or `api_key` in a subtitle URL, never `DeliveryUrl` as a fallback, subtitle URLs only from the session address (ADR-0016).
**What is and is not bounded:** PlaybackInfo POSTs: one running, at most about one per second. Sidecar fetches: **one track per hit** in slice 1 of
the list (the cap above). Tunes themselves have no rate limit (they skip `PlaybackMinStartGapMs` by design), so an outside flip flood between cached
channels is bounded by that one track, not by this design; the up-front-fetch device check **gates widening the cap**. Memory: the 1 MiB figure is a
parse cap, not a read cap (`JfTransfer` reads the whole body); that is the existing transport's limit and this plan does not claim to bound it.
The spike measured that the platform sends the content's `HttpHeaders` on a `SubtitleTracks` fetch (one firmware), so the sidecar carries the token
in the header only and the same origin rule applies as for the master playlist and segments; a refused fetch is just no captions.
Reported by the #123 device batch (counts only, a Streaming Stick on firmware 15.3.4; "Device findings" below), verbatim: "on a cross-origin redirect of the sidecar URL, Authorization
is dropped and custom headers are kept (same for roUrlTransfer)". So Authorization is dropped on a cross-origin redirect, for the Video platform's sidecar fetch and, per the "(same for
roUrlTransfer)" remark, for `roUrlTransfer`, the transport of every token call (prefetching adds up to one per second while the viewer surfs). **Which kind of origin change the rig
made (host, scheme or port) is NOT recorded**, so none of the three is established; an older libcurl kept credentials when only the scheme or port changed. Whether the "(same ...)"
remark also covers the custom-headers half for `roUrlTransfer` is not stated; do not rely on it. Do not treat "Redirected" as protection beyond what was measured.

## Slices (no dead code: each is visible)
1. **Cache + task + landing and miss fetch**, with `SubtitleTracks` (**one track**) on a **cache hit only** (D = 0), `mediaSourceId` unchanged: the
   pure cache, the one-running/pending/min-gap scheduler (pure, headless), the gate decision in `ResultGate.bs` (reusing `ResultGateSameSignIn` and
   `ResultGateFingerprint`, covering `SessionExpired` A then B), `stopPlaybackInfo`, the thin task, the origin-equality test.
   crew:architecture and crew:security.
2. **Next-item prefetch** so a block change is a hit. Gated on the redirect check in the Device checklist below: treat it as UNMET until a device run records which origin change (host, scheme, port) drops Authorization for `roUrlTransfer`, or the owner decides that the unrecorded "cross-origin" evidence is enough.
3. **The bounded wait on a miss**, after the device measurement: `PlaybackInfoWait`, the pending-tune state and its cancel paths.
4. **Wider track cap** (after the up-front-fetch check) and **the forced default** (`Video.subtitleTrack`).

## Device checklist (before the later slices rely on it)
- Does **`roUrlTransfer`** (the transport of the PlaybackInfo and every token call) forward the Authorization header across origins on a redirect? The #123 batch reported (see the verbatim sentence above) Authorization dropped on a cross-origin redirect, "same for roUrlTransfer", without recording the kind of origin change; so this gate for the **next-item prefetch slice** (prefetch adds token calls while the viewer surfs) stays **unmet** until a run records the host, scheme and port cases (the same host over http, another port, another host), or the owner decides the evidence is enough.
- PlaybackInfo round trip on this server, warm and cold (sets D, and whether waiting is worth it).
- ~~Can a playing content gain `SubtitleTracks`, or must they be set before play?~~ Settled: tracks must be set before play ("Device findings" below).
- Does the platform fetch all `SubtitleTracks` URLs up front when there are several (server extraction cost)? **Gates widening the cap.**
- ISO 639-2 B vs T language codes (`fre` vs `fra`).
- The script set slice 1's component XML must include: `CanonicalId`, `JfAddress`, `JfErrors`, `JfAuth`, `JfDevice`, `JfRequests`,
  `PlaybackUrl`, `PlaybackSubtitles` (plus the cache and task scripts); bsc's scope check catches a miss.

## Decisions left for the owner
1. D, the longest a tune may wait for subtitles on a miss (decided after the measurement; 0 until then). A larger D means more flip time on a cold
   server; 0 means captions only on a cache hit.
2. Whether the wait applies only when the Roku caption setting is on.
3. Items whose versions have ids other than the item id get no subtitles until a version picker exists: acceptable? (Answered by the owner's parity direction: a version choice is planned, subtitles-chip.md.)

## Device findings and the decisions they led to (the #123 batch, 2026-11-19; no device needed to decide)
Counts and timings only, from the owner-approved run on one firmware (a Streaming Stick, 15.3.4). See also `docs/spikes/roku-subtitle-headers.md`.

1. **Tracks must be set before play** (the spike: a track added to content that is already playing fetches nothing, and playback sat at 0 % buffering).
   The scene obeys it by construction: `SubtitleTracks` is set in exactly one place in the code (`.bs`), `playItem`, in the content's single `update()` call before
   `m.video.content` is set. Section 6o checks exactly that (the name, case-insensitive, once over `src/components` and `src/source`; one `update(` in
   `playItem`; the order), and that the scene has no `print` and traces neither the content, the fields nor the tracks (they hold the sidecar URL and the
   Authorization header). **A late PlaybackInfo answer is never applied to the picture that is already playing** (that is the design: a miss plays without a track and the answer
   serves the next tune of that item). A re-play with a track is the picker slice's `retuneAt`.
2. **The late sidecar GET after a flip to a never-visited channel (#136) is neither a retry nor a late track set.** For a single flip from rest: a flip wants
   the item on air after the 150 ms quiet period (`piWantOnAir`) and the tune follows at the 0.4 s settle, so the PlaybackInfo POST starts about 0.25 s
   before the tune. When the answer is in before `playItem` runs, that first air of the channel is a cache **hit**: `SubtitleTracks` is set before play and
   the platform fetches the sidecar a few hundred milliseconds after the picture starts (0.6 to 0.8 s after the POST). After the launch tune there is no
   earlier want, so the first air is a miss (no track, no GET); that is the difference seen. The lead shrinks after a start in the last second and is lost when the start was under about 0.6 s
   before the flip (surfing: it pushes the next start past the tune, so that landing is a miss), and a busy slot is polled every second, and a deep
   link or a guide tune has no earlier want either (misses, like the launch). The scheduler allows at most one PlaybackInfo POST per second across the whole app and none for an item already cached (a hit or a remembered failure), and the
   app never fetches a sidecar itself; the GET is the platform's, and nothing in the app can send it later than play. Whether the platform retries a
   sidecar fetch is not something the app can see (see item 4: two GETs per hit are recorded and unexplained); the cue appearing about 5 s after one tune
   is the platform's fetch and parse (or the cue's own time), not an app timer.
3. **Authorization is dropped on a cross-origin redirect of the sidecar URL; custom headers are kept (#137).** A sidecar behind a redirect is then
   refused by the server. The batch comment's "finding 4" (not this note's item 4) also says "(same for roUrlTransfer)"; this paragraph is about the Video platform's sidecar fetch, and the prefetch gate (Device checklist) stays unmet until the origin change is recorded or the owner decides. The app is **designed** so that this means no captions for that stream: it sets no error card for it (the error branch of
   `onVideoState` reacts only to the video's own `error` state, and the spike showed a refused sidecar as "no captions, nothing else"), never retries (the app
   does not fetch sidecars), and never logs a URL (6o above). **Unverified on a device:** that a refused sidecar never raises the video's `error` state (it would
   stop the stream, show the problem card and start a session check). **Which origin changes the batch exercised is not recorded** (host, scheme or port; the firmware was 15.3.4): add "a redirect to another host, to the same host over http, and to another port" to the next device run (an older libcurl kept credentials
   when only the scheme or port changed). **Invariant that other code now relies on: the token goes only in the `Authorization` header, never in a custom
   header** (custom headers survive a redirect); `PlaybackContent`'s `httpHeaders` is exactly one `Authorization` entry (`tests/playback.test.brs` and 6o pin it).
4. **With system captions Off the platform still fetches the sidecar, 2 GETs on a hit, although no cue shows (#137).** Two GETs for one track is itself
   unexplained (a platform retry or a double fetch; the count with captions On was not recorded here): an open device check, with the count with captions On.
   Decision: **keep offering the track** (accept the fetch). The reason is the viewer who turns captions On while this item plays (from Roku Settings; the
   remote's options key opens the guide here): the track must be on the content before play and cannot be added later (item 1), so skipping it when the
   global mode reads Off would leave that viewer without captions until the next tune. ("On instant replay" and "When mute" are separate modes from Off, so
   they are not an argument either way.) The cost is one small sidecar request per hit (two per hit as measured) to the session's own server, with the same
   header as every other request, and the server's extraction of an EMBEDDED text subtitle, once per item (the server caches the result). **Owner point:**
   skip the track when the global mode reads Off (`roDeviceInfo.GetCaptionsMode()`, unverified) to save that cost, at the price above.
