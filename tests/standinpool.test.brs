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
    store = StandInPoolStoreNew()
    store.channels["starter:test"] = { settings: settingsOf(), entries: entries }
    return store
end function

function requestOf(blockStartMs as double, lengthMs as double, exclude as object) as object
    return rawOf(5, "starter:test", MsPartsOf(blockStartMs), MsPartsOf(lengthMs), exclude)
end function

' A request as the scene sends it (StandInRunRequest): the times as Integer parts.
function rawOf(id as integer, channelId as string, start as object, length as object, exclude as object) as object
    return { requestId: id, channelId: channelId, blockStartHi: start.hi, blockStartLo: start.lo, lengthHi: length.hi, lengthLo: length.lo, exclude: exclude }
end function

function idsOf(items as object) as object
    out = []
    for each item in items
        out.push(item.id)
    end for
    return out
end function

' A copy of a value as a task field makes it: arrays and associative arrays are rebuilt, every scalar keeps its type.
function copyOf(value as dynamic) as dynamic
    kind = type(value)
    if kind = "roArray"
        out = []
        for each item in value
            out.push(copyOf(item))
        end for
        return out
    end if
    if kind = "roAssociativeArray"
        out = {}
        for each key in value
            out[key] = copyOf(value[key])
        end for
        return out
    end if
    return value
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
    everything = StandInPoolAnswer(store, requestOf(blockStart, 24# * hourMs(), []))
    check("a long block takes the whole pool, in the reference's order", everything.items.count() = 12 and sameList(idsOf(everything.items), idsOf(StandInPick(settings, n, pool, blockStart, 24# * hourMs(), {}))))

    ' Exclusions: never an excluded id, and the rest keep their order.
    banned = [answer.items[0].id, answer.items[1].id]
    rest = StandInPoolAnswer(store, requestOf(blockStart, 24# * hourMs(), banned))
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
    dayAnswer = StandInPoolAnswer(dayStore, requestOf(blockStart, 24# * hourMs(), []))
    got = idsOf(dayAnswer.items)
    check("the day pool leaves out a late, a deleted and an unairable item", got.count() = 2 and (got[0] = sid(1) or got[0] = sid(2)) and (got[1] = sid(1) or got[1] = sid(2)) and got[0] <> got[1])

    ' The channel's entries are used as they are held (a reference), never a copy made by the pick: a change to an entry is seen.
    pool[0].runtimeMs = 25# * hourMs()
    check("the pick reads the held entries (an entry made unairable drops out)", StandInPoolAnswer(store, requestOf(blockStart, 24# * hourMs(), [])).items.count() = 11)
    pool[0].runtimeMs = hourMs()

    ' A request that is not one, or a channel the store does not hold: no stand-in (ok false), never a made-up one.
    check("a channel the store does not hold has no stand-in", not StandInPoolAnswer(store, rawOf(2, "starter:other", MsPartsOf(blockStart), MsPartsOf(3600000#), [])).ok)
    check("no store has no stand-in", not StandInPoolAnswer(invalid, requestOf(blockStart, 3600000#, [])).ok)
    check("a request that is not an object has none", not StandInPoolAnswer(store, "x").ok and not StandInPoolAnswer(store, invalid).ok)
    check("a request with no channel id has none", not StandInPoolAnswer(store, { requestId: 2, blockStartHi: MsPartsOf(blockStart).hi, blockStartLo: MsPartsOf(blockStart).lo, lengthHi: 3, lengthLo: 600000, exclude: [] }).ok)
    check("a time part that is a Float, text or nothing has none", not StandInPoolAnswer(store, rawOf(2, "starter:test", { hi: CSng(1760000), lo: 0 }, MsPartsOf(3600000#), [])).ok and not StandInPoolAnswer(store, rawOf(2, "starter:test", { hi: "1760000", lo: 0 }, MsPartsOf(3600000#), [])).ok and not StandInPoolAnswer(store, rawOf(2, "starter:test", MsPartsOf(blockStart), { hi: invalid, lo: 0 }, [])).ok)
    check("a time part of ms outside 0 to 999999 has none", not StandInPoolAnswer(store, rawOf(2, "starter:test", { hi: 1760000, lo: 1000000 }, MsPartsOf(3600000#), [])).ok and not StandInPoolAnswer(store, rawOf(2, "starter:test", { hi: 1760000, lo: -1 }, MsPartsOf(3600000#), [])).ok)
    check("the old Double fields are no request", not StandInPoolAnswer(store, { requestId: 2, channelId: "starter:test", blockStartMs: blockStart, lengthMs: 3600000#, exclude: [] }).ok)
    check("an exclude list that is not a list has none", not StandInPoolAnswer(store, rawOf(2, "starter:test", MsPartsOf(blockStart), MsPartsOf(3600000#), "a")).ok)
    check("a refused answer carries no items and the id it could read", StandInPoolAnswer(store, { requestId: 2, channelId: "x" }).items.count() = 0 and StandInPoolAnswer(store, { requestId: 2, channelId: "x" }).requestId = 2)
    ' The request's id is echoed on EVERY answer, a refusal included, so the asker can tell its answer from a stale one (0 only when the request has none).
    echo = rawOf(77, "starter:test", MsPartsOf(blockStart), MsPartsOf(3600000#), [])
    check("the id is echoed on a good answer", StandInPoolAnswer(store, echo).requestId = 77)
    check("the id is echoed when there is no store", StandInPoolAnswer(invalid, echo).requestId = 77 and not StandInPoolAnswer(invalid, echo).ok)
    other = rawOf(77, "starter:other", MsPartsOf(blockStart), MsPartsOf(3600000#), [])
    check("the id is echoed for a channel the store does not hold", StandInPoolAnswer(store, other).requestId = 77 and not StandInPoolAnswer(store, other).ok)
    bad = rawOf(77, "starter:test", { hi: "1", lo: 0 }, MsPartsOf(3600000#), [])
    check("the id is echoed on a malformed request", StandInPoolAnswer(store, bad).requestId = 77 and not StandInPoolAnswer(store, bad).ok)
    check("a request with no id is answered with id 0", StandInPoolAnswer(store, noId(blockStart)).requestId = 0)
    check("an id that is not an integer is not echoed", StandInPoolAnswer(store, { requestId: "7", channelId: "starter:test", blockStartHi: MsPartsOf(blockStart).hi, blockStartLo: MsPartsOf(blockStart).lo, lengthHi: 3, lengthLo: 600000, exclude: [] }).requestId = 0)

    ' Range: a time outside 0 to the cap, NaN or infinity would send the day arithmetic (SchedFloorDiv) into a loop that a task stop does not interrupt: refused.
    ' Infinity and NaN by overflow (no division by zero, which a device would stop on): 10^400 does not fit a Double.
    inf = 1#
    for tens = 1 to 400
        inf = inf * 10#
    end for
    ' Infinity and NaN cannot be an Integer part, so they are refused by type (they are never split: SchedFloorDiv would loop on them).
    for each edge in [["infinity", { hi: inf, lo: 0 }], ["minus infinity", { hi: -inf, lo: 0 }], ["NaN", { hi: inf - inf, lo: 0 }], ["past the cap", MsPartsOf(StandInPoolMaxBlockStartMs() + 1#)], ["a huge time", MsPartsOf(9007199254740992#)], ["negative", MsPartsOf(-1#)]]
        refusal = StandInPoolAnswer(store, rawOf(3, "starter:test", edge[1], MsPartsOf(3600000#), []))
        check("a block start " + edge[0] + " is refused, with its id echoed and no items", not refusal.ok and refusal.requestId = 3 and refusal.items.count() = 0)
    end for
    check("a block start of 0 is allowed", StandInPoolAnswer(store, rawOf(3, "starter:test", MsPartsOf(0#), MsPartsOf(3600000#), [])).ok)
    check("the cap itself is allowed", StandInPoolAnswer(store, rawOf(3, "starter:test", MsPartsOf(StandInPoolMaxBlockStartMs()), MsPartsOf(3600000#), [])).ok)
    for each edge in [["zero", MsPartsOf(0#)], ["negative", MsPartsOf(-1#)], ["infinity", { hi: inf, lo: 0 }], ["NaN", { hi: inf - inf, lo: 0 }], ["longer than the channel's day", MsPartsOf(86400001#)], ["a Float", { hi: 0, lo: CSng(3600000#) }]]
        refusal = StandInPoolAnswer(store, rawOf(3, "starter:test", MsPartsOf(blockStart), edge[1], []))
        check("a length " + edge[0] + " is refused, with its id echoed and no items", not refusal.ok and refusal.requestId = 3 and refusal.items.count() = 0)
    end for
    check("a length of 1 ms and of the whole day are allowed", StandInPoolAnswer(store, requestOf(blockStart, 1#, [])).ok and StandInPoolAnswer(store, requestOf(blockStart, 86400000#, [])).ok)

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
    plain = StandInPoolAnswer(forged, requestOf(blockStart, 24# * hourMs(), []))
    forged.hashes[sid(1)] = Fnv1a64(SchedIdBytes(sid(9999)))
    moved = StandInPoolAnswer(forged, requestOf(blockStart, 24# * hourMs(), []))
    check("a hash held in the cache is the one the pick uses", not sameList(idsOf(moved.items), idsOf(plain.items)))
    forged.hashes.delete(sid(1))
    check("without the forged hash the pick is as before", sameList(idsOf(StandInPoolAnswer(forged, requestOf(blockStart, 24# * hourMs(), [])).items), idsOf(plain.items)))
    ' The cache never changes what is picked.
    check("a warm cache and a cold one give the same pick", sameList(idsOf(StandInPoolAnswer(cached, requestOf(blockStart, 3# * hourMs(), [])).items), idsOf(answer.items)))

    ' What the task does with the held pools after a lineup run (StandInPoolHold).
    check("a fresh build of a real snapshot replaces the pools", StandInPoolHold({ source: "snapshot", cached: false, ok: true }) = "replace")
    check("a fresh build over the made-up library does too", StandInPoolHold({ source: "synthetic", cached: false, ok: true }) = "replace")
    check("a cached lineup keeps what the task holds", StandInPoolHold({ source: "snapshot", cached: true, ok: true }) = "keep")
    check("a refusal clears the pools", StandInPoolHold({ source: "snapshot", cached: false, ok: false }) = "clear")
    check("a cached refusal clears them too", StandInPoolHold({ source: "snapshot", cached: true, ok: false }) = "clear")
    check("the demo lineup holds no pools (its ids are made up), cached or not", StandInPoolHold({ source: "demo", cached: false, ok: true }) = "clear" and StandInPoolHold({ source: "demo", cached: true, ok: true }) = "clear")
    check("a source that is not one of the three clears them", StandInPoolHold({ source: "", cached: false, ok: true }) = "clear")

    ' The pools survive the task's runs: they are held packed, in fields, and a run's store is made from the fields alone (on a device the task's `m` does not outlive a run: stick, main 9c04bd3).
    ' A field copies what it holds and keeps every value's type, so each field is simulated by copyOf (a deep copy that keeps types); the JSON round trip would turn a whole Double into an Integer.
    ' Realistic times: created at about 1.7e12 ms, one entry deleted before the day (out of the pool), one deleted after it (still in).
    source = storeOf(poolOf(12))
    for each entry in source.channels["starter:test"].entries
        entry.createdAtMs = 1700000000000#
    end for
    source.channels["starter:test"].entries[4].deletedAtMs = 1750000000000#
    source.channels["starter:test"].entries[5].deletedAtMs = 1770000000000#
    packed = StandInPoolPack(source)
    pools = copyOf(packed.pools)
    table = copyOf(packed.table)
    check("the table holds each distinct entry once, in id order, as parallel arrays", table.ids.count() = 12 and table.runtimes.count() = 12 and table.deleted.count() = 12 and table.ids[0] = sid(1) and table.ids[11] = sid(12))
    check("a channel that airs the whole table holds just that, and no entries", pools.channels["starter:test"].all = true and pools.channels["starter:test"].bits = "" and pools.channels["starter:test"].entries = invalid and pools.channels["starter:test"].ids = invalid)
    runOne = StandInPoolStoreOfHeld(pools, table, {})
    firstAnswer = StandInPoolAnswer(runOne, requestOf(blockStart, 3# * hourMs(), []))
    check("a run made from the fields answers", firstAnswer.ok and firstAnswer.items.count() = 3)
    check("the packed pools answer as the store they were packed from, whole numbers kept", sameList(firstAnswer, StandInPoolAnswer(source, requestOf(blockStart, 3# * hourMs(), []))) and sameList(StandInPoolAnswer(runOne, requestOf(blockStart, 24# * hourMs(), [])), StandInPoolAnswer(source, requestOf(blockStart, 24# * hourMs(), []))))
    check("an entry deleted before the day stays out of the pick and one deleted after it stays in", StandInPoolAnswer(runOne, requestOf(blockStart, 24# * hourMs(), [])).items.count() = 11)
    hashesField = copyOf(runOne.hashes)
    check("the first run's hashes are written back as text, one for each hashed entry", hashesField.count() = 11 and type(hashesField[sid(1)]) = "String" and Len(hashesField[sid(1)]) = 16)
    runTwo = StandInPoolStoreOfHeld(copyOf(pools), copyOf(table), hashesField)
    secondAnswer = StandInPoolAnswer(runTwo, requestOf(blockStart, 3# * hourMs(), []))
    check("a second run, from the fields alone, gives the same answer", sameList(secondAnswer, firstAnswer))
    check("a second run hashes nothing the first did", runTwo.hashes.count() = 11)
    ' A hash held as text is the one used (the forged-hash proof of the memory store, over the packed one).
    forgedField = copyOf(hashesField)
    forgedField[sid(1)] = U64ToHex(Fnv1a64(SchedIdBytes(sid(9999))))
    check("a held hash is the one the pick uses", not sameList(idsOf(StandInPoolAnswer(StandInPoolStoreOfHeld(copyOf(pools), copyOf(table), forgedField), requestOf(blockStart, 24# * hourMs(), [])).items), idsOf(StandInPoolAnswer(runTwo, requestOf(blockStart, 24# * hourMs(), [])).items)))
    brokenField = copyOf(hashesField)
    brokenField[sid(1)] = "zz"
    check("a held hash that is not 16 hex digits is not used (the entry is hashed again)", sameList(StandInPoolAnswer(StandInPoolStoreOfHeld(copyOf(pools), copyOf(table), brokenField), requestOf(blockStart, 24# * hourMs(), [])), StandInPoolAnswer(runTwo, requestOf(blockStart, 24# * hourMs(), []))))
    ' A cached run with nothing in the fields keeps nothing and answers none.
    check("a cached lineup over empty fields keeps them (hold keep) and the fields make no store", StandInPoolHold({ source: "snapshot", cached: true, ok: true }) = "keep" and StandInPoolStoreOfHeld({}, {}, {}) = invalid and StandInPoolStoreOfHeld(invalid, invalid, invalid) = invalid and StandInPoolStoreOfHeld({ channels: {} }, {}, {}) = invalid)
    check("no store answers nothing (a cleared field cannot answer from a stale store)", not StandInPoolAnswer(StandInPoolStoreOfHeld({}, {}, {}), requestOf(blockStart, 3600000#, [])).ok)
    bent = copyOf(packed.table)
    bent.runtimes.pop()
    check("a table whose arrays differ in length answers nothing", not StandInPoolAnswer(StandInPoolStoreOfHeld(copyOf(pools), bent, {}), requestOf(blockStart, 3600000#, [])).ok)
    check("a bitmap that is not text answers nothing", not StandInPoolAnswer(StandInPoolStoreOfHeld({ channels: { "starter:test": { settings: settingsOf(), bits: 5 } } }, copyOf(table), {}), requestOf(blockStart, 3600000#, [])).ok)
    check("the request's checks still hold on a packed store", not StandInPoolAnswer(runTwo, rawOf(4, "starter:test", MsPartsOf(-1#), MsPartsOf(3600000#), [])).ok and StandInPoolAnswer(runTwo, requestOf(blockStart, 3600000#, [])).requestId = 5)

    ' Several channels over one library: each distinct entry once, each channel its own pool, and one channel's pick is not another's.
    many = StandInPoolStoreNew()
    for channelNumber = 1 to 5
        members = []
        for n = 1 to 40
            if n mod channelNumber = 0 or channelNumber = 1
                members.push(entryOf(n, hourMs()))
            end if
        end for
        many.channels["starter:c" + StrI(channelNumber).trim()] = { settings: settingsOf(), entries: members }
    end for
    manyPacked = StandInPoolPack(many)
    check("five channels over one library keep each distinct entry once", manyPacked.table.ids.count() = 40)
    manyStore = StandInPoolStoreOfHeld(copyOf(manyPacked.pools), copyOf(manyPacked.table), {})
    sameAsMemory = true
    for each channelId in many.channels
        asked = rawOf(8, channelId, MsPartsOf(blockStart), MsPartsOf(5# * hourMs()), [])
        if not sameList(StandInPoolAnswer(manyStore, asked), StandInPoolAnswer(many, asked))
            sameAsMemory = false
        end if
    end for
    check("every channel of a packed library answers as the store it was packed from", sameAsMemory)
    onlyFives = StandInPoolAnswer(manyStore, rawOf(8, "starter:c5", MsPartsOf(blockStart), MsPartsOf(24# * hourMs()), []))
    fivesOk = onlyFives.ok and onlyFives.items.count() = 8
    for each item in onlyFives.items
        if (Val(Right(item.id, 2), 16)) mod 5 <> 0
            fivesOk = false
        end if
    end for
    check("a channel's pick comes from its own members only", fivesOk)
    check("a channel that airs part of the table holds a bitmap and the one that airs it all holds `all`", manyPacked.pools.channels["starter:c5"].all = false and Len(manyPacked.pools.channels["starter:c5"].bits) > 0 and manyPacked.pools.channels["starter:c1"].all = true)
    ' Ids in any order: the table is in ascending id order whatever order the pools came in, and the pick is the same as over the store itself.
    shuffled = StandInPoolStoreNew()
    ordered = poolOf(30)
    mixedUp = []
    for n = 0 to 29
        mixedUp.push(ordered[(n * 7) mod 30])
    end for
    shuffled.channels["starter:test"] = { settings: settingsOf(), entries: mixedUp }
    shuffled.channels["starter:half"] = { settings: settingsOf(), entries: [mixedUp[3], mixedUp[1], mixedUp[20], mixedUp[9]] }
    shuffledPacked = StandInPoolPack(shuffled)
    ascending = true
    for n = 1 to shuffledPacked.table.ids.count() - 1
        if not (shuffledPacked.table.ids[n - 1] < shuffledPacked.table.ids[n])
            ascending = false
        end if
    end for
    check("the table is in ascending id order whatever order the pools came in", ascending and shuffledPacked.table.ids.count() = 30)
    shuffledStore = StandInPoolStoreOfHeld(copyOf(shuffledPacked.pools), copyOf(shuffledPacked.table), {})
    shuffledOk = true
    for each channelId in shuffled.channels
        asked = rawOf(8, channelId, MsPartsOf(blockStart), MsPartsOf(5# * hourMs()), [])
        if not sameList(StandInPoolAnswer(shuffledStore, asked), StandInPoolAnswer(shuffled, asked))
            shuffledOk = false
        end if
    end for
    check("pools packed from ids in any order answer as the store they were packed from", shuffledOk)
    ' The edges of the bitmap: a channel with no entry (beside others, and alone with no table), and a channel with one entry at index 0 (the lowest bit of the first byte).
    edges = StandInPoolStoreNew()
    edges.channels["starter:empty"] = { settings: settingsOf(), entries: [] }
    edges.channels["starter:one"] = { settings: settingsOf(), entries: [entryOf(1, hourMs())] }
    edges.channels["starter:most"] = { settings: settingsOf(), entries: poolOf(9) }
    ' A tenth id in the table makes "most" a partial channel whose bits span bytes 0 and 1 (index 8 is the lowest bit of byte 1).
    edges.channels["starter:tenth"] = { settings: settingsOf(), entries: [entryOf(10, hourMs())] }
    edgesPacked = StandInPoolPack(edges)
    edgesStore = StandInPoolStoreOfHeld(copyOf(edgesPacked.pools), copyOf(edgesPacked.table), {})
    askedEdge = function(channelId as string) as object
        return rawOf(8, channelId, MsPartsOf(1760000000000#), MsPartsOf(5# * 3600000#), [])
    end function
    check("an empty channel beside others holds a bitmap of nothing and picks nothing, ok", edgesPacked.pools.channels["starter:empty"].all = false and edgesPacked.table.ids.count() = 10 and StandInPoolAnswer(edgesStore, askedEdge("starter:empty")).ok and StandInPoolAnswer(edgesStore, askedEdge("starter:empty")).items.count() = 0)
    check("a one-entry channel at index 0 picks that entry alone", idsOf(StandInPoolAnswer(edgesStore, askedEdge("starter:one")).items)[0] = sid(1) and StandInPoolAnswer(edgesStore, askedEdge("starter:one")).items.count() = 1)
    check("a partial channel whose bits span two bytes picks from its nine entries (not the tenth)", StandInPoolAnswer(edgesStore, askedEdge("starter:most")).items.count() = 5)
    nineIds = idsOf(StandInPoolAnswer(edgesStore, rawOf(8, "starter:most", MsPartsOf(1760000000000#), MsPartsOf(24# * 3600000#), [])).items)
    nineSeen = {}
    for each nineId in nineIds
        nineSeen[nineId] = true
    end for
    check("the nine entries of that channel are the ones picked over a whole day, the tenth is not", nineIds.count() = 9 and not nineSeen.doesExist(sid(10)) and nineSeen.doesExist(sid(9)) and nineSeen.doesExist(sid(1)) and edgesPacked.pools.channels["starter:most"].all = false)
    alone = StandInPoolStoreNew()
    alone.channels["starter:empty"] = { settings: settingsOf(), entries: [] }
    alonePacked = StandInPoolPack(alone)
    aloneStore = StandInPoolStoreOfHeld(copyOf(alonePacked.pools), copyOf(alonePacked.table), {})
    check("an empty channel with no table at all answers ok with nothing", alonePacked.table.ids.count() = 0 and StandInPoolAnswer(aloneStore, askedEdge("starter:empty")).ok and StandInPoolAnswer(aloneStore, askedEdge("starter:empty")).items.count() = 0)
    ' The order is the canonical one for lower-case hex ids written by hand (digits before a to f), whatever StrI(n, 16) gives: pinned with literals, not generated ids.
    literalIds = ["000000000000000000000000000001c0", "00000000000000000000000000000a1f", "000000000000000000000000000000ff", "0000000000000000000000000000009f", "00000000000000000000000000000b02"]
    literalPool = []
    for each literalId in literalIds
        literalPool.push({ id: literalId, runtimeMs: hourMs(), isEpisode: false, createdAtMs: 1000#, deletedAtMs: invalid })
    end for
    literalStore = StandInPoolStoreNew()
    literalStore.channels["starter:test"] = { settings: settingsOf(), entries: literalPool }
    check("hand-written lower-case ids come out in canonical order", FormatJson(StandInPoolPack(literalStore).table.ids) = FormatJson(["0000000000000000000000000000009f", "000000000000000000000000000000ff", "000000000000000000000000000001c0", "00000000000000000000000000000a1f", "00000000000000000000000000000b02"]))
    ' The table keeps no seriesId: the pick passes no repeat-gap map to the trim window, so an entry's series makes no difference (StandInPool.bs).
    withSeries = StandInPoolStoreNew()
    seriesEntries = poolOf(12)
    for each entry in seriesEntries
        entry.seriesId = sid(500)
    end for
    withSeries.channels["starter:test"] = { settings: settingsOf(), entries: seriesEntries }
    seriesPacked = StandInPoolPack(withSeries)
    check("an entry's series id makes no difference to the pick, so the table need not keep it", sameList(StandInPoolAnswer(StandInPoolStoreOfHeld(copyOf(seriesPacked.pools), copyOf(seriesPacked.table), {}), requestOf(blockStart, 24# * hourMs(), [])), StandInPoolAnswer(withSeries, requestOf(blockStart, 24# * hourMs(), []))))
    ' Size, logged only: the field's scalars for a library, against what a copy of every channel's pool would hold.
    bigStore = StandInPoolStoreNew()
    bigPool = poolOf(200)
    for channelNumber = 1 to 24
        part = []
        for each entry in bigPool
            if (Val(Right(entry.id, 3), 16)) mod channelNumber = 0
                part.push(entry)
            end if
        end for
        bigStore.channels["starter:b" + StrI(channelNumber).trim()] = { settings: settingsOf(), entries: part }
    end for
    bigPacked = StandInPoolPack(bigStore)
    bitsChars = 0
    for each channelId in bigPacked.pools.channels
        bitsChars = bitsChars + Len(bigPacked.pools.channels[channelId].bits)
    end for
    print "STANDIN-SIZE 24 channels x 200 items: table scalars " + StrI(bigPacked.table.ids.count() * 5).trim() + ", bitmap characters " + StrI(bitsChars).trim() + ", scalars a per-channel copy would hold " + StrI(24 * 200 * 5).trim()
    check("24 channels over one library hold each entry once", bigPacked.table.ids.count() = 200 and bitsChars <= 23 * 36)

    ' Cost, logged only (a wall-clock assertion would flake on a loaded machine; the count of hashes worked out is asserted above instead): the first pick over a pool hashes
    ' every id (about 32 ms an item headless, docs/stand-in-pool.md); a pick after that does not.
    timed = storeOf(poolOf(60))
    clock = CreateObject("roTimespan")
    StandInPoolAnswer(timed, requestOf(blockStart, 24# * hourMs(), []))
    coldMs = clock.totalMilliseconds()
    check("the first pick over 60 items worked out 60 hashes", timed.hashes.count() = 60)
    clock.mark()
    StandInPoolAnswer(timed, requestOf(blockStart + 1800000#, 24# * hourMs(), []))
    warmMs = clock.totalMilliseconds()
    check("the second pick over them worked out none", timed.hashes.count() = 60)
    print "     stand-in pick, 60 items: cold " + coldMs.toStr() + " ms, warm " + warmMs.toStr() + " ms"

    ' What a run does with the request field (StandInPoolRunStep): answer a waiting request, and with `only: true` (a real true) end there.
    check("no request is nothing to answer", not StandInPoolRunStep(invalid).answer and not StandInPoolRunStep({}).answer and not StandInPoolRunStep("x").answer)
    check("an empty request never makes a request-only run", not StandInPoolRunStep({}).only and not StandInPoolRunStep(invalid).only)
    partsChecks()
    packedTableChecks()
    crossingChecks(storeOf(poolOf(12)))
    check("a request without only is answered and the lineup is built after", StandInPoolRunStep({ requestId: 1 }).answer and not StandInPoolRunStep({ requestId: 1 }).only)
    check("a request with only true is answered and ends the run", StandInPoolRunStep({ requestId: 1, only: true }).answer and StandInPoolRunStep({ requestId: 1, only: true }).only)
    check("only is a real true: false, 1 and text do not end the run", not StandInPoolRunStep({ requestId: 1, only: false }).only and not StandInPoolRunStep({ requestId: 1, only: 1 }).only and not StandInPoolRunStep({ requestId: 1, only: "true" }).only)
    check("the only flag is no part of the pick: the answer is the same with it", FormatJson(StandInPoolAnswer(store, requestWithOnly(blockStart))) = FormatJson(StandInPoolAnswer(store, requestOf(blockStart, 3600000#, []))))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

function noId(blockStart as double) as object
    request = requestOf(blockStart, 3600000#, [])
    request.delete("requestId")
    return request
end function

' What a field crossing does on a device: a Double arrives as a single-precision Float (an Integer, text and the rest arrive as they were). Applied to every value of a request or an answer.
function crossed(value as dynamic) as dynamic
    kind = type(value)
    if kind = "Double" or kind = "roDouble"
        return CSng(value)
    end if
    if kind = "roAssociativeArray"
        out = {}
        for each key in value
            out[key] = crossed(value[key])
        end for
        return out
    end if
    if kind = "roArray"
        out = []
        for each item in value
            out.push(crossed(item))
        end for
        return out
    end if
    return value
end function

' MsPartsOf and MsPartsJoin: the round trip, and every refusal (a bad time is a refusal, never a hang or an overflow).
sub partsChecks()
    for each ms in [0#, 1#, 999999#, 1000000#, 1999999#, 1760003723457#, 4000000000000#]
        parts = MsPartsOf(ms)
        check("parts round trip " + ms.toStr(), MsPartsJoin(parts.hi, parts.lo) = ms and type(parts.hi) = "Integer" and type(parts.lo) = "Integer" and parts.lo >= 0 and parts.lo <= 999999)
    end for
    inf = 1#
    for tens = 1 to 400
        inf = inf * 10#
    end for
    for each bad in [["past the cap", 4000000000001#], ["negative", -1#], ["a huge time", 9007199254740992#], ["infinity", inf], ["minus infinity", -inf], ["NaN", inf - inf]]
        parts = MsPartsOf(bad[1])
        check("MsPartsOf of " + bad[0] + " returns at once, a pair the join refuses", MsPartsJoin(parts.hi, parts.lo) = invalid)
    end for
    for each bad in [["a Float hi", CSng(5), 0], ["a Float lo", 5, CSng(7)], ["a LongInteger hi", 5&, 0], ["a LongInteger lo", 5, 7&], ["a Boolean hi", true, 0], ["a Boolean lo", 5, true], ["a Double hi", 5#, 0], ["a Double lo", 5, 7#], ["text hi", "5", 0], ["no hi", invalid, 0], ["lo 1000000", 5, 1000000], ["lo -1", 5, -1], ["hi -1", -1, 0]]
        check("the join refuses " + bad[0], MsPartsJoin(bad[1], bad[2]) = invalid)
    end for
    check("the join takes Integers", MsPartsJoin(5, 7) = 5000007#)
end sub

' A Double rounded to what a single-precision Float holds (24 bits), as a Double. The headless interpreter's CSng clamps past 32 bits (CSng(1760003723457#) reads 2147484000), so it cannot show the
' size of the loss; this does, by rounding to a multiple of 2^(e-23) where 2^e <= x < 2^(e+1).
function floatRound(x as double) as double
    if x <= 0# or x < 16777216#
        return x
    end if
    unit = 1#
    while unit * 16777216# <= x
        unit = unit * 2#
    end while
    shift = 4503599627370496#
    return ((x / unit + shift) - shift) * unit
end function

' What a field would do to the packed table if it cut a Double to a Float (the model of crossed(), applied to the table the task keeps in its own field). UNVERIFIED on a stick: this shows what
' would differ, it is no proof that it does. Created and deleted times are epoch ms (about 1.7e12); a Float holds them to about 2 minutes (131072 ms).
sub packedTableChecks()
    source = StandInPoolStoreNew()
    entries = poolOf(12)
    entries[2].createdAtMs = 1760003723457#
    entries[3].deletedAtMs = 1760003723457#
    source.channels["starter:test"] = { settings: settingsOf(), entries: entries }
    table = StandInPoolPack(source).table
    cut = crossed(table)
    check("model: a created time held as a Double reads back as a Float", type(table.created[2]) = "Double" and type(cut.created[2]) = "Float")
    check("model: a runtime of an hour is exact as a Float", cut.runtimes[0] = table.runtimes[0] and floatRound(3600000#) = 3600000#)
    check("model: an epoch ms time rounded to 24 bits is minutes-scale off, not the time", floatRound(1760003723457#) <> 1760003723457# and abs(floatRound(1760003723457#) - 1760003723457#) <= 65536#)
    print "     epoch ms through a Float: " + Str(floatRound(1760003723457#) - 1760003723457#) + " ms off"
    ' Would the pick change? The same store with created and deleted rounded to 24 bits, for a day whose edge is near an entry's time.
    rounded = StandInPoolPack(source).table
    for index = 0 to rounded.ids.count() - 1
        if rounded.created[index] <> invalid
            rounded.created[index] = floatRound(rounded.created[index])
        end if
        if rounded.deleted[index] <> invalid
            rounded.deleted[index] = floatRound(rounded.deleted[index])
        end if
    end for
    pools = StandInPoolPack(source).pools
    exact = StandInPoolAnswer(StandInPoolStoreOfHeld(pools, StandInPoolPack(source).table, {}), requestOf(1760003723457#, 3# * hourMs(), []))
    lossy = StandInPoolAnswer(StandInPoolStoreOfHeld(pools, rounded, {}), requestOf(1760003723457#, 3# * hourMs(), []))
    print "     pick with the table's times rounded to Floats is the same as exact: " + sameList(idsOf(exact.items), idsOf(lossy.items)).toStr()
end sub

sub crossingChecks(store as object)
    ' A block start that is not a whole minute, as an epoch time in ms (a Float of it is minutes off).
    start = 1760003723457#
    ' The block is 2.5 hours; the viewer tunes in 10 min 7.123 s into it. The stand-in's pick is the same through the crossing as straight.
    finish = start + 9000000#
    cover = StandInRunNew("starter:test", start, finish, "dead", start, 1)
    asked = StandInRunRequest(cover)
    check("the request has no Double in it (a Double does not cross exactly)", type(asked.blockStartHi) = "Integer" and type(asked.blockStartLo) = "Integer" and type(asked.lengthHi) = "Integer" and type(asked.lengthLo) = "Integer" and type(asked.requestId) = "Integer")
    check("a Float is not the time (the premise: it holds an epoch ms to about 2 minutes)", floatRound(start) <> start)
    arrived = crossed(asked)
    check("the parts arrive as they were sent", arrived.blockStartHi = asked.blockStartHi and arrived.blockStartLo = asked.blockStartLo and arrived.lengthHi = asked.lengthHi and arrived.lengthLo = asked.lengthLo)
    check("the parts make the exact block start and length", MsPartsJoin(arrived.blockStartHi, arrived.blockStartLo) = start and MsPartsJoin(arrived.lengthHi, arrived.lengthLo) = 9000000#)
    straight = StandInPoolAnswer(store, asked)
    answer = StandInPoolAnswer(store, arrived)
    check("a request that crossed is picked for, as one that did not", answer.ok and answer.items.count() > 0 and answer.requestId = 1 and sameList(idsOf(answer.items), idsOf(straight.items)))
    ' The old shape, for the record: Doubles in the request arrive as Floats and the pick refused them (the stick's standin:answer none).
    old = crossed({ requestId: 1, channelId: "starter:test", blockStartMs: start, lengthMs: 9000000#, exclude: [] })
    check("Doubles that crossed are refused, not guessed at", not StandInPoolAnswer(store, old).ok)
    ' The answer crosses too: its runtimes arrive as Floats (exact for a whole ms below 2^24, about 4.6 hours), and the viewer joins the exact offset.
    at = start + 607123#
    played = StandInRunOnAnswer(cover, crossed(answer), at)
    check("the viewer joins a piece after the answer crossed", played.kind = "play" and cover.pieces.count() > 0)
    check("the join offset is exact to the ms (not the Float's)", played.positionMs = at - cover.pieces[0].startMs and cover.pieces[0].startMs = start and played.positionMs = 607123#)
end sub

function requestWithOnly(blockStart as double) as object
    request = requestOf(blockStart, 3600000#, [])
    request.only = true
    return request
end function
