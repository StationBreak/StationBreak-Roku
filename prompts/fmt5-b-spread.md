Port the spread end of the day of rules format 5 to this Roku port (BrighterScript `.bs`). ONE new file:
`src/source/core/Spread.bs`. Do not edit any other file.

Source (read-only): `spread.ts` and `spreadBreaks.ts` (the Vega OS port, ported one to one from the reference's Spread.kt and
SpreadBreaks.kt). Port both into Spread.bs one to one, in the same order, keeping every comment (adapted to the names below).

## Representation
- Times are Doubles holding whole milliseconds (a TS `bigint` becomes a Double). A bigint division `a / b` of non-negative values
  becomes `SchedFloorDiv(a, b)` (Timeline.bs; never `\` on Doubles). `Number(x)` is just x.
- `settings` (SchedSettings.bs): `settings.orderingMode` (string), `settings.alignToGrid`, `settings.gridMs` (Double),
  `settings.curated` (invalid, or `{ repeatGapMs, pairUpToMs }`). Compare mode strings with `RulesStrEq(a, b)`.
- An item is an associative array with `id`, `runtimeMs` (Double), `seriesId` (string or invalid) and more. A past airing is
  `{ item, endMs }`. `groups` is the GroupRules object.
- Blocks (Timeline.bs): `SchedProgramBlock(startMs, endMs, itemId)`, `SchedSlateBlock(startMs, endMs)`,
  `SchedBreakBlock(startMs, endMs)`. To move a regular block by `shift`, copy it: `{ startMs: b.startMs + shift, endMs: b.endMs +
  shift, itemId: b.itemId, mediaStartOffsetMs: b.mediaStartOffsetMs, isBreak: SchedIsBreak(b) }`.
- Existing helpers: `SchedStartAtOrAfter(settings, t)` (startAtOrAfter), `SchedGroupId(groups, item)` (groupId),
  `SchedItemGroupOf(item)` (scheduleItemGroupId), and from Breaks.bs `SchedBestFit(weightsMs, budgetMs)` and
  `SchedBestGroupedFit(groupKeys, weightsMs, budgetMs)`, which take PARALLEL ARRAYS (weightsMs[i] a Double, groupKeys[i] a string)
  instead of the TS weight and group functions, and return positions (ascending) into those arrays. Fill the arrays from the items
  with the weight the TS passes (`runtime`: item.runtimeMs; `slot`: SchedSpreadSlotOf). They never return invalid here (the pool
  is airable), but treat invalid as an empty list.
- `class SpreadEnd` becomes an associative array built by `SchedSpreadEndOf(settings, runEnds, visit, firstItem, aired, groups,
  startMs, endMs)` with the fields settings, runEnds, visit, firstItem, aired, groups, start, end, mode, wraps, c. Each method
  becomes a function taking it first: `SchedSpreadGroupKey(spreadEnd, item)`, `SchedSpreadFirstFit(spreadEnd)`, `SchedSpreadUnaired(spreadEnd)`,
  `SchedSpreadBestFitOf(spreadEnd, subset, budgetMs, bySlot as boolean)` (bySlot false = runtime weights), `SchedSpreadItemsAt(end,
  indices)`, `SchedSpreadCycleIndex(spreadEnd, v)`, `SchedSpreadEarliestPoints(spreadEnd)`, `SchedSpreadRunEnd(spreadEnd, airing)`.
- `class BreakPlan` becomes `{ points, units, cards, fill, placed }`.
- Function names: `SchedSpread(settings, regular, runEnds, visit, firstItem, aired, groups, layoutStart, layoutEnd)` (spread.ts
  `spread`), `SchedSpreadOnGrid(spreadEnd, regular)`, `SchedSpreadSlotOf(spreadEnd, item)`, `SchedSpreadEndOnGrid(spreadEnd, selection)`,
  `SchedSpreadExtraItem(spreadEnd, chosen)` (returns -1 for null), and from spreadBreaks.ts: `SchedSpreadBreaks(spreadEnd, regular)` (its
  `spread`), `SchedSpreadPlan`, `SchedSpreadPoints`, `SchedSpreadSeparated`, `SchedSpreadPlaceUnits`, `SchedSpreadCards`,
  `SchedSpreadEmit`, `SchedSpreadEmitBreak`. Constants: `SchedBreakSpacingMs()` returns 9000000#, `SchedMinCardMs()` returns 60000#.
- A TS `Set`/`Map` keyed by canonical ID becomes an associative array (`doesExist`). Canonical IDs are lower-case hex, so an
  associative array's case folding cannot merge two of them (say so once in a comment). Where ORDER matters (placeUnits' byGroup,
  a Map in insertion order), keep an roArray of keys in first-seen order beside the associative array. placeUnits' key is the
  group in `curated`, otherwise the fill index: write the index key as "#" + index.toStr() (it cannot collide with hex IDs).
- `chosen.includes(j)`: a loop. Sorting numbers: `roArray.sort()`. Sorting a unit's members by cycle index: an insertion sort by
  `SchedSpreadCycleIndex` (units are small). `abs`, `maxOf`, `minOf` on Doubles: write small helpers `SchedSpreadAbs`,
  `SchedSpreadMax`, `SchedSpreadMin`.
- `cards`: `new Array(breaks).fill(0n)` is a loop pushing 0#; `Math.floor(((j + 1) * breaks) / m) - 1` uses integer `\`
  (j, breaks and m are Integers there).

BrightScript rules: no `then` on `if` lines; never use box, pos, tab, run, eval, type, stop, next, step, exit, left, rem, string,
mod, end, mid, abs, instr, val as variable names (the TS `end` and `next` locals need other names: `spreadEnd`, `nextBreak`);
identifiers are case-insensitive (never name a local like a function); `sub` for functions that return nothing; `x = invalid` to
test invalid; no `continue for` (use if blocks); no default parameters; no closures.
