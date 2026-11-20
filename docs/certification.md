# Roku certification notes

Decisions and findings for the Roku certification must-haves that are not about a single feature (the checklist is issue #123). Deep linking has its own page,
`docs/deep-linking.md`. Each section says how sure it is.

**Source caveat.** developer.roku.com refuses automated fetches (HTTP 403) and the Roku blog's pages return no text to them, so what follows comes from search
summaries of Roku's certification criteria and update posts, and from third-party write-ups. A person should read Roku's current certification criteria once before
submission and check the points marked "unverified".

## Instant Resume (#123, row 13): not required for this channel; not implemented
- **Requirement (search summaries of Roku's certification criteria and the Spring 2026 update).** Apps in the **U.S. Roku Streaming Store that average more than
  5 million streamed hours a month over the last three months** must implement Instant Resume, effective 1 October 2026; the certification test for it is
  4.14 ("implemented per the integration guide"). It needs Roku OS 10.0 or later, runs on devices with multi-core ARM processors, and needs `sdk_instant_resume=1`
  in the manifest; Roku OS may still remove a suspended app from memory, so a relaunch is not guaranteed. (The Fall 2026 post repeats the threshold under
  "effective immediately"; sources disagree on whether that is a second change. Unverified.)
- **Decision: skip it.** StationBreak is a private-server channel with no store-wide streaming figure near that threshold, so the requirement does not apply. Nothing in
  `src/` or `src/manifest` mentions Instant Resume (no `sdk_instant_resume`, no suspend/resume handling), and nothing needs removing. Revisit if the channel is ever
  published at a scale that crosses the threshold: the work would be the manifest key and the channel's suspend/resume handling in `main.bs`/`LiveScene.bs` (what to
  persist and what to re-fetch on resume: the stored session already survives a relaunch; the tuned channel and position would not), designed from Roku's
  integration guide, which has not been read.
- **Related:** Continue Watching (the Fall 2026 update extends it to apps outside the U.S. store above 1 million hours a month) does not apply either, and a live
  channel has no per-title progress to continue.

## Fall 2026 rules that touch this channel (search summaries; unverified against Roku's text)
- **No use of Roku devices, connections or bandwidth for anything unrelated to the app's own function.** The channel talks to the viewer's own Jellyfin server only
  (sign-in, library, playback, reports, the captions PlaybackInfo and sidecar); no analytics, no third-party host, no background work for anyone else. Nothing to change.
  Keep it that way: any future telemetry or update check would need this rule read first.
- **`roHttpAgent.InitClientCertificates()` is deprecated.** Not used anywhere in `src/` (the channel uses `roUrlTransfer` inside tasks and the Video node's own HTTP).

## Already covered elsewhere
Launch beacons, deep linking, the manifest art and `rsg_version=1.3`: `#123` rows 2 to 4, 7, 8 and `docs/deep-linking.md`. The minimum firmware (15.1.0 or later for
the static-analysis check) is the Developer Dashboard's upload field, not a manifest key (row 9, owner action at upload).
