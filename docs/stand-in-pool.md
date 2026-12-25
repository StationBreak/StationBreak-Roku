# Stand-in pool: what it costs (Roku item 6, 6c-2)

Measurement first, as the 6c plan asked, before the lineup keeps anything for `StandInPick` (6c-1, `src/source/core/StandIn.bs`).
Everything below is headless (`brs` on a PC) or arithmetic from the caps. Nothing here is a device number; the device items are in
`docs/spikes/device-checklist.md` ("Stand-in pool").

## What the pick needs

For a block that cannot play, Fire keys EVERY airable item of the channel's pool (the whole pool, not the part on air in the guide window)
and takes them in key order until the runtimes cover the block. The lineup the scene holds does not have that pool: `lineup.items` is only
the items on air in the 7 h window (`LineupFromSnapshotItems`), and each channel's `dayItems` (its pool) is dropped after the days are built
(`LineupFromSnapshot`, step 4). So 6c-3 needs the pool back at the moment a block dies.

## Time (measured, headless, synthetic ids, one block)

| Pool size | Pick time |
| --------- | --------- |
| 100       | 3.4 s     |
| 200       | 6.4 s     |
| 400       | 12.9 s    |
| 800       | 26.0 s    |

Linear, about 32 ms an item. Split on 200 items: `Fnv1a64(SchedIdBytes(id))` 21 ms an item, `Splitmix64(U64Xor(base, h))` 10 ms an item,
the `SchedSort` under 2 ms an item. The device's interpreter is slower than this machine (the catalog notes put it at several times).
A 5,000 item pool is about 160 s headless for ONE pick. So the cost that decides this slice is TIME, not bytes: the pick cannot run on the
render thread, and over a big pool it cannot run inside a dead block's 3 s slate either.

What is block-independent: `Fnv1a64(id)` (two thirds of the cost) does not depend on the block, only the final `splitmix64` of
`base xor hash` does. A hash kept per item (one 64-bit value) turns a pick into about 10 ms an item.

## Memory (arithmetic from the caps; not measured on a device)

- Library caps: 50,000 items of each kind (`JfMaxTotalItems()`), the planner's 48 picks (`LineupPlannerPicks()`) plus pinned ones (the figures below were worked at 24 channels). One pool entry is
  `{ id, runtimeMs, isEpisode }`: a 32 character id, a Double and a boolean.
- Copies of the entries per channel (what 6c-2 was going to keep): 24 x the pool. At a 10,000 item pool that is 240,000 entries; at the cap
  1.2 million. An associative array entry costs far more than its three fields hold, so this is the wrong shape whatever the exact byte count.
- Sharing instead: the snapshot already holds one entry per item (`snapshot.items`: id, isEpisode, runtimeMs and more) and a pool member is
  one of those entries. `StandInPick` reads only `id`, `runtimeMs` and `isEpisode` and returns the entry it was given (tested: extra fields
  are ignored and the pick is the pool's own entry), so a channel can keep an ARRAY OF REFERENCES to the snapshot's entries (a pointer an
  item, no copy of the id string), or just the ids of its pool and look the entries up.
- Where the snapshot lives: `LineupTask` holds it (`snapshot` field); the scene does not. A node field read copies it (see the catalog
  sync memory notes), so the scene must NOT read the pool back through a field.

## Recommendation (a call for Phil; reversible)

1. Do the pick inside `LineupTask` (it already holds the snapshot and the settings), on request: the scene sends
   `{ channel id, day n, block start, block length, excluded ids }` and gets back a short list of `{ id, runtimeMs }`. No pool crosses a node
   boundary and the render thread never hashes.
2. Keep nothing per channel in the lineup. The pool is re-derived from the snapshot the task already has (the channel's rules are in the
   lineup build already; 6c-3 needs the same `PoolEvaluateUnder` result, kept in the task per channel as an array of references to snapshot
   entries). That is the only new memory: one pointer an item per channel (24 x pool), not an entry.
3. Cache the item hash (`Fnv1a64`) once per snapshot, so a pick is about 10 ms an item. Even so a 5,000 item pool is about a minute headless
   for one pick. If the device number is too slow, the fallback is a deterministic bounded candidate set (for example the first N of the pool
   by cached hash). That DIFFERS from Fire's whole-pool pick, so it needs Phil's yes and a note in the PR; the viewer-visible effect is a
   different stand-in order, never a different channel.
4. The stand-in is for a dead block with more than 30 minutes left (6a). The slate holds 3 s, so the pick must run while the slate shows or
   after it; a slow pick shows the ident card first and the stand-in starts when the answer arrives.

This slice changes no behaviour: it adds this note, the two checks of the point above, and the device item.

## What 6c-3 built (Phil's call: Fire's whole-pool pick, no bounded set)

- `LineupTask` answers the pick (`standInRequest` in, `standInResult` out), so the render thread never hashes. The request is
  `{ requestId, channelId, blockStartHi, blockStartLo, lengthHi, lengthLo, exclude }` (see "Times across the field" below); the answer `{ requestId, ok, items: [{ id, runtimeMs }] }`. The scene is not wired
  to it yet (the next slice: ask on a dead block, wait out the ident card, lay the items from the block's start as Fire's `standInsOf` does).
- The lineup run keeps, per channel, its settings and an ARRAY OF REFERENCES to the snapshot's own entries (`LineupFromSnapshot`'s `keep` option);
  nothing is copied and nothing goes through a field. The pool of the pick is the channel's epoch pool for the day the block starts in
  (`EpochPoolBuildSorted`, as the reference's `ChannelDay.dayPool`).
- The pools are held in the task's FIELDS, not in its `m`. Stick, main 9c04bd3: the store a first run built (5 channels) was gone on every later run (`standin:task:held`
  `snapshotcached` with none), so a request-only run answered none at once. On a device the task's `m` does not outlive a run; a field does. The lineup run keeps
  the pools by reference as before (`keep`), and when the run ends packs them (`StandInPoolPack`) into the fields `standInPools` and `standInTable`: each DISTINCT entry
  once, in a table of parallel arrays of id, runtime, kind and created and deleted times (what the pick reads, in id order), and per channel its settings and a bitmap of which
  entries of the table are its own; no entry objects, no reference to the snapshot. `StandInPoolHold` decides what the
  field holds: a fresh build replaces it (and empties `standInHashes`); a cached lineup keeps it; a refusal, or the demo lineup, clears it. The count of channels held
  is the field `standInHeldChannels` (read by the trace, so a cached run reports the real count without copying the pools). A request reads the fields once
  (a field read copies), and only the asked channel's entries are made from the table and its bitmap (`StandInPoolEntriesOf`). The scene swaps the snapshot without bumping `snapshotRevision`
  (it only clears the lineup cache), so nothing in the task can tell that a rebuild is the same snapshot; the pools are therefore replaced at each engine build
  rather than keyed. Memory: five scalars an entry of the library, once, plus a bitmap a channel (see the size paragraph below).
- The hash of each id is cached (`StandInPickCached`; the `hashes` map is store-private, only `StandInPoolAnswer` writes it) and written back to the field
  `standInHashes` (id to 16 hex digits, a field holds scalars) after a request, so the first pick over a pool hashes it and later picks, in later runs, read it. The hash is a pure function of the id, so a stale
  map could never change a pick; emptying it at each build also stops it growing.
- A request is refused (`ok: false`, its `requestId` still echoed) when it is malformed, names a channel the store does not hold, has a block start that is
  not whole-number parts of a time in 0 to `StandInPoolMaxBlockStartMs()` (4e12 ms, about the year 2096) or a length that is not over 0 and at most the channel's day, or a part that is not an Integer (a Float, text, NaN and infinity are never Integers). The
  range matters: `SchedFloorDiv` loops for a time near 2^53 or beyond, or infinity, and a task `STOP` does not interrupt a running loop, so the lineup would
  never rebuild.

### Cost

Measured headless on a loaded machine (60 items; the test prints it): a cold pick about 56 ms an item, a warm one about 20 ms. On the 6c-2 machine that is
about 32 ms cold and about 10 ms warm (the split above: the hash is two thirds). So a warm pick is about a third of a cold one.
A 5,000 item pool is still about a minute for one warm pick on the 6c-2 machine, and the device is slower. The pick holds the task while it runs, so no lineup
rebuild starts meanwhile.

### Memory

While a lineup run builds, the store it fills holds references into the task's OWN copy of the snapshot (the `snapshot` field is copied when the task reads it), so that copy lives
until the run ends and the store is dropped. What the task holds BETWEEN runs is the packed copy in its fields, which holds no reference into the snapshot (see the fields
paragraph above), so the snapshot copy is not kept alive by it. The peak: the pools of the last build are cleared when an engine build STARTS (before it reads its own copy of the
snapshot, so the fields never hold a copy beside the new build's); during the build the task holds its snapshot copy and the by-reference store; after the result is handed over
the store is packed (one more copy: the table and the bitmaps) and then dropped, so the peak at the pack is the snapshot copy, the store and the pack together, for as long as the
pack takes. A request holds, besides the fields, one copy of them (a field read copies) and the entries of the one channel it is asked about.

Size, measured headless (`brs`; the interpreter reports no memory, so scalars are counted and times are the interpreter's, which the device's is slower than; one-off runs of
`tests/standinpool.test.brs` with the library raised to 10,000, whose size print stays at 200 entries): 24 channels over one library of 10,000 entries. The table holds 50,000 scalars
(5 arrays of 10,000). A channel that airs the whole table holds just `all`; a channel with part of it holds a bitmap of about 1.7 KB, and 23 such channels (the 24th airs the whole table: each 10,000 / n of the library,
37,775 memberships in all) hold 38,364 characters in all. A per-channel copy of the entries would be 1,200,000 scalars in the worst case (24 x 10,000 x 5), about 24 times more.
The hashes are one 16-character text an id, at most one for each distinct entry of the table, and are replaced at each engine build.

Time to pack, headless: 7.2 s for the 24 channels above (23 partial) and 7.0 s for the worst case (24 channels each airing all 10,000, so `all` and no bit set). The first version took 63 s for the worst case:
it sorted the distinct entries with a comparator written in BrightScript (about 12 s for 3,000 entries, and growing faster than the count) and set a bit per entry per channel. Now the ids are
sorted by the array's native sort (the ids are canonical lower-case hex, so the native order is the canonical one; a test pins it), the channels that air the whole table set no bit, and the rest is the union of the ids and one pass over the
members. A request makes the entries of its one channel from the table: 2.0 s headless for 10,000.

THE TASK IS BUSY WHILE IT PACKS. The pack runs after the lineup result is handed over, so the guide model is not delayed by it, but the task stays in state "run" until it returns, and the scene
holds three things while the task runs: the minute tick that rebuilds the model, the hand-off of a refreshed snapshot (it waits, then the tick hands it over), and the stand-in send (a
request is parked in the field and answered by the next run, as it is for any build). So for the length of the pack, 7 s headless in the worst case and longer on a device, those three wait.
NOT measured on a device: the pack time and the field's memory there, and the cost of a field read (a task thread reading its own node's field is a rendezvous); that is for a bridge run on the stick.

### Decisions for the wiring slice (the scene asks)

- A deadline and a fallback: the answer can be slow (a minute or more over a big pool). The scene waits only as long as the dead block's slate plus a bound it
  chooses, then shows the ident card or the slate again, never a black picture.
- `requestId` 0, or an id that is not the one just asked, is a failure: the scene ignores it. The id is echoed on every answer, refusals included.
- A stale `standInResult` must not be mistaken for a new one: the scene keys on `requestId` (a new one for every ask), and clears the field's
  observer before it drops the node.
- A fresh node answers `ok: false` until its first lineup build has finished (no store yet): the scene asks only after a real lineup is on screen, and treats
  `ok: false` as "no stand-in", not as an error.
- Ask only when the task is not running a build (a request set during a build is answered by the next run, because every run answers a waiting request first).

### Request-only runs (6c-4)

A request with `only: true` (a real true) makes the run answer and return before it builds the lineup (`StandInPoolRunStep`): no lineup `result` is emitted, the held store is left as it
is, and the scene's model is not rebuilt for an ask. Without it the run answers and then builds, as before. A request-only run emits no result, so the scene does not wait for one: its one-second tick sends a request when the task is idle (`StandInRunSendStep`), waits while the task is busy, and sends again if the task
idled without answering after a three second grace. While a request is with the task no lineup run is started over it (`standInBusy`).

### The scene's side (6c-4)

`LiveStandIn.bs` carries out the run of `StandInRun.bs` for a dead block with more than 30 minutes left (`PlaybackDeadPlan` "card"): it asks the pick while the slate and the ident card show, applies the answer after the slate, joins the
piece on at the clock and plays it live (`playItem`, the dead block's slot as its block, so the block timer still moves the channel on at the block's end), plays the next piece when one ends, and on a failure (or a piece that ends
early) excludes it and asks again, up to Fire's two. A stand-in is never reported (Fire: "A stand-in is never reported"), and has no transport (pause and step are 6c-5). Roku's own numbers, each in one place and reversible: the five minute
wait (`StandInGiveUpMs`) and the margin that tells an early end from the slot's end (`StandInEarlyEndMs`, two seconds).

### Times across the field

A Double put in a node field (`assocarray`) arrives in the task as a single-precision Float (found on firmware 15.3.4: `type()` reads `roFloat`, and the pick was refused, so a dead block never got a
stand-in). A Float has 24 bits, so an epoch time in ms (about 1.7e12) is minutes off and "join at the clock" would land in the wrong place. The request therefore carries each time as two Integers,
`ms = hi * 1000000 + lo` (`MsPartsOf` / `MsPartsJoin`, `source/core/MsParts.bs`); an Integer crosses exactly. The other fields are safe: `requestId` is an Integer, `channelId` and the ids are strings.
The answer's `runtimeMs` does arrive as a Float: exact for a whole ms up to 16777216 (about 4.66 hours), at most a few ms off above that. `MsPartsOf` is total: a time outside 0 to 4e12 ms, NaN or infinity gives `{ hi: -1, lo: 0 }`, which `MsPartsJoin` refuses (so the request is refused, never a hang or a `CInt` overflow). The debug line `standin:task:parttype` prints the type of each of the four
parts as one letter each (`IIII` expected; `F` is a Float). `tests/standinpool.test.brs` models the crossing (every Double becomes a Float) and asserts the pick runs and the join offset is exact.

A second place a Double might be cut, UNVERIFIED on the stick: `StandInPoolPack` keeps the runtimes and the created and deleted times (epoch ms) as Doubles in the task's own field `standInTable`, and `answerStandIn` reads
that field back. If a field cut them to Floats they would be about 2 minutes off (up to 65536 ms), which matters only for a pick near a day's edge. The headless model (`tests/standinpool.test.brs`, a Double rounded to 24 bits;
the interpreter's own `CSng` clamps past 32 bits, so it cannot size the loss) shows a created time about 28 s off and the same pick for the test pool. The debug line `standin:task:tabletype` prints the types of
`table.created[0]` and `table.deleted[0]` as read back (`Double` expected); the table is not redesigned here. The answer's `runtimeMs` stays a Double: `CInt` of a Double goes through a Float on the device (device sweep 4c41b30), so it would not make it exact.
