# Roku certification notes

Decisions and findings for the Roku certification must-haves that are not about a single feature (the checklist is issue #123). Deep linking has its own page,
`docs/deep-linking.md`. Each section says how sure it is.

**Source caveat.** developer.roku.com refuses automated fetches (HTTP 403) and the Roku blog's pages return no text to them, so what follows comes from search
summaries of Roku's certification criteria and update posts, and from third-party write-ups. A person should read Roku's current certification criteria once before
submission and check the points marked "unverified".

## Instant Resume (#123, row 13): not required for this channel; not implemented
- **Requirement (search summaries of Roku's certification criteria and the Spring 2026 update).** Apps in the **U.S. Roku Streaming Store that average more than
  5 million streamed hours a month over the last three months** must implement Instant Resume, effective 1 October 2026 (unverified). The summaries also give:
  certification test 4.14 ("implemented per the integration guide"), Roku OS 10.0 or later, devices with multi-core ARM processors, `sdk_instant_resume=1` in the
  manifest, and that Roku OS may still remove a suspended app from memory so a relaunch is not guaranteed (all unverified). The Fall 2026 post repeats the threshold
  under "effective immediately"; sources disagree on whether that is a second change (unverified); either date gives the same answer here.
- **Decision: skip it.** StationBreak is a private-server channel with no store-wide streaming figure near that threshold, so the requirement does not apply.
  Nothing in `src/` or `src/manifest` mentions Instant Resume (no `sdk_instant_resume`, no suspend or lifecycle handling: `main.bs` only handles screen close,
  input and exit requests; the `resume` matches in `src/` are playback pause/resume and Jellyfin resume points, not this feature). Revisit if the channel is ever
  published at a scale that crosses the threshold.
- **What it would take, and what must never be persisted.** What survives a relaunch today: the session (`SessionStore`) and the viewer's channel choices
  (`ViewerChoices`); what does not: the tuned channel and any time-shift offset. The live position comes from the clock, so a resume would put the viewer at "now".
  The work would be the manifest key and suspend/resume handling designed from Roku's integration guide (not read). **Persist only the tuned channel key (a
  position at most) in the registry. Never persist, put on a new node field or log the `ContentNode`, its `HttpHeaders` (the token is in `Authorization`), the
  playback or subtitle URL, the `PlaySessionId` or `m.global.session`.** On resume, read the token from `SessionStore` as today and rebuild the URL through
  `PlaybackWhatNow` and `PlaybackContent` (the schedule has moved on); treat a revoked token as SessionExpired. A suspended process also keeps the token in memory,
  which is not new storage.
- **Related:** Continue Watching does not apply: a live, schedule-driven channel has no per-title progress to continue, and the Fall 2026 update's extension of it to
  non-U.S. apps above 1 million hours a month would not reach this channel either.

## Fall 2026 rules that touch this channel (search summaries; unverified against Roku's text)
- **No use of Roku devices, connections or bandwidth for anything unrelated to the app's own function.** Every request the channel builds goes to the viewer's chosen
  Jellyfin server (the address typed at sign-in, then the signed-in server) (sign-in, library, playback, reports, the captions PlaybackInfo and sidecar): no analytics, no update check, no third-party host, no background work
  for anyone else. Exceptions to state plainly: the **demo `streamUrl` launch argument** (`main.bs`), which plays a URL the launcher supplies in a release build
  too (see `docs/deep-linking.md`, "Other untrusted launch input"); and what a server decides: redirects (`roUrlTransfer` follows them) and the segment URLs inside a
  playlist. Keep it that way: any future telemetry or update check would need this rule read first.
- **`roHttpAgent.InitClientCertificates()` is deprecated, and the channel calls it.** `src/source/platform/TaskTransfer.bs:66` calls `xfer.initClientCertificates()`
  on every HTTPS request made through `JfTransfer` (the one `roUrlTransfer` in `src/`, which implements `ifHttpAgent`, where the method lives; the Video node's own HTTP for
  the stream and the sidecar does not make this call); `docs/spikes/device-checklist.md:286` lists it as a device item. It is
  not needed for a Jellyfin server, which never asks for Roku's client certificate. **Proposed follow-up (a separate small code change, not made here): remove that one
  line**, keeping `setCertificatesFile` and both `enablePeerVerification` / `enableHostVerification` calls, and run the device checklist's certificates item
  afterwards. Until then the static-analysis check may flag it.

## Already covered elsewhere
Launch beacons, deep linking, the manifest art and `rsg_version=1.3`: `#123` rows 2 to 4, 7, 8 and `docs/deep-linking.md`. The minimum firmware (15.1.0 or later for
the static-analysis check) is the Developer Dashboard's upload field, not a manifest key (row 9, owner action at upload).
