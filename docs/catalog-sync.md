# Catalog sync (Roku item 4)

Matches Fire's local catalog sync where Roku can. Reference: the Fire app at 94c4c413 (read only): `data/library` (`FirstSync*`, `StayCurrent*`, `SyncRetryPolicy`, `SyncTriggerPolicy`, `RunnerSyncNow`), ADR-0015,
the onboarding and guide `strings.xml`. Plan and order were agreed with the orchestrator; this file grows with each PR.

## What Fire does (summary)
First sync walks the ticked libraries into a local database with per-page checkpoints; stay-current reconciles ids on every open and runs an incremental pass when the last success is over 6 h old, plus a 6 h periodic job
and never retries itself; the lineup is rebuilt when the catalog moved; a manual "Update library" row shows Updating / Updated at / the failure. A server failure is retried 3 times, a network failure for as long as it lasts, a
rejected session and gone libraries never.

## What Roku has
No persisted catalog: every load walks the chosen libraries into an in-memory snapshot. The lineup is rebuilt every minute from that snapshot; nothing refetches while the channel is open.

## PR 1: the policy (`src/source/app/SyncPolicy.bs`, tests in `tests/syncpolicy.test.brs`, section 4v)
Pure and unwired: `SyncVerdict` (Fire's `SyncRetryPolicy`), `SyncIsStale` / `SyncPlanOnOpen` / `SyncPlanPeriodic` (Fire's `SyncTriggerPolicy`), and the Update library words (`SyncRunningLine`, `SyncDoneLine`,
`SyncFailureReason` / `SyncFailureLine`, Fire's strings verbatim). Outcome and kind names are constants (`SyncKindNetwork()` ...), so a typo cannot silently fail closed.

- **Times.** Wall-clock milliseconds (about 1.8e12): only a finite Double or LongInteger is a time. An Integer or a Float is rejected. A caller converting seconds widens first: `(0# + dateTime.AsSeconds()) * 1000#`
  (`roDateTime.AsSeconds()` is an Integer; `* 1000` in Integer arithmetic overflows silently). The wiring PR owns that conversion.
- **Fail closed, one rule.** An input that is not what it says never starts the heavier pass: a bad last success or now is never stale; an interval that is not a time, or is 0 or less (negative too), is OFF (nothing runs).
  A valid last success ahead of a valid now means the clock went back: stale, as in Fire.
- **Kill switch.** `SyncRefreshIntervalMs()` is the default (6 h, Fire's) and cannot be 0. The planners take the interval as an argument; 0 or less, or not a time, means off. The wiring PR decides where an off value comes from.
- **Attempts.** `priorFailures` counts the failed runs before this one; the first failure is judged with 0. The cap of 3 means three retries, so a run is made at most four times. Every outcome but "completed" needs a valid count
  first, so even the uncapped network retry stops on a count it cannot trust.

## Calls made
- **In memory only.** There is no persisted catalog this item: the registry is about 16 KB and cache-file storage (`cachefs:/`, `tmp:/`) is unverified on a device. This is the main gap against Fire (no resumable first sync,
  no "only happens once"); a later PR could persist after a device probe on the synthetic server.
- "Last success" is a wall-clock time kept in memory; it is gone after a relaunch, so an open is always a fresh walk.
- Fail closed: an outcome the policy does not know stops (no retry), as does a bad attempt count.
- Fire's mapping of `cacheRace` to the "server had a problem" line is kept; a Roku walk has no stored copy to race, so the kind is carried for parity only.
- A cancel has no failure line (nothing is shown for one). A kind with no sentence of its own, and a typo, read as "The server had a problem.": a Roku choice, because Fire's kinds are a closed enum and these are strings.
- New UI copy: none (Fire's strings, verbatim).

## PR 2: the loading screen
The words, the count and the bar are `src/source/ui/SyncScreen.bs` (section 4w); `LiveScene` draws them. A screen-only change over the progress the fetch already reports (no new request, no session or token path).

### What it shows (Fire's first-sync screen, reference 94c4c413)
- Starting: "Getting your library ready", "Asking your server for your library…", an empty bar track.
- Reading: "This can take a few minutes.", the bar filling and "N of M programmes" (the total is the sum of the first pages' `TotalRecordCount` the fetch has seen; it grows as the next library starts). With no total yet: "N programmes so far" and an empty track. The count line flips from "N of M" to "N so far" if more is read than was declared.
- Building: "Building your channels…" with an empty track (Fire's unknown-length bar).
- Failed: "Your library isn't ready yet" and a Retry button, the only focusable thing (the scene's OK key still retries). No bar.
- Nothing takes focus while it loads. The fetch's progress record gained one count, `declaredItems`.

THE SWITCH: `SyncScreenFireCopy()` (true = Fire's words and screen; false = the old "Loading your library" cards word for word, no bar, no button, OK to retry).

### The bar
It never goes back and is never full while reading: the fill is capped at `SyncScreenWalkCap()` (0.95). Roku learns each library's total when that library starts, so a first library read 200 of 200 would otherwise hold the bar full while the second
reads 200 of 400 up to 399 of 400. Fire's full bar is its "ready" screen, which Roku has no equivalent of. `SyncScreenNextFloor` keeps the largest fill shown and starts over for a load that starts again, a failure and the building phase, so a Retry
after a failure at 60% begins empty and a later load does not start full (`beginLibrary` reaches `startLibraryLoad`, which shows "starting"; the reset is in the pure floor function, so it does not depend on which path started the load).

### Layout and the guide
The bar, count and button are placed in one place (`showSyncScreen`) from the card line's own position and width, so they follow the card when `setPicture` moves it. A load is never shown beside the guide: the guide cannot open while there is no lineup
(`openGuide` returns false with no model or channel, which covers a load that is up and a failed one), and a load that starts closes it (`dropLineup`). The Retry button is centred while it stays 320 wide; the count and the button are never shown together,
so their boxes may overlap.

### Calls made (PR 2)
- Dropped Fire's "This only happens once": Roku walks the library on every load, so the sentence would be false; the line reads "This can take a few minutes."
- "Waiting for your network…" is not shown: it is Fire's WorkManager retry state, and Roku has no automatic retry; a failed walk is the failure screen and Retry.
- "Sign in again" is not a button: a refused session still signs out at once and the sign-in screen shows (existing behaviour, `loadFailed`); Fire's button is the same step one press later.
- The failure screen has no reason line: Fire's per-reason lines for the first sync were not traced; the Update library PR uses the failure words from the policy.
- ASCII apostrophe in "isn't" (Fire uses a typographic one).
- The fill is capped at 0.95 while reading (above).
- Tests: the words, the count, the fill and the floor are behavioural (section 4w). The wiring (`showSyncScreen`, hiding the widgets on every other card, the focus handoff from a hidden Retry) is pinned by source checks only and is DEVICE-CHECKED ONLY.
- New UI copy (draft table for the PR body): "Getting your library ready" / "Asking your server for your library…" / "This can take a few minutes." (Fire's, one clause dropped) / "N of M programme(s)" / "N programme(s) so far" / "Building your channels…" / "Your library isn't ready yet" / "Retry".

## PR 3: the stay-current refresh (`src/source/app/SyncRefresh.bs`, `ResultGateRefresh`, `LiveScene`; sections 4x, 6d and 7l)
A lineup that is on air is refreshed in the background every `SyncRefreshIntervalNow()` (6 h, the policy's default; 0 when `SyncRefreshOn()` is false: then no timer ever starts and nothing is read). Fire's stay-current never retries itself and neither does this:
the next tick is the retry. Roku has no stored catalog and no change cursor yet, so a refresh is the SAME read as the foreground load (a second `SnapshotTask` node, no new request, no new input); the cheaper reconcile and incremental passes are PR 4.

**How it runs.** The timer is armed when the lineup first comes on air (`onLineup`, the state becoming `ready`). `onRefreshTimer` asks the pure `SyncRefreshTick` (session mode, lineup `ready`, a session, no refresh or trial already running, the item count known and
within `SyncRefreshMaxItems()`), then starts one `SnapshotTask` node (`background = true`) and observes only its `result`. The node reads the stored session and the stored library choice itself, as the foreground one does, so no token, address or choice is on a field.
A snapshot over `SyncRefreshMaxItems()` is "keep" (rejected).

**The trial (a refresh can never take a working lineup off air).** An accepted snapshot is not handed to the scene's own lineup task. A SECOND `LineupTask` node builds a lineup from it (`startTrial`), and `onTrialResult` commits only when the engine built a lineup from
it (`source` "snapshot") with something to flip through (`GuideFlipOrder` count above 0): `SyncRefreshTrialVerdict`, rows for a refused, an empty, a stand-in and a bad result. A refused or empty trial is discarded: the old snapshot and lineup are untouched, nothing is
shown, the load state is not touched (the scene's `onLineup`, which would drop the lineup on a refusal, never sees it). A commit waits in `m.pendingSnapshot` and is handed over by `startLineupTask` only when the lineup task is idle; the old snapshot field is released first,
and the lineup cache is cleared, because its key does not name the snapshot (a cached lineup would otherwise be handed back for up to half an hour). The lineup is then rebuilt by the existing path (a channel that left is the existing "lost" handling).

**Gating (proof).** The refresh answer is used only if `ResultGateRefresh` (6d, one row per case) takes it: the sender is the scene's CURRENT refresh node, session mode, load state exactly `ready`, a usable session, the SAME sign-in fingerprint as the attempt (an empty one is never
the same), the attempt the refresh started in (`refreshRevision` = `revision`), and never a cancelled result. The trial answer goes through `ResultGateLineup` (the sender is the current trial node, the same revision, ready, the same sign-in). `stopRefresh` (called by
`stopLibraryTask`, so by every load start, choice change and `endSession`) unobserves and cancels the walk, stops the trial, stops the timer and discards a waiting snapshot. The snapshot is applied only if its server id equals the lineup task's.

**SessionExpired (proof).** A gated refused-session answer goes through `loadFailed(result, false)`, the foreground path's own function (state "expired", then `sessionExpired`, then the sign-out); the timer stays stopped and `endSession` clears the rest, so it cannot loop.
A real refusal by the server (a 401) is SessionExpired for the walk; but a stored session that is GONE or CHANGED while a background walk runs is a Cancelled result (`JfSnapSessionChangedFailure(background)`, tested), which the gate drops: a re-sign-in written to the store before the
scene's session updates is never signed out by a six-hourly walk. A foreground load keeps its SessionExpired.

**A failed walk (proof).** Anything but an acceptable snapshot or a refused session is "keep": nothing is applied, the old snapshot and lineup are untouched, nothing is shown, and the timer goes on (the next tick is the retry), except that a dropped answer re-arms the timer only
when it is still the same sign-in. A convention check pins that nothing in the refresh or the trial assigns to the scene's own task (`m.task.snapshot`, `serverId`, `userId`) and that `m.pendingSnapshot` is assigned once, from a committed trial.

**No leak (proof).** The refresh code (the subs above and `gateView`) has no `print`, no `JfDebugTrace`, no token, base URL or address (a convention check reads them), shows no failure copy at all, and reads the answer's reason only as a fixed word. The node's result is
`{ ok, reason, causes }` or the snapshot (no URL, header, body or server text, per SnapshotTask's contract).

**The first-sync screen (#188).** A refresh NEVER shows it: no `showCard`, `showRestCard`, `showSyncScreen` or `showLoadFailedCard`, no `progress` observer, no assignment to `m.loadState`, and it never touches `m.syncFloor` or the loading widgets (`SyncScreenNextFloor`, `showSyncScreen` and `hideSyncScreen` are called only by the foreground load; pinned by the same check, which now also rejects any `SyncScreen` or `syncFloor` in the refresh code). After the merge with #188 the only shared hunk is `onSnapshotResult`: `showSyncScreen("choosing", invalid)` (the foreground's screen) followed by `m.refreshItems = ...` (the refresh's item count); the refresh timer is armed in `onLineup`, not there.

**Memory (a device item).** While a refresh runs the old snapshot stays in memory, and during a trial there are several snapshot-sized copies at once, plus lineups: (1) the old snapshot in the lineup task's field; (2) a copy in that task's own thread if a rebuild is running; (3) the walk
node's `result` field; (4) the render-thread copy `event.getData()` returns; (5) the trial task's `snapshot` field; (6) the copy the trial thread reads; and two lineups (the trial's built lineup and its `getData` copy) next to the scene's own. The scene keeps no copy of its own while the trial
runs (the candidate is read back from the trial node when it commits), the old field is released before a commit assigns the new one, a lineup over `SyncRefreshMaxItems()` (20,000 items) is not refreshed, and the WALK stops early past that limit (`SnapshotTask.maxItems`, set only for background walks,
`JfSnapOverCap`, tested: a result far over the guard is never built, copied or handed over). The walk's own cap is 50,000. The batch should measure free memory with the walk and the trial running (`docs/spikes/device-checklist.md`).

**Verified from the code (review round 2).** (a) The hand-off has its own idle check: `startLineupTask` swaps the snapshot (and clears the cache) only when `m.task.state <> "run"` and the sign-in is still the attempt's (`ResultGateSameSignIn`); otherwise the snapshot stays pending, and the minute tick is the main path that hands it over (`onLineup` also tries, but its result can arrive while the task still reads as running)
(`stopRefresh` no longer touches it; a load that starts over discards it). (b) `LineupTask.xml` has these inputs: `nowSeconds`, `utcOffsetMinutes`, `snapshot`, `serverId`, `userId`, `snapshotRevision`, `useSyntheticSnapshot` and `cache`; the scene sets `useSyntheticSnapshot` only outside session mode and `cache` only to clear it, so
the trial (which sets the other six, and leaves the switch off and the cache empty so it computes fresh) runs on the same inputs as the real rebuild; the lineup task also reads the viewer's channel choices itself from the registry, the same in both. A convention check compares the fields the trial sets with the component's interface.
(c) `ResultGateLineup` accepts a ready session's snapshot lineup of this attempt (tests: accept, refused taken for the verdict to discard, older revision, another sign-in, older node, not-ready states dropped), so a trial is not silently dropped.

**Stuck nodes and a rescan (my choices).** A refresh or trial node that has been busy for two intervals is dropped by the tick (`SyncRefreshIsStuck`, a monotonic clock; `dropRefreshNodes`, which leaves the repeating timer running, so a replacement that also hangs is dropped at a later tick too, pinned) so a lost node cannot stop the refresh until the next load. A refreshed library under HALF the held one (for a held library of 20 or more items) is not tried until a second
refresh AGREES with it (within a tenth of the first one's count): a rescan in progress must not make the viewer's channels disappear (`SyncRefreshDropVerdict`, 14 rows); a refresh that recovers is accepted at once. Both are constants in the pure file.

**Calls made.** (1) Kill switch `SyncRefreshOn()` (true); the interval is the policy's 6 h. (2) The memory guard is a guess. (3) One full re-walk stands in for Fire's reconcile plus incremental until PR 4. (4) The trial builds the lineup twice on a commit (once to judge, once on the scene's own task); a cost, not a risk, and off the render thread.
(5) Not device-verified: a 21,600 s Timer on a running channel, the memory of the copies above, the cost of a walk and a trial on a big library. (6) No new UI copy.

**Known costs (review round 3).** The walk's item limit is checked before each next request, so the last page can finish over it; `SyncRefreshOutcome`'s own guard then rejects the snapshot. A library that has grown past `SyncRefreshMaxItems()` is not refreshed at all (the tick skips it) and one whose refreshed walk lands just over costs a walk of about 20,000 items every 6 h that ends in "keep"; accepted until a device run says otherwise.

## PR 5: the Update library chip (`src/source/app/SyncNow.bs`, `GuideModel`, `GuideOverlay`, `LiveScene`; sections 4y, 4x, 6b)
Fire's settings sheet has an "Update library" row with a state line; Roku's equivalent of that sheet is the guide's menu row, so the chip sits there: Channels, Libraries, **Update library**, Sign out, Exit (`GuideMenuItems`). OK on it runs the stay-current refresh NOW and the line under it says what
happened, in Fire's words: "Updating…", "Updated at <time>" (the guide's clock text, local), or the failure sentence with " Nothing changed." (a refresh that failed kept the old snapshot, so it never wrote anything): "Couldn't reach the server.", "Sign-in expired.",
"The server had a problem.", "The server sent something StationBreak couldn't read.", "This TV's libraries are gone from the server. Choose them in Libraries."

**No second request path (proof).** A press calls `startSyncNow`, which calls `launchRefresh`, the very function the timer's tick uses (the only place a refresh `SnapshotTask` is created, pinned): the same task (`background = true`: a changed store is a cancel, never a sign-out),
the same `ResultGateRefresh`, the same trial lineup (`startTrial`, `ResultGateLineup`), the same `loadFailed` sign-out for a refused session. The chip adds no `CreateObject`, no observer, no field with a secret and no log line (a convention check reads its five subs: no card or loading-screen call, no token, address or print).
A background refresh already in flight is joined (the chip says Updating… and the same answer ends it), not doubled.

**State (pure, `SyncNow.bs`, 71 checks).** A press is ignored while running, and when the scene cannot run one: `SyncRefreshMayRun` (session mode, the lineup `ready`, a session, the item count within the memory guard) is the rule the tick shares. An answer ends only a RUNNING update: a snapshot that
the trial commits is "Updated at"; a failure maps by `SyncKindOfReason` (a connection that did not work = network, a refused token = sign-in expired, no library left = libraries gone, the rest = server); an EMPTY snapshot for a lineup that held items, a snapshot over the guard, and a snapshot the
engine could not build a lineup from are all "suspect" (Fire rejects an empty list for a library that had items the same way) and are not applied. A refused session signs out through the foreground's path and nothing is shown. Cancel = Idle: a load that restarts, a sign-out or a dropped answer returns a running
update to idle (`cancelSyncNow`). The 15-minute bound is a one-shot Timer (`onSyncNowTimeout`): a running update ends as a server failure, the walk and trial in flight are dropped by `dropRefreshNodes` (the teardown the stuck-node recovery uses, which leaves the background timer running) and the timer is armed again; `SyncNowExpired` is the pure form.

**The first-sync screen.** The chip never shows it: no card, loading-screen or `m.syncFloor` call in its subs (pinned), the guide stays open and only the line changes.

THE SWITCH: `GuideUpdateChipOn()` in `GuideModel.bs` (true). False removes the entry from the menu (`GuideMenuItemsFor(false)`, tested) and the overlay draws Sign out and Exit in their old places; nothing in `SyncNow` is then reachable. It is independent of `SyncRefreshOn()` (the background refresh).

**Review round 1 (crew:security).** (1) An Update library does NOT skip #189's rescan guard: a refreshed library under half the held one (held of 20 or more items) ends the update as "suspect" (" Nothing changed.") and is remembered (`m.refreshDropSeen`); a second press whose walk agrees within a tenth is accepted. An empty snapshot for a lineup that held items is suspect for an update whatever its size (`SyncNowAnswer`, now on the apply path too); a snapshot that passes goes to the trial, which still discards a lineup with nothing to flip through. (2) `resetSyncNow` returns the state to idle and clears the guide's line unconditionally in `endSession` and `startLibraryLoad` (so a new sign-in, a user switch and a library-choice restart never see a stale "Updated at" or failure line). (3) A press is not allowed while a committed snapshot is still waiting for the lineup task (`SyncNowMayPress`), so the current snapshot, the waiting one, a new walk and the trial's copy are never all held by repeated presses. (4) `HttpForbidden` reads as a server problem, not "Sign-in expired."; the chip respects `SyncRefreshOn()` too (one switch stops every walk, the chip included; `GuideUpdateChipOn()` hides it); the timeout re-arms the background timer only for the same sign-in.

**Review round 2 (crew:security).** The "second reading within a tenth" rule was built for background ticks hours apart; a manual retry comes seconds after the first "suspect" line, and a server in the middle of a rescan often returns about the same partial count twice. So the decision is now ONE pure function used by the background refresh and the Update library alike (`SyncNowApplyDecision(running, result, held, dropSeen, nowMs)` -> `{ action: "trial" | "suspect", dropSeen }`, 18 rows plus a two-quick-presses check): a big drop is stored with a MONOTONIC time (`m.refreshDropSeen = { count, atMs }`), and a second reading confirms it only if it agrees (within a tenth) AND is at least `SyncDropMinGapMs()` (10 minutes) after the stored one; an agreeing reading that comes sooner is suspect again and does NOT replace the stored one (the clock keeps running); a reading that does not agree replaces it; a stored reading older than `SyncDropMaxAgeMs()` (two refresh intervals, 12 h) or without a usable time is forgotten; a manual empty answer leaves the stored reading alone (a runner pin: `m.refreshDropSeen` is only ever assigned `invalid` or the decision's). **What the viewer sees:** the first press on a partial listing ends "The server sent something StationBreak couldn't read. Nothing changed."; a second press within ten minutes ends with the SAME line (nothing changes, and the line gives no reason, by design: Fire's sentence is kept); a press ten minutes or more later that sees the same partial listing is accepted ("Updated at ..."), and the lineup then shrinks to it (recoverable: nothing is persisted, the next refresh restores it). Nits: a press while a committed snapshot still waits for the lineup task now JOINS that hand-off ("Updating…" until it lands, then "Updated at"), instead of being silently ignored, and launches no second walk (`SyncNowShouldLaunch`); `onSyncNowTimeout` stops the background timer explicitly when the sign-in changed.

**Calls made.** (1) The line takes the place of the focused programme's overview text while the menu row is focused: nothing else on the guide is free to hold it, and the grid starts at y 498. A device check should confirm it reads. (2) The chip is ignored unless the lineup is ready (a refused card is retried with OK, a
failed one too); it is also ignored for a library over the memory guard, silently. (3) The time is the local clock in the guide's format ("8:12 PM"); Fire uses the device's own format. (4) The chip's width (212) widens the row; Sign out and Exit moved right by 224 px (the row ends at x 1024, inside the panel's 1184). (5) "Updated at" appears
after the trial commit, and the lineup is rebuilt just after, so a change shows in the guide within a minute (the existing per-minute rebuild) or at once when the lineup task is idle. (6) New UI copy: only the chip's label "Update library" (Fire's `guide_settings_sync_now`); every line is Fire's. (7) Not device-verified: the layout, the line's readability, the Timer, the
walk and trial on a real library; the wiring is source-pinned plus pure-tested, device-checked only.

## PR 6a: the lost-block repair, as a pure unit (`src/source/core/GapFill.bs`, `src/source/app/LineupRepair.bs`; sections 4z and 4za)
Fire repairs a block whose item left the library (ADR-0025, spec 26; `GapFill.kt`, `LostRepair.kt` at 94c4c413): a successor by id if the channel admits it, else `GapFill.pick`: the longest live item of the day pool that still fits what is left of the block (never past its
end, never the gone item), ties by `splitmix64(base xor fnv1a64(id))` with `base = splitmix64(fnv1a64(channel) + slotStartMs)`; time nothing fits stays a gap. The programme on air and everything that ended are kept. This PR ports that as pure, UNWIRED code (nothing calls it).

**Provenance, said plainly.** The only Kotlin-sourced vector is the reference's own pinned order (`GapFillTest.kt` lines 95 to 104, `pinnedOrder_forAFixedChannelSlotAndEqualRuntimes`: channel "pinned-channel", slot 1760000000000, eight 30-minute items `id(1)` to `id(8)` (`id(n)` is `LineupFixtures.kt` line 92), a 90-minute
gap: `id(4)`, `id(7)`, `id(1)`), and the port reproduces it. There is NO JVM here, so the base and key vectors (six channel and slot pairs, one with a non-ASCII channel, one with an emoji, one whose slot start has non-zero low 24 bits, one pre-1970), the UTF-8 bytes and the wrap were computed by an INDEPENDENT Python implementation of
the same formulas: they check this arithmetic, they are not Kotlin-sourced. I read the Kotlin in full; structure and formula follow it. Differences: none known except text the reference treats as malformed (see below).

- `GapFill.bs`: `GapFillPick`, `GapFillExclusions`, `GapFillBase`, `GapFillKey`. Times are Doubles of whole milliseconds (a fraction is floored: no sub-millisecond sliver). A slot start before 1970 wraps modulo 2^64 as Kotlin's `Long.toULong()` does. The channel id is hashed as UTF-8 with the 4-byte branch (an emoji is 240, 159, 152, 128; every byte is 0 to 255);
  a device spells an emoji as one character and a UTF-16 interpreter (the headless one) as a surrogate pair, both give the same bytes (the code point branch is tested directly, the pair branch through the string); a lone surrogate has no Kotlin analogue here and is replaced by U+FFFD (EF BF BD), the replacement `encodeToByteArray` documents (not run).
- **Contract (decided now, because changing a signature later breaks the wiring):** every id set is an ASSOCIATIVE ARRAY keyed by id (lower-case hex, so key folding cannot join two ids): the live set, the exclusions, the successors (`{ goneId: successorId }`) and the admitted successors (`{ "channelId|itemId": true }`), so a lookup is one step however large the library is (a 20,000-item library has thousands of gone blocks to ask about); a pool entry is `{ id, runtimeMs }`.
- `LineupRepair.bs`: `LineupRepairGone(lineup, liveSet, successors, admitted, nowMs)` over the guide-shaped lineup: only the blocks whose item is gone are replaced (a live, admitted successor that is not gone itself and is not the gone id airs in the block's slot from the block's own media start, shorter than the slot or not: the block keeps the slot's times and the rest is the player's concern, as the reference's piece does;
  else the gap fill; a slate for time nothing fits); a block is repaired only when it is still AHEAD (it starts after `nowMs`: a block that ended and the block on air are kept) and has positive length; the day still covers its window; a second run repairs nothing while the items it filled with stay live (when a filler itself leaves, the next run repairs it); the input is never changed (a text snapshot before and after).
  Runtimes and times may be any number type (a lineup that came through `ParseJson` has Integer, LongInteger or Float): they are read as Doubles and floored. A successor chain is not followed: a successor that is gone itself is not taken.
- **Against the reference (read):** two gone blocks of one day are filled independently, each from its own slot start (so each has its own tie order and can pick the same item), as in `LostRepair.fixOf`: nothing remembers what an earlier block picked; the reference's day pool is the whole epoch pool (it includes the items already airing that day), while the guide-shaped lineup carries no pool, so here a day's pool is the live items its own blocks name (the ones that air that day), which is narrower: the one real difference, and why this stays a unit.
- **The evidence (4za, over the real day builder, asserted exactly):** with eight items of 30 to 60 minutes the day has 12 blocks; removing ONE item from the pool and re-laying the day out leaves exactly 1 of the 12 the same, while the repair changes exactly the blocks that named the gone item and no other. That is what a refresh does today (#189 swaps the snapshot, so the rest of the day is re-laid out from the new pool), and it is the gap against Fire below.

**Calls made (PR 6a).** (1) Not wired; no behaviour change; no kill switch is needed until 6b. (2) KNOWN GAP AGAINST FIRE, skipped by decision: Fire's D1 keeps today stable until the broadcast-day boundary (a repair changes only gone items' blocks; new items wait for tomorrow). Roku re-lays the whole rest of today out when #189's refresh commits (the programme on air keeps playing until its block ends); 6b (day-stable refresh) is NOT approved and waits for the device batch. (3) Successors (Fire's `ReIdMatch`/`ReIdRead`, not read here) are an input, not computed. (4) The pool is narrower than the reference's (above). (5) No authenticated path, no copy.
