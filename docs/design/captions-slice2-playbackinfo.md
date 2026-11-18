# Captions slice 2: PlaybackInfo around a tune (design note, for review before code)

Status: proposal. Slice 1 (#121) is the pure `PlaybackSubtitleTracks(address, itemId, source)`; it needs a parsed PlaybackInfo source. This note
decides how that source reaches a tune. Roku and Jellyfin points are from search summaries and the repo's own code, not measured on a device.

## What happens today
- A flip sets `m.channel`, then waits the settle timer (0.4 s, `LiveScene.xml`); a guide or Channels tune and a launch go straight on.
- `emitTuned` -> `airNow(.., tuning=true)` -> `playItem`: it builds the master URL **from the item id alone** (`mediaSourceId = itemId`, "the
  reference takes it from PlaybackInfo, which also covers items with several versions (follow-up)"), sets the ContentNode and plays. There is
  **no network call before the picture's own request**, and a tune bypasses the 5 s minimum start gap (`PlaybackMinStartGapMs`) by design.
- A Task's function is not interrupted by `control = "STOP"`; its result arrives later. The repo's answer is `ResultGate` (a result is
  checked against what the scene is doing now) and replacing the node (`LiveScene.newAttempt`).
- `JfReqPlaybackInfo` (POST `Items/{id}/PlaybackInfo`, the device profile as body, the token only in the Authorization header),
  `JfParsePlaybackInfo` (strict, capped at 256 streams) and the `"playbackInfo"` parser in `JellyfinTask` already exist and are headless-tested.
  The transport's default wait is 30 s; a request may ask for 1 to 30 s (`timeoutMs`).

## What the reference does (`PlaybackResolver.resolve`)
One `PlaybackInfo` call per play, **before** the URL: send the device capabilities, the start, and the audio/subtitle override; choose one
source (the preferred one if the answer has it); choose the route (direct play, or HLS when the client overrules the server); on an HLS route an
embedded text subtitle is fetched as WebVTT (ADR-0016, update 2026-10-22). A second call happens only to apply carried language preferences when
they differ from the server's defaults (not ported: this port has no stored track preferences). A failed first call is a failure; a failed second
call leaves the first answer. The resolver code read for this note asks the server on every play and keeps no per-item cache (I did not read the callers); an app with an in-app spinner can afford the round trip.

## The cost, and why this port cannot copy the order
A live channel's tune is "flip and see a picture": every added round trip before the picture is flip time. PlaybackInfo is a POST with a device
profile of several KB, and on a cold library (a file the server has not probed yet) it can take seconds. Doing the reference's order literally
adds one round trip to **every** tune, and up to the timeout on a hung server.

## Options
| | what | added time to a tune | captions on a tune |
|---|---|---|---|
| A | fetch, then play (the reference's order) | one round trip every tune; up to the wait on a failure | always |
| B | play now; fetch in parallel; add tracks when the answer lands | none | only if the platform lets a playing content gain `SubtitleTracks` (unverified; it may restart the picture) |
| C | **cache + start the fetch early (recommended)**: start it when the viewer lands on a channel (during the 0.4 s settle window), keep the parsed source per item, prefetch the next scheduled item; play from the cache, waiting at most a short deadline D on a miss | none on a hit (the common case); at most D on a miss | on a hit and on a miss that answers within D; none otherwise |
| D | skip PlaybackInfo: `GET Items/{id}?Fields=MediaSources` and treat every text stream as a sidecar | one lighter call | needs a new parser; loses the server's delivery facts; diverges from the reference |

Recommendation: **C**. The settle window hides most of the round trip: a flip already waits 0.4 s, so a fetch started at the flip (not at the settle)
usually answers before the picture would start. Misses are guide jumps, a cold launch and a server that is slow or down.

## Design (C)
1. **Pure model** `src/source/playback/PlaybackInfoCache.bs` (headless-tested): `{ item id -> { source, atMs } }`, at most 32 entries (oldest out),
   10 minute lifetime, `Lookup`, `Store`, `Clear`. It holds the parsed **source** (`JfSourceOf`'s shape: ids, delivery, language, flags), never a
   token, a URL or a title. The `PlaySessionId` is not kept or reused: the master URL does not send one today.
2. **Fetch**: one `JellyfinTask` node per fetch (the `newAttempt` pattern), `parser = "playbackInfo"`, request `timeoutMs` 3000 (a hung server must not
   hold the node for 30 s), at most **one in flight**: a newer landing replaces it by node (the old node's result is still stored in the cache if it
   is for a different item, because it is valid, but never acted on). No retry. Fast flips cost one request per landing that settles, not one per key
   press: the fetch starts after a short quiet period (150 ms, inside the 0.4 s settle) and only for the channel the viewer is on.
3. **Gate** (pure, like `ResultGate`): act on an answer only when the session fingerprint is the one that asked, the scene is still on that item,
   and the sender is the current node. Otherwise store it (same session) or drop it (other session).
4. **Tune** (`playItem`): look up the cache. Hit: build the source's tracks, the master URL from the source's id, play. Miss: if a fetch for this
   item is in flight, wait for it **at most D = 600 ms** (a Timer; the answer or the Timer, whichever first), then play with what there is. A
   failed, refused or too-late answer means: **play without subtitles, with the master URL exactly as today** (`mediaSourceId = itemId`). Nothing
   blocks the picture longer than D, and no error is shown (a failed PlaybackInfo is not a playback problem).
5. **One address, one source**: the subtitle URLs (`JfSubtitleUrl`, an address value) and the master URL (`PlaybackContent`, base-URL text) must
   come from the same session address and the same source id, or they can drift (base path, port, IPv6 brackets). Slice 2 adds the test that
   `JfParseAddress(session.baseUrl)` gives the address `PlaybackSubtitleTracks` takes, and makes the master URL take `mediaSourceId` from the source
   (the reference does; it also fixes items with several versions). Which source: the first the server lists, until a version picker exists.
6. **Forced default**: when the server's default subtitle is a forced track, set `Video.subtitleTrack` to it after play (slice 1's header).
7. **Next item**: when a block is within 30 s of its end, fetch the next scheduled item's source into the cache, so the block change is a hit.
8. **Sign-out and session change** clear the cache and drop any fetch (the `endSession` path), as they do the lineup and the report task.

## Failure and cancellation
- Timeout, HTTP error, `SessionExpired`: play without subtitles. `SessionExpired` goes the way it already does (the scene signs out); a plain
  failure is silent. Nothing is retried on a tune; the next tune of the item asks again.
- A fast flip: the in-flight node is replaced; its late answer is gated, and stored if useful. A Task cannot be stopped, so up to one stale request
  completes in the background; the work is one round trip.
- No logging of the request, the answer, ids or URLs (CONVENTIONS.md); only fixed words and counts through `JfDebugTrace`.

## Security
An authenticated POST whose answer is server-parsed. The token goes only in the Authorization header (the existing transport); the body is the
device profile (no credential). The answer passes `JfParsePlaybackInfo` (type-strict, size and stream caps) and `JfSourceOf`, and only validated ids,
indices, codes and delivery names reach a URL or a track field (slice 1, reviewed). The cache holds no secret and is bounded. The subtitle token
question stays open: if the platform does not send the content's HttpHeaders for a SubtitleTracks fetch (the spike), the answer is **not** a token in
the URL (ADR-0016).

## Slices
- **2a** pure cache + gate + wait decision (`PlaybackInfoWait`: hit / wait / play now), headless vectors. No behaviour change.
- **2b** the fetch task and its wiring (flip landing, tune, next item, sign-out), `mediaSourceId` from the source, `SubtitleTracks` on the content.
- **2c** the forced default, `Video.subtitleTrack`.
Each with crew:architecture; 2b with crew:security.

## Device checklist (before 2b relies on it)
- PlaybackInfo round trip on this server: warm and cold (it sets whether D = 600 ms is right).
- Can a playing content gain `SubtitleTracks`, or must they be set before play (decides whether B is possible)?
- The spike: does a SubtitleTracks download carry HttpHeaders?
- Does the platform fetch all SubtitleTracks URLs up front (server extraction cost for embedded tracks)?
- ISO 639-2 B vs T language codes (`fre` vs `fra`).
- The script set slice 2's component XML must include for `PlaybackSubtitleTracks` and the cache: `CanonicalId`, `JfAddress`, `JfErrors`, `JfAuth`,
  `JfDevice`, `JfRequests`, `PlaybackUrl`, `PlaybackSubtitles` (bsc's scope check catches a miss).

## Decisions for the owner
1. D, the longest a tune may wait for subtitles on a miss: 600 ms proposed. 0 means captions only from a cache hit (flip tunes rarely get them);
   a larger D means more flip time on a cold server.
2. Fetch at landing (a request for every settled flip) versus only at the settle: the first costs more requests, the second hides less of the round trip.
