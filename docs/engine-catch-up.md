# Engine catch-up to Fire (Roku)

The Roku holds and pools are at `kid-hold-15` / `grown-up-hold-16` (slice 2b). The catalog is 32 and the planner makes the lineup's first choice (slice 6a with 6c).
The catch-up ports Fire's engine at `REFERENCE_COMMIT_NEXT` (the commit just before rules format 6: catalog 32, kid-hold-15, grown-up-hold-16; the same one the Vega port moved to) in small slices.
Fire's Kids Mode lock, hours of operation and Pro are not part of it. Rules formats 6 (`CuratedPasses`) and 7 (Fire v1.0.0, `2bb2001c`) follow the last slice (#256). Tracker: #68.

## How a slice reads the newer Fire

`REFERENCE_COMMIT` has moved to the newer commit. `REFERENCE_COMMIT_NEXT` and `scripts/reference-next.js` still name the same one for the rating generators; a cleanup removes them.

## Slices

1a rating tables data (`gen-ratings.js`, `CountryRatingTables.bs`, `BoardRatings.bs`) · 1b rating map rules (`NoiseTidy`, `ExplicitLabels`, prefix rule, bare ages, `isExplicit`, the kid-hold-8 to 15 rating rows) ·
2a explicit tier, `RatingTier`, `KidHold`, `GrownUpHold` (done, unwired) · 2b pool policy, pool, ceilings on the mapped level, version names to kid-hold-15 / grown-up-hold-16 (done; this is where `RatingMapNext.bs` and `RatingTierNext.bs` took the old files' places, so 1c is done too; the `ExplicitOnly` policy comes with slice 3) · 3a `Season` (done, unwired) · 3 `ChannelCeilings`, `ChannelFloors`, `KidStatus`, `Recipe` fields (done, unwired) ·
4a `Titles`, `AdultSignal` (done, unwired: `core/Titles.bs`; the anime-studio table is still catalog 7's, updated at 6c) · 4b `Curation`, `CurationLanes` (done with `CurationDefaults` and `LateOnPool`, unwired; the theme fields `keepOutTitles` and `adultSignalOnGenreEntry` arrive with 6a) · 5a `FitScore`, `Selection` (done, unwired; `core/CurationSelection.bs`) · 5b `PlannerSelection`, first choice (done, unwired; `core/PlannerSelection.bs`; the refresh with #259) · 5c `LineupPlanner`, first choice (done, unwired; `core/LineupPlanner.bs`) · 5d `FloorMigration`, `FreeNumbers`, `MovedNotice` ·
5e `LineupEdits` and `Leftovers` deltas · 5f `LineupRoll`, `PastAiring`, `EpisodeRating`, `ExtrasFilter`, `SpreadBreaks` if the planner needs them · 6a catalog 7 to 32 · 6b `CatalogRenumbering` ·
6c the pin flip and the planner replacing the shortcut selection (done with 6a), agreement · 7 `ChannelNumbers`, `BandNeeded`.

## The planner stretch (3, 5b, 5c, 6a)

Every merge releases, so one PR switched everything. Until then new code sat beside the old, unwired, and was tested with small hand-made catalogs.

1. **Slice 3.** The new bands (Kids 1-33, Family 34-66, Teen 67-99, Seasonal 900-999), the recipe's season, ceiling and qualifying bar, kid status, ceilings, floors and the `ExplicitOnly` policy. `RecipeBandNumbers` and `KidStatus` do not change.
2. **Slices 5b and 5c, first choice only.** Roku stores no lineup and builds one on each launch, so it needs the planner's first choice with the viewer's channel choices applied. The refresh of a stored lineup (shelf reasons that persist, keepers, previous rules, retired recipes, `FloorMigration`) comes with #259, which stores one.
3. **6a with 6c, one PR.** `REFERENCE_COMMIT` moves, the catalog is regenerated at 32 (its generator reads the pinned tree), the new bands replace the old ones, the planner replaces the shortcut selection, the number floors (from 5e) go into `LineupEdits` and `ViewerChoices`, and `REFERENCE_COMMIT_NEXT` goes. Try the pin move on a scratch branch first; test changes that don't depend on the catalog land ahead.

What a viewer sees at the catalog switch: young channels move to their new numbers once. A stored number of their own still holds, except a Family channel's number inside 1-33, which falls back to the default. A new default that collides with a viewer's number shelves that channel; one they switched on takes a free number instead. Each curated starter airs its curated cut (homes, guests, title weights and series trim). The four Odds & Ends channels air what no other channel does; the Channels screen lists them to switch off and on, not to renumber.

Open risk for the catalog switch: the planner resolves, evaluates and curates every recipe, with no candidate cap or time budget before the choice. The first build was already slow on the stick (#278), so it is measured there before 6a merges; #259 (keeping the lineup) may have to come first.
