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
