# Library selection

Which libraries of the Jellyfin server StationBreak builds channels from. Ported from the Fire TV app (StationBreak/stationbreaktv#233, spec 05, decision 7:
every library but home videos is ticked by default). This page is the plan and the contract; the code is named below.

## What exists

| Piece                                               | Where                                                                                           |
| --------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| The defaults and the decisions of a change          | `src/source/core/LibraryDefaults.bs` (slice 1)                                                  |
| The stored choice, one registry value per account   | `src/source/platform/LibraryChoiceStore.bs`, key `libraries.<serverId>.<userId>` (slice 2)      |
| The new-sign-in clear                               | `src/source/app/LibrarySetup.bs` (`LibrarySetupOnNewSignIn`)                                    |
| The fetch reads only the chosen libraries           | `src/source/jellyfin/JfSnapshotFetch.bs`, `LibrariesToRead` (slice 3)                           |
| The picker model, pure                              | `src/source/ui/LibraryPicker.bs` (slice 4)                                                      |
| The router, pure, and the task that feeds it        | `src/source/app/LibraryRoute.bs`, `src/components/LibrariesTask.bs` (slice 5b); `LiveScene.followRoute` follows it |

## Slices 3 to 6 ship together

A release between them leaves a server with only home videos, or no usable library, on the generic "Your library could not be loaded" card with no way out. This is a
release constraint, enforced by process: no release tag and no channel publish until slice 6 has merged (the orchestrator holds them; the PR bodies say so). Until
slice 6 the picker's "change" mode is exercised only by tests.

## Slice 5 hard requirements (the picker screen and its routing)

1. DONE in 5a. `LibraryChoiceWrite` takes a budget object built by `LibrarySetup` from `AccountValuesBudget`, like `ViewerChoicesWrite`. Today it has its own narrower evict
   rule (platform cannot import app), so it answers `noRoom` while other accounts' channel choices hold the room.
2. DONE in 5b (decided: cancel and refetch; `LibraryLoadOnChoiceChanged`, wired in `LiveScene.onLibraryChoiceChanged`, which the picker's save and the later Libraries screen set through the `libraryChoiceChanged` field). The choice is read once at fetch start. When the picker saves a new choice while a fetch runs, the finished snapshot reflects the old one. Slice 5 either
   cancels and refetches on a change, or puts a choice fingerprint on the snapshot.
3. DONE in 5b for the routing (`LibraryRoute`: absent, unreadable and all-gone go to the picker; until 5c adds the screen `LiveScene.showPickerStub` reads a picker route as a fetch; 5c replaces that sub, and a runner check fails if a picker is wired into a component while the stub is still there). A stored choice that is unreadable (`choiceUnreadable`) is routed to the picker, which overwrites it (the first pick). The fetch never reads it as the
   defaults or as every library.
4. DONE in 5a. Remove the `ViewerChoicesSectionName` / `ViewerChoicesOpen` aliases when their callers are touched (`AccountValuesSectionName` / `AccountValuesOpen` in
   `platform/AccountKey.bs` are the owners).
5. DONE in 5a. The `""` keep-key sentinel: `AccountValuesBudgetLibraryKeep` returns `""` and `LibraryChoiceOtherKeys` / `LibraryChoiceEvictOther` / `LibraryChoiceEvictable`
   read `""` as keep-nothing (every `libraries.*` key). Reject it at construction (`AccountValuesBudgetNew` for a bad account yields a budget that never evicts, or
   the write fails there) and make the helpers reject `""` unless the caller passes an explicit keep-nothing. Check that `LibraryChoiceWrite`'s own narrower evict
   never passes `""` on purpose. Keep the chain guards as defence in depth.
6. DONE in 5a (the loose detector is "needs" within 30 characters of a `.bs` name, because plain "needs" is in 13 headers). The runner's `Needs` check (section 6q) fails silently when it cannot find "Needs". Add a loose detector (`/\bneeds\b/i` anywhere in the first comment block)
   and flag any file where it hits but the strict reader does not (a "Needs" after a colon, a semicolon or a dash, in a second paragraph, or a first line that is
   not exactly the licence line). Nits: a hyphen in a file name ends the name list (loud through `partial`, fine); the "cannot read the list" message is
   misleading for prose such as "Needs a restart."; the long sentence in `docs/session-storage.md` about the library write wants re-wrapping.
7. The picker needs copy (the draft table is in the slice 4 PR; Phil approves it), the key handling for a list of rows with a Done button, and the sign-in
   routing: after a NEW sign-in the account has no choice, so the picker shows before the first fetch; a stored choice goes straight to the fetch.

## The picker model

`LibraryPicker.bs` is pure: events in (the listing, a press, Done, the save's answer), `{ state, effect }` out. It has no copy: it gives words (phase, kind,
reason) and the screen maps them to text. The phases are loading, loadFailed, noLibraries, choosing, saving, saveFailed and finished. A first pick starts from the
defaults; a stored choice (the later Libraries screen) is shown ticked as far as the server still lists it, and Done goes through `LibraryChoicesChange`. Done with
nothing ticked is never saved.

## The picker screen's input contract (slice 5c)

What the screen and its host (MainScene) can rely on, fixed before any scene code:

- `LiveScene` stays the load orchestrator. It keeps the router's values in `m.routeValue` (`serverId`, `serverName`, `choice`, `listed`) and the plan in `m.routePlan`
  (`route`, `why`, `afterFetch`), cleared in the same places (a new load, a sign-out). The `why` (`noChoice`, `choiceUnreadable`, `chosenGone`, `noVideoLibraries`,
  `onlyHomeVideos`) and the provenance give the host what it needs for copy and pre-ticks. The host gets them through an interface field on `LiveScene` set by `followRoute`.
- A picker or panel route after a FAILED fetch (`afterFetch`) never shows `routeValue.listed`: the router's listing predicted "fetch", so it is stale. `followRoute` runs the
  router again once (`LibraryAfterFetchAction`: restart, then the generic card on a second failure, so no loop) and only then shows the picker from the fresh listing.
- The picker saves under `routeValue.serverId` through `LibrarySetupSave`. The scene never carries the choice: the restart that follows a save re-reads the store (a
  `libraryChoiceChanged` set on `LiveScene` restarts the load from the top).
- One place decides a failed load (`LiveScene.loadFailed`, for both tasks): a session that expired signs out (state `expired`; `SignInScene.signOut` always clears
  `m.global.session`, so the scene is reset even if the store could not be cleared); anything else follows `LibraryRouteAfterFetchFailure`.
- The load states are one table (`LoadState.bs`, `LoadStateActions`): every state is classified as restart or ignore for a saved choice, so a new state must be classified.
  `LibraryRoute.bs` does not depend on `ResultGate.bs` any more.
- BACK on the first-run picker (reference: Fire's Back goes to its "Signed in as ... Continue / Switch user" screen, so Back never skips setup and never leaves the viewer on a
  dead screen): Back opens the Sign out question (the same dialog as the guide's Sign out row, in Fire's words since #183, with "Stay signed in" focused, so Back then OK never signs out); cancelling it returns to the
  picker; confirming signs out through `SignInScene.signOut`, as everywhere else. It never saves, never fetches and never leaves the picker without a stored choice or a
  sign-out. On the later Libraries screen (`change` mode) Back leaves without saving. While a save is running Back does nothing (`LibraryPickerBack`).

### The host contract (what MainScene consumes)

- `LiveScene` has an interface field `libraryRoute` (an associative array, `alwaysNotify`). When the picker or the no-libraries panel is SHOWN the scene sets it once, before
  the view changes, to a fixed payload `{ route, why, serverId, serverName, choice, listed }` (`LibraryRouteEvent`, exactly those six fields, `why` one of the five fixed words
  or empty). It is never set for a restart, the generic card or a fetch, so `afterFetch` is not part of the contract. The field is declared now; the scene that sets and consumes it is
  the next slice.
- While MainScene hosts the picker the scene's load state is `picking` (one explicit row of `LoadStateActions`: a saved choice or a Retry restarts the load). A choice saved on a
  scene that was torn down is ignored (the mode is reset, and `LibraryLoadOnChoiceChanged` checks the mode first).
- The scene keeps the library load's state in ONE record, `m.library = { value, plan, restarted }`, reset in `init` and `endSession`; a load start clears `value` and `plan` and the
  guard, except the one restart (`restartRouterOnce` calls `beginLibrary(true)`), so no call order matters.

## The picker screen (slice 5c)

`LibraryPickerScene` (a `MarkupList` of `LibraryRow` items, a `Button` and `Label`s) draws the model and presses; `MainScene` hosts it. `LiveScene.followRoute` calls
`showPicker` for a picker or no-libraries route: the scene enters `picking` and publishes `libraryRoute` once (`LibraryRouteEvent`). MainScene shows the screen, brackets its wait
with the dialog beacons like the sign-in, and on `finished` or `retry` sets `libraryChoiceChanged` so the load restarts from the top (the store is read again). The screen is always the
first pick in this slice: whatever was stored is not shown, so a corrupt value is overwritten and a choice whose libraries are all gone is chosen again from the defaults. Back asks the
Sign out question (Fire's words, "Stay signed in" focused); cancelling returns the focus to the picker. The words are `src/source/ui/LibraryPickerCopy.bs` (Fire's strings verbatim where they exist, the
gaps marked); the copy table is in the slice 5c PR for Phil's approval, which gates the merge.

The host never sets focus on the picker group itself (`setFocus` on a group focuses the group, not its children): `show()` and a `focus` function take the focus to the list (or the Retry
button), and the host calls `focus` after the Sign out question is cancelled. The host sets `mode` ("first" now; "change" is slice 6, where Back dismisses without saving and `show` shows
the stored choice). LiveScene takes the picker back with an empty `libraryRoute` whenever a load starts or the session ends, so a second sign-in never leaves it up on the old route.
`finished.ids` is not used by the host yet (slice 6 uses it). The dialog beacons are one pair over the set of screens asking (`DialogBeaconStep`).

For slice 6: `MainScene.onPickerExit` reads `m.picker.mode` at exit time, so the mode must not change between `show` and the exit. The picker refuses a press unless its route still carries canonical ids (`hide` empties the route, so a press queued before a hide stores nothing), and the router publishes no route without canonical ids.

## The Libraries screen (slice 6)

6a (this slice's pure part): the `libraryRoute` event has an eighth field, `mode` (`first` or `change`, default `first`: nothing changes today), the host sets the picker's mode from it, and the
copy has the screen's title ("Libraries", Fire's settings_libraries_title). 6b opens the screen from a "Libraries" row in the guide menu (the guide model's menu item and its drawn chip move
together in that PR, because the menu is drawn by hand), runs a read-only `LibrariesTask` for the listing and the stored choice, publishes the route with mode `change` without changing the scene's
load state, and handles Done through the change rules (`LibraryChoicesChange`) and a reload (`libraryChoiceChanged`). Back in change mode dismisses without saving.

### The publish contract of the two ways the picker is opened (6b)

- `LiveScene.libraryRoute` is the FIRST PICK's field (a picker or no-libraries route from the router, mode `first`, state `picking`). `LiveScene.librariesScreen` is the Libraries screen's own field
  (mode `change`, published by the guide's "Libraries" row after a read-only peek). They are separate observables, so a change event can never enter `showPicker`'s load-state path.
- A change event never replaces a pending first pick: MainScene drops a `librariesScreen` route while a picker is up (there is no queue; the guide cannot be open while the first pick is).
- A stale change event is dropped twice: LiveScene publishes only the result of its CURRENT peek task for the sign-in it began for (the same sender and fingerprint gate as the router's), and
  takes it back with an empty `librariesScreen` when a load starts or the session ends; MainScene also compares the payload's `userId` with the live session's `userId` (a public id: `LibraryRouteIsCurrent`
  reads nothing else, never the token) and the picker never reads the session.
- A saved choice or Retry reloads through `libraryChoiceChanged` in either mode; Back reloads nothing (`LibraryExitAction`: first asks the Sign out question, change dismisses). MainScene snapshots the mode when it
  shows the screen and decides every exit from that snapshot, so the mode cannot change between show and exit.
- The mode vocabulary is owned by `LibraryHost.bs` (the event normalises it, `LibraryRouteEvent` requires it, MainScene assigns it unchanged).

### 6b: what it does

The guide menu is Channels, Libraries, Sign out, Exit (`GuideMenuItems`; a "Libraries" chip is drawn between Channels and Sign out). OK on it asks `LiveScene.openLibraries`: only for a session scene that is on air
(`ready`) with no peek running, it closes the guide and runs a `LibrariesTask` (read-only; one token-bearing listing call), gates the result with `ResultGatePeek`, and publishes it on `librariesScreen` with mode `change`
(the load state does not change). A failed peek publishes an `unavailable` event (`LibraryUnavailableEvent`: the screen shows its load-failed line, no button, Back leaves); an expired session signs out through the
one failure place. MainScene shows the screen over the picture; Done goes through `LibraryChoicesChange` and reloads (`libraryChoiceChanged`); Back dismisses with no reload.

6b behaviour rules (from the #179 reviews): a finished peek is decided by `LibraryPeekOutcome` (a screen, an expired session, an error shown as the generic card, or nothing for a non-result), so a result whose ids are not
canonical still ends in the unavailable screen and nothing is a silent no-op after the guide closed; a listing with no video library opens the picker's no-libraries panel (Retry reloads). The peek ends on the current node's
answer whatever the gate says, is stopped when the guide or Channels open (and a peek is not started while Channels is open), and MainScene does not open the screen over the Sign out question (`modalUp`) or a picker that is up.
The load-failed phase is reached only by the Libraries screen's unavailable route (the first pick's failures are handled before it is shown, so its Retry is unaffected); the picker's render resets the button every time.

### The picker's focus (device batch finding)

A device batch found two blockers in the first version: a `CheckList` wraps from its last row to its first (a thin divider marks the wrap), so Down never left the list and Continue could not be reached; and
re-assigning the list's content on every press reset the focus to the first row. Root cause and fix: the list is now a `LabelList` (`vertFocusAnimationStyle="floatingFocus"`: no wrap, so a Down at the last row is
passed to the scene, which moves the focus to the button; Up returns to the last row with `jumpToItem`), each row's title carries its tick (`[x]` or `[ ]`), the content is assigned only when the set of rows
changes, and a press (`itemSelected`) updates the titles in place so the focus stays on the pressed row. The bullet dot seen beside the button is the standard `Button`'s default icon slot: the button now sets
`iconUri` and `focusedIconUri` to empty (UNVERIFIED on a device: the fields are documented, but the dot was not seen here). Device check: Down from the last row reaches Continue, Up returns to the last row, OK keeps the
focus on the row, no wrap divider, no dot.

**In-place row edit and its fallback.** The edit is the one thing not proven on a device (a row observes its `ContentNode`'s `ticked` field and redraws). If an older Roku OS does not redraw it, flip the one
constant `rowsInPlace()` in `LibraryPickerScene.bs` to `false`: the content is then assigned again and `jumpToItem` puts the focus back on the row that was focused (`m.focused`, kept by `onFocused` for this
only). The decision (in place, assign again, or a fresh list) is the pure `LibraryPickerRowsPlan`, tested headless. A disabled Continue (nothing ticked) is not focusable, so Down then stays on the last row.

**The rows are Fire's** (`LibrariesScreen.kt` LibraryRow and TickBox): `LibraryRow` is the `MarkupList`'s item component, a Panel card with a 28 px box drawn from `Rectangle`s (Line border; Orange fill and an Ink tick when ticked), the name in Manrope Medium 32 and the kind line in Manrope Regular 22, hidden when it repeats the name (`LibraryPickerRowKindLine`). The list keeps `floatingFocus`; that a `MarkupList` does not wrap with it is UNVERIFIED until a device run (#258), so `onFocused` also catches a wrap (last row to first, `LibraryPickerWrapped`), puts the list back on the last row and moves on to Continue. The focus ring is the list's default feedback, not Fire's Cream ring (UNVERIFIED how it looks). A one-row list that wraps onto itself cannot be told from no key.

### The Sign out question and Back on the picker (device batch finding)

**Copy.** The dialog read "Sign out of this server? You will need your user name and password to sign in again.", which is not Fire's text (and wrong after Quick Connect). Fire's question
(`settings_sign_out_question`, `settings_sign_out_note`, `settings_sign_out_stay`, `settings_sign_out`, pinned reference 94c4c413) is now used verbatim: "Sign out?", "You'll need to sign in again on this TV.",
the buttons "Stay signed in" (first, so the focused one) and "Sign out". Fire also names the server ("Signed in to <name>"); not added here.

**Back on the picker or the no-libraries panel.** Fire's picker hands Back to its caller, which goes to "Signed in as" (a screen with Switch user); the viewer is never signed out silently
(`LibrariesScreen.kt`, `SignedInViewModel.kt`). Here Back asks the Sign out question, and the old dialog had "Sign out" focused, so Back then OK landed on the empty Server address screen. With "Stay signed in" focused
Back then OK returns to the picker, as Fire's Back never signs out. A "Signed in as" screen is not built; the question is the stand-in (a Call made).

### The refused card is not a dead end (device batch finding)

**Finding.** With a lineup that was refused (too few titles to fill the channels) the card said "Press OK to try again" and only OK (retry) and Back (exit) did anything: no way to the Libraries screen or Sign
out, and a relaunch showed the same card.

**Fire's reading (pinned reference 94c4c413, read only).** Fire has no "refused" panel. A signed-in lineup with no channel is the slate `NoChannels` ("NOTHING ON THE AIR", detail "BACK, THEN MENU › CHANNELS"),
a lost library choice is `NoLibraries` ("NOTHING ON THE SHELF", detail "BACK, THEN MENU › SETTINGS › LIBRARIES"); both are in the `OFF_SCREEN` set (no flipping) and both leave Back to the guide, which with no
grid says "Nothing on the guide yet" and still has its menu row (Channels, Libraries, Sign out). So on Fire the viewer is never stuck: Back opens the guide, Back again the menu.

**Fix.** After a refusal Back (and the options key) opens the guide over the card with an empty model (`openEmptyGuide`): no cell is focused, the first Back goes to the menu row, Left reaches Sign out and
Libraries. Libraries opens the same peek and picker as on air (the result gate and `openLibraries` now accept the "refused" load state as well as "ready"); a saved choice reloads (`LoadStateActions` already
said refused restarts). The keys are the pure `LoadStateRestKey` (OK retries after a failure or a refusal; Back and options open the menu after a refusal only). A failed load keeps OK and Back as before:
the peek needs the server. Calls made: no copy change (the card line is the widest card text, docs/certification.md); a hint such as "Back for the menu" is draft copy for the owner.

### The Libraries screen while the peek runs (device batch finding)

**Finding.** With the server unreachable, OK on Libraries showed a black screen with no text for about 22 s, then "Can't connect to your server".

**Cause.** The peek's first call is the public-info probe, whose transport wait is 20 s (the reference's call timeout, `JfTimeoutMs`), plus the connect and the paint: about 22 s. Nothing was drawn until the answer.

**Fix.** The screen opens at once in a loading phase with Fire's `libraries_loading` line ("Loading your libraries…", `LibraryPickerLoadingText`): LiveScene publishes a loading event (`LibraryLoadingEvent`, the same shape as the unavailable one, route word `loading`) as the peek starts,
and the answer (the list, the unavailable line or the no-libraries panel) replaces it (`LibraryScreenMayShow`). Back on the loading line dismisses the screen and MainScene sets `librariesDismissed`, which stops the peek, so its answer never opens a screen
over the picture. Any answer that shows nothing (a sign-out, a dropped result) clears the loading line first. The wait is bounded: each of the peek's two calls waits at most `LibraryPeekWaitMs()` (8 s), so an unreachable
server reads "Can't connect to your server" after about 8 s, 16 s at the very most; the first load keeps the 20 s probe. 8 s is this port's choice, not a reference value (a device measurement could settle it).
Also here (crew:security NITs on the refused menu): `openEmptyGuide` returns when there is no session, and `dropLineup` clears `m.lineupAccount`.

Review notes (crew:security CONCERN, #185), each checked against the code: (1) an older peek's late answer never reaches `onPeekResult`'s decision: `LibraryPeekResultStep` says "ignore" for a node that is not the current peek's, so it cannot clear the next peek's loading line (headless test of that sequence); the current peek's answer that shows nothing clears its own line. (2) `librariesDismissed` is set only for a dismissal in change mode, never for the first pick's exits or the Sign out path; `stopPeekTask` is idempotent (it acts only while `m.peekTask` is set) and touches only the peek's node, no session state. (3) A loading line cannot outlive the session: a sign-out or expiry ends in `showSignIn` (`hidePicker` resets `pickerLoading`) and `endSession` clears the screen and stops the peek (convention checks pin both). (4) Back on the loading phase leaves (`LibraryPickerBack`, unit check), unlike a save in progress. (5) `dropLineup` clearing `m.lineupAccount` does not touch `gateView` or `ResultGatePeek` (neither reads it; only `openChannels` does), and `LibraryPeekMayStart` (tested) lets the peek start from the "refused" state; `openEmptyGuide` has one caller (the Back key) and returning false leaves the key unhandled with the card already on screen. (6) `JfReqLibraries` and `JfReqPublicInfo` build a fresh request per call (`JfRequest` returns a new associative array and headers each time), so setting `timeoutMs` on one never leaks into another call.


## "Use my collections" (#263)

The Libraries screen ends with one more row, "Use my collections" (Fire's `CollectionsRow`, its words), on by default. Differences from Fire, on purpose: it is a tick box like the library rows (Fire draws a switch), and there is no "Takes effect tomorrow" line, because this channel builds the lineup afresh: Done saves the flag with the choice, and the lineup built next reads it (`LineupTask`, the `household` option of `LineupFromSnapshot`). Off drops the household's own collection sources (the ones not named "... Collection") from every starter. The flag is stored by `platform/HouseholdFlagStore.bs` (`docs/session-storage.md`).
