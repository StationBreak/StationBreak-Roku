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
