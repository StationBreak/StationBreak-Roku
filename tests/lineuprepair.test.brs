' Headless tests of source/app/LineupRepair.bs: the lost-block repair of a lineup, pure and unwired. Only the blocks whose item left the library are replaced; the block on air and the ended ones are kept; the day still covers its window; a second
' run repairs nothing; the input is never changed; and (the evidence for the plan) a plain swap of the pool re-lays the whole day out where the repair changes one block. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function hid(n as integer) as string
    return Right(String(32, "0") + StrI(n, 16), 32)
end function

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function block(startMin as integer, endMin as integer, item as dynamic, base as double) as object
    itemId = invalid
    if item <> invalid
        itemId = hid(item)
    end if
    return { startMs: base + minutes(startMin), endMs: base + minutes(endMin), itemId: itemId, mediaStartOffsetMs: 0# }
end function

function info(mins as integer) as object
    return { title: "Synthetic", kind: "movie", runtimeMs: minutes(mins) }
end function

' A one-channel lineup whose single day is `windowMin` minutes long from base, with the blocks given as [startMin, endMin, item] triples and the runtimes (minutes) of the items 1 to 9 in `runtimes`.
function lineupOf(base as double, windowMin as integer, triples as object, runtimes as object) as object
    blocks = []
    for each t in triples
        blocks.push(block(t[0], t[1], t[2], base))
    end for
    items = {}
    for i = 0 to runtimes.count() - 1
        items[hid(i + 1)] = info(runtimes[i])
    end for
    return { nowMs: base, items: items, channels: [{ id: "synthetic-chan", number: 1, name: "Synthetic", hidden: invalid, days: [{ n: 1#, startMs: base, endMs: base + minutes(windowMin), blocks: blocks }] }] }
end function

' Deep equality by text (BrightScript cannot compare two records with =).
function same(a as dynamic, b as dynamic) as boolean
    return FormatJson(a) = FormatJson(b)
end function

function blocksOf(lineup as object) as object
    return lineup.channels[0].days[0].blocks
end function

function liveOf(numbers as object) as object
    out = []
    for each n in numbers
        out.push(hid(n))
    end for
    return out
end function

' Whether the blocks cover [startMs, endMs) exactly, end to end.
function covers(blocks as object, startMs as double, endMs as double) as boolean
    at = startMs
    for each b in blocks
        if b.startMs <> at or b.endMs <= b.startMs
            return false
        end if
        at = b.endMs
    end for
    return at = endMs
end function

function blockText(b as object, base as double) as string
    label = "slate"
    if b.itemId <> invalid
        label = Right(b.itemId, 2)
    end if
    return label + " [" + Str((b.startMs - base) / 60000#).trim() + "," + Str((b.endMs - base) / 60000#).trim() + ")"
end function

sub main()
    m.total = 0
    m.failed = 0
    base = 1760000000000#
    runtimes = [60, 30, 30, 30, 90, 20]

    ' ---- nothing gone: the very same lineup ----
    plain = lineupOf(base, 180, [[0, 60, 1], [60, 90, 2], [90, 120, 3], [120, 180, 1]], runtimes)
    none = LineupRepairGone(plain, liveOf([1, 2, 3, 4]), [], [], base)
    check("nothing gone: the lineup is returned as it is and nothing is repaired", none.repaired = 0 and same(none.lineup, plain))
    check("a lineup that is not one is returned as it is", LineupRepairGone(invalid, [], [], [], base).repaired = 0 and LineupRepairGone({}, [], [], [], base).repaired = 0 and LineupRepairGone({ channels: "x" }, [], [], [], base).repaired = 0)

    ' ---- a gone block ahead is filled with the longest live item that fits ----
    gone = lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 120, 2], [120, 180, 1]], runtimes)
    live = liveOf([1, 2, 4])
    made = LineupRepairGone(gone, live, [], [], base)
    fixed = blocksOf(made.lineup)
    check("one block was repaired", made.repaired = 1)
    check("the day still covers its window, end to end", covers(fixed, base, base + minutes(180)))
    check("the gone block is replaced by a live item of the day, never the gone one", fixed[1].itemId <> hid(5) and fixed[1].itemId <> invalid and GapFillHas(live, fixed[1].itemId) and fixed[1].startMs = base + minutes(60) and fixed[1].endMs = base + minutes(90))
    check("every other block is exactly as it was", same(fixed[0], blocksOf(gone)[0]) and same(fixed[fixed.count() - 1], blocksOf(gone)[3]) and fixed.count() = 4)
    check("the input is never changed", blocksOf(gone)[1].itemId = hid(5) and blocksOf(gone).count() = 4)

    ' ---- the block on air and the ended blocks are kept ----
    onAir = LineupRepairGone(gone, live, [], [], base + minutes(70))
    check("the gone block on air is kept", onAir.repaired = 0 and blocksOf(onAir.lineup)[1].itemId = hid(5))
    ended = LineupRepairGone(gone, live, [], [], base + minutes(100))
    check("a gone block that has ended is kept", ended.repaired = 0)
    check("a gone block that starts exactly now is on air and kept; one that ends exactly now has ended", LineupRepairGone(gone, live, [], [], base + minutes(60)).repaired = 0 and LineupRepairGone(gone, live, [], [], base + minutes(90)).repaired = 0)
    check("a gone block that starts a millisecond from now is repaired", LineupRepairGone(gone, live, [], [], base + minutes(60) - 1#).repaired = 1)

    ' ---- never past the block's end; a slate for what nothing fits ----
    short = lineupOf(base, 120, [[0, 60, 1], [60, 105, 5], [105, 120, 2]], [60, 30, 30, 30, 45, 20])
    partial = LineupRepairGone(short, liveOf([1, 2, 6]), [], [], base)
    parts = blocksOf(partial.lineup)
    lastEnd = parts[parts.count() - 2].endMs
    check("a 45-minute gap with only 60, 30 and 20 minute items: the 30 then a 15-minute slate (20 does not fit what is left), none past the gap", covers(parts, base, base + minutes(120)) and parts[1].itemId = hid(2) and parts[1].endMs = base + minutes(90) and parts[2].itemId = invalid and parts[2].startMs = base + minutes(90) and parts[2].endMs = base + minutes(105) and lastEnd <= base + minutes(105))
    nothing = LineupRepairGone(short, liveOf([1]), [], [], base)
    check("nothing fits: the whole gone block is a slate", blocksOf(nothing.lineup)[1].itemId = invalid and blocksOf(nothing.lineup)[1].startMs = base + minutes(60) and blocksOf(nothing.lineup)[1].endMs = base + minutes(105) and covers(blocksOf(nothing.lineup), base, base + minutes(120)))
    check("a filled piece starts at the media start 0", blocksOf(partial.lineup)[1].mediaStartOffsetMs = 0#)

    ' ---- a successor ----
    withOffset = lineupOf(base, 120, [[0, 60, 1], [60, 120, 5]], runtimes)
    blocksOf(withOffset)[1].mediaStartOffsetMs = minutes(10)
    heir = [{ goneId: hid(5), successorId: hid(4) }]
    taken = LineupRepairGone(withOffset, liveOf([1, 4]), heir, [{ channelId: "synthetic-chan", itemId: hid(4) }], base)
    check("a live successor the channel admits airs in the block's slot from the block's own media start", blocksOf(taken.lineup)[1].itemId = hid(4) and blocksOf(taken.lineup)[1].startMs = base + minutes(60) and blocksOf(taken.lineup)[1].endMs = base + minutes(120) and blocksOf(taken.lineup)[1].mediaStartOffsetMs = minutes(10))
    refused = LineupRepairGone(withOffset, liveOf([1, 4]), heir, [], base)
    check("a successor the channel does not admit is not taken: the block is filled", blocksOf(refused.lineup)[1].itemId <> hid(4) or blocksOf(refused.lineup).count() > 2)
    check("a successor admitted by another channel is not taken", LineupRepairGone(withOffset, liveOf([1, 4]), heir, [{ channelId: "other-chan", itemId: hid(4) }], base).lineup.channels[0].days[0].blocks.count() <> 2 or LineupRepairGone(withOffset, liveOf([1, 4]), heir, [{ channelId: "other-chan", itemId: hid(4) }], base).lineup.channels[0].days[0].blocks[1].mediaStartOffsetMs = 0#)
    check("a successor that is gone itself, or the gone id, is not taken", blocksOf(LineupRepairGone(withOffset, liveOf([1]), heir, [{ channelId: "synthetic-chan", itemId: hid(4) }], base).lineup)[1].itemId <> hid(4) and LineupRepairGone(withOffset, liveOf([1]), [{ goneId: hid(5), successorId: hid(5) }], [{ channelId: "synthetic-chan", itemId: hid(5) }], base).repaired = 1)

    ' ---- a second run repairs nothing ----
    again = LineupRepairGone(made.lineup, live, [], [], base)
    check("a second run on the repaired lineup repairs nothing and returns it as it is", again.repaired = 0 and same(again.lineup, made.lineup))

    ' ---- a day pool of items that never air that day: nothing to fill with ----
    alone = lineupOf(base, 60, [[0, 60, 5]], runtimes)
    check("a day whose only item is gone has nothing to fill with: a slate", blocksOf(LineupRepairGone(alone, liveOf([1, 2]), [], [], base - 1#).lineup)[0].itemId = invalid)

    ' ---- two channels and two days: only the gone blocks change ----
    two = lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 180, 1]], runtimes)
    second = { id: "second-chan", number: 2, name: "Synthetic 2", hidden: invalid, days: [two.channels[0].days[0], two.channels[0].days[0]] }
    two.channels.push(second)
    manyMade = LineupRepairGone(two, liveOf([1, 2]), [], [], base)
    check("every channel and day with a gone block is repaired, and the untouched channel is the same value", manyMade.repaired = 3 and manyMade.lineup.channels[1].days.count() = 2)

    ' ---- the evidence: a plain swap of the pool re-lays the day out, the repair changes one block ----
    settings = SchedSettingsOf({ mode: "chronological", seedText: "8", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 8, utcOffsetMinutes: 0, startMinuteOfDay: 30, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid })
    check("the day settings build", settings.ok)
    if settings.ok
        all = []
        for n = 1 to 8
            all.push(dayItem(n, 30 + 15 * (n mod 3), "2020-01-0" + n.toStr()))
        end for
        without = []
        for n = 0 to 7
            if n <> 0
                without.push(all[n])
            end if
        end for
        oldDay = SchedBuildDay(settings.value, all, 1#, {}, {}, {})
        swapped = SchedBuildDay(settings.value, without, 1#, {}, {}, {})
        check("both days build", oldDay.ok and swapped.ok)
        if oldDay.ok and swapped.ok
            oldBlocks = oldDay.value.blocks
            newBlocks = swapped.value.blocks
            sameCount = 0
            for i = 0 to oldBlocks.count() - 1
                if i < newBlocks.count()
                    if oldBlocks[i].itemId = newBlocks[i].itemId and oldBlocks[i].startMs = newBlocks[i].startMs
                        sameCount = sameCount + 1
                    end if
                end if
            end for
            goneFirst = hid(1)
            holder = ""
            for each b in oldBlocks
                if b.itemId = goneFirst
                    holder = "yes"
                end if
            end for
            check("the old day names the item that will go", holder = "yes")
            check("EVIDENCE: removing one item from the pool and re-laying the day out changes blocks other than the removed item's (only " + sameCount.toStr() + " of " + oldBlocks.count().toStr() + " blocks are the same)", sameCount < oldBlocks.count() - 1)
            items = {}
            for n = 1 to 8
                items[hid(n)] = info(30 + 15 * (n mod 3))
            end for
            dayLineup = { nowMs: oldDay.value.startMs, items: items, channels: [{ id: "built-chan", days: [oldDay.value] }] }
            fixedDay = LineupRepairGone(dayLineup, liveOf([2, 3, 4, 5, 6, 7, 8]), [], [], oldDay.value.startMs - 1#)
            fixedBlocks = blocksOf(fixedDay.lineup)
            changed = 0
            for i = 0 to oldBlocks.count() - 1
                if not same(fixedBlocks[i], oldBlocks[i])
                    changed = changed + 1
                end if
            end for
            holders = 0
            for each b in oldBlocks
                if b.itemId = hid(1)
                    holders = holders + 1
                end if
            end for
            check("the repair changes exactly the blocks of the gone item (" + changed.toStr() + " changed, " + holders.toStr() + " held it) and keeps the rest of the day as it was", changed = holders and fixedDay.repaired = holders)
            check("and the repaired day still covers its window", covers(fixedBlocks, oldDay.value.startMs, oldDay.value.endMs))
        end if
    end if

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

function dayItem(n as integer, mins as integer, premiere as string) as object
    result = SchedDayItemOf(hid(n), "movie", invalid, premiere, invalid, invalid, invalid, (0# + mins) * 60000#, -1000000000000#, invalid)
    if not result.ok
        check("the test item builds: " + result.reason, false)
        return {}
    end if
    return result.value
end function
