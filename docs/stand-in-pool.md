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

- Library caps: 50,000 items of each kind (`JfMaxTotalItems()`), 24 channels (`LineupFromSnapshotMaxChannels()`). One pool entry is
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
  `{ requestId, channelId, blockStartMs, lengthMs, exclude }`; the answer `{ requestId, ok, items: [{ id, runtimeMs }] }`. The scene is not wired
  to it yet (the next slice: ask on a dead block, wait out the ident card, lay the items from the block's start as Fire's `standInsOf` does).
- The lineup run keeps, per channel, its settings and an ARRAY OF REFERENCES to the snapshot's own entries (`LineupFromSnapshot`'s `keep` option);
  nothing is copied and nothing goes through a field. The pool of the pick is the channel's epoch pool for the day the block starts in
  (`EpochPoolBuildSorted`, as the reference's `ChannelDay.dayPool`).
- The hash of each id is kept per snapshot (`StandInPickCached`): the first pick over a pool hashes it, later picks read it. A new snapshot (another
  revision, server or source) starts a new store and drops the hashes; a rebuild of the same snapshot keeps them.
- Measured headless, 60 items on a loaded machine: a cold pick about 56 ms an item, a warm one about 20 ms (about a third, as the split above says).
  A 5,000 item pool is still about a minute for one warm pick on this machine, and the device is slower. The pick holds the task while it runs, so the
  lineup does not rebuild meanwhile; the scene asks only when no build is running. The device number is the open item in `docs/spikes/device-checklist.md`.
- Revert: stop asking (nothing asks yet); the keep option and the fields can stay, they cost one array of pointers per channel.

