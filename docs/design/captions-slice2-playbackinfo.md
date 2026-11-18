# Captions slice 2: PlaybackInfo around a tune (design note, for review before code)

Status: proposal, revised after crew:architecture and crew:security plan reviews (both CONCERN on the first draft; their findings are settled below)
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
(the preferred one if the answer has it, so a version is stable); choose the route; on an HLS route an embedded text subtitle is fetched as a WebVTT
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
- Bound to the **session fingerprint** (`ResultGateFingerprint`: base URL, device id, server id, sign-in serial). `Lookup`/`Store` under another
  fingerprint is a miss and clears the cache. Keyed by **the item id the client asked for** (the answer carries none), never by anything from the answer.
- Holds a **reduced** source only: `id`, `defaultSubtitleIndex`, and subtitle streams (`index`, `codec`, `language`, `isForced`, `delivery`).
  Never `name`, `transcodeReasons`, a path, a URL or a token. At most 32 entries (oldest out), 10 minute lifetime. Tests: account A stores, account B
  looks up: a miss.
- **Failures are remembered** for about 1 minute (a short "no answer" entry), so an item that keeps failing is not waited on at every tune.
- Cleared at the **top** of `endSession` (before its mode branches, next to `stopReporting`), which also covers a sign-in replaced by another
  (`onSessionChanged` calls `endSession`).

### 2. The fetch: a thin `PlaybackInfoTask`
- It **reads the stored session itself** and re-checks it with `JfSessionSame` just before sending, the `SnapshotTask`/`ReportTask` pattern. No
  token on a field; the scene never builds a `bound` session. A node queued before a sign-out sends nothing. It builds `JfReqPlaybackInfo` from
  `{ itemId }` and reuses `JfRunCall` (not a new parser). `timeoutMs` 3000.
- **Real concurrency bound (Task threads cannot be stopped):** at most **one running node**. While it runs, the scene keeps only the **latest wanted
  item id** as pending; when the node ends, a pending item that differs and is still wanted is fetched next. A **minimum gap** between starts
  (1 s). A landing on the item already being fetched keeps that fetch. So an outsider flooding flips or deep links cannot cause more than about one
  authenticated POST per second, and never two threads.
- A **late answer from a replaced or stale sender is dropped** (the node is unobserved, as `newAttempt` does). It is not stored. With the bound
  above a non-current sender should not occur anyway.
- The request asks for: the item's `userId` (from the session), `startMs` 0, `forceTranscode` false, **no audio or subtitle index** (so the server
  applies the user's own preferences and reports `DefaultSubtitleStreamIndex`). This channel always plays HLS, so slice 1 treats an embedded text
  subtitle as a sidecar whatever delivery the server computed for a possible direct play.

### 3. When it starts
After a **150 ms quiet period** following a landing on a channel (inside the 0.4 s settle window), for the item that is on air there. Guide and
Channels tunes and the launch start it at once. Also **once per block, for the tuned channel only**, 30 s before the block ends, for the next
scheduled item (a one-shot Timer armed when the block starts), under the same one-running rule; a landing fetch wins the slot.

### 4. Tune (`playItem`): a hit, and (later) a bounded wait
- **Slice order puts the wait last.** First behaviour: look up the cache; a **hit** builds the source's tracks and plays at once; a **miss** plays
  exactly as today (D = 0). The viewer sees captions from the second visit of an item, and on a prefetched next item.
- **The bounded wait (a later slice, after the device measurement)** is a pending-tune state and must be designed as one: a pure decision
  `PlaybackInfoWait` (hit / wait / play now) with explicit inputs. Captured: the session fingerprint, the item, the block. When the wait ends
  (answer or a Timer of D): re-run `activeSession()`, the channel and `PlaybackWhatNow` (the block may have changed), never reuse the captured
  `what`. Cancelled by: another flip or `onSettled`, `onBlockTimer`, `onGuideAction`, `onChannelsEffect`, a transport go-live/catch-up,
  `endSession`, `dropLineup`, `stopStream` and the video's `finished`. `m.lastStartMs` and `m.air` are set when the picture starts, not at the wait.
  Only a **tune** (`tuning=true`) waits; a block change or item end uses the cache only (it was prefetched).
  Worst case today 0.4 s; with a landing fetch and D, a cold flip is about 0.15 + 0.4 + D. D is chosen after the measurement, and may be
  conditional on the device's caption setting being on (unverified).
- **Any failure, refusal, timeout or an answer with no usable source: play without subtitles, the master URL exactly as today
  (`mediaSourceId = itemId`).** Never an error card; a failed PlaybackInfo is not a playback problem.

### 5. One address, one source, one builder
- **Source choice:** the source whose id equals `itemId`, else the first (the reference's `prefer`), so hit and miss play the **same version**
  (runtime and the schedule's math depend on it).
- The source id must pass `PlaybackIdOk` (64) when stored (`JfSourceOf` accepts 128); otherwise, and for an answer with no sources, the item plays
  with `mediaSourceId = itemId` and no subtitles.
- **`PlaybackContent` stays the master-URL builder** (its golden vectors and Roku limits; `JfHlsUrl` adds an audio index and a different shape, and
  moving to it would change the master contract). It takes `mediaSourceId` from the source. The subtitle URLs use `JfSubtitleUrl` with the address
  parsed from the **same** `session.baseUrl`; slice 2 adds the test that `JfParseAddress(session.baseUrl)` gives the address slice 1 takes.

### 6. Tracks and the forced default
- `PlaybackSubtitleTracks` gets a cap (16 tracks) and drops duplicate indices (a slice-1 follow-up), because every embedded track may cost the
  server an extraction if the platform fetches all `SubtitleTracks` URLs up front (device check; the spike made one request for its one track).
- A default subtitle that is a **picture** codec gives no track and no forced step. When the server's default is a forced text track, set
  `Video.subtitleTrack` to it after play (a later slice).

## Failure and cancellation
- Timeout, HTTP error, `SessionExpired`: play without subtitles. `SessionExpired` goes the way it already does; a plain failure is silent and
  remembered for a minute. Nothing is retried on a tune.
- Fast flips: the pending item is replaced, the running node finishes (one request, bounded), its answer is stored only if the asker is still the
  current session and node.
- Nothing is logged (CONVENTIONS.md): no request, answer, id, URL or title; only fixed words and counts through `JfDebugTrace`.

## Security
An authenticated POST whose answer is server-parsed. Token only in the Authorization header, read by the task from the store and re-checked before
sending; body = the device profile (no credential), to the session's own origin. The answer passes `JfParsePlaybackInfo` and `JfSourceOf`
(type-strict; size, source and stream caps); only validated ids, indices, codes and delivery names reach a URL or a track field. The cache is
bounded, holds no secret, no title, is bound to the session and is cleared at sign-out. At most one running request and one start per second bound
what an outside party (ECP key presses, deep-link floods) can cause. The server never supplies a URL we use (`DeliveryUrl` and `Path` are never read).
**Never** a token or `api_key` in a subtitle URL, never `DeliveryUrl` as a fallback, subtitle URLs only from the session address (ADR-0016).
The spike measured that the platform sends the content's `HttpHeaders` on a `SubtitleTracks` fetch (one firmware): the sidecar carries the token in
the header only, so the same origin rule applies to it as to the master playlist and segments, and a refused fetch is still just no captions.
Open: whether `roUrlTransfer` (the PlaybackInfo call) forwards the Authorization header across origins on a redirect (the transport has been
measured following a cross-origin 307/308), and whether the platform does for a redirected subtitle fetch: device checks; do not treat
"Redirected" as protection until they are known.

## Slices (no dead code: each is visible)
1. **Cache + task + landing fetch**, with `SubtitleTracks` and `mediaSourceId` **on a cache hit only** (D = 0): the pure cache, the fingerprint
   binding, the one-running/pending/min-gap decision (pure, headless), the gate decision in `ResultGate.bs` (reusing `ResultGateSameSignIn` and
   `ResultGateFingerprint`), the task. crew:architecture and crew:security.
2. **The bounded wait on a miss**, after the device measurement: `PlaybackInfoWait`, the pending-tune state and its cancel paths.
3. **Next-item prefetch.**
4. **The forced default** (`Video.subtitleTrack`).
Slice 1 of this list is the first change a viewer can see; the pure pieces ship with it, not before it.

## Device checklist (before the later slices rely on it)
- PlaybackInfo round trip on this server, warm and cold (sets D, and whether waiting is worth it).
- Can a playing content gain `SubtitleTracks`, or must they be set before play (decides whether B is possible)?
- Does the platform fetch all `SubtitleTracks` URLs up front when there are several (server extraction cost)? (The spike answered the header
  question for one track on one firmware.)
- Does `roUrlTransfer` forward the Authorization header across origins on a redirect?
- ISO 639-2 B vs T language codes (`fre` vs `fra`).
- The script set slice 1's component XML must include: `CanonicalId`, `JfAddress`, `JfErrors`, `JfAuth`, `JfDevice`, `JfRequests`,
  `PlaybackUrl`, `PlaybackSubtitles` (plus the cache and task scripts); bsc's scope check catches a miss.

## Decisions left for the owner
1. D, the longest a tune may wait for subtitles on a miss (decided after the measurement; 0 until then). A larger D means more flip time on a cold
   server; 0 means captions only on a cache hit.
2. Whether the wait applies only when the Roku caption setting is on.
