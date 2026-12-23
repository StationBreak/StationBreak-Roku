# Engine catch-up to Fire (Roku)

The Roku holds and pools are at `kid-hold-15` / `grown-up-hold-16` (slice 2b); the catalog is still 7 (`REFERENCE_COMMIT`), and Roku does not have the planner and curation stack at all (`LineupFromSnapshot.bs`, "SHORTCUTS").
The catch-up ports Fire's engine at `REFERENCE_COMMIT_NEXT` (the commit just before rules format 6: catalog 32, kid-hold-15, grown-up-hold-16; the same one the Vega port moved to) in small slices.
Fire's Kids Mode lock, hours of operation and Pro are not part of it. Rules formats 6 (`CuratedPasses`) and 7 (Fire v1.0.0, `2bb2001c`) follow the last slice (#256). Tracker: #68.

## How a slice reads the newer Fire

`REFERENCE_COMMIT` stays where it is until the last slice, so every check that reads the reference's working tree (version names, the generated catalog, the vectors) keeps passing while the engine
moves up. A slice that needs the newer reference reads it with `git show <REFERENCE_COMMIT_NEXT>:<path>` from the same read-only checkout (`scripts/reference-next.js`; `reference.sh` clones the full
history). The last slice moves `REFERENCE_COMMIT` to that commit, regenerates the catalog, flips the version names together and deletes `REFERENCE_COMMIT_NEXT`.

## Slices

1a rating tables data (`gen-ratings.js`, `CountryRatingTables.bs`, `BoardRatings.bs`) · 1b rating map rules (`NoiseTidy`, `ExplicitLabels`, prefix rule, bare ages, `isExplicit`, the kid-hold-8 to 15 rating rows) ·
2a explicit tier, `RatingTier`, `KidHold`, `GrownUpHold` (done, unwired) · 2b pool policy, pool, ceilings on the mapped level, version names to kid-hold-15 / grown-up-hold-16 (done; this is where `RatingMapNext.bs` and `RatingTierNext.bs` took the old files' places, so 1c is done too; the `ExplicitOnly` policy comes with slice 3) · 3a `Season` (done, unwired) · 3 `ChannelCeilings`, `ChannelFloors`, `KidStatus`, `Recipe` fields (done, unwired) ·
4a `Titles`, `AdultSignal` (done, unwired: `core/Titles.bs`; the anime-studio table is still catalog 7's, updated at 6c) · 4b `Curation`, `CurationLanes` (done with `CurationDefaults` and `LateOnPool`, unwired; the theme fields `keepOutTitles` and `adultSignalOnGenreEntry` arrive with 6a) · 5a `FitScore`, `Selection` (done, unwired; `core/CurationSelection.bs`) · 5b `PlannerSelection`, first choice (done, unwired; `core/PlannerSelection.bs`; the refresh with #259) · 5c `LineupPlanner`, first choice (done, unwired; `core/LineupPlanner.bs`) · 5d `FloorMigration`, `FreeNumbers`, `MovedNotice` ·
5e `LineupEdits` and `Leftovers` deltas · 5f `LineupRoll`, `PastAiring`, `EpisodeRating`, `ExtrasFilter`, `SpreadBreaks` if the planner needs them · 6a catalog 7 to 32 · 6b `CatalogRenumbering` ·
6c the pin flip, the planner replaces the shortcut selection, agreement · 7 `ChannelNumbers`, `BandNeeded`.

## The planner stretch (3, 5b, 5c, 6a)

Every merge releases, so catalog 7 and today's shortcut lineup stay as they are until one PR switches everything. New code sits beside the old under new names, unwired, and is tested with small hand-made catalogs.

1. **Slice 3.** The new bands (Kids 1-33, Family 34-66, Teen 67-99, Seasonal 900-999), the recipe's season, ceiling and qualifying bar, kid status, ceilings, floors and the `ExplicitOnly` policy. `RecipeBandNumbers` and `KidStatus` do not change.
2. **Slices 5b and 5c, first choice only.** Roku stores no lineup and builds one on each launch, so it needs the planner's first choice with the viewer's channel choices applied. The refresh of a stored lineup (shelf reasons that persist, keepers, previous rules, retired recipes, `FloorMigration`) comes with #259, which stores one.
3. **6a with 6c, one PR.** `REFERENCE_COMMIT` moves, the catalog is regenerated at 32 (its generator reads the pinned tree), the new bands replace the old ones, the planner replaces the shortcut selection, the number floors (from 5e) go into `LineupEdits` and `ViewerChoices`, and `REFERENCE_COMMIT_NEXT` goes. Try the pin move on a scratch branch first; test changes that don't depend on the catalog land ahead.

What a viewer sees at the catalog switch: young channels move to their new numbers once. A stored number of their own still holds, except a Family channel's number inside 1-33, which falls back to the default. A new default that collides with a viewer's number shelves that channel; one they switched on takes a free number instead. The leftovers (Odds & Ends) channels still do not air on Roku; they are a later slice.

Open risk for the catalog switch: the planner resolves and evaluates every recipe, then curates them, where today's shortcut stops at a candidate cap and a time budget. The first build is already slow on the stick (#278), so measure the planner there before it merges; #259 (keeping the lineup) may have to come first.
