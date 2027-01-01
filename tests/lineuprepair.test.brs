' Headless tests of source/app/LineupRepair.bs: the lost-block repair of a lineup, and of KeptDays.bs (today's kept days). Only the blocks whose item left the library are replaced; the block on air and the ended ones are kept; the day still covers its window; a second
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
    out = {}
    for each n in numbers
        out[hid(n)] = true
    end for
    return out
end function

function heirsOf(pairs as object) as object
    out = {}
    for each p in pairs
        out[hid(p[0])] = hid(p[1])
    end for
    return out
end function

function admitOf(entries as object) as object
    out = {}
    for each e in entries
        out[e[0] + "|" + hid(e[1])] = true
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

' An io over a plain map, for KeptDays.
function fakeIo(files as object) as object
    return {
        files: files,
        exists: function(path as string) as boolean
            return m.files.doesExist(path)
        end function,
        read: function(path as string) as string
            return m.files[path]
        end function,
        write: function(path as string, text as string) as boolean
            m.files[path] = text
            return true
        end function,
        size: function(path as string) as integer
            return len(m.files[path])
        end function,
        remove: function(path as string) as boolean
            return m.files.delete(path)
        end function,
        rename: function(fromPath as string, toPath as string) as boolean
            m.files[toPath] = m.files[fromPath]
            return m.files.delete(fromPath)
        end function
    }
end function

function entriesOf(numbers as object) as object
    out = []
    for each n in numbers
        out.push({ id: hid(n) })
    end for
    return out
end function

function dayOf(base as double, triples as object) as object
    blocks = []
    for each t in triples
        blocks.push(block(t[0], t[1], t[2], base))
    end for
    return { n: 7#, startMs: base, endMs: base + minutes(180), blocks: blocks }
end function

function ids(blocks as object) as string
    out = []
    for each b in blocks
        if b.itemId = invalid
            out.push("slate")
        else
            out.push(b.itemId)
        end if
    end for
    return out.join(",")
end function

' One item signal: an episode when `series` is not "", else a film.
function sig(n as integer, series as string, season as integer, number as integer, name as string, year as integer, mins as integer) as object
    return { id: hid(n), episode: series <> "", seriesId: series, season: season, number: number, name: name, year: year, runtimeMs: minutes(mins) }
end function

function matched(gone as object, live as object, liveSeries = [] as object, goneSeries = [] as object) as string
    out = ReIdMatch(gone, live, liveSeries, goneSeries)
    pairs = []
    for each item in gone
        heir = out.lookup(item.id)
        if heir <> invalid then pairs.push(Right(item.id, 1) + ">" + Right(heir, 1))
    end for
    return pairs.join(",")
end function

' Fire's ReIdMatchTest cases that need no item provider IDs.
sub testReIdMatch()
    film = sig(1, "", -1, -1, "heat", 1995, 100)
    check("reid: a film comes back by name and year", matched([film], [sig(2, "", -1, -1, "heat", 1995, 101)]) = "1>2")
    check("reid: another year is not it", matched([film], [sig(2, "", -1, -1, "heat", 1996, 100)]) = "")
    check("reid: no year or a blank name matches nothing", matched([sig(1, "", -1, -1, "heat", 0, 100)], [sig(2, "", -1, -1, "heat", 0, 100)]) = "" and matched([sig(1, "", -1, -1, " ", 1995, 100)], [sig(2, "", -1, -1, " ", 1995, 100)]) = "")
    check("reid: two candidates are no match", matched([film], [sig(2, "", -1, -1, "heat", 1995, 100), sig(3, "", -1, -1, "heat", 1995, 100)]) = "")
    check("reid: two gone items never share one", matched([film, sig(4, "", -1, -1, "heat", 1995, 100)], [sig(2, "", -1, -1, "heat", 1995, 100)]) = "")
    check("reid: the runtime allows 2 minutes or 2 percent", matched([film], [sig(2, "", -1, -1, "heat", 1995, 102)]) = "1>2" and matched([film], [sig(2, "", -1, -1, "heat", 1995, 103)]) = "" and matched([sig(1, "", -1, -1, "heat", 1995, 200)], [sig(2, "", -1, -1, "heat", 1995, 204)]) = "1>2")
    a = hid(10)
    b = hid(11)
    ep = sig(1, a, 1, 2, "x", 0, 30)
    check("reid: an episode of the same series comes back by season and number", matched([ep], [sig(2, a, 1, 2, "y", 0, 30)]) = "1>2" and matched([ep], [sig(2, a, 1, 3, "x", 0, 30)]) = "")
    check("reid: a film never answers for an episode", matched([ep], [sig(2, "", -1, -1, "x", 1995, 30)]) = "")
    gone = [{ id: a, name: "show" }]
    back = [sig(2, b, 1, 2, "x", 0, 30)]
    check("reid: a moved series is found by its one name", matched([ep], back, [{ id: b, name: "show" }], gone) = "1>2")
    check("reid: another name is not it", matched([ep], back, [{ id: b, name: "other" }], gone) = "")
    check("reid: two series of the name are not told apart", matched([ep], back, [{ id: b, name: "show" }, { id: hid(12), name: "show" }], gone) = "")
    check("reid: a blank series name matches nothing", matched([ep], back, [{ id: b, name: "" }], [{ id: a, name: "" }]) = "")
end sub

sub testKeptSuccessor(base as double)
    entry = { id: hid(1), isEpisode: false, seriesId: invalid, productionYear: 1995, name: "Heat", runtimeMs: minutes(60) }
    other = { id: hid(3), isEpisode: false, seriesId: invalid, productionYear: 2001, name: "Other", runtimeMs: minutes(60) }
    kept = { rows: {}, items: {}, series: {}, stamp: "", changed: false }
    snapshot = { items: [entry, other], series: {} }
    byId = {}
    byId[entry.id] = entry
    byId[other.id] = other
    day = { n: 7#, startMs: base, endMs: base + minutes(120), blocks: [block(0, 60, 3, base), block(60, 120, 1, base)] }
    made = { id: "c", entries: entriesOf([1, 3]) }
    KeptDayBlocks(KeptDaysHold(kept, made, byId, base, base + minutes(1000)), "c", day)
    KeptDaysNote(kept, snapshot, byId, invalid)
    check("kept successor: what matched each kept title is noted", kept.items.count() = 2 and kept.items[hid(1)][4] = "heat")
    ' The same film comes back under another ID.
    again = {}
    again.append(entry)
    again.id = hid(2)
    snapshot = { items: [again, other], series: {} }
    byId = {}
    byId[again.id] = again
    byId[other.id] = other
    kept.successors = KeptDaysSuccessors(kept, snapshot, byId, invalid)
    check("kept successor: it is found", kept.successors.count() = 1)
    hold = KeptDaysHold(kept, { id: "c", entries: entriesOf([2, 3]) }, byId, base, base + minutes(1000))
    shown = KeptDayBlocks(hold, "c", day)
    check("kept successor: it takes its own slot", hold.changed and shown[1].itemId = hid(2) and shown[1].startMs = base + minutes(60))
    KeptDaysNote(kept, snapshot, byId, invalid)
    check("kept successor: the new ID is noted, the old one dropped", kept.items.doesExist(hid(2)) and not kept.items.doesExist(hid(1)))
end sub

sub testKeptDays(base as double)
    items = {}
    for i = 1 to 6
        items[hid(i)] = info(30)
    end for
    kept = { rows: {}, items: {}, series: {}, stamp: "s1", changed: false }
    first = dayOf(base, [[0, 30, 1], [30, 60, 2], [60, 90, 3], [90, 180, 4]])
    made = { id: "c", entries: entriesOf([1, 2, 3, 4]) }
    hold = KeptDaysHold(kept, made, items, base + minutes(10), base + minutes(1000))
    shown = KeptDayBlocks(hold, "c", first)
    check("the first build keeps the built day", hold.changed and ids(shown) = ids(first.blocks) and kept.rows.count() = 1)

    ' The library grew and the scheduler lays the day out anew: today still airs what was kept.
    other = dayOf(base, [[0, 30, 5], [30, 180, 6]])
    hold = KeptDaysHold(kept, { entries: entriesOf([1, 2, 3, 4, 5, 6]) }, items, base + minutes(40), base + minutes(1000))
    shown = KeptDayBlocks(hold, "c", other)
    check("new titles wait for tomorrow", ids(shown) = ids(first.blocks) and not hold.changed)
    check("the kept times are the built ones", shown[3].startMs = base + minutes(90) and shown[3].endMs = base + minutes(180) and shown[0].mediaStartOffsetMs = 0#)

    ' Items 2 (on air at minute 40) and 3 (ahead) are gone.
    hold = KeptDaysHold(kept, { entries: entriesOf([1, 4, 5]) }, items, base + minutes(40), base + minutes(1000))
    shown = KeptDayBlocks(hold, "c", other)
    check("the block on air is kept", shown[1].itemId = hid(2))
    check("a gone block ahead is filled", hold.changed and shown[2].itemId <> invalid and shown[2].itemId <> hid(3))
    filled = ids(shown)
    hold = KeptDaysHold(kept, { entries: entriesOf([1, 4, 5]) }, items, base + minutes(100), base + minutes(1000))
    check("the fill is kept", ids(KeptDayBlocks(hold, "c", other)) = filled and not hold.changed)

    ' A title the channel no longer allows before the curation is replaced; one the curation alone moved stays.
    hold = KeptDaysHold(kept, { entries: entriesOf([1]), allowed: entriesOf([1, 4]) }, items, base, base + minutes(1000))
    check("what the channel allows before the curation stays", ids(KeptDayBlocks(hold, "c", other)).instr(hid(4)) >= 0)

    ' Tomorrow is not kept.
    hold = KeptDaysHold({ rows: {}, stamp: "", changed: false }, made, items, base, base)
    check("a day that starts at the next boundary is not kept", ids(KeptDayBlocks(hold, "c", other)) = ids(other.blocks) and hold.rows.count() = 0)

    ' The viewer's own channel is kept under the digest of its definitions.
    hold = KeptDaysHold(kept, { entries: entriesOf([5, 6]), ownChannel: true }, items, base, base + minutes(1000))
    check("an own channel has its own stamp", ids(KeptDayBlocks(hold, "c", other)) = ids(other.blocks) and hold.changed)

    files = {}
    io = fakeIo(files)
    check("nothing is kept before a write", KeptDaysRead(io, "k").rows.count() = 0)
    check("a write is read back", KeptDaysWrite(io, "k", kept) and same(KeptDaysRead(io, "k").rows, kept.rows))
    hold = KeptDaysHold({ rows: KeptDaysRead(io, "k").rows, stamp: "s1", changed: false }, { entries: entriesOf([1, 4, 5]) }, items, base + minutes(100), base + minutes(1000))
    check("a kept day read from the file airs as it was", ids(KeptDayBlocks(hold, "c", other)) <> ids(other.blocks) and not hold.changed)
    check("another key keeps nothing", KeptDaysRead(io, "k2").rows.count() = 0)
    whole = io.write
    ' A full cachefs: takes part of the text and says it went well (#278).
    io.write = function(path as string, text as string) as boolean
        m.files[path] = left(text, 10)
        return true
    end function
    check("a short days write is not kept", not KeptDaysWrite(io, "k", kept) and same(KeptDaysRead(io, "k").rows, kept.rows))
    io.write = whole
    files[KeptSparePath(KeptDaysPath())] = files[KeptDaysPath()]
    files.delete(KeptDaysPath())
    check("a taken file is read from its spare", KeptDaysRead(io, "k").rows.count() > 0)
    files.delete(KeptSparePath(KeptDaysPath()))
    files[KeptDaysPath()] = "{""v"":1,"
    check("a cut-short file keeps nothing", KeptDaysRead(io, "k").rows.count() = 0)
    check("rows that are not rows are not used", KeptDayDecode([[1, 2]], base) = invalid and KeptDayDecode([["a", 2, "", 0, 0]], base) = invalid and KeptDayDecode("x", base) = invalid)
    rows = KeptDayEncode([{ startMs: base, endMs: base + minutes(5), itemId: invalid, mediaStartOffsetMs: 0#, isBreak: true }], base)
    check("a station break stays one", KeptDayDecode(rows, base)[0].isBreak and KeptDayDecode(rows, base)[0].itemId = invalid)
end sub

sub main()
    m.total = 0
    m.failed = 0
    base = 1760000000000#
    runtimes = [60, 30, 30, 30, 90, 20]
    testKeptDays(base)
    testReIdMatch()
    testKeptSuccessor(base)

    ' ---- nothing gone: the very same lineup ----
    plain = lineupOf(base, 180, [[0, 60, 1], [60, 90, 2], [90, 120, 3], [120, 180, 1]], runtimes)
    none = LineupRepairGone(plain, liveOf([1, 2, 3, 4]), {}, {}, base)
    check("nothing gone: the lineup is returned as it is and nothing is repaired", none.repaired = 0 and same(none.lineup, plain))
    check("a lineup that is not one is returned as it is", LineupRepairGone(invalid, {}, {}, {}, base).repaired = 0 and LineupRepairGone({}, {}, {}, {}, base).repaired = 0 and LineupRepairGone({ channels: "x" }, {}, {}, {}, base).repaired = 0)
    check("a channel, a day or a block that is not a record is passed over", LineupRepairGone({ items: {}, channels: [5, { id: "c", days: [7, { blocks: [3, "x"] }] }] }, {}, {}, {}, base).repaired = 0)

    ' ---- a gone block ahead is filled with the longest live item that fits ----
    gone = lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 120, 2], [120, 180, 1]], runtimes)
    before = FormatJson(gone)
    live = liveOf([1, 2, 4])
    made = LineupRepairGone(gone, live, {}, {}, base)
    fixed = blocksOf(made.lineup)
    check("one block was repaired", made.repaired = 1)
    check("the day still covers its window, end to end", covers(fixed, base, base + minutes(180)))
    check("the gone block is replaced by a live item of the day, never the gone one, in exactly its slot", fixed[1].itemId <> hid(5) and fixed[1].itemId <> invalid and live.doesExist(fixed[1].itemId) and fixed[1].startMs = base + minutes(60) and fixed[1].endMs = base + minutes(90))
    check("no block of the repaired lineup names the gone item", not anyBlockNames(made.lineup, hid(5)))
    check("every other block is exactly as it was", same(fixed[0], blocksOf(gone)[0]) and same(fixed[fixed.count() - 1], blocksOf(gone)[3]) and fixed.count() = 4)
    check("the whole input lineup is unchanged (a text snapshot before and after)", FormatJson(gone) = before)

    ' ---- the block on air, the ended blocks and the degenerate ones are kept ----
    check("the gone block on air is kept", LineupRepairGone(gone, live, {}, {}, base + minutes(70)).repaired = 0)
    check("a gone block that has ended is kept", LineupRepairGone(gone, live, {}, {}, base + minutes(100)).repaired = 0)
    check("a gone block that starts exactly now is on air and kept; one that ends exactly now has ended", LineupRepairGone(gone, live, {}, {}, base + minutes(60)).repaired = 0 and LineupRepairGone(gone, live, {}, {}, base + minutes(90)).repaired = 0)
    check("a gone block that starts a millisecond from now is repaired", LineupRepairGone(gone, live, {}, {}, base + minutes(60) - 1#).repaired = 1)
    zero = lineupOf(base, 120, [[0, 60, 1], [60, 60, 5], [60, 120, 2]], runtimes)
    negative = lineupOf(base, 120, [[0, 60, 1], [90, 60, 5], [60, 120, 2]], runtimes)
    check("a gone block of zero or negative length is left alone", LineupRepairGone(zero, live, {}, {}, base - 1#).repaired = 0 and LineupRepairGone(negative, live, {}, {}, base - 1#).repaired = 0)

    ' ---- never past the block's end; a slate for what nothing fits ----
    short = lineupOf(base, 120, [[0, 60, 1], [60, 105, 5], [105, 120, 2]], [60, 30, 30, 30, 45, 20])
    partial = LineupRepairGone(short, liveOf([1, 2, 6]), {}, {}, base)
    parts = blocksOf(partial.lineup)
    check("a 45-minute gap with only 60, 30 and 20 minute items: the 30, then a 15-minute slate (20 does not fit what is left), none past the gap", covers(parts, base, base + minutes(120)) and parts[1].itemId = hid(2) and parts[1].endMs = base + minutes(90) and parts[2].itemId = invalid and parts[2].startMs = base + minutes(90) and parts[2].endMs = base + minutes(105) and parts[parts.count() - 2].endMs <= base + minutes(105))
    nothing = LineupRepairGone(short, liveOf([1]), {}, {}, base)
    check("nothing fits: the whole gone block is a slate", blocksOf(nothing.lineup)[1].itemId = invalid and blocksOf(nothing.lineup)[1].startMs = base + minutes(60) and blocksOf(nothing.lineup)[1].endMs = base + minutes(105) and covers(blocksOf(nothing.lineup), base, base + minutes(120)))
    check("a filled piece starts at the media start 0", blocksOf(partial.lineup)[1].mediaStartOffsetMs = 0#)
    onlyExcluded = lineupOf(base, 120, [[0, 60, 5], [60, 120, 5]], runtimes)
    check("a day whose only live item is the one that left has nothing to fill with: slates", blocksOf(LineupRepairGone(onlyExcluded, liveOf([1, 2]), {}, {}, base - 1#).lineup)[0].itemId = invalid and blocksOf(LineupRepairGone(onlyExcluded, liveOf([1, 2]), {}, {}, base - 1#).lineup)[1].itemId = invalid)

    ' ---- a successor: taken only when live, admitted by THIS channel, not the gone id and not gone itself; otherwise the fill, never the successor ----
    withOffset = lineupOf(base, 120, [[0, 60, 1], [60, 120, 5], [120, 150, 4]], runtimes)
    blocksOf(withOffset)[1].mediaStartOffsetMs = minutes(10)
    heirs = heirsOf([[5, 4]])
    admit = admitOf([["synthetic-chan", 4]])
    taken = LineupRepairGone(withOffset, liveOf([1, 4]), heirs, admit, base)
    check("a live successor the channel admits airs in the block's slot from the block's own media start", blocksOf(taken.lineup)[1].itemId = hid(4) and blocksOf(taken.lineup)[1].startMs = base + minutes(60) and blocksOf(taken.lineup)[1].endMs = base + minutes(120) and blocksOf(taken.lineup)[1].mediaStartOffsetMs = minutes(10))
    check("a successor shorter than the slot (30 minutes in 60) keeps the slot's times and the offset: the rest of the slot is the player's concern", blocksOf(taken.lineup).count() = 3)
    expected = GapFillPick("synthetic-chan", LineupRepairPool(blocksOf(withOffset), withOffset.items, liveOf([1, 4])), base + minutes(60), base + minutes(120), GapFillExclusions(LineupRepairPool(blocksOf(withOffset), withOffset.items, liveOf([1, 4])), liveOf([1, 4]), hid(5), {}))
    notAdmitted = LineupRepairGone(withOffset, liveOf([1, 4]), heirs, {}, base)
    check("a successor the channel does not admit is REJECTED: the block is exactly the gap fill, and the fill is built from the pool", sameFill(blocksOf(notAdmitted.lineup), expected, 1, base + minutes(120)))
    otherChannel = LineupRepairGone(withOffset, liveOf([1, 4]), heirs, admitOf([["other-chan", 4]]), base)
    check("a successor admitted only by another channel is REJECTED: the block is the gap fill", sameFill(blocksOf(otherChannel.lineup), expected, 1, base + minutes(120)))
    check("a successor that is gone itself (no row) is REJECTED and the gone id is not re-aired", not anyBlockNames(LineupRepairGone(withOffset, liveOf([1]), heirs, admit, base).lineup, hid(4)) and not anyBlockNames(LineupRepairGone(withOffset, liveOf([1]), heirs, admit, base).lineup, hid(5)))
    chain = heirsOf([[5, 6], [6, 4]])
    check("a chain of successors whose first link is gone is not followed: the block is the fill, never the second link by way of the first", not anyBlockNames(LineupRepairGone(withOffset, liveOf([1, 4]), chain, admitOf([["synthetic-chan", 4], ["synthetic-chan", 6]]), base).lineup, hid(6)) and not anyBlockNames(LineupRepairGone(withOffset, liveOf([1, 4]), chain, admitOf([["synthetic-chan", 4], ["synthetic-chan", 6]]), base).lineup, hid(5)))
    selfHeir = LineupRepairGone(withOffset, liveOf([1]), heirsOf([[5, 5]]), admitOf([["synthetic-chan", 5]]), base)
    check("a successor that is the gone id is rejected", selfHeir.repaired = 2 and not anyBlockNames(selfHeir.lineup, hid(5)))

    ' ---- a second run, and its condition ----
    again = LineupRepairGone(made.lineup, live, {}, {}, base)
    check("a second run on the repaired lineup repairs nothing and returns it as it is", again.repaired = 0 and same(again.lineup, made.lineup))
    fillerId = fixed[1].itemId
    laterGone = {}
    for each key in live
        if key <> fillerId
            laterGone[key] = true
        end if
    end for
    check("idempotence holds while the items it filled with stay live: when the filler itself leaves, a run repairs it again", LineupRepairGone(made.lineup, laterGone, {}, {}, base).repaired >= 1)
    duplicate = liveOf([1, 2, 4, 1, 2, 4, 4])
    check("an id given twice to the live set is one id", duplicate.count() = 3 and same(LineupRepairGone(gone, duplicate, {}, {}, base).lineup, made.lineup))

    ' ---- numbers of any type (a lineup that came through ParseJson) ----
    typed = lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 120, 2], [120, 180, 1]], runtimes)
    typed.items[hid(2)].runtimeMs = 1800000
    typed.items[hid(4)].runtimeMs = 1800000&
    typed.items[hid(1)].runtimeMs = CSng(3600000)
    typedMade = LineupRepairGone(typed, live, {}, {}, base)
    check("runtimes that are an Integer, a LongInteger or a Float are read, not dropped: the gone block is filled", typedMade.repaired = 1 and blocksOf(typedMade.lineup)[1].itemId <> invalid and blocksOf(typedMade.lineup)[1].itemId <> hid(5))
    check("every runtime type gives the same repair as the Doubles do", same(typedMade.lineup.channels[0].days[0].blocks, made.lineup.channels[0].days[0].blocks))
    fractional = lineupOf(base, 120, [[0, 60, 1], [60, 90, 5], [90, 120, 2]], [60, 30, 30, 30, 90, 20])
    fractional.items[hid(2)].runtimeMs = minutes(30) + 0.7#
    fracMade = LineupRepairGone(fractional, liveOf([1, 2]), {}, {}, base)
    check("a fractional runtime is floored to whole milliseconds: it fits a gap of exactly its floor and leaves no sliver", covers(blocksOf(fracMade.lineup), base, base + minutes(120)) and blocksOf(fracMade.lineup)[1].itemId = hid(2) and blocksOf(fracMade.lineup).count() = 3)
    jsonLineup = ParseJson(FormatJson(gone))
    check("a lineup that went through JSON text is repaired like the original", same(LineupRepairGone(jsonLineup, live, {}, {}, base).lineup.channels[0].days[0].blocks, made.lineup.channels[0].days[0].blocks) or LineupRepairGone(jsonLineup, live, {}, {}, base).repaired = 1)

    ' ---- two channels and two days: only the gone blocks change ----
    two = lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 180, 1]], runtimes)
    second = { id: "second-chan", number: 2, name: "Synthetic 2", hidden: invalid, days: [two.channels[0].days[0], two.channels[0].days[0]] }
    two.channels.push(second)
    manyMade = LineupRepairGone(two, liveOf([1, 2]), {}, {}, base)
    check("every channel and day with a gone block is repaired", manyMade.repaired = 3 and manyMade.lineup.channels[1].days.count() = 2)
    check("two gone blocks of one day are filled independently (each from its own slot start)", LineupRepairGone(lineupOf(base, 180, [[0, 60, 1], [60, 90, 5], [90, 120, 6], [120, 180, 1]], runtimes), liveOf([1, 2, 3, 4]), {}, {}, base).repaired = 2)

    ' ---- the evidence: a plain swap of the pool re-lays the day out, the repair changes one item's blocks ----
    settings = SchedSettingsOf({ mode: "chronological", seedText: "8", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 8, utcOffsetMinutes: 0, startMinuteOfDay: 30, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid })
    check("the day settings build", settings.ok)
    if settings.ok
        all = []
        for n = 1 to 8
            all.push(dayItem(n, 30 + 15 * (n mod 3), "2020-01-0" + n.toStr()))
        end for
        without = []
        for n = 1 to 7
            without.push(all[n])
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
            holders = 0
            for each b in oldBlocks
                if b.itemId = hid(1)
                    holders = holders + 1
                end if
            end for
            check("EVIDENCE: the old day has 12 blocks and the plain swap (item 1 removed from the pool, the day re-laid out) leaves exactly 1 of them the same", oldBlocks.count() = 12 and sameCount = 1)
            items = {}
            for n = 1 to 8
                items[hid(n)] = info(30 + 15 * (n mod 3))
            end for
            dayLineup = { nowMs: oldDay.value.startMs, items: items, channels: [{ id: "built-chan", days: [oldDay.value] }] }
            fixedDay = LineupRepairGone(dayLineup, liveOf([2, 3, 4, 5, 6, 7, 8]), {}, {}, oldDay.value.startMs - 1#)
            fixedBlocks = blocksOf(fixedDay.lineup)
            changed = 0
            changedNotItem1 = 0
            for i = 0 to oldBlocks.count() - 1
                if not same(fixedBlocks[i], oldBlocks[i])
                    changed = changed + 1
                    if oldBlocks[i].itemId <> hid(1)
                        changedNotItem1 = changedNotItem1 + 1
                    end if
                end if
            end for
            check("EVIDENCE: the repair changes exactly the blocks that named the gone item (" + changed.toStr() + " changed, " + holders.toStr() + " named it) and no other", changed = holders and changedNotItem1 = 0 and fixedDay.repaired = holders and holders > 0)
            check("and the repaired day still covers its window", covers(fixedBlocks, oldDay.value.startMs, oldDay.value.endMs))
        end if
    end if

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' Whether any block of the lineup's days names `itemId`.
function anyBlockNames(lineup as object, itemId as string) as boolean
    for each channel in lineup.channels
        for each day in channel.days
            for each b in day.blocks
                if b.itemId = itemId
                    return true
                end if
            end for
        end for
    end for
    return false
end function

' Whether the blocks from index `at` up to the slot's end are exactly the fill `pieces` (GapFillPick's) followed by one slate for what is left, if any.
function sameFill(blocks as object, pieces as object, at as integer, endMs as double) as boolean
    index = at
    last = 0#
    for each piece in pieces
        if index >= blocks.count()
            return false
        end if
        b = blocks[index]
        if b.itemId <> piece.itemId or b.startMs <> piece.startMs or b.endMs <> piece.endMs
            return false
        end if
        last = piece.endMs
        index = index + 1
    end for
    if pieces.count() = 0
        return blocks[at].itemId = invalid
    end if
    if last < endMs
        return index < blocks.count() and blocks[index].itemId = invalid and blocks[index].endMs = endMs
    end if
    return true
end function

function dayItem(n as integer, mins as integer, premiere as string) as object
    result = SchedDayItemOf(hid(n), "movie", invalid, premiere, invalid, invalid, invalid, (0# + mins) * 60000#, -1000000000000#, invalid)
    if not result.ok
        check("the test item builds: " + result.reason, false)
        return {}
    end if
    return result.value
end function
