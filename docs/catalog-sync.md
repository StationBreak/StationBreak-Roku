
## PR 2: the loading screen (`src/source/ui/SyncScreen.bs`, section 4w; drawn by `LiveScene`)
A screen-only change over the progress the fetch already reports (no new request). The words, the count and the bar are pure (`SyncScreenModel`): "Getting your library ready" with "Asking your server for your library…" while
asking, then "This can take a few minutes." with a bar and "N of M programmes" (the total is the sum of the first pages' `TotalRecordCount` the fetch has seen; it grows as the next library starts, so the bar keeps the largest
fill it has shown and never goes back; with no total yet it reads "N programmes so far" and shows no bar), "Building your channels…" while the lineup is built, and on failure "Your library isn't ready yet" with a Retry button (the
one focusable thing; the scene's OK key still retries). Nothing takes focus while it loads. The fetch's progress record gained `declaredItems` (the declared total, a count); nothing else changed in it.
THE SWITCH: `SyncScreenFireCopy()` (true = Fire's words and screen; false = the old "Loading your library" cards word for word, no bar, no button, OK to retry).

Calls made (PR 2):
- Dropped Fire's "This only happens once": Roku walks the library on every load, so the sentence would be false; the line reads "This can take a few minutes."
- "Waiting for your network…" is not shown: it is Fire's WorkManager retry state, and Roku has no automatic retry; a failed walk is the failure screen and Retry.
- "Sign in again" is not a button: a refused session still signs out at once and the sign-in screen shows (existing behaviour, `loadFailed`); Fire's button is the same step one press later.
- The failure screen has no reason line: Fire's per-reason lines for the first sync were not traced; PR 5 (Update library) uses the failure words from the policy. 
- ASCII apostrophe in "isn't" (Fire uses a typographic one).
- New UI copy (draft table for the PR body): "Getting your library ready" / "Asking your server for your library…" / "This can take a few minutes." (Fire's, one clause dropped) / "N of M programme(s)" / "N programme(s) so far" / "Building your channels…" / "Your library isn't ready yet" / "Retry".
