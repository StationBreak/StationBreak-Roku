' Headless tests of source/app/StandInPool.bs (Roku item 6, 6c-3): the store the stand-in is picked from, and the answer to the scene's request. Synthetic ids only.
'
' The oracle is StandIn.bs's StandInPick, which tests/standin.test.brs pins to the reference's own golden order: the answer must be that pick over the channel's day
' pool (the epoch pool of the day the block starts in), whatever the cache holds. What this file adds is the shape around it: the day pool, the exclusions, the
' hash cache (reused, invalidated by a new snapshot) and the cost of a pick after the cache is warm.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function sid(n as integer) as string
    return Right(String(32, "0") + StrI(n, 16), 32)
end function

function hourMs() as double
    return 3600000#
end function

' A snapshot entry, with more fields than the pick reads (as the real ones have). Created long before every block below.
function entryOf(n as integer, runtimeMs as double) as object
    return { id: sid(n), runtimeMs: runtimeMs, isEpisode: false, createdAtMs: 1000#, deletedAtMs: invalid, name: "x" + sid(n) }
end function

function poolOf(count as integer) as object
    pool = []
    for n = 1 to count
        pool.push(entryOf(n, hourMs()))
    end for
    return pool
end function

function settingsOf() as object
    return SchedSettingsOf({
        mode: "shuffle", seedText: "42", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 24, utcOffsetMinutes: 0,
        startMinuteOfDay: 360, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid
    }).value
end function

function storeOf(entries as object) as object
    store = StandInPoolStoreOf(invalid, "snapshot-1")
    store.channels["starter:test"] = { settings: settingsOf(), entries: entries }
    return store
end function

function requestOf(blockStartMs as double, lengthMs as double, exclude as object) as object
    return { requestId: 5, channelId: "starter:test", blockStartMs: blockStartMs, lengthMs: lengthMs, exclude: exclude }
end function

function idsOf(items as object) as object
    out = []
    for each item in items
        out.push(item.id)
    end for
    return out
end function

function sameList(a as object, b as object) as boolean
    return FormatJson(a) = FormatJson(b)
end function

' The day the block starts in, as the channel's own epoch counts it (the settings' offset 0, broadcast day from 06:00, 24 hours).
function dayOf(settings as object, blockStartMs as double) as double
    return SchedFloorDiv(blockStartMs + settings.offsetMs - settings.startMs, settings.epochMs)
end function

sub Main()
    m.total = 0
    m.failed = 0
    settings = settingsOf()
    blockStart = 1760000000000#
    n = dayOf(settings, blockStart)
    pool = poolOf(12)
    store = storeOf(pool)

    ' The answer is the reference's pick over the whole pool, for the day the block starts in.
    answer = StandInPoolAnswer(store, requestOf(blockStart, 3# * hourMs(), []))
    oracle = StandInPick(settings, n, pool, blockStart, 3# * hourMs(), {})
    check("the answer is ok and echoes the request id", answer.ok and answer.requestId = 5)
    check("the answer is the reference's pick over the whole pool", sameList(idsOf(answer.items), idsOf(oracle)) and answer.items.count() = 3)
    check("an item is { id, runtimeMs } and nothing else", FormatJson(answer.items[0]) = FormatJson({ id: answer.items[0].id, runtimeMs: hourMs() }))
    check("the block of this test is in day 20370 of the channel's epoch", n = 20370#)
    ' Pinned from a run (the formula is StandInPick's, which standin.test.brs pins to the reference): this pool, seed and block make this order, day number included.
    check("the pick over this pool, seed and block is pinned", sameList(idsOf(answer.items), [sid(12), sid(9), sid(2)]))
    check("another block start gives another pick", not sameList(idsOf(StandInPoolAnswer(store, requestOf(blockStart + 1800000#, 3# * hourMs(), [])).items), idsOf(answer.items)))
    check("another day gives another pick", not sameList(idsOf(StandInPoolAnswer(store, requestOf(blockStart + 86400000#, 3# * hourMs(), [])).items), idsOf(answer.items)))

    ' The whole pool, not a part of it: asking for more than a block's worth walks every airable item, in the reference's order.
    everything = StandInPoolAnswer(store, requestOf(blockStart, 100# * hourMs(), []))
    check("a long block takes the whole pool, in the reference's order", everything.items.count() = 12 and sameList(idsOf(everything.items), idsOf(StandInPick(settings, n, pool, blockStart, 100# * hourMs(), {}))))

    ' Exclusions: never an excluded id, and the rest keep their order.
    banned = [answer.items[0].id, answer.items[1].id]
    rest = StandInPoolAnswer(store, requestOf(blockStart, 100# * hourMs(), banned))
    check("an excluded id is never picked", rest.items.count() = 10 and not sameList(idsOf(rest.items), idsOf(everything.items)))
    kept = []
    for each id in idsOf(everything.items)
        if id <> banned[0] and id <> banned[1]
            kept.push(id)
        end if
    end for
    check("the others keep the reference's order", sameList(idsOf(rest.items), kept))
    check("an id that is not text in the exclude list is ignored", StandInPoolAnswer(store, requestOf(blockStart, 3# * hourMs(), [7, invalid, {}])).items.count() = 3)

    ' The day pool (EpochPool): an item created after the day's cutoff, or deleted before it, is not in that day's pool, as in the reference's ChannelDay.dayPool.
    cutoff = EpochPoolCutoff(SchedEpochStart(settings, n), settings.graceHours)
    late = entryOf(13, hourMs())
    late.createdAtMs = cutoff + 1#
    gone = entryOf(14, hourMs())
    gone.deletedAtMs = cutoff - 1#
    short = entryOf(15, 59999#)
    dayStore = storeOf([pool[0], pool[1], late, gone, short])
    dayAnswer = StandInPoolAnswer(dayStore, requestOf(blockStart, 100# * hourMs(), []))
    got = idsOf(dayAnswer.items)
    check("the day pool leaves out a late, a deleted and an unairable item", got.count() = 2 and (got[0] = sid(1) or got[0] = sid(2)) and (got[1] = sid(1) or got[1] = sid(2)) and got[0] <> got[1])

    ' The channel's entries are used as they are held (a reference), never a copy made by the pick: a change to an entry is seen.
    pool[0].runtimeMs = 25# * hourMs()
    check("the pick reads the held entries (an entry made unairable drops out)", StandInPoolAnswer(store, requestOf(blockStart, 100# * hourMs(), [])).items.count() = 11)
    pool[0].runtimeMs = hourMs()

    ' A request that is not one, or a channel the store does not hold: no stand-in (ok false), never a made-up one.
    check("a channel the store does not hold has no stand-in", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:other", blockStartMs: blockStart, lengthMs: 3600000#, exclude: [] }).ok)
    check("no store has no stand-in", not StandInPoolAnswer(invalid, requestOf(blockStart, 3600000#, [])).ok)
    check("a request that is not an object has none", not StandInPoolAnswer(store, "x").ok and not StandInPoolAnswer(store, invalid).ok)
    check("a request with no channel id has none", not StandInPoolAnswer(store, { requestId: 2, blockStartMs: blockStart, lengthMs: 3600000#, exclude: [] }).ok)
    check("a block start that is a Float or text has none", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:test", blockStartMs: CSng(1760000000000#), lengthMs: 3600000#, exclude: [] }).ok)
    check("a block start that is not a number has none", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:test", blockStartMs: "1", lengthMs: 3600000#, exclude: [] }).ok)
    check("a length that is not a number has none", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:test", blockStartMs: blockStart, lengthMs: invalid, exclude: [] }).ok)
    check("an exclude list that is not a list has none", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:test", blockStartMs: blockStart, lengthMs: 3600000#, exclude: "a" }).ok)
    check("a refused answer carries no items and the id it could read", StandInPoolAnswer(store, { requestId: 2, channelId: "x" }).items.count() = 0 and StandInPoolAnswer(store, { requestId: 2, channelId: "x" }).requestId = 2)
    empty = StandInPoolAnswer(storeOf([]), requestOf(blockStart, 3600000#, []))
    check("an empty pool is ok with nothing to air", empty.ok and empty.items.count() = 0)

    ' The hash cache: filled by the first pick, reused by the next, kept for the same snapshot and dropped for a new one.
    cached = storeOf(poolOf(12))
    check("a new store has no hashes", cached.hashes.count() = 0)
    StandInPoolAnswer(cached, requestOf(blockStart, 3# * hourMs(), []))
    check("a pick hashes each airable item once", cached.hashes.count() = 12)
    StandInPoolAnswer(cached, requestOf(blockStart + 1800000#, 5# * hourMs(), [sid(3)]))
    check("another block over the same pool hashes nothing more", cached.hashes.count() = 12)
    ' Proof that a cached hash is the one used: plant a forged hash and the order follows it, as the same pool with that hash would.
    forged = storeOf(poolOf(12))
    plain = StandInPoolAnswer(forged, requestOf(blockStart, 100# * hourMs(), []))
    forged.hashes[sid(1)] = Fnv1a64(SchedIdBytes(sid(9999)))
    moved = StandInPoolAnswer(forged, requestOf(blockStart, 100# * hourMs(), []))
    check("a hash held in the cache is the one the pick uses", not sameList(idsOf(moved.items), idsOf(plain.items)))
    forged.hashes.delete(sid(1))
    check("without the forged hash the pick is as before", sameList(idsOf(StandInPoolAnswer(forged, requestOf(blockStart, 100# * hourMs(), [])).items), idsOf(plain.items)))
    ' The cache never changes what is picked.
    check("a warm cache and a cold one give the same pick", sameList(idsOf(StandInPoolAnswer(cached, requestOf(blockStart, 3# * hourMs(), [])).items), idsOf(answer.items)))

    sameKey = StandInPoolStoreOf(cached, "snapshot-1")
    check("the same snapshot keeps its hashes and none of its channels", sameKey.hashes.count() = 12 and sameKey.channels.count() = 0)
    newKey = StandInPoolStoreOf(cached, "snapshot-2")
    check("a new snapshot starts with no hashes", newKey.hashes.count() = 0 and newKey.channels.count() = 0 and newKey.key = "snapshot-2")
    check("no earlier store starts with none", StandInPoolStoreOf(invalid, "a").hashes.count() = 0 and StandInPoolStoreOf("x", "a").hashes.count() = 0)
    check("the key names the source, server and revision", StandInPoolKeyOf("snapshot", "ab", 3) = "snapshot|ab|3" and StandInPoolKeyOf("snapshot", "ab", 4) <> StandInPoolKeyOf("snapshot", "ab", 3) and StandInPoolKeyOf("synthetic", "ab", 3) <> StandInPoolKeyOf("snapshot", "ab", 3))

    ' Cost: the first pick over a pool hashes every id (about 32 ms an item headless, docs/stand-in-pool.md); a pick after that does not. The ratio, not a time, is
    ' what is asserted, so a loaded machine does not fail it (the hash is about two thirds of the cost, so a warm pick is about a third of a cold one).
    timed = storeOf(poolOf(60))
    clock = CreateObject("roTimespan")
    StandInPoolAnswer(timed, requestOf(blockStart, 100# * hourMs(), []))
    coldMs = clock.totalMilliseconds()
    clock.mark()
    StandInPoolAnswer(timed, requestOf(blockStart + 1800000#, 100# * hourMs(), []))
    warmMs = clock.totalMilliseconds()
    print "     stand-in pick, 60 items: cold " + coldMs.toStr() + " ms, warm " + warmMs.toStr() + " ms"
    check("a pick after the cache is warm costs well under the cold pick", warmMs * 10 < coldMs * 7)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
