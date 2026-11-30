# Catalog sync, PR 2: the loading screen

Part of the Roku item 4 plan (see `docs/catalog-sync.md` once the policy PR has landed; this file stands alone so the two PRs never conflict). The words, the count and the bar are `src/source/ui/SyncScreen.bs` (section 4w); `LiveScene` draws them.
A screen-only change over the progress the fetch already reports (no new request, no session or token path).

## What it shows (Fire's first-sync screen, reference 94c4c413)
- Starting: "Getting your library ready", "Asking your server for your library…", an empty bar track.
- Reading: "This can take a few minutes.", the bar filling and "N of M programmes" (the total is the sum of the first pages' `TotalRecordCount` the fetch has seen; it grows as the next library starts). With no total yet: "N programmes so far" and an empty track. The count line flips from "N of M" to "N so far" if more is read than was declared.
- Building: "Building your channels…" with an empty track (Fire's unknown-length bar).
- Failed: "Your library isn't ready yet" and a Retry button, the only focusable thing (the scene's OK key still retries). No bar.
- Nothing takes focus while it loads. The fetch's progress record gained one count, `declaredItems`.

THE SWITCH: `SyncScreenFireCopy()` (true = Fire's words and screen; false = the old "Loading your library" cards word for word, no bar, no button, OK to retry).

## The bar
It never goes back and is never full while reading: the fill is capped at `SyncScreenWalkCap()` (0.95). Roku learns each library's total when that library starts, so a first library read 200 of 200 would otherwise hold the bar full while the second
reads 200 of 400 up to 399 of 400. Fire's full bar is its "ready" screen, which Roku has no equivalent of. `SyncScreenNextFloor` keeps the largest fill shown and starts over for a load that starts again, a failure and the building phase, so a Retry
after a failure at 60% begins empty and a later load does not start full (`beginLibrary` reaches `startLibraryLoad`, which shows "starting"; the reset is in the pure floor function, so it does not depend on which path started the load).

## Layout and the guide
The bar, count and button are placed in one place (`showSyncScreen`) from the card line's own position and width, so they follow the card when `setPicture` moves it. A load is never shown beside the guide: the guide cannot open while there is no lineup
(`openGuide` returns false with no model or channel, which covers a load that is up and a failed one), and a load that starts closes it (`dropLineup`). The Retry button is centred while it stays 320 wide; the count and the button are never shown together,
so their boxes may overlap.

## Calls made
- Dropped Fire's "This only happens once": Roku walks the library on every load, so the sentence would be false; the line reads "This can take a few minutes."
- "Waiting for your network…" is not shown: it is Fire's WorkManager retry state, and Roku has no automatic retry; a failed walk is the failure screen and Retry.
- "Sign in again" is not a button: a refused session still signs out at once and the sign-in screen shows (existing behaviour, `loadFailed`); Fire's button is the same step one press later.
- The failure screen has no reason line: Fire's per-reason lines for the first sync were not traced; the Update library PR uses the failure words from the policy.
- ASCII apostrophe in "isn't" (Fire uses a typographic one).
- The fill is capped at 0.95 while reading (above).
- Tests: the words, the count, the fill and the floor are behavioural (section 4w). The wiring (`showSyncScreen`, hiding the widgets on every other card, the focus handoff from a hidden Retry) is pinned by source checks only and is DEVICE-CHECKED ONLY.
- New UI copy (draft table for the PR body): "Getting your library ready" / "Asking your server for your library…" / "This can take a few minutes." (Fire's, one clause dropped) / "N of M programme(s)" / "N programme(s) so far" / "Building your channels…" / "Your library isn't ready yet" / "Retry".
