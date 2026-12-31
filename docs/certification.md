# Roku certification notes

Decisions and findings for the Roku certification must-haves that are not about a single feature (the checklist is issue #123). Deep linking has its own page,
`docs/deep-linking.md`. Each section says how sure it is.

**Source caveat.** developer.roku.com refuses automated fetches (HTTP 403) and the Roku blog's pages return no text to them, so what follows comes from search
summaries of Roku's certification criteria and update posts, and from third-party write-ups. A person should read Roku's current certification criteria once before
submission and check the points marked "unverified".

## Instant Resume (#123 row 13, #259): implemented for relaunch, not for certification
Certification requires it only of far larger channels. It is here because a relaunch could not count on `cachefs:/` for the library (#259), and Instant Resume keeps
the running channel, its library and lineup included, in memory after Home (https://developer.roku.com/dev/docs/instant-resume).

- **What it is:** `sdk_instant_resume=1` and `run_as_process=1` in the manifest; `MainScene` declares the suspend and resume handlers. Suspending stops playback, its
  reports and the refresh. Resuming tunes what is on now (a paused place first), rebuilds the lineup and signals `AppResumeComplete`.
- **What it does not cover:** a reboot, the channel's own Exit, and Roku closing a suspended channel to free memory. Each is a cold launch, which opens from
  `cachefs:/` only if the files are still there.
- **Not persisted:** nothing new. The token stays in memory with the process, as while running.
- **To check on a device:** that a sideloaded build suspends at all, how long it stays suspended, and the sign-out question and pickers across a resume.

## Fall 2026 rules that touch this channel (search summaries; unverified against Roku's text)
- **No use of Roku devices, connections or bandwidth for anything unrelated to the app's own function.** Every request the channel builds goes to the viewer's chosen
  Jellyfin server (the address typed at sign-in, then the signed-in server) (sign-in, library, playback, reports, the captions PlaybackInfo and sidecar): no analytics, no update check, no third-party host, no background work
  for anyone else. Exceptions to state plainly: the **demo `streamUrl` launch argument** (`main.bs`), which plays a URL the launcher supplies, in debug builds
  only (see `docs/deep-linking.md`, "Other untrusted launch input"); and what a server decides: redirects (`roUrlTransfer` follows them) and the segment URLs inside a
  playlist. Keep it that way: any future telemetry or update check would need this rule read first.
- **`roHttpAgent.InitClientCertificates()` is deprecated as of Roku OS 16.0** (an error that blocks publishing from 1 April 2027:
  https://developer.roku.com/docs/references/brightscript/interfaces/ifhttpagent.md). The channel no longer calls it; a test keeps it out.

## Static-analysis self-audit (#123, row 9 and the static-analysis items; read from the repo, 2026-11-19)
Roku's Static Analysis tool reports **errors** (the channel fails certification) and **warnings** (it may fail now or later, or hurt performance). The list below is
from search summaries of Roku's Static Analysis pages and the Spring and Fall 2026 update posts (unverified against Roku's text); the full message list was not
found, and the Developer Dashboard's own report is the place to confirm the open points.
- **Server TLS.** `JfTransfer` sets the CA bundle and turns peer and host verification on. The Video node's own TLS (the stream and the sidecar)
  relies on platform defaults; those calls do not apply to it.
- **Manifest (`src/manifest`), present:** `title`; `major_version`/`minor_version`/`build_version` (0/1/0; the summaries say Roku flags a manifest whose version
  attributes are all 0: unverified); `ui_resolutions=fhd`; `supports_input_launch=1`; `mm_icon_focus_fhd`/`hd`; `splash_screen_fhd`/`hd`/`sd`; `bs_const=SB_DEBUG_SIGNIN=false` (the
  debug flag is off in a release build). **`rsg_version=1.3` is present, so the rule that targets a MISSING `rsg_version=1.3` (a warning, and per the summaries an
  error from 1 October 2026: unverified) does not apply to this channel**; the Dashboard report should still be read before submission. Icon and splash sizes are
  asserted by test section 6i (the PNG header width and height, opaque, in the staged package): focus icons 540x405 (FHD) and 290x218 (HD), splash screens 1920x1080,
  1280x720 and 720x480. The minimum firmware (15.1.0 or later for the check) is a Developer Dashboard upload field, not a manifest key (owner action at upload).
- **API use in `src/`, nothing flagged:** `roDeviceInfo` only for `getRandomUUID` (`SignInScene.bs`, `SnapshotTask.bs`), none of the deprecated getters; `roAppInfo.getVersion()`
  is the app version; no `roChannelStore`, sockets, `Eval`/`Run`, `roScreen`/`roList` or `GetGlobalAA`; the only `print` is in the debug helper (`JfDebug.bs`, inside
  `#if SB_DEBUG_SIGNIN`); `roUrlTransfer` only in `TaskTransfer.bs`, inside Tasks, never on the render thread; beacons are the local `signalBeacon` calls. `npm run lint`
  reports no errors (bslint's warnings do not fail it; neither tool is Roku's Static Analysis).
- **Not applicable:** subscriptions and Roku Pay (Enhanced Subscription Recovery); an in-channel screensaver (Req 4.5: nothing implements one).
- **Open (needs Roku's pages or the Dashboard report):** whether `ui_resolutions=fhd` alone is accepted; whether Static Analysis has any message about `bs_const` values or about
  the splash screens (the key is present and false in release; acceptance is not known).

## Safe zones and buffering (#123, read from the repo, 2026-11-19)
Evidence: Roku's graphics and UX design guidance via search summaries (the exact certification text could not be fetched; unverified). The summaries give **action-safe** as 90 %
of the UI resolution for important visuals and **title-safe** as 80 % for text the viewer must read, and quote FHD figures of 1726x970 at offset 96,53 and 1534x866 at offset
192,106. Those figures are Roku's as summarised, not exact percentages (90 % of FHD is 1728x972 at 96,54; 80 % is 1536x864 at 192,108). **This scan uses the exact 90 % box,
x 96..1824 and y 54..1026**; against the quoted figures a few edges (the banner (right 1824, bottom 1026) and the actions row (right 1824), the guide and Channels hints, the guide grid and the
Channels panel at 1824) would sit 2 to 3 px outside, which does not change the conclusions. A Roku forum says both areas are rules of thumb, not a hard certification threshold.
Keeping the viewer informed during buffering and channel loading is described as a **best practice**; no stated certification test for a spinner was found (confirm in the criteria).
- **Action-safe (a scan of every component XML and of the nodes the guide and Channels screens build in code, FHD):** everything is inside except full-screen backgrounds and the
  Video (edge to edge, fine), the guide's focus rings, the now line and the corner picture window ring (a few pixels outside by design). The transport strip
  (`LiveScene.xml`, `transportStrip`) is at x=96, y=54. The banner and the captions actions row sit inside (x 96..1824, bottom 1026).
  The card and sign-in title labels are 1920 wide and centered. What they show is fixed strings and "number  name" (not programme titles; the 80-character cap is on programme
  titles), and the widest is a `cardLine` message of about 80 characters ("Your library does not have enough to fill the channels yet. Press OK to try again", `LiveScene.bs`):
  at the medium font that is inside the margins by estimate, **not measured**. A long channel name or message could in principle run past 96 or 1824; a held option is to give
  `cardTitle` and `cardLine` x=96 and width=1728 like the sign-in screen's `status` label (`setPicture` resets the card's width, so that touches code).
- **Title-safe: not applied, and not to be:** text starts at x=96..128 and the guide's hints and the banner's bottom line reach below the title-safe margins. Not required (above);
  adopting it is a layout rework of the guide, hints and banner. **Decision (owner-accepted recommendation, 2026-11-19, via the orchestrator): do not adopt title-safe margins.**
- **Buffering:** the Video is `enableUI="false"` (no platform buffering bar). `playItem` sets `m.video.control = "play"` and then calls `showVideo()` at once, which hides the text card
  (`LiveScene.bs`), so from the tune until the first frame the viewer sees a black Video: **no on-screen indicator during the initial load either, not only during a stall**. A mid-play
  `buffering` state only reports a stall to the server (when a reporting visit is open; debug builds also trace the state word) and shows nothing. The only spinner node in `src/`
  is the transport strip's seek arc. The #123 device batch (https://github.com/StationBreak/StationBreak-Roku/issues/123#issuecomment-7008369055, spike build on a throwaway channel) saw tracks added after play start trigger no fetch while playback sat at 0 % buffering for more than 8 seconds: a stall after tracks were added mid-play on the spike channel, not this channel's tune path, so it is context only; the conclusion above rests on the code.
- **Proposals, held by the owner (2026-11-19, via the orchestrator; the files are shared with the UI and branding work):** (1) a small buffering indicator: a `BusySpinner` shown from the
  tune until the first `playing` (or keeping the card until `playing`) and again when the Video's state is `buffering` for more than about a second, hidden on `playing`, `stopped`, `error`
  and teardown; no text from the server or the player (a test should confirm it never takes `errorMsg`, `errorStr`, `errorInfo.dbgmsg` or any content field), with a source check and a
  state test; (2) done: the transport strip is at x=96.

## Already covered elsewhere
Launch beacons, deep linking and the manifest art: `#123` rows 2 to 4, 7, 8 and `docs/deep-linking.md`; `rsg_version=1.3` and the minimum firmware: the audit above.
