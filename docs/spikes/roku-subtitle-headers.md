# Spike: does a SubtitleTracks download carry the content's HttpHeaders?

Question (from the captions design, `docs/design/captions-slice2-playbackinfo.md`): when a Video node fetches a `ContentNode.SubtitleTracks`
sidecar, or an HLS subtitle rendition, does the platform send the content's `HttpHeaders` (the channel's `Authorization` header)? The answer decides
whether a sidecar can be authenticated by the header (the token never goes in a URL, ADR-0016).

## Setup
- A throwaway synthetic channel and a logging server on branch `spike/subtitle-headers` (commit `c24bf25bbcd3f8a10144592dc493776e9210f4ba`). The
  branch is **never merged**. No Jellyfin, no real token, no `.env`.
- One Video node played an 8 s synthetic HLS clip with `content.HttpHeaders = ["X-SB-Spike: 1", "Authorization: MediaBrowser Token=\"spike-not-a-token\""]`
  (a fake literal).
  - Route `sidecar`: `content.SubtitleTracks` = one WebVTT sidecar URL.
  - Route `hlssub`: an HLS master with an `EXT-X-MEDIA TYPE=SUBTITLES` WebVTT rendition.
- The server noted, per request, only the kind, the path and whether each header arrived (yes/no): never a value or an address.
- System caption setting On during the runs; afterwards set back to Off and the release build redeployed.
- Run through the device-testing session with the owner's go-ahead for this one run, TV off for the header counts, on for the screenshots.

## Result (two runs of each route)
| request kind | `X-SB-Spike` | `Authorization` |
|---|---|---|
| master playlist (sidecar route) | yes | yes |
| segment | yes | yes |
| sidecar `.vtt` | yes | yes |
| HLS master | yes | yes |
| HLS variant playlist | yes | yes |
| HLS segment | yes | yes |
| HLS subtitle playlist | yes | yes |
| HLS subtitle segment | yes | yes |

Every request of every kind carried both headers. (Counts reported for the first sidecar run: sidecar `.vtt` 2 of 2, master 2 of 2, segments 8 of 8.
Per-kind counts for the other runs were not reported.)

Captions rendered with the system caption setting On:
- **Sidecar route: yes** (the cue was visible).
- **HLS-rendition route: no.** The subtitle playlist and segment were fetched with the headers, no cue appeared in six screenshots, and no error was shown.

## What it settles, and what it does not
- Settled (on this firmware, this clip): `ContentNode.HttpHeaders` reaches the `SubtitleTracks` fetch; a sidecar authenticated by the header works and
  renders; subtitles inside the HLS playlist did not render here, so that route (which would also change the master URL) is not an option.
- Firmware version: the #123 batch's results comment records a Streaming Stick on firmware 15.3.4 for the batch's run; this spike's own run did not record it.
- Not settled: several `SubtitleTracks` at once (the spike had one; whether the platform fetches all of them up front is the server-extraction
  question in the design note); ISO 639-2 B vs T codes. These stay on the device checklist.
- Settled later (the #123 batch, `docs/design/captions-slice2-playbackinfo.md`, "Device findings"): `Authorization` is dropped on a cross-origin redirect of
  the sidecar URL and custom headers are kept (which kind of origin change was exercised, host, scheme or port, is not recorded; the batch's firmware was 15.3.4); tracks must be set before play (a
  track added to content that is already playing fetches nothing).
