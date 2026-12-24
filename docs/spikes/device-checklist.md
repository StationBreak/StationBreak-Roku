# Device-only checks

Things the headless runner (the `brs` interpreter) cannot settle and a Roku must. Tick each after a device run and note the
firmware.

## Channel pool (#5)

- [ ] **Emoji in a rules-file name.** `pool.json`, case "string matching: a tag with an emoji (a surrogate pair in the file)
      matches by its code points". The strict JSON reader decodes a surrogate-pair escape with one `Chr(codePoint)`; the
      interpreter's `Chr()` keeps 16 bits, so the headless run uses an override (`tests/poolInterpreterOverrides.js`, the pool is
      empty there). On a device the pool must be the reference's, items `...101` and `...102`: run the case with the override
      removed.
- [ ] **`CDbl()` precision.** The interpreter's `CDbl()` returns a single-precision Float, so `RuleSnapshot.bs` uses `0# + value`.
      Confirm on a device that a creation time near 1.7e12 survives `PoolItemOf` unchanged (`EpochPool` boundary checks, item 13).
- [ ] **Speed.** `RatingSpaceRun` (binary search over `left`/`right`) and `PoolEvaluate` on a snapshot of tens of thousands of
      items; measure on the lowest-end device (CONVENTIONS.md, Roku specifics).

## Scheduler play orders (#6, part 1)

- [ ] **Speed of an order on a big pool.** `SchedShuffle`, `SchedChronological`, `SchedOrderingGroups` + `SchedRotationTurns`,
      `SchedCappedShuffle` and `SchedCuratedRuns` on a synthetic pool of 10,000 items (a few hundred series): time each on the
      lowest-end device. The hash keys (`SchedShuffleKey`, one `Fnv1a64` + `Splitmix64` per item or group) are the dominant cost;
      the sorts are a written merge sort (O(n log n)). Record the figures in issue #6.
- [ ] **Short-circuit.** The code never relies on `and`/`or` short-circuiting (an index is read only after its bound is known).
      Nothing to confirm; listed so a later edit keeps to it.
- [ ] **Doubles in the walk.** The curated clock, `last` and pass values are Doubles (exact to 2^53) and `NEVER` is `-2^63`;
      the capped shuffle's counts key is `(size - count) * 2^32 + group` as a Double. Confirm on a device that
      `Int(key / 4294967296#)` and `CInt(key)` give the same numbers as the interpreter (the vectors cover this headlessly).

## Scheduler whole days (#6, part 2)

- [ ] **Time to build one whole day of a 10,000-item synthetic pool.** The issue's "Done when" asks for this on a real device.
      `tests/daytiming.test.brs` builds the pool (300 series of 30 episodes and 1,000 films, synthetic) and times
      `SchedBuildDay` with `roTimespan`, one mode a run, for `shuffle`, `shuffle` with caps, `chronological`, `randomInOrder`,
      `rotation`, `inOrder` and `curated` (a `TIMING` line each). The headless interpreter's figures (in the PR) are only a sanity
      check; measure on the lowest-end device (CONVENTIONS.md, Roku specifics) and record the seven figures in issue #6. The cost
      is the cycle of the whole pool (one `Fnv1a64` + `Splitmix64` per item or group, the merge sort, the capped walk's heaps);
      the layout of the day itself touches only the blocks of one epoch.
- [ ] **Floor division of times.** `SchedFloorDiv` rounds with the 2^52 trick instead of `Int()` (which is 32-bit on a device), and
      corrects the estimate with an exact multiply. Confirm on a device that `SchedFloorMod(-1000000000000001#, 1800000#)` is 799999 and
      that the start of the day at `n = -1, 0, 20760` is where the interpreter puts it (the vectors cover this headlessly).
- [ ] **`roTimespan` and string building.** The day's `SchedWholeText` builds the epoch number text for the seed; confirm it
      gives `-1`, `0` and `20760` on a device (`Str()` writes a leading space, `toStr()` of a large Double may use an exponent).

## Double arithmetic on a device (catalog sync, #195/#196 reviews)

- [ ] **Is Double `+`, `-`, `*`, `/` exact on a device, and what type does it have?** `JfFloor`, `GuideFloorDiv`, `GapFillFloor` and every exact time construction assume it; the 2026-11-13 device sweep (4c41b30) measured only that `Int()`, `Fix()` and `CInt()` of a Double take a Float. Run
      `node --env-file=.env scripts/device-test.js deviceprobe3.test.brs core/GapFill` on a device and record every `PROBE3` line: `(16777217# + 2^52) - 2^52` is 16777217, `256# * 6890496# + 193#` is 1763967169, `(1760003723# * 1000#) + 457#` is 1760003723457, `1760003723457# / 256#`, `GapFillFloor` at 16777217.5 and 1760003723457.75, the bytes of 1760003723457 (193, 144, 101, 200, 153, 1, 0, 0), and a Double stored in an associative array. Each line says `type=` (roDouble vs roFloat) and `exact=yes|NO`.
      If any reads `NO` or roFloat, JfFloor, GuideFloorDiv and GapFill are unsound on the device and nothing more is built on them until the construction is redone (LongInteger is the candidate, with its own device check).
- [ ] **Catalog sync clock types and the shown minute** (also under the Update library item above): `update:doneat` reads roLongInteger, `update:doneatsec` an Integer, `update:finetype` and `update:guidetype` must not read roFloat; the guide's top clock at :59.0 to :59.9 s and at 11:59 and 23:59 shows the ending minute, never the next one and never "12:00 PM" at 23:59.

- [ ] **The open guide's top clock moves at the minute boundary (guide clock tick).** With the guide open for 5 minutes, compare the header (and the Now marker) with the wall clock at :00 to :02 s and :58 to :59 s of each minute: it must turn to the new minute within about a second of the boundary, never skip a minute, never lag. Close the guide for a minute and reopen it: the first frame must already be right. (Before this fix the header lagged by 1 to 2 minutes and once skipped one.) A DEBUG build prints nothing new; the switch is `GuideClockTimerOn()`. **Unverified on firmware:** `armGuideClock` stops then starts a one-shot `Timer` inside the handler of the same timer's `fire`; the 5-minute check above covers it (if the header stops moving after the first boundary, that is the cause).

- [ ] **Time gates on a device (catalog sync, #198).** `SyncIsMs` and `SyncClockMs` now accept the container name `roFloat` for a Double read back from an associative array. Check, on a build with a lineup of a few hundred items: (a) the Update library bound: start an update against a server that does not answer (paused or blocked) and confirm it ends with the timeout line after 15 minutes (`SyncNowExpired`), not "Updating..." forever; (b) the stuck-walk detector: a background refresh walk against a paused or blocked server ends (`SyncRefreshIsStuck` fires from `m.refreshStartedMs`) and the next tick can run, instead of staying busy. It needs twice `SyncRefreshIntervalMs` (12 h) busy and is judged at a 6 h tick, with no debug override: 12 to 18 hours of waiting, so it stays a unit-only pin unless a debug interval is added (not added); (c) the "Updated at" line shows the time for a finished update.

- [ ] **The guide rebuilds at the minute and at a block's end (guide parity B2).** With the guide open on a channel whose programme ends mid-minute (a synthetic block that ends at :20 past a minute), watch the grid: at the end the cell must leave "on now" (the marker moves, the "Now" line and the next programme take over) within about a second of the block's end, not up to a minute later; the header clock still turns at the minute. Open the guide, scroll the viewport 3 hours right: a block ending outside the view needs no rebuild. Close and reopen: the first frame is right. (The rebuild runs the lineup task each minute while the guide is open, as the 60 s timer did; note whether the guide stutters during it on the lowest-end device.) Also: a block that ends at :20.7 past a minute leaves "on now" at about :21 (the build reads whole seconds); with the guide open for 3 minutes there is one rebuild a minute, and after closing it the banner never shows a lineup older than about a minute.

- [ ] **The guide panel: Playing, NOW, progress and the time row (guide parity D2/D3).** Focus the playing channel's programme on now: the top line reads "3 · Name · Playing", the NOW word shows in accent at the left of the time row, a thin progress bar sits between the episode line and the time row, and the row reads the start time, "N min left" and the end time across the panel; the bar and "N min left" move at the minute. Focus a later programme and a slate on now: no bar; the slate says NOW and its slot with "N min left". Nothing overlaps the Update library line (focus the menu row) or the overview. Look at each state at 1080p AND 720p: a programme on now, a slate on now, a station break on now, a removed programme on now (NOW, no bar, "slot  N min left"), a later programme, an ended programme, and the channel box (focus the channel column: no NOW, no bar, no time row).

- [ ] **The first visit's note (guide parity D4).** On a freshly installed channel (or after clearing its registry) with a synthetic server, sign in and finish library setup: when the first channel plays the guide opens by itself with "Here are your channels / Choose one to watch, or press OK to keep watching this one." in the panel's place; the first key press clears the note and does its job (an arrow moves, OK tunes, Back walks the ladder). Close the guide and relaunch: no note and no automatic guide. Sign in as a second account: the note shows once for it (the one-slot deviation: the first account sees it once more on its next first tune). Fill the registry nearly full (many accounts' choices): the note and the automatic guide simply do not appear, and the session is not lost.

- [ ] **The channel banner's text (guide parity E1).** Flip to a channel with a programme: the number reads two digits ("03"), the line to the right of the name reads "8:00 – 8:30 PM · N min left" and the minutes move at the minute, the next line reads "Up next: <title> at <time>". Flip to a channel on a slate or a station break, and to one whose programme was removed from the synthetic server: no blank line under the name, and the episode line (if any) sits where the title would be. Check at 1080p and 720p that the right-hand text does not run into the channel name. Also the number width (the label is as wide as its text; the name is placed after it, measured again 60 ms after each show; it was a fixed 150 px and cut 110 and 130 to "1…" at 720p): needs a lineup with a 2-digit channel (e.g. 16), 3-digit channels 110, 130 and 138, and a 999 (a number override in Channels, if the lineup has none); look at the first banner after launch, then flip 16 -> 110 -> 130 -> 138 -> 16 -> 999 -> 16 and also 110 -> 16: every digit shows whole, the name starts after the number with a gap and ends before the range text, a 2-digit number leaves the name where it was, and any shift after a flip settles within a few frames (no lasting overlap); at 1080p AND 720p, with a short and a long channel name.

- [ ] **The hint row's words (guide parity C5).** In the guide: on the playing programme the Back hint reads "Back  Open the menu" (then Back opens the menu row on Channels); away from it "Back  To what's playing"; on the menu row "Back  Exit live TV"; with the focus on the channel column "Right  Back to programmes"; OK reads "Watch" on a programme on now and "Watch channel" on a later one. On the channel column OK reads "About this channel" and opens that channel's sheet. The hint row fits on one line at 1080p and 720p.

## Kid hold and grown-up hold (#7, slice 1)

- [ ] **Kotlin whitespace on a device.** `KotlinText.bs` makes Kotlin's blank and trim from `Replace(Chr(code), " ")` for each of
      its 27 non-space whitespace code points, then measures the runs of spaces with `RatingSpaceRun`. On a device strings are UTF-8
      and `Chr()` of a code point above 127 must give that one character. Confirm `KotlinIsBlank(Chr(160) + Chr(8199) + Chr(8239))`
      is true, `KotlinTrim(Chr(160) + "NR" + Chr(8239))` is `NR`, and that U+200B and U+FEFF are not whitespace (the headless run
      checks the same in UTF-16: `tests/kidhold.test.brs`, the `port:` cases and Vega's no-break-space cases).
- [ ] **Speed of a held pool.** `KidHoldIsMadeForKids` scans the folded name lists (8 genres, 59 studios) for each of an item's
      own names and its series', with no hash (a name is never an associative-array key). `PoolEvaluateUnder` with `kidsOnly` and
      `grownUp` on a snapshot of tens of thousands of items: measure on the lowest-end device and compare with `open`.
- [ ] **A long rating costs once.** A rating is server text with no length cap. `RatingFactsOf` (`RatingFacts.bs`) works out
      everything the holds and the ceiling ask of it (absent, Kotlin-blank, ladder name and rank, the unrated spelling) ONCE, when
      `PoolItemOf` or `PoolSeriesOf` builds the entry, and an episode reads its series' facts; no hold or ceiling check touches the
      text. A text that starts and ends with a printable ASCII character skips the 27 `Replace()` passes; any other text pays them
      once per item or series. Confirm on the lowest-end device that building a snapshot whose series rating is 100,000 characters
      of U+00A0 takes about the same whatever the number of episodes, and that `tests/kidhold.test.brs`'s "the cost does not grow"
      figures hold (the headless run is only a sanity check).

## Lineup leaves, Recipe and Theme (#7, slice 2)

- [ ] **`instr()` is case-sensitive.** `MatcherIndexOf` (`Theme.bs`) takes a candidate from `instr()` and verifies it with `RulesStrEq`, so
      the answer is right either way, but a case-insensitive `instr()` would cost extra candidates. Confirm
      `Instr(1, "xABCx", "abc")` is 0 on a device. The headless run's `=` on two strings is case-sensitive (checked); confirm the same on a
      device, because `Rating.bs` and `RulesVocabulary.bs` assume it folds case and never rely on either.
- [ ] **A capital hex id finds a lower-case key.** `HouseholdNameOf` (`HouseholdSources.bs`) refuses an id that is not canonical before it
      looks it up, because an associative array folds case. `tests/lineupleaves.test.brs` ("an id that only differs in case") asserts the
      trap exists (`doesExist` finds `...0A` for `...0a`); confirm it does on a device, so the guard is still needed.
- [ ] **Speed of the curation tables.** `CurationAnimeStudios()` builds 29 matchers (a studio clean and fold each) on every call. Time one
      call and a loop of 5,000 `MatcherMatches` over the table on the lowest-end device before the curation (a later slice) calls it per item.
- [ ] **Clean of a long collection name.** `NameCleanStudio` gives "" over 1,024 characters, so `HouseholdIsOnly` calls such a name
      household-only (the reference's Kotlin has no cap). Confirm no real collection name is that long, or lift the cap for this caller.

## Starter catalog 3 (#7, slice 3)

- [ ] **Time to build the catalog.** `StarterCatalog()` (`StarterCatalog.bs`) builds the 95 recipes and 2 leftovers recipes of
      `CatalogData.bs` through the checked constructors (about 600 sources and 160 name matchers, each checked, cleaned and folded)
      on the first call and keeps the result in `m`. The headless interpreter takes about 13 s (`tests/catalog.test.brs` prints a
      `TIMING catalog build` line; the figure is a sanity check only, the interpreter is far slower than a device). Time the first
      call with `roTimespan` on the lowest-end device and record it in issue #7. It must run in a `Task` node, never on the render
      thread; a second call in the same thread must cost nothing (the test prints `cached 0 ms`).
- [ ] **The cache lives in the caller's `m`.** `StarterCatalog()` reads and writes `m.starterCatalogBuilt`. Confirm that in a `Task`
      node `m` is the task's own and the cache survives between calls of one task run, and that two tasks each build their own
      (no shared `m.global` copy of the catalog: a field of that size would be copied across threads).
- [ ] **Memory of the built catalog.** Note the free memory (`roAppMemoryMonitor` or `roDeviceInfo`) before and after the build on
      the lowest-end device. The catalog is roughly 95 recipes with about 160 matchers and 600 source objects.
- [ ] **The generated file loads.** `CatalogData.bs` is generated (`node scripts/gen-catalog.js`) as one function per band, the
      largest with about 30 recipes of nested array and associative-array literals. Confirm the channel side-loads and
      `CatalogDataRecipes()` returns 95 entries on the lowest-end device (no "function too large" or parser error).
- [ ] **The fingerprint over UTF-8 on a device.** The frozen fingerprints (`CatalogManifestV3`) hash the UTF-8 bytes of text that
      includes the kids' genre "Children" + U+2019 + "s" (three bytes for the apostrophe). The headless check passes, but its strings
      are UTF-16. On a device, run the manifest check of `tests/catalog.test.brs` (or only `fingerprintOf` over the catalog) and
      confirm every fingerprint matches, in particular a grown-up recipe such as `laugh-track`. Confirm `Utf8Bytes(Chr(8217)).count()`
      is 3. (The fingerprint code is test support, not part of the channel.)

## Lineup model, rules writer and recipe resolver (#7, slice 5)

- [ ] **`name-100-code-points.json` round-trips on a device.** The headless interpreter keeps strings as UTF-16 units, so it reads the
      example (100 supplementary-plane characters) as invalid (200 units) and `tests/ruleswriter.test.brs` can only check that verdict and
      the 200 units. On a device the reader must give `ok` and `RulesWrite` must give back the file's bytes (the writer copies every
      character above U+007F as it is). The other 33 example files already round-trip headlessly.
- [ ] **Escaped byte count with a real code point.** `RecipeResolverEscapedBytes` counts a code point above U+FFFF as 4 bytes whether the
      runtime holds it as one character (a device) or as a UTF-16 pair (the interpreter). Confirm on a device that
      `RecipeResolverEscapedBytes(Chr(128512))` is 4 and that it equals `Utf8Bytes(RulesWriteQuote(text)).count() - 2` for a text with
      an emoji, a quote, a backslash and a tab.
- [ ] **`roRegex` classes and `split` on a device.** `RulesWriteEscapeRegex` finds a character that needs escaping with the one
      expression `[\x01-\x1f\x22\x5c]` (the interpreter's `Chr(0)` is the empty string, so a string holds no NUL and 0 is left out), and
      `RecipeResolverEscapedBytes` takes the plain characters out with `[\x0a\x20\x21\x23-\x5b\x5d-\x7f]` and counts the line feeds with
      `text.split(Chr(10)).count() - 1`. Confirm on a device that `isMatch(Chr(9))`, `isMatch(Chr(34))` and `isMatch(Chr(92))` are true
      and `isMatch("abc")` is false for the first, that `replaceAll("ab" + Chr(233) + Chr(10), "")` of the second leaves `Chr(233)`, and that
      `split` of a text with two line feeds counts 3.
- [ ] **The resolver's seed cache lives in the caller's `m`.** `RecipeResolverSeedOf` keeps each seed (`m.recipeResolverSeeds`, keyed by the
      server ID and the recipe key, both lower-case) once the two 64-bit hashes are done; confirm in a `Task` node that `m` is the task's own,
      as for the catalog cache above, and that a second resolve of the same recipe costs no hash.
- [ ] **Text order of studio names.** `LibraryNamesStudioKeys` orders the folded studio names with `SchedSort` and `SchedCompareIds`
      (`<` and `>` on text, the same code-unit order the scheduler relies on). On a device a text comparison is by code point, which
      differs from Kotlin's UTF-16 order only for a name that mixes a character above U+FFFF with one from U+E000 to U+FFFF. Confirm
      `"a" + Chr(128512) < "a" + Chr(65533)` is false on a device (the Kotlin's `String.compareTo` says true), and decide whether a
      library can hold such a studio pair (the list is only ever matched, and the two orders give the same sources unless two studios
      differ in that position).
- [ ] **Speed of the library names.** `LibraryNames` folds each series and film name once (the studio clean and the ASCII fold), on the
      first title anchor, and sorts every folded studio of the library once, on the first studio anchor or theme studio. Time both on a
      snapshot of 10,000 items with a few hundred series on the lowest-end device (`LibraryNamesTitles`, `LibraryNamesStudios`).
- [ ] **Speed of a resolve.** `RecipeResolverResolve` checks the rules three times (`RulesCheckChannelRules`), writes them once and
      measures each further source on its own. Time the 95 recipes of the catalog against an empty library and against a synthetic
      library of 300 collections on the lowest-end device; the headless interpreter takes about 0.6 s a recipe (a third of it the three
      `RulesCheckChannelRules` passes, a third the write, the rest the sources).
- [ ] **`roArray.sortBy("id")` on lower-case hex.** `CollectionNamesNew` and `LibraryNames` order records by the text of their canonical
      IDs with `sortBy("id")`, relying on a case-sensitive, code-unit text order for lower-case hex (as `PoolSnapshotOf` does for items).
      Confirm the order on a device with IDs that differ only in their digits and letters (`...0a`, `...0b`, `...10`).

## Live scene, channel banner and guide shell (#9, #10, first cut)

Everything on screen here is unverified: SceneGraph cannot run under `brs`, so the build only proves the components compile. The
decisions behind it (flip order, `whatsOn`, clipping, focus, viewport, the Back ladder, banner and details text) are tested headless
(`tests/guidemodel.test.brs`, `tests/demolineup.test.brs`). Run on a real Roku, on the lowest-end device first, with the stand-in
lineup (no server needed; on a debug build, `npm run build:debug`, add `streamUrl=...` to the launch arguments to put a real video under it, never into a commit or a log).

- [ ] **The channel loads and shows the neutral card.** With no `streamUrl`: the card reads "1  Synthetic One / No stream set", the
      banner appears for about 4 s and then goes. Nothing is printed to the debug console that looks like a URL.
- [ ] **The guide's clock is the wall clock.** `clockOffsetMinutes()` (`LiveScene.bs`) takes the local offset from `roDateTime`
      (`ToLocalTime()` then `AsSeconds()`): confirm the banner and the guide's time columns read local time, in the right zone and across
      a daylight-saving change. If they read UTC, `AsSeconds()` after `ToLocalTime()` does not shift on this firmware.
- [ ] **Grid rendering.** Five rows of 84 px, the 90 minute window (three half-hour columns) from x 348 to 1824, the channel column
      (number over name), cells cut at the window edge marked with `<` and `>`, a slate cell dimmed and titled "Off air", the red now line
      at the right place. Text sits inside the safe zone (96 px sides, 54 px top and bottom) on a TV with overscan, and Medium/Small system
      fonts are legible from the sofa at FHD (nothing truncated that should fit; ellipsis where it should not).
- [ ] **Focus.** The focused cell is orange with a white ring and dark text and can be found at a glance from across the room. Up/Down keep
      the time column and wrap past the first and last row, skipping rows with nothing; Left/Right stop at the ends of a row and scroll the
      viewport a slot at a time; a cell that began before the viewport still counts as visible. Rows scroll one at a time past the fifth.
- [ ] **Held keys.** Hold Left, Right, Up and Down: the grid keeps up and focus never disappears (it rebuilds about 90 nodes per press; the
      reference's ADR-0008 numbers say this is the weak spot). If it stutters on the lowest-end device, pool the cell nodes before anything
      else. The key-repeat rate of a held Up/Down while flipping in the picture is also unmeasured (the reference paces it, `LiveTimings`).
- [ ] **Flip.** Up goes to the next higher channel number, Down the next lower, wrapping; channel 4 (empty) is never landed on. The banner
      shows at once on each press; `tuned` fires about 400 ms after the last press, once, for the channel stopped on.
- [ ] **Banner timing.** Up for about 4 s after a flip, after OK, and after a tune from the guide; a second flip while it is up keeps it up
      for another 4 s from that press; it does not show while the guide is open. Progress bar and the "Next: ... at ..." line match the
      guide for the same channel.
- [ ] **Overlay over video.** With a `streamUrl` playing, opening the guide shrinks the Video into the top-right window (1184, 54, 640 x
      360) without a black flash or a restart, the picture keeps playing, and closing the guide restores full screen. If resizing a playing
      Video misbehaves on any model, switch `setPicture` to leave it full screen and draw the guide on a translucent panel.
- [ ] **Back.** From the picture, Back opens the guide on the playing cell. In the guide: Back from another cell returns to the playing
      cell with the grid at now; Back from the playing cell moves to the Exit entry; only Back (or OK) there leaves the channel. The hint row
      names each step as it is. Back never leaves the channel on its first or second press in the guide. Home leaves at once (Roku's).
- [ ] **OK in the guide.** OK on the cell on air now tunes that channel and closes the guide; OK on a later cell, a slate or an unavailable
      cell does nothing (the reference opens an info overlay on a later programme; not built yet). `*` hides the guide.
- [ ] **Rebuild each minute.** The `LineupTask` re-runs every minute: the now line and the banner's slot move on, the guide's focus stays on
      its cell (or returns to the playing cell if that cell has left the window), and the picture does not hiccup when the task finishes.
      Time the task with a real engine before keeping the one-minute period.

## Lineup from a snapshot (#10)

Nothing here runs under the headless interpreter: the tests (`tests/lineupfromsnapshot.test.brs`) cover the engine over the synthetic
library, not the Task node, the scene wiring or the speed on a device. Sideload a debug build (`npm run build:debug`) with the launch argument `syntheticLibrary=1` (the
debug switch, `source/main.bs`); without it the stand-in lineup shows, as before. Use a synthetic library only; never a real one.

- [ ] **The debug switch reaches the task.** Launched with `syntheticLibrary=1`, the card says "Loading the lineup", then the guide
      shows engine channels (names such as "Saturday Morning", numbers from the catalog: 16, 20, 28, ...), with titles "Film N", "Show A"
      and "S1 E2 - Episode A1x2". Launched without it, the five "Synthetic One..Five" stand-in channels show. If the switch is set after
      the stand-in's first run has finished, the scene starts over once (no tuned event for the stand-in lineup survives).
- [ ] **How long the first lineup takes.** Time from launch to the guide on each model you have, lowest-end first. Headless on a busy
      machine, 126 items: the catalog builds in about 20 s, the synthetic snapshot in about 11 s, and each starter looked at costs about
      1.7 s (the kid hold is rebuilt on every pool call: 0.75 s of that). The first five channels qualify within ten candidates; the task
      looks at up to 30 candidates and stops at 24 channels or 120 s. Record the seconds; if the device is slower than the interpreter
      here, lower `LineupFromSnapshotMaxCandidates()` or the budget, or fix the kid hold's cost first. The result must be the same on every
      run and every device: if two runs show different channel numbers, the time budget (not the candidate count) stopped the walk.
- [ ] **Off the render thread.** While the first lineup builds, the remote still responds (Home leaves the channel at once; Back is left to
      Roku), and nothing else is drawn late. A watchdog or "not responding" at any point means the Task is running on the render thread.
- [ ] **The cache.** After the first lineup, the one-minute rebuild is quick (it rebuilds only the guide model): the now line moves on
      without a pause or a loading card. The engine runs again only when the half hour changes; at the half hour a pause of the first
      lineup's length must not freeze the picture or the keys. The cache is a field of the Task node (`cache`); confirm the second run
      sees it (a rebuild that takes as long as the first means the field is not shared between runs).
- [ ] **The guide shape.** A row per channel, numbers ascending; each row is filled across the 7 hour window with programmes and, where the
      day's blocks were cut (more than 64 around the window), an "Off air" slate; no row is empty; the window across 06:00 local (the
      broadcast-day start) shows a programme ending and the next starting at 06:00 with no gap. Run it once with the clock set to 03:00
      to see two broadcast days in one window.
- [ ] **Titles.** Every title is at most 80 characters and shows no box or odd glyph (the synthetic names are plain; a real library's are
      the Jellyfin client's to check against the cap and the control-character strip).
- [ ] **Fallback.** With the time budget made tiny (edit `LineupFromSnapshotBudgetMs()` for the build), the engine refuses ("The time
      budget ran out before the lineup was chosen"), and the stand-in lineup shows instead of "Nothing is on right now". Put the budget
      back.
- [ ] **Flip and tune on engine channels.** Up/Down visit every engine channel by number, wrapping; `tuned` carries the channel's
      `starter:<key>` ID and the item on air, with an offset that matches the guide's cell.

## Playing the schedule from a Jellyfin 12 server (#9, playback slice)

Headless tests cover the URL and header text and the "what to play now" decisions (`tests/playback.test.brs`). Everything below needs a
Roku and a Jellyfin 12 test server, with `m.global.session` set by the sign-in slice (or a temporary local edit that is never
committed). Do not paste a URL, a token or a server address into the notes: write only what the screen and the player did.

- [ ] **RELEASE BLOCKER: header behaviour on the Video node.** `PlaybackContent` returns the token only as an `Authorization` header, and
      `LiveScene.bs` sets it with `content.update({ HttpHeaders: [...] }, true)`. Confirm on the firmware floor and a current model that
      the server sees the header on the master playlist AND on every variant playlist and segment request (the server's log or a
      reverse proxy in front of it shows an authenticated request, not a 401), and that playback starts. If `HttpHeaders` is not a
      ContentNode field on a model, or is not sent on segments, switch to an `roHttpAgent` with `AddHeader` and `m.video.setHttpAgent`.
      **Release blocker (a):** check the header is not sent to another ORIGIN (another host, another scheme or another port, including the same
      host over http, where the token would travel in cleartext) if the master playlist, a variant playlist or a segment redirects (a leaked token
      otherwise). The #123 batch measured that the Video node drops Authorization on a cross-origin redirect of the SIDECAR URL and keeps custom
      headers (docs/design/captions-slice2-playbackinfo.md, "Device findings"); it did not record which origin changes it tested (the firmware was 15.3.4),
      and a sidecar redirect does not stand in for a master playlist, variant playlist or segment redirect. The token must stay in Authorization
      only. The header is only ever set on content whose master URL `PlaybackContent` built from the session's own base URL; never on a
      server-supplied URL.
- [ ] **RELEASE BLOCKER (b): no playlist carries a key.** Jellyfin's own playlists can carry `api_key=` in the variant and segment URLs (the reference strips
      it in its media client). Check whether the server's playlists for this request do on Jellyfin 12; if so, those URLs expose the
      token in the server's access log and the Roku's own network traffic, and the next step is a decision, not a fix in this slice.
- [ ] **RELEASE BLOCKER (c): the debug console prints no URL on a failure.** Make a segment request fail with a 401 and with a 404
      (a wrong token on the proxy, a deleted item mid-play): the firmware's debug console (port 8085) and the crash log print no URL
      or header. Plain `http` is accepted only to local-network hosts; check a public `http` address is refused with the fixed reason.
- [ ] **Start offset accuracy.** Tune a channel 10, 40 and 90 minutes into an item (a long film and a short episode): the picture
      lands within 2 s of the clock offset (the reference's seek tolerance). `playStart` is whole seconds, rounded down. Check that
      `playStart` is honoured for a transcoded HLS VOD playlist from the server, that the first frame is not from time 0, and the time
      to first picture. If `playStart` is ignored or lands on a segment boundary far from the offset, add a `seek` after `playing`.
- [ ] **End-of-stream event.** Let an item play to its end: `state` becomes `finished` once, the scene asks the clock what is on, and
      the next block starts at its own offset (0 when on time). For an item that ends before its block ends (a file shorter than the
      scheduled run) the card reads "Next programme soon" until the block's end and the item is not replayed. For one that runs past
      its block, the next block starts at the boundary (the block timer) with no wait for the player.
- [ ] **Stop on channel change.** Flip while an item plays: the old picture continues until the settle delay, then stops and the new
      channel starts. Check on the server's dashboard that the old stream's transcode ends (no stream left running after a few
      flips), and that audio from the old stream never overlaps the new one. Flip onto a slate: the card reads "Off air" and no
      stream is left playing.
- [ ] **Errors show a fixed line.** Make an item fail (an item ID the server does not have): the card reads "Playback problem /
      This programme can't be played right now", the debug console prints no URL, token or server text, and the next block still starts
      at its boundary.
- [ ] **Start gap and sign-out.** With a schedule of very short blocks (a few seconds each), starts are at least 5 s apart (watch the
      server's dashboard: no stream per second) and the card reads "One moment" between them. Clearing `m.global.session` to `{}`
      while a stream plays stops the picture, leaves no timer running, and shows the neutral card.

**Where the token lives.** `m.global.session` is the only place the access token is held in memory. It is read when a stream starts
and is never observed into anything that serialises or logs it (the scene observes the field only to stop playing when it is no longer
usable), and the sign-in clears it to `{}` on sign-out. The content node that carries the header is dropped (`content = invalid`) every
time a stream is stopped.

## Jellyfin transport and sign-in (#8)

`JellyfinTask` (`roUrlTransfer`), the session registry and `SignInScene` cannot run under `brs`. The decisions behind them (the plan, the
cleartext and redirect rules, the size cap, which parser reads which answer, the failure names, the stored session, the sign-in messages)
are tested headless (`tests/jftransport.test.brs`, `tests/jfsession.test.brs`). Use a synthetic or a throwaway test server, never a real
library, and put no address, key or title into a commit, an issue or a log.

- [ ] **Redirects (owed before password sign-in is allowed in a release build).** `roUrlTransfer` follows redirects, and no way to refuse one
      or to see where a transfer ended has been found. Measure, against a test server that answers `307` (and `301`/`302`) to another origin
      and to the same host over http: (a) does `roUrlTransfer` follow a 3xx at all, and can a 3xx status ever reach the code (MEASURED, per the code's comments citing `spike/redirects/README.md`, not in this tree: it follows every redirect itself and reports the final status); (b) is
      `Authorization` re-sent to the other origin (OPEN for host, scheme and port: the #123 batch reported it dropped on a cross-origin redirect without recording the kind); (c) is a `POST` body re-sent there (307/308) (MEASURED: yes, `JfTransportPlan.bs`, owner decision of 2026-11-14); (d) what does the event expose about the final
      URL (the response headers, `GetResponseCode()` of the last hop, `GetTargetIpAddress()`, `GetFailureReason()`; say plainly if it is
      nothing): PARTLY MEASURED: the status reported is the final one and the headers exposed are the first 3xx response's, so its `Location` header is visible
      (`JfDebugSignIn.bs`, `TaskTransfer.bs`, citing `spike/redirects/README.md`, not in this tree); `GetTargetIpAddress()` and `GetFailureReason()` are still open. `JfCheckFinalUrl` (`JfTransportPlan.bs`) compares a final URL with the session's origin and maps anything else to `Redirected`,
      but the Task passes none today; a redirect is detected only AFTER it was followed (a 3xx status or a `Location` header fails the answer as `Redirected`, `TaskTransfer.bs`), so nothing is stopped and no final URL is available. The pure client's comments that a 3xx "is never followed" describe the
      reference's OkHttp client, not this transport. **Until the owner re-justifies or removes it, password sign-in is a DEBUG-ONLY
      allowance** (`docs/debug-signin.md`): a build made with `bs_const` `SB_DEBUG_SIGNIN` may send a password, only to a private IP-literal host;
      a default build, and so a release build, refuses every body-secret call with `TransportUnsafe` except the Quick Connect sign-in (`JfQuickConnectSignInAllowed`, owner decision of 2026-11-14). The allowance is removed or re-justified by the owner. A 3xx status or a `Location` header on an answer is failed as `Redirected` in every build. The sign-in's server-id check against the probe gives no protection against a followed redirect (the id is public data), so it does not lessen this item. The allowance is not a finding that the transport is safe; the PR must say so.
- [ ] **Token-bearing calls on redirect.** The pure client holds only body-secret calls to the strict rule; a token-bearing call (`Users/Me`,
      items, PlaybackInfo) is sent. Partial answers: the #123 batch reported Authorization dropped on a cross-origin redirect, "same for roUrlTransfer", without recording whether
      it was a host, scheme or port change (docs/design/captions-slice2-playbackinfo.md, "Device findings"); this item stays open for the kinds not recorded. The POST body
      is NOT open: an earlier device measurement is recorded in the code as an owner decision of 2026-11-14 (`JfTransportPlan.bs`, citing `spike/redirects/README.md`,
      which is not in this tree): `roUrlTransfer` follows a cross-origin 307/308 and RE-SENDS the body. If (b) of the Redirects item shows the header is re-sent cross-origin, that call is also exposed to a hostile or
      hijacked server's redirect; decide whether to hold those too.
- [ ] **Response code of a failed transfer.** `JfTransportFailureOf` reads a negative `GetResponseCode()` as the negated libcurl code (6 DNS,
      7 refused, 28 timeout, 35/53/54/66/80/82 handshake, 51/58/60/77/83 certificate). Confirm on a device with: a name that does not
      resolve, a closed port, a black-holed address, a self-signed certificate, an expired certificate, a certificate for another name,
      plain http on an https port, and https on a plain port. Record what each gives; fix the table where it differs. Certificate failures are
      not told apart by a code (all read as `tls-untrusted`); check whether `GetFailureReason()` can, without logging it.
      Measured (stick, OS 15.3.4, #72): https on a plain port is -35, `TLS connect error: error:0A00010B:lib(20)::reason(267)` (OpenSSL "wrong
      version number"), now read as `not-tls`.
- [ ] **Fallback to http.** With a bare host typed, https is tried first and http (marked as a fallback, confirmation required) only after
      a refusal, an unreachable network or a plaintext answer. Confirm which of those a real "nothing on 443" gives on this device.
- [ ] **Size cap.** `AsyncGetToString` reads the whole body before the code can look at it, so the cap (1 MiB, 64 KiB for the probe) only
      refuses to parse; it cannot stop the read. Measure the memory on the lowest-end device when a server sends a 50 MB body, and whether
      `Content-Length` is visible in `GetResponseHeaders()` (the code drops the body when it declares more than the cap).
- [ ] **Timeouts.** The task cancels at 20 s (probe) and 30 s (everything else): this port's own numbers (the reference's probe call timeout
      is 20 s). Check they suit a slow home network and a transcode start.
- [ ] **DELETE.** `SetRequest("DELETE")` then `AsyncGetToString()` is how `Videos/ActiveEncodings` is sent. Confirm the verb on the wire.
- [ ] **Certificates.** `SetCertificatesFile("common:/certs/ca-bundle.crt")` + `InitClientCertificates()` + peer/host verification: confirm a
      server with a public certificate (a test one) is accepted and a self-signed one is refused.
- [ ] **Registry.** The session survives a channel restart and a reboot; signing out removes it (restart and see the sign-in); the device id
      survives sign-out and a channel update. The registry's size limit is no concern (nine short values).
- [ ] **Sign-in dialogs.** `StandardKeyboardDialog` for the address, the user name and the password: the password is masked
      (`textEditBox.secure`), OK and Cancel work, Back on a dialog is the same as Cancel (the screen then reads "Press OK to start again").
      Dialogs opened from a child of the scene (`m.top.getScene().dialog`) take focus and give it back to the sign-in screen.
- [ ] **Sign-out row.** The guide's menu has a Sign out row (open the guide with Back, Back again for the menu, then Left or Right to Sign out, OK): it asks "Sign out?" with "Stay signed in" focused; the
      live scene's own keys still work otherwise. Check that Back, or OK on the default "Stay signed in", keeps the session (the picture goes on; a tester pressing OK on the default stays signed in, which is not a failure),
      and that moving to "Sign out" and pressing OK stops the picture and starts the sign-in.
- [ ] **A stored session skips the sign-in**, and on a debug build a `streamUrl=` launch argument still goes straight to the live scene without one.
- [ ] **Nothing is printed.** With the debug console open through a whole sign-in, a failure and a sign-out: no URL, header, body, key or
      server text appears.
- [ ] **`ParseJson` on hostile bodies.** Every answer goes through `ParseJson` (`JfJsonRoot`, `StrictJson`). Does a malformed body make `ParseJson`
      print an excerpt of it to the debug console (the headless interpreter prints `ParseJSON: Expected double-quoted property name ... at
      position N`; check whether a device prints any of the body, which could be a token or server text)? And how does it behave on deep
      nesting (a body of 100,000 `[`): an error, a crash of the Task, or memory exhaustion? Use a synthetic body; record the firmware.


## Sign in, load the library, watch the guide it makes (integration demo, #8, #9, #10)

Nothing here has run: the headless tests cover the pure parts (the snapshot fetch machine, the engine, the playback decisions and
that the ids agree), not one SceneGraph node. Use a throwaway Jellyfin 12 server with synthetic media only. Do not write an address, a
user name, a title or a token in the notes: write what the screen and the player did.

- [ ] **Flow.** Sideload one build (`npm run build:debug` for a private test server over http, see `docs/debug-signin.md`). Sign-in shows
      first; after signing in a card "Loading your library" shows with counts only (titles, series, collections); then "Choosing your
      channels"; then the picture and the banner of the lowest channel.
- [ ] **Time.** Note how long each step takes on the Roku (the library fetch, the engine). The engine was measured only headless (about
      1.7 s a candidate on a PC); the time budget is 120 s and, when it runs out, the message "Your library could not be turned into
      channels" shows instead of a lineup.
- [ ] **Titles and numbers.** The guide's rows carry the server's titles (capped at 80 characters) and the channel numbers of the starters.
      A film and an episode both play from their own offset into the hour.
- [ ] **Too small a library.** With a server holding a handful of items, the fixed message "Your library does not have enough to fill the
      channels yet" shows and OK tries again; nothing plays and no stand-in channel shows.
- [ ] **Load failure.** Stop the server during the fetch: the fixed message "Your library could not be loaded" shows; OK tries again.
- [ ] **Session expired.** Revoke the device's token on the server (Dashboard, Devices) and relaunch, or press OK on a failed load after
      revoking: the app returns to sign-in (the stored session is cleared) rather than retrying forever.
- [ ] **Playback of an engine item.** Tune a channel: the item on air plays at the offset the clock gives, and a 401 from the stream (an
      expired token mid-programme) shows "Playback problem" (the player's error does not say why; a 401 on playback does not sign out yet).
- [ ] **Sign-out.** Guide menu, Sign out row, then Right or Down to the "Sign out" button, OK: the picture stops, the lineup and the library are gone, sign-in shows; signing in as another user
      starts a fresh load (no channel of the earlier user).
- [ ] **No fallback.** With a session, the synthetic and stand-in lineups never show, even with the launch argument `syntheticLibrary=1` on a debug build.

## Snapshot fetch (#8)

`SnapshotTask` cannot run under `brs`; the state machine behind it (`JfSnapshotFetch.bs`) is tested headless (`tests/jfsnapshotfetch.test.brs`).
Use a synthetic or a throwaway test server, never a real library.

- [ ] **Snapshot memory budget (the real number is owed).** The caps count entries (`JfMaxTotalItems()`, 50,000 of each kind, and the
      collections and their members in all) and the fetch keeps a running total of the sizes of all the answers it read, failing `ServerError`
      past `JfSnapshotMaxBytes()` (`JfSnapshotFetch.bs`). The 64 MiB there is a conservative GUESS, not a measurement. On the lowest-end
      Roku, build a synthetic library at the item cap (with long overviews/genres, and many collections) and record the memory of the
      `SnapshotTask` thread and of the node-field copy of the result (the snapshot is copied when `result` is set; doubles and `invalid`
      members may not survive the copy: check). Then set `JfSnapshotMaxBytes()` and the entry caps from that, and record the numbers here.
      The size counted is the body's text length or a plain-digits `Content-Length`, whichever is larger (a floor on bytes): check that
      `Content-Length` is visible on a device.
- [ ] **A changed session stops the fetch.** Start a fetch against a throwaway server, sign out (and, separately, sign in as another user) while
      it runs: it ends `SessionExpired` and the server sees no further request.
- [ ] **Cancel works when the store clear fails.** The scene sets `SnapshotTask.cancel` on sign-out. With a store that cannot be cleared (the
      sign-out message about not forgetting the sign-in shows), sign out while a fetch runs: the server sees no further request from the old
      token. Also sign in twice without a sign-out between (a second sign-in has a new serial in `m.global.session`): the first library goes,
      the second loads, and the guide never shows the first's titles.
- [ ] **Stay-current refresh memory (catalog sync PR 3).** With a lineup of a few thousand items on air, force one refresh tick (a scratch build with a short interval, never committed) and watch free memory (`roAppManager`'s memory or the channel's memory monitor) through the walk, the trial lineup build and the hand-off: about six snapshot-sized copies can coexist (the old snapshot in the lineup task, a copy in its thread if a rebuild runs, the walk's result field, the render-thread copy, the trial task's field and the copy its thread reads) plus two lineups; the walk stops early past `SyncRefreshMaxItems` (20,000). At commit the scene also reads the candidate back from the trial node (one more transient copy of up to 20,000 items on the render thread: watch for a UI stall at that moment). Record the peak and whether anything is killed; the 20,000-item guard (`SyncRefreshMaxItems`) is a guess until this is measured. Also: a tick with the server paused changes nothing on screen; a tick after the library gained an item reaches the guide; a tick with a re-sign-in in between does not sign out.
- [ ] **Clock types and the shown minute (catalog sync, Update library).** On a DEBUG build read the console after an Update library finishes: `update:doneat` (type of the recorded ms), `update:doneatsec` (type of the recorded seconds), `update:finetype` (type of `clockNowMsFine()`, the transport's clock) and `update:guidetype` (type of `clockNowMs()`, the guide's clock): if either of the last two reads roFloat those clocks are minutes coarse and move to the LongInteger construction (follow-up). On any build compare the SHOWN MINUTE of the guide's top clock and of the "Updated at" line with the wall clock at :00-:29 s and :30-:59 s into a minute (the guide clock floors now: it must never be a minute ahead). Also read the top clock just before a minute turns (:59.0-:59.9 s, and 11:59 / 23:59 if you can wait): it must show the minute that is ending, never the next one and never "12:00 PM" at 23:59 (the Float-rounding case, which only a device shows).

- [ ] **Dead program (item 6a; synthetic Jellyfin only, TV off, keep the video short).** Make the dead item by REMOVING it from the server library after the lineup is built (device job R: deleting or corrupting the file did not error, and a blocked tag did not refuse the stream; only a removed item gave a player error). The player sends `finished` 55-66 ms after the `error`: the slate must still show (the `finished` of a stopped stream is ignored). Tune its channel: the card reads "Technical difficulties" with the channel line for 3 s. With 30 minutes or less left in its block the next show then plays from its start (check the next block's item and that the picture starts at 0:00, not mid-show); with more left the card then reads "Playback problem" until the block ends. Flip away, or follow a deep link, during the 3 s: no move-on follows on the new channel. Exit from the guide during the 3 s: nothing starts. Sign out during the 3 s: no stream starts. After the move-on, pause, step back and step ahead: the transport line and the steps act on the new show (its bounds are in the sitting's time). Select shows the banner for the playing show. With every item on the channel refused (server down), or a stream that plays a few seconds and then errors: three slates and moves on, then "Playback problem" until the real end of the block and one fresh try after it (no request every few seconds; the run starts over only after 30 s of picture; the drift never passes two hours). Watch for: an `error` that arrives AFTER a `finished` of the same stream (the finished of a played stream asks the schedule, which may start the next stream, and the late error then reads as a dead program of that new stream: look for a new picture that is killed at once); and a stream that reports `finished` without ever playing and without an error (join near the end of an item whose server runtime is longer than the real file; or Pause / Rewind during the first buffering, then let it finish): after 2 s the card reads "Next programme soon" (no black picture, the home screen is reported rendered on a first tune), the transport line is gone, and the next show starts at the block's end even if the viewer was behind live; a `finished` within 2 s of a start is rechecked when the 2 s end (on the steady clock): a stream that is still `finished` then (a runtime longer than the file) holds the card, and one that has gone on to buffering or playing is left alone (the dead stream's stale `finished`).
- [ ] **A program that left the library (item 6b; synthetic Jellyfin only).** Build a lineup, then remove an on-air item from the throwaway server and force a rebuild (Update library). Tune its channel: the card reads the channel line and "Off the air · Back with the next programme" at once (no "Technical difficulties", no stream request for it, no move-on); the guide cell reads "Removed"; at the block's end the next show plays normally.
- [ ] **Retry at the place (item 6d; synthetic Jellyfin only, TV off, keep the video short).** Make a play fail once while it plays (remove the item from the server library after the lineup is built, then restore it before the failure; or block the stream request once). LIVE: the card reads "One moment" and the same programme comes back from the clock, once; a second failure in the same block shows "Technical difficulties" (the dead plan), and the next block has its own retry. BEHIND (Rewind or Pause then Play, then fail): the picture comes back at the place the viewer was, the transport line still shows how far behind, and playing carries on; a failure at the very end of the item catches up to the schedule. PAUSED then failed: the channel card with the paused line, no slate and nothing starts, past the block's end too; Left and Right move the place only; Play plays there once (its retry), and with the retry taken shows "Technical difficulties", or what is on now once the block has ended. Watch the server log: up to 2 stream requests per block for a failing item (the start and its one retry, a few ms apart as Fire's retry is immediate), none after a sign-out; a revoked token may be sent once more by the retry before the session check answers.
- [ ] **Kept paused place (item 6, 6e-3; synthetic Jellyfin only, TV off; the Home press is sent by ECP, never by touching the TV).** Tune a channel, press Play/Pause: paused. Press Home (ECP), wait about 30 s, relaunch the channel: it starts on that channel with the picture paused at the place, the transport line showing how far behind it is; press Play: it plays from there and the slot is cleared (relaunch again: live, not the place). Pause, step back with Rewind and wait for it to settle, press Home, relaunch: the stepped place. Hold Rewind (many steps): the registry is written once per two seconds at most (watch the debug trace, never the place's contents). Relaunch after more than 60 minutes: live, and the slot is cleared. Pause, then sign out and sign in as another user, relaunch: live (the place is gone with the session, and another account never reads it). Pause on channel A, flip to B and wait for the tune: the place is cleared. Pause, press Home, relaunch with a deep link: the deep link wins. A place on a block that has ended by the clock (pause near the end, relaunch after it ended, inside the hour): the place plays paused and catches up at the item's end. Remove the paused item from the server library after pausing, relaunch: live (the block or item no longer matches), the slot cleared. Never any title, id or address in a log.
- [ ] **The stored place reads back exactly (item 6, 6e-3 review; the whole-number text was a 24 bit Float risk on the stick).** On a DEBUG build with synthetic Jellyfin: pause, press Home (ECP), relaunch: read the console line the debug trace prints for the slot's length and for whether the decoded start, end, media and saved-at are whole milliseconds equal to what was saved (numbers and a yes or no, never the text, an id or an address). A restore that lands on the live programme instead of the place means the exact-match check failed: record the length and which field differs. Also check that a Play pressed before the first frame of a restored picture leaves it playing (no late pause), that removing the paused item from the server library before the relaunch gives live and clears the slot (no request for the removed item at the next launch), and that a deep link at launch, even one that names no channel, never restores.
- [ ] **Last channel (item 6f-1; synthetic Jellyfin only, TV off).** On a lineup with three channels: Left on the first channel after launch does nothing (no last channel). Flip Down to channel 2, then press Left: the card and banner show channel 1 at once and, after the settle, channel 1 plays. Press Left again: back on channel 2 (it swaps). Flip Down twice more (to 4), press Left: it goes to the channel you left, not to channel 1. Press Left twice quickly: it goes to the last channel and straight back (each press is a commit, as Fire's Menu). Flip Down once (the number moves) and press Left before it settles: it goes to the channel before the one that was playing and the pending flip is dropped. Switch the last channel off in Channels, wait for the lineup rebuild to land (the switch-off only starts an async rebuild; the old lineup is used until it does), then press Left: nothing happens. With the guide open, Left moves the guide's focus and does not change channel; with Channels open likewise; while paused Left is the step back (below); while playing behind live Left does nothing. Up, Down, OK, Options, Back and the media keys are unchanged.
- [ ] **A kept place survives the cold-launch order (item 6, 6e-3 round 2 BLOCK).** The library load stops the stream before the launch plan reads the slot: with a paused place saved by an earlier run, sign in (or relaunch with a stored session), let the library load and the lineup build: the channel must come up PAUSED at the place (not live). Then press Back to the guide and choose Exit while paused: relaunch: the place is still there (Exit keeps it). A deep link at launch (even one that names no channel) tunes live and never restores; the same relaunch with no deep link restores.
- [ ] **The guide's Exit ends the channel (device finding on the stick, main e2367f2: Select on Exit stopped the stream and saved the place but the channel stayed on the guide). Debug build, synthetic Jellyfin.** Open the guide, go to the menu row, choose Exit with OK. Expected console words, in order: the guide action `exit`, `scene:exit:set`, then `main:exit:requested` followed by a node word (`live` when the live scene's own field delivered it, `?` when the scene's alias did), and the channel closes to the home screen. Report which of the three lines appear and the node word. If `scene:exit:set` appears but `main:exit:requested` does not, the event never reached main.bs by either path (record it; then main.bs cannot be the receiver and the exit must be asked another way, e.g. from a Task-free scene function). Also press Exit twice in one run if the first does nothing: the second must now also notify (the field notifies on every set). A paused place saved before Exit is still there at the next launch (Exit keeps it).
- [ ] **Left and Right scrub while paused, OK plays (item 6, 6f-2a; Fire: OverlayKeys.kt `scrubbing`; synthetic Jellyfin only, TV off).** Pause with Play/Pause: Left steps ten seconds back and Right thirty ahead (hold or press repeatedly: the steps add up and settle into one seek when the key comes up, as with Rewind and Fast-forward; the line shows how far behind); OK plays from the paused place. While playing behind live, Left and Right do nothing; live, Left is the last channel and Right does nothing yet (the program info is 6f-2b). With the guide open Left and Right move its focus. Tap Left, wait 600 ms (the seek settles), tap Left again: the second step starts from the first one's place (ten seconds further back, not from the player's stale position). Tap Left and press OK within 400 ms: the picture plays from the aimed place with no play-then-jump. OK while paused plays and no longer shows the banner row (as in Fire: Select plays while paused; the banner row is reached by pausing off first). Known limit: Right while paused past the block's cut cannot reach live (the cut stops it).
- [ ] **Stand-in pool: the cost of one pick (item 6, 6c-2; docs/stand-in-pool.md; synthetic Jellyfin only, TV off).** Headless the pick costs about 32 ms an item (hash 21, key 10, sort under 2). On the stick, build a synthetic library at 1,000, 5,000 and 20,000 airable items with the debug build, and time one `StandInPick` over the whole pool in a Task (the console line carries the count and the milliseconds only) and record the free memory before and after the pool is held as an array of references to the snapshot's entries. State the numbers here; they decide whether a bounded candidate set is needed (the recommendation in the doc).
- [ ] **Stand-ins fill a dead block (item 6, 6c-4; Fire: DeadItems.fillIn; synthetic Jellyfin only, TV off, one batched run).** On a synthetic server, make the scheduled item of a block with MORE than 30 minutes left fail (an item whose stream the synthetic server refuses), tune the channel and check, in order: (1) the slate "Technical difficulties" shows for 3 s, then the ident card; (2) THE PICK TIME: note, from the debug trace words only, how long from the slate to the first stand-in picture on a small (about 100 items) and a large (a few thousand items) pool, and that the guide's minute tick does not rebuild meanwhile and does after; (3) the stand-in is a title of THIS channel's pool (never one a kid channel could not air), joins at the clock, that is `now - piece start` into the item, not at its start, and plays; (4) when it ends the next piece starts at its start, and the last one is cut at the block's end, where the channel moves on to the next program; (5) a failing piece (make the first stand-in's stream fail): the card shows, the pick is asked again WITHOUT it (a different title), and after two failures the ident card holds to the block's end and nothing is asked again; (6) no answer in five minutes (hold the synthetic server's replies to the lineup, or use a pool of tens of thousands): the ident card holds and a late answer starts nothing; (7) a flip, a deep link or the guide's exit during the wait or during a piece: nothing starts on the new channel and the old run does not come back; (8) a request raised while the minute rebuild is running is sent within a second of that build's end (the trace shows one ask), and flipping the dead channel to another dead channel while the first pick still runs sends the second request only when the first answer has come (the stale answer starts nothing), without waiting for the minute tick; no lineup rebuild starts while a request is with the task, and the guide's model is rebuilt after; (8a) a piece whose video ends 0.5 s before its slot's end goes on to the NEXT piece, not the same one again (no burst of starts in the trace); (8b) a piece that finishes without ever playing (a stream that ends at once) counts as a failed piece and the pick is asked again; (8c) an answer that arrives during the 3 s slate starts the piece when the slate is over, and a stop during the slate does not leave it waiting; (8d) the end of the last piece shows a card, not a black picture, until the block timer moves on; (8e) a lineup start asked for while a stand-in request is with the task (change the Channels list, or wait for the snapshot hand-off, during a pick) runs within a second of the run leaving asking (answer, ident card, or the block ending), not at the next minute tick, and the guide's model then updates; (8f) with an answer held through the slate and a request still to send, the held answer is applied before anything is sent (one trace line of each, in that order); (8g) every way off the dead channel (a flip, a deep link, the guide's exit, sign-out, a new library) leaves no stand-in request, wait or tick behind: the trace shows no ask or timer after it, and the next dead block asks afresh; (8h) a dead block that ends while its request is still with the task (a long pick) settles the run at the block's end, and no lineup run waits behind it; (9) a stand-in is NEVER reported: the synthetic server's log shows no playback report for a stand-in's item; (10) pause and the step keys do nothing on a stand-in (6c-5 adds them); (11) with 30 minutes or less left the old behaviour is unchanged (moves on to the next show). Record the pick time here.
- [ ] **Stand-in: the request crosses to the task intact (item 6, 6c-3/6c-4; synthetic Jellyfin only, TV off).** On firmware 15.3.4 the request's times arrived as roFloat and the pick was refused (`standin:task:answer kind=none`, then `standin:ident`, never `standin:play`). The times now go as Integer parts (`MsPartsOf`). On the debug build with a dead block: `standin:task:parttype` must read `IIII` (the four parts, one letter each; `F` is a Float), `standin:task:tabletype` should read the single word `createdDoubledeletedDouble` (or `createdDoubledeletedNothing`) (a `Float` there means the packed table's epoch times are cut too, a follow-up), `standin:task:answer` must read `ok` (not `none`), `standin:answer` `ok`, then `standin:play` follows. Also confirm the joined position is the clock's offset into the piece (a block started at a non-minute time), not minutes off. Also, once: on the debug build confirm a NaN comparison is false on the stick (`MsPartsOf` rests on `not (ms >= 0# and ms <= 4e12)` refusing NaN; the headless interpreter says it does). (The old check that `x - x = 0#` tells infinity and NaN apart is retired: an Integer part cannot be either.)
- [ ] **The program info (item 6, 6f-2b part 2; Fire: Info shows the playing program's info; synthetic Jellyfin only, TV off).** Live, no overlay: press Right. A panel covers the lower picture: the channel line (`3 · Name · Playing`), the title, the episode line, the start, minutes left and end with a progress bar for a programme on now, and the overview (a slate or a movie with no overview shows only what it has). A long overview: Up and Down scroll it one line at a time and stop at the first line and at the last full view; the text is clipped inside the panel (no overlap with the times row), and the lines are whole (no half line at the edge). Back, OK, Right or Options close it. While it is up Left, Play, the media keys and flips do nothing. Flip the channel with Up or Down once it is closed: it does not reopen. With it open, wait for the programme to end (or a tune by deep link): it closes. Pause then press Right: the scrub (ahead), not the info; paused then OK plays; with the guide open Right moves the guide's focus. Measure on the stick: that the overview's line count and the window fit what the panel claims (a very long overview scrolls to its last line, and the last line is fully visible). Review fixes to check too: Right while paused still scrubs one step ahead and does not open the panel; a long overview scrolls by whole lines with no sliver of the next line under the panel's bottom edge; with no stream (a card showing) Right does nothing; a dead program or a block change while the panel is up closes it. Hold Right while live: the panel opens once and stays up (no flicker from the held key's repeats); it closes on the next Right press after the release. THE DEVICE GATE for the overview: measure on the stick the line pitch (the probe label's height at the small font) and the clipping window, that a long overview scrolls to its last line and shows whole lines only, and that a slow first layout (probe or overview height 0 at first) still ends with a scrollable overview.
- [ ] **Channel marks, slice A (logic only; nothing is drawn yet; synthetic Jellyfin only, TV off).** No visible change is expected: the guide still shows names. What to check on the stick is only that the rows now carry a mark key and initials without a cost or a crash: open the guide and the Channels screen on a lineup of the largest size the stick builds, and note that they open in the same time as before. The Unicode limits (see the header of `src/source/ui/ChannelMarks.bs`) are checked when slice B draws the initials: a custom channel named in Cyrillic, Greek, accented Latin and CJK should show one or two characters; a script outside the covered ones (Armenian, Georgian) may differ in case from the Fire app's initials.
- [ ] **Launch reaches the first screen (Main() order; device finding on the stick, firmware 15.3.4, main 44390fb).** A `findNode` on the scene BEFORE `screen.show()` blocked forever ("roSGNode.FindNode: Rendezvous aborted for Scene") and the channel hung on the splash. The live scene's exit observer is now set after `show()`. Check: launch shows the sign-in or the library; then RE-VERIFY the Exit trace words on the stick (guide:action:exit, video:stopped, scene:exit:set, main:exit:requested live) with the observer in its new place, and that an Exit press still ends the channel.
- [ ] **A step while paused stays paused (device finding on the stick, main b056829; synthetic Jellyfin only, TV off).** Pause, press Left, then Right, then tap-wait-tap: the step counts are as before (about -13.5 s back, +27 s ahead) and after each step the picture stays paused (the trace may show video:buffering then video:playing and then a pause again; the Paused label and the player agree, the position does not advance). OK then resumes, and Play pauses again. This is the ONLY real behavioural check of the fix (the scene wiring is source-pinned; the rule itself is unit-tested): also look at whether the Roku player honours a pause sent while it is still buffering after the seek, and note that the server sees Stall, Resumed, then Paused after a step (a reporting flicker, not a repeat).
- [ ] **Channel marks drawn (slice B2; Fire: ChannelMark on the guide tile and panel, the Channels list and panels and the live banner; synthetic Jellyfin only, TV off).** Check on the stick: (1) the guide's channel tile is the number then a 100 x 56 px mark (the logo, else the channel's initials), no name in the tile; the focused tile's initials are dark on the orange; (2) the guide's channel box (focus on a tile) shows the large mark before CHANNEL N, the name and the tag line, which sit right of it; any other focus hides it; (3) the Channels list rows are number, mark, name, labels; a custom channel shows initials; the actions panel and the number picker's header show the mark before the name; (4) the live banner is the mark, the number, and the channel NAME ONLY when no logo shows (the 6 catalog keys with no mark and custom channels); (5) the first guide open does not stall (the folder is listed once, then kept in memory; note the time of the first mark and of the next) and a long guide scroll stays smooth with the extra ChannelMark nodes per row; (6) the logos are sharp at 128 x 72 in a 100 x 56 box (scaleToFit). The Poster load is async: look for a flash of the initials before a logo appears (there should be none, the initials are hidden while a logo is set). Also (guardian round 1): (7) the guide's channel box lines do not run under the clock: with the mark shown the "CHANNEL N" line ends at x 796 and the clock label starts at 800, a long tag line is cut by its own width, and the title and subtitle end at 1136 as before; with no mark they are where they always were; (8) the five guide row marks are ONE pool of nodes that are only set: scroll the guide up and down through a list with logos and initials and check a recycled mark never shows the previous channel's logo for a moment (a Poster whose uri is cleared and set again may show blank or the old bitmap until the new one loads: UNVERIFIED on the stick); (9) the Channels list name column is 270 px (was 380) to make room for the mark: check long names still read; (10) Main() lists the package folder once before the splash ends: note the launch time before and after, and that every mark is a logo on the first guide open (a failed listing is not kept, and a node whose key has no logo and whose index is empty lists the folder again ONCE and keeps that index; a custom channel's empty key never lists).
- [ ] **A paused Right that reaches the live edge stays paused (stick finding on main 4a10319; Fire: BehindPlay.kt settle, a paused settle is a seek and "Paused stays paused"; synthetic Jellyfin only, TV off).** Pause near live (a few seconds behind), press Right until the step would pass the live edge, wait for the settle: the picture does NOT re-tune (no video:stopped, no play:playstart), stays paused at about the live edge, the Paused label stays, and Play then resumes from there (and Right while NOT paused and behind still goes live). Note the position it lands at and the behind line.
- [ ] **Stand-in trace words (debug build; stick finding on main 3c196a2: a dead block with more than 30 min left held the "Playback problem" card and never started a stand-in).** The words, in the order one run prints them: `standin:begin` (number: the request id) and `standin:minutesleft`; `standin:sent` (kind: the lineup task's state when it was sent, number: seconds since the run began) or `standin:waiting` (every 15 s of a wait: kind: the task state it waits on, number: seconds); on the task thread `standin:task:store` (number: the channels the store holds, none when there is no store) and `standin:task:answer` (kind ok or none, number: milliseconds the pick took on this device); back on the scene `standin:answer` (kind ok or none, number: the items picked) or `standin:stale` (the answer's request id) or `standin:held` (the answer came during the slate); then the run's decision `standin:play` (number: the second into the piece; `standin:pieces` first: the pieces laid), `standin:ask`, `standin:ident`, `standin:done`; a piece's `standin:piecefailed` and `standin:pieceend`; `standin:giveup` (number: seconds waited) when the 5 minutes run out; `standin:notwanted` (kind: the scene mode) when none was asked. Around them `lineup:buildstart`, `lineup:buildms` (the engine build's milliseconds) and `standin:task:held` (kind: source and built or cached, number: the channels the task holds a stand-in pool for, after every run). After the pools-in-fields fix (the pools were lost between task runs; they are now a table and a bitmap a channel in task fields), `standin:task:held` on a cached run reports the real channel count (not none), and `standin:task:store` on a request after a cached minute-tick run is that count too. Run the dead-block case (more than 30 min left) once and send the lines in order: they show whether the request was sent, parked behind a build, answered (ok or none) and how long the pick took.
- [ ] **A paused Right at the live edge leaves the player paused (stick finding on #241: the clamped step ended video:paused then video:playing and the player read "play" 3.5 s later while the scene thought it paused).** Pause near live, Right until the edge, then Right again within a second and again after a pause: no video:playing without a pause after it, the Paused label and the player agree for 10 s, Play then resumes and does not act as a double resume. A paused step that moves the place by under a second is no seek (no video:buffering). The transport timer (every 0.5 s while the line shows) also pauses a player that plays under a paused transport: look for a stray pause in the trace and report it.
- [ ] **Launch survives the marks' package listing (hotfix; stick finding on main 3c196a2: `CreateObject("roFileSystem").ListDir` does not exist on firmware 15.3.4 and Main() crashed at launch).** The listing is now `GetDirectoryListing("pkg:/images/channelmarks/")` (the method the device has, with the exact folder string the stick tester's patch used and drew marks with). Check: launch reaches sign-in or the library; the guide shows logos (113 names listed, a name per file); if the listing came back empty or failed the app still launches and the marks show initials (a failed listing is retried once per mark node).
- [ ] **The info panel card and its details (item 6, info panel c2; Fire: ProgramInfoOverlay; synthetic Jellyfin only, TV off).** Right while live opens a compact card at the bottom-left of the safe area (about 1123 px wide at 1080p, as tall as its rows), not a full-width panel: the channel line, the title, the episode line, the times (a progress bar for a programme on now), a detail line (year, genres, runtime, with a middle dot between) and the overview once the server answers, then "Back to close". While the answer is on its way three grey placeholder bars stand where the overview goes; a server that fails or has no overview leaves the card without them. Measure on the stick: the line pitch of the small font (the overview window is 6 lines; a longer overview scrolls 3 lines per Up or Down press, with a veil at the edge that has more behind it), that the card's rows do not overlap at the real font sizes, that no row is clipped, and that the card never rises above the safe area. Check the traffic on the throwaway server: one GET Items/{id} per open of an item not opened before (a second open of the same item asks nothing), none with no session, and that closing the card while it loads sends nothing more. No token, id or overview text appears in the debug log. Also on the stick: the overview is measured through `boundingRect()` while the panel's window is `visible=false` (InfoPanel.bs `measure`, `onMeasure`); whether a label under a hidden parent reports its laid-out height is UNVERIFIED, and if the measure runs out its 5 tries at height 0 the overview never shows and the placeholder bars stay. Check that the card does not collapse and regrow when the answer arrives or comes from the cache (the bars hold the overview's height until the first successful measure), and that the overview and the title are the same programme at a block edge, after a move-on, in a hold and with a stand-in piece playing (the fetch is for the card's own programme, not the item on air).


- [ ] **Stall watchdog (item 6 follow-up of #68; synthetic Jellyfin only, TV off).** Fire treats a play that does not reach playing, or a stall that does not end, within 20 s as a failed play (`PLAYING_TIMEOUT`). Roku arms a 20 s timer when the Video node enters `buffering` and stops it in any other state. With one HLS media segment held back (the master and PlaybackInfo answer) on the debug build, read the console: `video:buffering`, then `stall:timeout` about 20 s later, then the dead path (the scene runs its error path itself: `video:error`), the one retry, the slate and `standin:begin`. A paused play that buffers is not killed. Flip channel during the 20 s: no `stall:timeout` for the old channel. Record the time from `video:buffering` to `stall:timeout`.
      The first stream after launch waits 45 s (Fire's COLD_PLAYING_TIMEOUT) to start, every later stream 20 s: `stall:timeout` for a failing first stream should come about 45 s after `video:buffering`, for a later one about 20 s.

- [ ] **Stand-by card on a channel change.** Change channel: Stan's "Please stand by" card covers the screen (the guide's corner window too) until the new picture plays, with the banner over it. The picture must start while covered, with no black flash after the card goes.
- [ ] **Static on a channel change.** Settings, Changing channel: Static. Change channel: snow moves (no flicker) over the screen, and in the guide's corner window, until the picture plays, and for at least half a second. Left picks the stand-by card, Right picks Static.
