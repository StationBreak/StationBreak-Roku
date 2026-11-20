# Deep linking

What the channel accepts, the sample parameters for the Roku submission form, and what is decided about the launch beacon after a deep link. Code:
`src/source/app/DeepLink.bs` (pure, headless-tested in `tests/deeplink.test.brs`), `src/source/main.bs` (launch args and `roInputEvent`),
`MainScene.bs` and `LiveScene.bs` (the tune). Certification context: `#123`, row 4.

**Source caveat.** developer.roku.com refuses automated fetches (HTTP 403), so everything about Roku's requirements below comes from search summaries and
third-party write-ups, and says how sure it is. A person should read Roku's deep linking and "Measuring app performance" pages once before submission.

## What the channel does
- `supports_input_launch=1` is in `src/manifest`. A deep link arrives as `{ mediaType, contentId }` in the launch arguments of `main()` (a cold launch) or as an
  `roInputEvent` while the channel runs. Both go through `DeepLinkFrom`, which takes only `mediaType = "live"` and a `contentId` of 1 to 128 printable characters
  (case-sensitive, no control characters). The values are untrusted (a voice command, `ECP`, another app): a `contentId` is only ever compared with the lineup's
  channel ids; it is never put in a path, a URL or a log.
- A `contentId` is a lineup channel id: `starter:<key>` for a catalog channel (`LineupStarterId`), kept when it becomes a custom channel. An id that is not in the
  signed-in lineup, a link with no stored sign-in, or a link that fails the checks is a **normal launch** (Roku's guidance for an invalid link is to open the
  home screen). A link that arrives before the lineup has loaded is held and applied when it has. A link is dropped while the Sign out question is up and tunes
  after Back.
- It tunes the channel: the same path as a flip's landing, so the picture is what is on air now. It does not open a details page (a live channel has none).

## Sample parameters for the submission form
The Developer Dashboard asks for sample deep link parameters (a `contentId` and a `mediaType` per media type). For this channel:

| mediaType | contentId (example) | Opens |
| --- | --- | --- |
| `live` | `starter:western` | the channel with that id, tuned to what is on air |

`starter:western` is an example catalog channel id; the reviewer needs an id of a channel that is in the lineup they sign in to (the channel numbers and names differ
per library). Try it on a device in developer mode (`ECP`, port 8060; the channel id of a sideloaded app is `dev`):

```
curl -d '' 'http://<roku-ip>:8060/launch/dev?contentId=starter:western&mediaType=live'   # a cold launch
curl -d '' 'http://<roku-ip>:8060/input?contentId=starter:western&mediaType=live'        # while the channel runs
```

**Open question on the media type (see below):** Roku's documented media types may not include `live`.

## The media type value (needs the owner and a person with the Roku page)
`#108` chose `mediaType=live`. Two third-party write-ups of Roku certification (a vendor's blog and a merged pull request in an unrelated Roku client; secondhand,
not Roku's own words) list the types Roku sends as `movie`, `episode`, `season`, `series`, `shortFormVideo`, `tvSpecial`, `special` and, for live content,
**`liveFeed` and `sportsEvent`**. Neither names `live`. If that is right, Roku's discovery features would send `liveFeed` for a live channel and `DeepLinkFrom` would
refuse it today (a normal launch, not a tune). Recommendation, for the owner to confirm: accept `liveFeed` as well as `live` (a one-line, tested change in
`DeepLinkFrom`; `live` stays so nothing that works today breaks) and put a `liveFeed` sample on the form. Not done here: this PR is docs only.

Also unverified: whether live linear channels are exempt from the deep linking requirement. The archived SDK page lists live streams as exempt; a 2026 analysis says
Roku's Spring 2026 certification update removed that exemption (the Roku blog post itself returned no text). Treat deep linking as **required** (it is also a
static-analysis ERROR, requirement 5.2, as summarised in `#123`) until a person confirms otherwise.

## AppLaunchComplete after a deep link: decided
Question (`#123`, row 4): does Roku want `AppLaunchComplete` again when playback starts after a deep link?
- Search summaries of Roku's measuring page say the beacon is fired when the home page is fully rendered, **and also when video playback starts after handling a
  deep link**. Two third-party sources say it is a **once per launch** beacon (the launch measurement), fired for a deep-link launch when the first usable
  screen or the playback is up, **not again for a link that arrives while the app runs**. Nobody quotes a rule that it must fire twice.
- What the channel does: `MainScene` fires `AppLaunchComplete` **once per launch**, when `LiveScene.rendered` becomes true: a picture playing (the video's
  `playing` state) or a resting card (a station break, off air, a hold). For a launch with a deep link the lineup loads, the link tunes its channel, and the beacon
  goes out when that channel's picture is playing (or its resting card is up), not at the "Loading" card and not at sign-in (the sign-in is bracketed by
  `AppDialogInitiate`/`AppDialogComplete` instead). A link that arrives at runtime fires nothing further.
- **Decision: keep it as is.** It satisfies both readings (the beacon goes out when playback of the deep-linked channel starts, once), and a second beacon for a
  runtime link would contradict the once-per-launch sources. The #123 device batch (D, E) saw the beacon order and the deep link cases pass. If a person reading
  Roku's measuring page finds a stricter rule, the place to change is `MainScene.onLiveRendered`.

## Tests and device checks
- Headless: `tests/deeplink.test.brs` (the parse and the lookup, including a boxed value, a control character, an over-long id, an unknown id).
- Device (done, `#123` batch E): launch with a link, `roInput` while running, the same link twice with a flip between, a link while Channels or the guide is
  open, and the Sign out question cases. Not done: a launch into a station break or off air via a link.
