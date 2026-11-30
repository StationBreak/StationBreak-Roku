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

## PR 3: the stay-current refresh (`src/source/app/SyncRefresh.bs`, `ResultGateRefresh`, `LiveScene`; sections 4x and 6d)
A lineup that is on air is refreshed in the background every `SyncRefreshIntervalNow()` (6 h, the policy's default; 0 when `SyncRefreshOn()` is false: then no timer ever starts and nothing is read). Fire's stay-current never retries itself and neither does this:
the next tick is the retry. Roku has no stored catalog and no change cursor yet, so a refresh is the SAME read as the foreground load (a second `SnapshotTask` node, no new request, no new input); the cheaper reconcile and incremental passes are PR 4.

**How it runs.** `armRefresh` starts a repeating Timer once a load's snapshot is in (the lineup is then built); `onRefreshTimer` asks the pure `SyncRefreshTick` (session mode, lineup `ready`, a session, no refresh already running, the item count known and within
`SyncRefreshMaxItems()`), then starts one `SnapshotTask` node and observes only its `result`. The node reads the stored session and the stored library choice itself, as the foreground one does, so no token, address or choice is on a field. On success the new
snapshot waits in `m.pendingSnapshot` and is handed to the lineup task by `startLineupTask` only when that task is idle (never assigned while it runs); the lineup is then rebuilt from it (the same rebuild that runs every minute from the old snapshot),
so a library change reaches the guide, the banner and the on-air channel through the existing lineup path (a channel that left is the existing "lost" handling).

**Gating (proof).** The answer is used only if `ResultGateRefresh` (tests in 6d, one check per row) takes it: the sender is the scene's CURRENT refresh node (an older or stopped node is dropped), session mode, load state exactly `ready` (a load that restarted,
failed, was refused or expired drops it), a usable session, the SAME sign-in fingerprint as the attempt (another user or device is dropped, an empty fingerprint is never the same), and the attempt the refresh started in (`refreshRevision` = `revision`; every new attempt
bumps the revision), and never a cancelled result. A refresh in flight is stopped, unobserved first, by `stopLibraryTask` (so by every load start, library choice change and `endSession`), and `endSession` stops it in session mode. A new load discards a snapshot still
waiting in `m.pendingSnapshot`. The new snapshot is applied only if its server id equals the lineup task's (another server's data is never swapped in).

**SessionExpired (proof).** A refused session in the gated answer goes through `loadFailed(result, false)`, the very function the foreground load uses (state "expired", then the scene's `sessionExpired`, then the sign-out); the refresh timer stays stopped and `endSession`
clears the rest, so it cannot loop. A SessionExpired that fails the gate (an older node, another sign-in) does nothing.

**A failed walk (proof).** Anything but a snapshot or a refused session is "keep": nothing is applied, the old snapshot and lineup are untouched, nothing is shown, and the timer goes on (the next tick is the retry). A success with no items list is "keep" too.

**No leak (proof).** The refresh code has no `print`, no `JfDebugTrace`, no token, base URL or address (a convention check reads its four subs), shows no failure copy at all, and the answer's reason is read only as a fixed word. The node's result is `{ ok, reason, causes }` or the
snapshot: no URL, header, body or server text (SnapshotTask's contract).

**The first-sync screen (#188).** A refresh NEVER shows the loading screen: it calls no `showCard`, `showRestCard` or `showSyncScreen`, never observes `progress` and never sets `m.loadState` (a convention check pins all four). The screen belongs to the foreground load only.

**Calls made.** (1) Kill switch `SyncRefreshOn()` (true); the interval is the policy's 6 h. (2) Memory guard: the old snapshot stays in memory while the new one is read, so a lineup over `SyncRefreshMaxItems()` (20,000 items) is not refreshed; a guess, to be measured on a device
(the walk's own cap is 50,000). (3) One full re-walk stands in for Fire's reconcile plus incremental until PR 4. (4) The timer starts when a load's snapshot is in and is not shifted by the viewer's activity. (5) Not device-verified: a Timer of 21,600 s on a running channel,
the memory use of two snapshots, the cost of a walk on a big library; the batch measures them. (6) No new UI copy.
