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
2a explicit tier, `RatingTier`, `KidHold`, `GrownUpHold` (done, unwired) · 2b pool policy, pool, ceilings on the mapped level, version names to kid-hold-15 / grown-up-hold-16 (done; this is where `RatingMapNext.bs` and `RatingTierNext.bs` took the old files' places, so 1c is done too; the `ExplicitOnly` policy waits for the catalog that has After Hours) · 3a `Season` (done, unwired) · 3 `ChannelCeilings`, `ChannelFloors`, `KidStatus`, `Recipe` fields ·
4a `Titles`, `AdultSignal` (done, unwired: `core/Titles.bs`; the anime-studio table is still catalog 7's, updated at 6c), `CurationDefaults`, `LateOnPool` · 4b `Curation`, `CurationLanes` (done with `CurationDefaults` and `LateOnPool`, unwired; the theme fields `keepOutTitles` and `adultSignalOnGenreEntry` arrive with 6a; homing a subset over lanes built once comes with the selection) · 5a `FitScore`, `Selection` (done, unwired; `core/CurationSelection.bs`) · 5b `PlannerSelection` · 5c `LineupPlanner` · 5d `FloorMigration`, `FreeNumbers`, `MovedNotice` ·
5e `LineupEdits` and `Leftovers` deltas · 5f `LineupRoll`, `PastAiring`, `EpisodeRating`, `ExtrasFilter`, `SpreadBreaks` if the planner needs them · 6a catalog 7 to 32 · 6b `CatalogRenumbering` ·
6c the pin flip, the planner replaces the shortcut selection, agreement · 7 `ChannelNumbers`, `BandNeeded`.
