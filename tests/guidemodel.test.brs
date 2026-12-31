' Headless test for src/source/ui/GuideModel.bs: the rows and cells of the grid (clipping at both edges, half-hour alignment, merging
' a programme split at midnight), whatsOn for tuning, flipping, the focus rules, the viewport, the Back ladder, and the text the
' banner and details panel show. Real-sized timestamps (about 1.76e12 ms, past 32 bits) throughout.
' Prints one FAIL line per failed check and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

function blockOf(startMs as double, endMs as double, itemNumber as dynamic, offsetMs as double) as object
    itemId = invalid
    if itemNumber <> invalid
        itemId = hid(itemNumber)
    end if
    return { startMs: startMs, endMs: endMs, itemId: itemId, mediaStartOffsetMs: offsetMs }
end function

' A one-day channel from [startMin, endMin, item or invalid] triples, minutes from base.
function channelOf(id as string, number as integer, base as double, triples as object) as object
    blocks = []
    for each triple in triples
        blocks.push(blockOf(base + minutes(triple[0]), base + minutes(triple[1]), triple[2], 0#))
    end for
    return { id: id, number: number, name: "Synthetic " + id, hidden: invalid, days: [{ n: 1#, startMs: base, endMs: base + 86400000#, blocks: blocks }] }
end function

function testItems() as object
    items = {}
    items[hid(1)] = { title: "Synthetic Movie", kind: "movie", seriesName: invalid, season: invalid, episode: invalid, runtimeMs: 0#, overview: "" }
    items[hid(2)] = { title: "Synthetic Episode Title", kind: "episode", seriesName: "Synthetic Show", season: 2, episode: 5, runtimeMs: 0#, overview: "Synthetic overview." }
    items[hid(3)] = { title: "Synthetic Orphan Episode", kind: "episode", seriesName: invalid, season: 1, episode: 1, runtimeMs: 0#, overview: "" }
    return items
end function

function lineupOf(base as double, nowMs as double, channels as object) as object
    return { nowMs: nowMs, channels: channels, items: testItems() }
end function

function cellsOf(model as object, rowIndex as integer) as object
    return model.rows[rowIndex].cells
end function

function sameFocus(a as object, b as object) as boolean
    return a.channelId = b.channelId and a.cellStartMs = b.cellStartMs
end function

sub main()
    m.total = 0
    m.failed = 0
    ' Local midnight 1762578000000 (2025-11-08 00:00 at UTC-5). A real-sized base: every number below is past 2^32.
    base = 1762578000000#
    half = 1800000#
    span = GuideWindowSpanMs()
    check("the window is at least 6 hours plus the half hour of alignment", span >= 6# * 3600000# + half)
    check("a slot is half an hour", GuideSlotMs() = half)

    ' ---------------------------------------------------------------- floor arithmetic on real-sized doubles
    check("floor div: exact", GuideFloorDiv(base, 86400000#) * 86400000# <= base and (GuideFloorDiv(base, 86400000#) + 1#) * 86400000# > base)
    check("floor div: negative rounds down", GuideFloorDiv(-1#, 1800000#) = -1#)
    check("floor div: negative exact", GuideFloorDiv(-1800000#, 1800000#) = -1#)
    check("floor mod: is in range", GuideFloorMod(base + 12345#, half) = GuideFloorMod(12345#, half))
    check("floor mod: of a negative", GuideFloorMod(-1#, half) = half - 1#)

    ' ---------------------------------------------------------------- half-hour alignment
    check("origin of an aligned now is now", GuideOriginMs(base + 22# * 3600000#) = base + 22# * 3600000#)
    check("origin rounds down to the half hour", GuideOriginMs(base + minutes(22 * 60 + 29)) = base + minutes(22 * 60))
    check("origin of 22:30 exactly", GuideOriginMs(base + minutes(22 * 60 + 30)) = base + minutes(22 * 60 + 30))
    check("origin of 22:59:59.999", GuideOriginMs(base + minutes(22 * 60 + 59) + 59999#) = base + minutes(22 * 60 + 30))

    ' ---------------------------------------------------------------- cells: clipping, merging, kinds
    now = base + minutes(22 * 60 + 17)
    origin = base + minutes(22 * 60)
    windowEnd = origin + span
    channel = channelOf("a", 1, base, [
        [0, 1230, 1],
        [1230, 1380, 2],
        [1380, 1395, invalid],
        [1395, 1410, 1],
        [1410, 1440, 2]
    ])
    lineup = lineupOf(base, now, [channel])
    model = GuideBuildModel(lineup, now, span)
    check("model origin", model.originMs = origin)
    check("model end is origin plus span", model.endMs = origin + span)
    check("one row", model.rows.count() = 1)
    held = channelOf("h", 1, base, [[1320, 1350, 1]])
    held.holds = { titles: 7 }
    check("a row keeps what its channel holds, for the channel box", GuideBuildModel(lineupOf(base, now, [held]), now, span).rows[0].holds.titles = 7)
    cells = cellsOf(model, 0)
    check("blocks ended before the window are left out", cells[0].endMs > origin)
    check("first cell is the one started before the window", cells[0].startMs = base + minutes(1230))
    check("left clip: shown start is the origin", cells[0].shownStartMs = origin)
    check("left clip: flagged", cells[0].clippedStart = true and cells[0].clippedEnd = false)
    check("left clip: real start kept", cells[0].startMs = base + minutes(1230))
    check("second cell is a slate", cells[1].kind = "slate" and cells[1].title = "OFF THE AIR" and cells[1].itemId = invalid)
    check("a cell inside the window is not clipped", cells[2].clippedStart = false and cells[2].clippedEnd = false and cells[2].shownStartMs = cells[2].startMs)
    check("cell titles: movie", cells[2].title = "Synthetic Movie")
    check("cell titles: episode shows the series", cells[3].title = "Synthetic Show")
    check("cell subtitle: episode line (Fire: S2 E5 middle dot title)", cells[3].subtitle = "S2 E5 " + Chr(183) + " Synthetic Episode Title")
    check("cell subtitle: movie is empty", cells[2].subtitle = "")

    ' A block that ends exactly on the origin is out; one that starts exactly on the end is out.
    edge = channelOf("e", 2, base, [[0, 1320, 1], [1320, 1500, 2], [1740, 1800, 1]])
    edgeModel = GuideBuildModel(lineupOf(base, now, [edge]), now, span)
    check("a block ending exactly at the origin is out", cellsOf(edgeModel, 0)[0].startMs = origin)
    check("a block starting exactly at the window end is out", cellsOf(edgeModel, 0).count() = 1)
    check("a block starting at the origin is not clipped", cellsOf(edgeModel, 0)[0].clippedStart = false)

    ' Right clip: a block that runs on past the window end.
    longer = channelOf("l", 3, base, [[0, 1700, 1], [1700, 2000, 2]])
    longModel = GuideBuildModel(lineupOf(base, now, [longer]), now, span)
    ' day is only 24 hours: blocks past 1440 are simply data the day does not hold, but the model must still clip them.
    check("right clip: shown end is the window end", cellsOf(longModel, 0)[1].shownEndMs = windowEnd)
    check("right clip: flagged and real end kept", cellsOf(longModel, 0)[1].clippedEnd = true and cellsOf(longModel, 0)[1].endMs = base + minutes(2000))
    check("a block touching the window end exactly is not clipped", cellsOf(GuideBuildModel(lineupOf(base, now, [channelOf("x", 1, base, [[1320, 1740, 1]])]), now, span), 0)[0].clippedEnd = false)
    both = channelOf("b", 4, base, [[1200, 1900, 1]])
    bothCell = cellsOf(GuideBuildModel(lineupOf(base, now, [both]), now, span), 0)[0]
    check("clipped at both edges", bothCell.clippedStart and bothCell.clippedEnd and bothCell.shownStartMs = origin and bothCell.shownEndMs = windowEnd)

    ' Sub-slot alignment: now on the half hour exactly.
    onHalf = base + minutes(22 * 60 + 30)
    halfModel = GuideBuildModel(lineupOf(base, onHalf, [channel]), onHalf, span)
    check("now on a half hour: the origin is now", halfModel.originMs = onHalf)

    ' Merging a programme split at midnight: two blocks of one item, the second continuing the media.
    dayOne = { n: 1#, startMs: base, endMs: base + 86400000#, blocks: [blockOf(base + minutes(1380), base + minutes(1440), 1, 0#)] }
    dayTwo = { n: 2#, startMs: base + 86400000#, endMs: base + 172800000#, blocks: [blockOf(base + minutes(1440), base + minutes(1500), 1, minutes(60)), blockOf(base + minutes(1500), base + minutes(1530), 2, 0#)] }
    crossing = { id: "c", number: 5, name: "Synthetic c", hidden: invalid, days: [dayOne, dayTwo] }
    crossModel = GuideBuildModel(lineupOf(base, now, [crossing]), now, span)
    crossCells = cellsOf(crossModel, 0)
    check("a programme across midnight is one cell", crossCells.count() = 2)
    check("the merged cell spans both blocks", crossCells[0].startMs = base + minutes(1380) and crossCells[0].endMs = base + minutes(1500))
    ' Not a continuation: the same item again at its own start (a repeat) stays a cell of its own.
    repeatDay = { n: 2#, startMs: base + 86400000#, endMs: base + 172800000#, blocks: [blockOf(base + minutes(1440), base + minutes(1500), 1, 0#)] }
    repeating = { id: "r", number: 6, name: "Synthetic r", hidden: invalid, days: [dayOne, repeatDay] }
    check("a repeat is not merged", cellsOf(GuideBuildModel(lineupOf(base, now, [repeating]), now, span), 0).count() = 2)
    ' Not a continuation: a gap between the blocks.
    gapDay = { n: 2#, startMs: base + 86400000#, endMs: base + 172800000#, blocks: [blockOf(base + minutes(1450), base + minutes(1500), 1, minutes(60))] }
    gapping = { id: "g", number: 7, name: "Synthetic g", hidden: invalid, days: [dayOne, gapDay] }
    check("a gap is not merged", cellsOf(GuideBuildModel(lineupOf(base, now, [gapping]), now, span), 0).count() = 2)
    ' Slates merge when contiguous.
    slateOne = { n: 1#, startMs: base, endMs: base + 86400000#, blocks: [blockOf(base + minutes(1400), base + minutes(1440), invalid, 0#)] }
    slateTwo = { n: 2#, startMs: base + 86400000#, endMs: base + 172800000#, blocks: [blockOf(base + minutes(1440), base + minutes(1470), invalid, 0#)] }
    slates = { id: "s", number: 8, name: "Synthetic s", hidden: invalid, days: [slateOne, slateTwo] }
    slateCells = cellsOf(GuideBuildModel(lineupOf(base, now, [slates]), now, span), 0)
    check("a slate across midnight is one cell", slateCells.count() = 1 and slateCells[0].startMs = base + minutes(1400) and slateCells[0].endMs = base + minutes(1470))
    ' A station break (rules format version 5): a "break" cell with no item, titled in capitals, never joined to the slate after it.
    breakBlock = blockOf(base + minutes(1400), base + minutes(1410), invalid, 0#)
    breakBlock.isBreak = true
    breakDay = { n: 1#, startMs: base, endMs: base + 86400000#, blocks: [blockOf(base + minutes(1380), base + minutes(1400), 1, 0#), breakBlock, blockOf(base + minutes(1410), base + minutes(1440), invalid, 0#)] }
    breaking = { id: "b", number: 10, name: "Synthetic b", hidden: invalid, days: [breakDay] }
    breakModel = GuideBuildModel(lineupOf(base, now, [breaking]), now, span)
    breakCells = cellsOf(breakModel, 0)
    check("break: a station break is its own cell, not joined to the slate after it", breakCells.count() = 3 and breakCells[2].kind = "slate")
    check("break: a 'break' cell titled STATION BREAK with no item", breakCells[1].kind = "break" and breakCells[1].title = "STATION BREAK" and breakCells[1].itemId = invalid)
    breakDetails = GuideDetailsFor(breakModel, { channelId: "b", cellStartMs: breakCells[1].startMs }, now, -300)
    check("break: the panel title is Station break", breakDetails.title = "Station break")
    check("break: a slate follows, so the meta line has the break's end alone", breakDetails.subtitle = "Up next at " + GuideClockText(base + minutes(1410), -300))

    ' The station-break polish (reference e1eb2743): up next past the breaks that follow, with the programme's title; a break narrower
    ' than the unlabelled width is not a focus stop.
    pausing = channelOf("q", 11, base, [[1320, 1350, 1], [1350, 1351, invalid], [1351, 1353, invalid], [1353, 1380, 2], [1380, 1410, invalid], [1410, 1440, 3]])
    pausing.days[0].blocks[1].isBreak = true
    pausing.days[0].blocks[2].isBreak = true
    pausing.days[0].blocks[4].isBreak = true
    landing = channelOf("r", 12, base, [[1320, 1350, 1], [1350, 1351, invalid], [1351, 1440, 2]])
    landing.days[0].blocks[1].isBreak = true
    polish = GuideBuildModel(lineupOf(base, now, [pausing, landing]), now, span)
    pc = cellsOf(polish, 0)
    check("polish: both breaks before a programme are up next at its start with its title", pc[1].upNextMs = base + minutes(1353) and pc[2].upNextMs = base + minutes(1353) and pc[1].upNextTitle = "Synthetic Show")
    upNext = GuideDetailsFor(polish, { channelId: "q", cellStartMs: pc[1].startMs }, now, -300)
    check("polish: the meta line names the programme up next", upNext.title = "Station break" and upNext.subtitle = "Up next: Synthetic Show at " + GuideClockText(base + minutes(1353), -300))
    check("polish: the narrow threshold is the unlabelled width's time", polish.narrowBreakBelowMs > minutes(7) and polish.narrowBreakBelowMs < minutes(8))
    fromFirst = GuideFocusOf("q", pc[0].startMs, pc[0].startMs, polish.originMs)
    check("polish: Right passes over two narrow breaks", GuideMove(polish, fromFirst, "right", now).cellStartMs = base + minutes(1353))
    fromSecond = GuideFocusOf("q", pc[3].startMs, pc[3].startMs, polish.originMs)
    check("polish: Left passes over them back", GuideMove(polish, fromSecond, "left", now).cellStartMs = base + minutes(1320))
    check("polish: a 30-minute break is still a stop", GuideMove(polish, fromSecond, "right", now).cellStartMs = base + minutes(1380))
    everyStop = {}
    everyStop.append(polish)
    everyStop.narrowBreakBelowMs = invalid
    check("polish: with no threshold every break is a stop", GuideMove(everyStop, fromFirst, "right", now).cellStartMs = base + minutes(1350))
    anchored = GuideFocusOf("q", pc[0].startMs, base + minutes(1350) + 30000#, polish.originMs)
    down = GuideMove(polish, anchored, "down", base + minutes(1320))
    check("polish: Down landing on a narrow break goes on to the programme after it", down.channelId = "r" and down.cellStartMs = base + minutes(1351))
    check("held: Down to the next row does not wrap", not GuideStepWraps(polish, anchored, "down", base + minutes(1320)))
    check("held: Down from the last row and Up from the first wrap", GuideStepWraps(polish, down, "down", base + minutes(1360)) and GuideStepWraps(polish, anchored, "up", base + minutes(1320)))
    check("held: Left and Right never wrap", not GuideStepWraps(polish, anchored, "right", base + minutes(1320)) and not GuideStepWraps(polish, anchored, "left", base + minutes(1320)))
    check("held: Down landed on the last row, and Up from it does not wrap", down.channelId = "r" and not GuideStepWraps(polish, down, "up", base + minutes(1360)))
    breakOn = GuideWhatsOn(breaking, base + minutes(1405))
    check("whatsOn: a station break has no item and says it is a break", breakOn.item = invalid and breakOn.offsetMs = invalid and breakOn.isBreak)
    check("whatsOn: a slate is not a break", not GuideWhatsOn(breaking, base + minutes(1420)).isBreak)
    ' The first part of a split programme ended before the window, the second is in it: still one cell, started before the window.
    earlyDay = { n: 1#, startMs: base, endMs: base + 86400000#, blocks: [blockOf(base + minutes(1000), base + minutes(1440), 1, 0#)] }
    lateDay = { n: 2#, startMs: base + 86400000#, endMs: base + 172800000#, blocks: [blockOf(base + minutes(1440), base + minutes(1500), 1, minutes(440))] }
    splitting = { id: "p", number: 9, name: "Synthetic p", hidden: invalid, days: [earlyDay, lateDay] }
    splitCell = cellsOf(GuideBuildModel(lineupOf(base, now, [splitting]), now, span), 0)[0]
    check("merging happens before the window clips", splitCell.startMs = base + minutes(1000) and splitCell.endMs = base + minutes(1500) and splitCell.clippedStart)

    ' Unavailable: the item left the library.
    missing = channelOf("m", 10, base, [[1320, 1380, 99]])
    missingCell = cellsOf(GuideBuildModel(lineupOf(base, now, [missing]), now, span), 0)[0]
    check("an item not in the table is an unavailable cell, labelled", missingCell.kind = "unavailable" and missingCell.title = "Removed" and missingCell.itemId = hid(99))
    orphan = channelOf("o", 11, base, [[1320, 1380, 3]])
    check("an episode with no series shows its own title", cellsOf(GuideBuildModel(lineupOf(base, now, [orphan]), now, span), 0)[0].title = "Synthetic Orphan Episode")

    ' Rows: hidden channels are out, rows are in number order, an empty row stays.
    hiddenChannel = channelOf("h", 3, base, [[1320, 1380, 1]])
    hiddenChannel.hidden = "EmptyToday"
    emptyRow = { id: "z", number: 2, name: "Synthetic z", hidden: invalid, days: [{ n: 1#, startMs: base, endMs: base + 86400000#, blocks: [] }] }
    unsorted = lineupOf(base, now, [channelOf("q", 9, base, [[1320, 1380, 1]]), hiddenChannel, emptyRow, channelOf("k", 4, base, [[1320, 1380, 2]])])
    rowsModel = GuideBuildModel(unsorted, now, span)
    check("hidden channels are not rows", rowsModel.rows.count() = 3)
    check("rows are in number order", rowsModel.rows[0].number = 2 and rowsModel.rows[1].number = 4 and rowsModel.rows[2].number = 9)
    check("a channel with nothing in the window keeps its row, with no cells", rowsModel.rows[0].cells.count() = 0)

    ' ---------------------------------------------------------------- visible slice of a cell
    sliceCell = cells[0]
    visible = GuideCellVisible(sliceCell, origin + half, 5400000#)
    check("visible: a cell wider than the viewport is cut at both edges", visible.fromMs = origin + half and visible.toMs = base + minutes(1380))
    check("visible: a cell outside the viewport is invalid", type(GuideCellVisible(sliceCell, base + minutes(1500), 5400000#)) = "Invalid")
    check("visible: a cell ending exactly at the viewport start is out", GuideCellVisible({ shownStartMs: origin, shownEndMs: origin + half }, origin + half, 5400000#) = invalid)
    check("visible: a cell starting exactly at the viewport end is out", GuideCellVisible({ shownStartMs: origin + 5400000#, shownEndMs: origin + 7200000# }, origin, 5400000#) = invalid)

    ' ---------------------------------------------------------------- whatsOn
    twoDays = { id: "w", number: 1, name: "Synthetic w", hidden: invalid, days: [dayOne, dayTwo] }
    atMidnight = GuideWhatsOn(twoDays, base + minutes(1440))
    check("whatsOn: the edge belongs to the later block", atMidnight.item.itemId = hid(1) and atMidnight.blockStartMs = base + minutes(1440))
    check("whatsOn: offset continues across the day edge", atMidnight.offsetMs = minutes(60))
    inFirst = GuideWhatsOn(twoDays, base + minutes(1400))
    check("whatsOn: offset inside a block", inFirst.offsetMs = minutes(20))
    check("whatsOn: the last millisecond of a block", GuideWhatsOn(twoDays, base + minutes(1380) + 3599999#).offsetMs = 3599999#)
    check("whatsOn: the first millisecond of a block", GuideWhatsOn(twoDays, base + minutes(1380)).offsetMs = 0#)
    afterBlock = GuideWhatsOn(twoDays, base + minutes(1500) + 1#)
    check("whatsOn: the next block", afterBlock.item.itemId = hid(2) and afterBlock.offsetMs = 1#)
    check("whatsOn: a time past the days is invalid", type(GuideWhatsOn(twoDays, base + minutes(3000))) = "Invalid")
    check("whatsOn: a time before the days is invalid", GuideWhatsOn(twoDays, base - 1#) = invalid)
    check("whatsOn: a time no block holds is invalid", type(GuideWhatsOn(twoDays, base + minutes(100))) = "Invalid")
    slateOn = GuideWhatsOn(slates, base + minutes(1450))
    check("whatsOn: a slate has no item and no offset", slateOn.item = invalid and slateOn.offsetMs = invalid and slateOn.blockEndMs = base + minutes(1470))
    check("whatsOn: nonzero media start offset on the first block", GuideWhatsOn({ days: [{ startMs: base, endMs: base + 86400000#, blocks: [blockOf(base, base + minutes(10), 1, minutes(5))] }] }, base + minutes(1)).offsetMs = minutes(6))

    ' ---------------------------------------------------------------- flipping
    order = GuideFlipOrder(unsorted)
    check("flip order skips hidden channels and sorts", order.count() = 3 and order[0].number = 2 and order[2].number = 9)
    check("flip up: next higher", GuideFlipStep(order, 2, "up").number = 4)
    check("flip up: wraps to the lowest", GuideFlipStep(order, 9, "up").number = 2)
    check("flip down: next lower", GuideFlipStep(order, 9, "down").number = 4)
    check("flip down: wraps to the highest", GuideFlipStep(order, 2, "down").number = 9)
    check("flip up from a number that is gone", GuideFlipStep(order, 3, "up").number = 4)
    check("flip down from a number that is gone", GuideFlipStep(order, 3, "down").number = 2)
    check("flip up past the top wraps", GuideFlipStep(order, 50, "up").number = 2)
    check("flip down past the bottom wraps", GuideFlipStep(order, 1, "down").number = 9)
    check("flip over no channels is invalid", GuideFlipStep([], 1, "up") = invalid)
    check("flip over one channel stays", GuideFlipStep([order[0]], 2, "up").number = 2 and GuideFlipStep([order[0]], 2, "down").number = 2)

    ' ---------------------------------------------------------------- focus: initial and moves
    demo = DemoLineup(1762658220000#, -300)
    demoNow = 1762658220000#
    demoModel = GuideBuildModel(demo, demoNow, span)
    check("the demo model has four rows (the empty channel is hidden)", demoModel.rows.count() = 4)
    focus = GuideInitialFocus(demoModel, "synthetic-channel-3", demoNow)
    check("initial focus: the playing channel's cell on air now", focus.channelId = "synthetic-channel-3")
    onAir = GuideOnAirCell(demoModel.rows[GuideIndexOf(demoModel, focus).row], demoNow)
    check("initial focus: the cell holds now", onAir.startMs = focus.cellStartMs)
    unknown = GuideInitialFocus(demoModel, "nope", demoNow)
    check("initial focus: an unknown channel falls to the first row with cells", unknown.channelId = "synthetic-channel-1")
    check("initial focus: no current channel", GuideInitialFocus(demoModel, invalid, demoNow).channelId = "synthetic-channel-1")
    check("initial focus: nothing at all is invalid", GuideInitialFocus({ originMs: origin, endMs: windowEnd, nowMs: now, rows: [] }, "a", now) = invalid)
    check("initial focus: the anchor is clamped to the origin", focus.anchorMs >= demoModel.originMs)

    ' Up/Down keep a time anchor and wrap.
    one = GuideInitialFocus(demoModel, "synthetic-channel-1", demoNow)
    down = GuideMove(demoModel, one, "down", demoNow)
    check("down goes to the next row", down.channelId = "synthetic-channel-2")
    rowTwo = demoModel.rows[1]
    cellTwo = rowTwo.cells[GuideIndexOf(demoModel, down).cell]
    check("down lands on the cell holding the anchor", cellTwo.startMs <= down.anchorMs and down.anchorMs < cellTwo.endMs)
    check("down moves the anchor up to now (never earlier)", down.anchorMs = demoNow)
    up = GuideMove(demoModel, one, "up", demoNow)
    check("up from the first row wraps to the last", up.channelId = "synthetic-channel-5")
    wrapDown = GuideMove(demoModel, GuideInitialFocus(demoModel, "synthetic-channel-5", demoNow), "down", demoNow)
    check("down from the last row wraps to the first", wrapDown.channelId = "synthetic-channel-1")
    check("up then down returns to the row", GuideMove(demoModel, up, "down", demoNow).channelId = "synthetic-channel-1")

    ' Left and Right: along the row, stay at the ends.
    right = GuideMove(demoModel, one, "right", demoNow)
    check("right goes to the next cell", right.cellStartMs > one.cellStartMs and right.channelId = one.channelId)
    check("right resets the anchor to the new cell start", right.anchorMs = right.cellStartMs)
    leftBack = GuideMove(demoModel, right, "left", demoNow)
    check("left returns", leftBack.cellStartMs = one.cellStartMs)
    firstCell = { channelId: "synthetic-channel-1", cellStartMs: demoModel.rows[0].cells[0].startMs, anchorMs: origin }
    check("left at the first cell stays", GuideMove(demoModel, firstCell, "left", demoNow).cellStartMs = firstCell.cellStartMs)
    lastRow = demoModel.rows[0]
    lastCell = lastRow.cells[lastRow.cells.count() - 1]
    lastFocus = { channelId: lastRow.channelId, cellStartMs: lastCell.startMs, anchorMs: lastCell.startMs }
    check("right at the last cell stays", GuideMove(demoModel, lastFocus, "right", demoNow).cellStartMs = lastCell.startMs)
    gone = { channelId: "synthetic-channel-1", cellStartMs: 5#, anchorMs: 5# }
    check("a focus whose cell is gone stays put", GuideMove(demoModel, gone, "right", demoNow).cellStartMs = 5#)

    ' The anchor is never earlier than now: an anchor kept from an hour ago must not land on an ended programme.
    stale = { channelId: "synthetic-channel-1", cellStartMs: one.cellStartMs, anchorMs: origin }
    stalled = GuideMove(demoModel, stale, "down", demoNow + 1000000#)
    check("a stale anchor moves up to now", stalled.anchorMs = demoNow + 1000000#)

    ' Up and Down skip rows with no cells.
    skipModel = GuideBuildModel(unsorted, now, span)
    skipFocus = GuideInitialFocus(skipModel, "k", now)
    check("down skips the row with no cells and wraps", GuideMove(skipModel, skipFocus, "down", now).channelId = "q")
    check("up skips the row with no cells and wraps", GuideMove(skipModel, GuideInitialFocus(skipModel, "q", now), "up", now).channelId = "k")
    onlyOne = GuideBuildModel(lineupOf(base, now, [channel]), now, span)
    soloFocus = GuideInitialFocus(onlyOne, "a", now)
    check("one row: up and down stay put", sameFocus(GuideMove(onlyOne, soloFocus, "down", now), soloFocus) and sameFocus(GuideMove(onlyOne, soloFocus, "up", now), soloFocus))
    oneWithEmpty = GuideBuildModel(lineupOf(base, now, [channel, emptyRow]), now, span)
    check("a second row with no cells: stay put", sameFocus(GuideMove(oneWithEmpty, soloFocus, "down", now), soloFocus))

    ' An anchor before every cell of the target row picks that row's first cell (the reference picks its last, which is no cell
    ' near the anchor).
    lateRow = channelOf("late", 20, base, [[1400, 1500, 1], [1500, 1600, 2]])
    lateModel = GuideBuildModel(lineupOf(base, now, [channel, lateRow]), now, span)
    earlyAnchor = { channelId: "a", cellStartMs: cellsOf(lateModel, 0)[0].startMs, anchorMs: origin }
    check("anchor before the target row's cells: its first cell", GuideMove(lateModel, earlyAnchor, "down", origin).cellStartMs = base + minutes(1400))

    ' ---------------------------------------------------------------- viewport
    span90 = GuideViewportSpanMs()
    check("the viewport is 90 minutes", span90 = 5400000#)
    wideFocus = GuideInitialFocus(onlyOne, "a", now)
    check("viewport: stays when the cell overlaps it", GuideViewportStart(onlyOne, wideFocus, origin, invalid, span90) = origin)
    farCell = cellsOf(onlyOne, 0)[cellsOf(onlyOne, 0).count() - 1]
    farFocus = { channelId: "a", cellStartMs: farCell.startMs, anchorMs: farCell.startMs }
    farStart = GuideViewportStart(onlyOne, farFocus, origin, "right", span90)
    check("viewport: left/right moves to the slot holding the cell start", farStart = origin + GuideFloorDiv(farCell.startMs - origin, half) * half)
    check("viewport: always a whole number of slots from the origin", GuideFloorMod(farStart - origin, half) = 0#)
    check("viewport: never before the origin", GuideViewportStart(onlyOne, wideFocus, origin - 3600000#, "left", span90) >= origin)
    check("viewport: a rebuild moves like left/right", GuideViewportStart(onlyOne, farFocus, origin, invalid, span90) = farStart)
    ' Up/Down keep the columns steady; only when the cell does not overlap is the range moved, to show the anchor.
    anchored = { channelId: "a", cellStartMs: farCell.startMs, anchorMs: farCell.startMs + 60000#}
    check("viewport: up/down reveal the anchor with the fewest slots", GuideViewportStart(onlyOne, anchored, origin, "down", span90) = origin + half)
    check("viewport: up/down reveal the anchor", GuideViewportStart(onlyOne, anchored, origin, "down", span90) <= anchored.anchorMs and anchored.anchorMs < GuideViewportStart(onlyOne, anchored, origin, "down", span90) + span90)
    check("viewport: up/down with a cell ending before the viewport go back to its anchor", GuideViewportStart(onlyOne, wideFocus, origin + 4# * half, "up", span90) = origin)

    ' ---------------------------------------------------------------- first visible row
    check("rows: stays when the focus is visible", GuideFirstVisibleRow(2, 0, 5, 12) = 0)
    check("rows: scrolls up a row at the edge", GuideFirstVisibleRow(2, 3, 5, 12) = 2)
    check("rows: scrolls down a row at the edge", GuideFirstVisibleRow(5, 0, 5, 12) = 1)
    check("rows: clamps at the end", GuideFirstVisibleRow(11, 7, 5, 12) = 7)
    check("rows: fewer rows than the window", GuideFirstVisibleRow(1, 0, 5, 3) = 0)
    check("rows: wrap to the last row scrolls to the end", GuideFirstVisibleRow(11, 0, 5, 12) = 7)
    check("rows: wrap to the first row scrolls to the start", GuideFirstVisibleRow(0, 7, 5, 12) = 0)
    check("opening row: the focus row at the top, clamped", GuideOpeningRow(3, 12, 5) = 3 and GuideOpeningRow(10, 12, 5) = 7 and GuideOpeningRow(0, 2, 5) = 0)

    ' Back from a channel's About sheet the guide is where it was left (Fire's guide stays under its sheet).
    wasAt = GuideStateOpen(demoModel, "synthetic-channel-3", demoNow)
    wasAt = GuideStateKey(demoModel, wasAt, "down", "synthetic-channel-3", demoNow).state
    wasAt = GuideStateWithChannel(wasAt, true)
    ' A taller grid than the five rows shown, left scrolled down and two time columns later.
    tall = { originMs: demoModel.originMs, endMs: demoModel.endMs, rows: [] }
    for copy = 0 to 2
        for each row in demoModel.rows
            cells = []
            for each cell in row.cells
                moved = {}
                moved.append(cell)
                moved.channelId = row.channelId + copy.toStr()
                cells.push(moved)
            end for
            tall.rows.push({ channelId: row.channelId + copy.toStr(), number: row.number, name: row.name, cells: cells })
        end for
    end for
    scrolled = GuideStateShowing(tall, GuidePlayingFocus(tall, tall.rows[8].channelId, demoNow))
    scrolled.firstVisibleRow = 6
    scrolled.viewportStartMs = tall.originMs + 2# * GuideSlotMs()
    for each cell in tall.rows[8].cells
        if cell.startMs <= scrolled.viewportStartMs and scrolled.viewportStartMs < cell.endMs then scrolled.focus = { channelId: cell.channelId, cellStartMs: cell.startMs, anchorMs: scrolled.viewportStartMs }
    end for
    again = GuideStateReturned(tall, scrolled, "synthetic-channel-30", demoNow)
    check("about return: a scrolled grid keeps its top row and time window", again.firstVisibleRow = 6 and again.viewportStartMs = scrolled.viewportStartMs and again.focus.cellStartMs = scrolled.focus.cellStartMs)
    wasAt.onMenu = true
    back = GuideStateReturned(demoModel, wasAt, "synthetic-channel-3", demoNow)
    check("about return: the same column, row and window, the menu closed", GuideIsOnChannel(back) and back.focus.channelId = wasAt.focus.channelId and back.focus.channelId <> "synthetic-channel-3" and back.firstVisibleRow = wasAt.firstVisibleRow and back.viewportStartMs = wasAt.viewportStartMs and not back.onMenu)
    wasAt.focus = { channelId: wasAt.focus.channelId, cellStartMs: 1#, anchorMs: 1# }
    passed = GuideStateReturned(demoModel, wasAt, "synthetic-channel-3", demoNow)
    check("about return: a cell that has passed stays on its channel and column", passed.focus.channelId = wasAt.focus.channelId and passed.focus.cellStartMs <> 1# and GuideIsOnChannel(passed) and passed.firstVisibleRow = wasAt.firstVisibleRow and passed.viewportStartMs = wasAt.viewportStartMs)
    wasAt.focus = { channelId: "no-such-channel", cellStartMs: 0#, anchorMs: 0# }
    check("about return: a channel that is gone opens on the playing one", GuideStateReturned(demoModel, wasAt, "synthetic-channel-3", demoNow).focus.channelId = "synthetic-channel-3")

    ' ---------------------------------------------------------------- state: open, keys and the Back ladder
    state = GuideStateOpen(demoModel, "synthetic-channel-3", demoNow)
    check("open: focused on the playing cell", state.focus.channelId = "synthetic-channel-3" and state.onMenu = false)
    check("open: the viewport starts at the origin", state.viewportStartMs = demoModel.originMs)
    check("open: the playing row is at the top", state.firstVisibleRow = GuideOpeningRow(GuideIndexOf(demoModel, state.focus).row, demoModel.rows.count(), 5))
    check("ladder: on the playing cell goes to the menu", GuideBackAction(demoModel, state, "synthetic-channel-3", demoNow) = "toMenu")
    moved = GuideStateKey(demoModel, state, "right", "synthetic-channel-3", demoNow)
    check("a move changes the state and has no action", moved.action.kind = "none" and moved.state.focus.cellStartMs > state.focus.cellStartMs)
    check("ladder: away from the playing cell goes there", GuideBackAction(demoModel, moved.state, "synthetic-channel-3", demoNow) = "toPlaying")
    movedDown = GuideStateKey(demoModel, state, "down", "synthetic-channel-3", demoNow)
    check("ladder: away on another row goes to the playing cell", GuideBackAction(demoModel, movedDown.state, "synthetic-channel-3", demoNow) = "toPlaying")
    backOne = GuideStateKey(demoModel, moved.state, "back", "synthetic-channel-3", demoNow)
    check("back (1): to the playing cell, viewport at now, no action", backOne.action.kind = "none" and sameFocus(backOne.state.focus, state.focus) and backOne.state.viewportStartMs = demoModel.originMs and backOne.state.onMenu = false)
    backTwo = GuideStateKey(demoModel, backOne.state, "back", "synthetic-channel-3", demoNow)
    check("back (2): to the menu, no action, nothing exits", backTwo.action.kind = "none" and backTwo.state.onMenu = true)
    check("ladder: on the menu it exits", GuideBackAction(demoModel, backTwo.state, "synthetic-channel-3", demoNow) = "exit")
    backThree = GuideStateKey(demoModel, backTwo.state, "back", "synthetic-channel-3", demoNow)
    check("back (3): exit is only asked for here", backThree.action.kind = "exit")
    check("the guide never exits on the first or second back", backOne.action.kind <> "exit" and backTwo.action.kind <> "exit")
    ' Fire opens its menu on Channels (GuideViewModel.back), never on Exit: one OK there must not leave the app.
    check("the menu Back opens is on Channels, and OK there opens Channels (it never exits)", GuideMenuItem(backTwo.state) = "channels" and GuideStateKey(demoModel, backTwo.state, "OK", "synthetic-channel-3", demoNow).action.kind = "channels")
    check("a menu state with no menuItem field is on Channels, not Exit", GuideMenuItem(GuideStateOf(invalid, 0#, 0, true)) = "channels")
    exitMenu = GuideStateOf(backTwo.state.focus, backTwo.state.viewportStartMs, backTwo.state.firstVisibleRow, true)
    exitMenu.menuItem = "exit"
    check("menu: OK on the Exit entry exits (Fire's Select on Exit)", GuideStateKey(demoModel, exitMenu, "OK", "synthetic-channel-3", demoNow).action.kind = "exit")
    ' A freshly opened menu: the hint and a refresh agree with where it landed.
    check("fresh menu: the menu hints only Back, which exits live TV", GuideHints(demoModel, backTwo.state, "synthetic-channel-3", demoNow).ok = "" and GuideHints(demoModel, backTwo.state, "synthetic-channel-3", demoNow).back = "Back  Exit live TV")
    check("fresh menu: a model refresh keeps it on Channels (never Exit)", GuideMenuItem(GuideStateRefresh(demoModel, backTwo.state, "synthetic-channel-3", demoNow)) = "channels" and GuideStateRefresh(demoModel, backTwo.state, "synthetic-channel-3", demoNow).onMenu)
    aboutRow = GuideStateKey(demoModel, backTwo.state, "up", "synthetic-channel-3", demoNow).state
    check("menu: up from Channels is About the focused channel, and up stops there", GuideMenuItem(aboutRow) = "about" and GuideMenuItem(GuideStateKey(demoModel, aboutRow, "up", "synthetic-channel-3", demoNow).state) = "about")
    about = GuideStateKey(demoModel, aboutRow, "OK", "synthetic-channel-3", demoNow).action
    check("menu: OK on About asks for the focused channel's sheet", about.kind = "about" and about.channelId = "synthetic-channel-3")
    check("menu: About is labelled with the channel's name, and the sheet hints no OK", GuideAboutLabel(demoModel, aboutRow) = "About " + demoModel.rows[GuideIndexOf(demoModel, aboutRow.focus).row].name and GuideHints(demoModel, aboutRow, "synthetic-channel-3", demoNow).ok = "")
    check("menu: left does nothing, down moves on", GuideMenuItem(GuideStateKey(demoModel, backTwo.state, "left", "synthetic-channel-3", demoNow).state) = "channels" and GuideMenuItem(GuideStateKey(demoModel, backTwo.state, "down", "synthetic-channel-3", demoNow).state) = "settings")
    check("menu: with no grid there is no About row", GuideMenuItems(false).count() = 3 and GuideAboutLabel(demoModel, GuideStateOf(invalid, 0#, 0, true)) = "")
    leave = GuideStateKey(demoModel, backTwo.state, "right", "synthetic-channel-3", demoNow)
    check("menu: right returns to the playing cell", leave.state.onMenu = false and sameFocus(leave.state.focus, state.focus))
    check("back with nothing playing and nothing focused goes to the menu", GuideBackAction(demoModel, state, invalid, demoNow) = "toMenu")
    check("back when the playing channel is not in the model goes to the menu", GuideBackAction(demoModel, moved.state, "gone-channel", demoNow) = "toMenu")

    ' OK, as in Fire (GuideViewModel.select / selectCell): tunes the channel of a programme (on air now, later, or ended but still on the grid: it plays what is on now), and of any cell on air now (a slate too); a later slate, break or unavailable cell has nothing to watch, so it does nothing.
    tune = GuideStateKey(demoModel, state, "OK", "synthetic-channel-3", demoNow)
    check("OK on the cell on air now tunes that channel", tune.action.kind = "tune" and tune.action.channelId = "synthetic-channel-3")
    movedAt = GuideIndexOf(demoModel, moved.state.focus)
    movedCell = demoModel.rows[movedAt.row].cells[movedAt.cell]
    laterTune = GuideStateKey(demoModel, moved.state, "OK", "synthetic-channel-3", demoNow)
    check("OK on a later programme tunes its channel (Fire: Watch channel)", movedCell.kind = "program" and movedCell.startMs > demoNow and laterTune.action.kind = "tune" and laterTune.action.channelId = "synthetic-channel-3")
    playingAt = GuideIndexOf(demoModel, state.focus)
    playingCell = demoModel.rows[playingAt.row].cells[playingAt.cell]
    endedNow = playingCell.endMs + 1000#
    endedTune = GuideStateKey(demoModel, state, "OK", "synthetic-channel-3", endedNow)
    check("OK on a programme that ended but is still on the grid tunes its channel", endedTune.action.kind = "tune" and endedTune.action.channelId = "synthetic-channel-3")
    check("the hint on an ended programme says Watch channel", GuideHints(demoModel, state, "synthetic-channel-3", endedNow).ok = "OK  Watch channel")
    slateRow = demoModel.rows[2]
    slateFocus = invalid
    for each cell in slateRow.cells
        if cell.kind = "slate"
            slateFocus = { channelId: slateRow.channelId, cellStartMs: cell.startMs, anchorMs: cell.startMs }
        end if
    end for
    check("the demo has a slate cell to test with", slateFocus <> invalid)
    slateAt = slateRow.cells[GuideIndexOf(demoModel, slateFocus).cell]
    slateNow = slateAt.startMs + 1000#
    slateModel = GuideBuildModel(demo, slateNow, span)
    slateState = { focus: { channelId: slateFocus.channelId, cellStartMs: slateFocus.cellStartMs, anchorMs: slateNow }, viewportStartMs: slateModel.originMs, firstVisibleRow: 0, onMenu: false }
    check("OK on a slate cell on air tunes its channel (Fire: a slate too)", GuideStateKey(slateModel, slateState, "OK", "synthetic-channel-3", slateNow).action.kind = "tune")
    ' GuideOkKind straight, on hand-built cells (Fire's selectCell: a cell on air now always tunes; otherwise only a programme does). The moment is 1000; a cell is on air when start <= now < end.
    okRows = [
        ["a later break", "break", 2000#, 3000#, "none"],
        ["a later unavailable cell", "unavailable", 2000#, 3000#, "none"],
        ["a break on air", "break", 500#, 1500#, "watch"],
        ["an unavailable cell on air", "unavailable", 500#, 1500#, "watch"],
        ["a programme whose end is exactly now (ended, still on the grid)", "program", 100#, 1000#, "watchChannel"],
        ["a slate whose end is exactly now", "slate", 100#, 1000#, "none"],
        ["a cell whose start is exactly now", "slate", 1000#, 2000#, "watch"],
        ["an ended slate", "slate", 100#, 900#, "none"],
        ["an ended break", "break", 100#, 900#, "none"],
        ["a later programme", "program", 2000#, 3000#, "watchChannel"]
    ]
    for each row in okRows
        check("OK kind: " + row[0], GuideOkKind({ kind: row[1], startMs: row[2], endMs: row[3] }, 1000#) = row[4])
    end for
    check("the hint on a slate on air says Watch", GuideHints(slateModel, slateState, "synthetic-channel-3", slateNow).ok = "OK  Watch")
    laterSlateNow = slateAt.startMs - 5000#
    check("OK on a later slate does nothing, and its hint says nothing", GuideStateKey(slateModel, slateState, "OK", "synthetic-channel-3", laterSlateNow).action.kind = "none" and GuideHints(slateModel, slateState, "synthetic-channel-3", laterSlateNow).ok = "")
    check("options closes the guide", GuideStateKey(demoModel, state, "options", "synthetic-channel-3", demoNow).action.kind = "close")
    check("an unknown key changes nothing", GuideStateKey(demoModel, state, "play", "synthetic-channel-3", demoNow).action.kind = "none")

    ' Refresh after the clock ticks: a focus that survives stays; one whose cell is gone re-opens on the playing cell.
    later = demoNow + 3600000#
    laterModel = GuideBuildModel(demo, later, span)
    refreshed = GuideStateRefresh(laterModel, moved.state, "synthetic-channel-3", later)
    check("refresh: a focus that still resolves is kept", GuideIndexOf(laterModel, refreshed.focus) <> invalid)
    broken = { focus: { channelId: "synthetic-channel-3", cellStartMs: 5#, anchorMs: 5# }, viewportStartMs: 0#, firstVisibleRow: 0, onMenu: false }
    check("refresh: a vanished cell re-opens on the playing cell", sameFocus(GuideStateRefresh(laterModel, broken, "synthetic-channel-3", later).focus, GuideInitialFocus(laterModel, "synthetic-channel-3", later)))
    on3 = GuideInitialFocus(demoModel, "synthetic-channel-3", demoNow)
    onCell = demoModel.rows[GuideIndexOf(demoModel, on3).row].cells[GuideIndexOf(demoModel, on3).cell]
    ended = onCell.endMs + 1000#
    followed = GuideStateRefresh(demoModel, GuideStateOf(on3, demoModel.originMs, 0, false), "synthetic-channel-3", ended, demoNow).focus
    check("refresh: a focus on a programme that ended goes to what is on now in its row", followed.channelId = "synthetic-channel-3" and followed.cellStartMs = onCell.endMs)
    check("refresh: without the last time it was seen on, the focus stays", sameFocus(GuideStateRefresh(demoModel, GuideStateOf(on3, demoModel.originMs, 0, false), "synthetic-channel-3", ended).focus, on3))
    other = GuideStateRefresh(laterModel, { focus: { channelId: "synthetic-channel-5", cellStartMs: 5#, anchorMs: 5# }, viewportStartMs: 0#, firstVisibleRow: 0, onMenu: false }, "synthetic-channel-3", later).focus
    check("refresh: a vanished cell stays on its own row", other.channelId = "synthetic-channel-5")
    check("refresh: the viewport never goes before the new origin", GuideStateRefresh(laterModel, moved.state, "synthetic-channel-3", later).viewportStartMs >= laterModel.originMs)

    ' The Back ladder at the scene level.
    check("scene back: the picture opens the guide", GuideSceneBack(false) = "openGuide")
    check("scene back: the guide takes its own ladder", GuideSceneBack(true) = "guideLadder")
    ' A Back this screen took acts once (Fire BackKey.kt v1.0.0): repeats and the release are consumed, nothing else is touched.
    check("live back: a first press acts", LiveBackStep(false, "back", true) = "act")
    check("live back: a repeat of a held press is swallowed", LiveBackStep(true, "back", true) = "swallow")
    check("live back: the release of a held press is consumed", LiveBackStep(true, "back", false) = "release")
    check("live back: a release with no press taken here is left alone (the guide closed on the press)", LiveBackStep(false, "back", false) = "act")
    check("live back: other keys are never swallowed", LiveBackStep(true, "up", true) = "act" and LiveBackStep(true, "OK", false) = "act" and LiveBackStep(true, "right", true) = "act")
    ' A held Back over info, banner, guide: press, repeat, repeat, release; then a fresh press acts again.
    held = false
    log = ""
    for each ev in [true, true, true, false, true]
        backAct = LiveBackStep(held, "back", ev)
        log = log + Left(backAct, 1)
        held = (backAct = "swallow") or (backAct = "act" and ev)
    end for
    check("live back: press, repeats, release, then a new press", log = "assra")

    ' Hints say what the keys do, so the exit is never a surprise.
    ' The description waits until the focus rests on a programme (Fire: restedOn).
    first = { channelId: "synthetic-channel-1", cellStartMs: 1000 }
    second = { channelId: "synthetic-channel-1", cellStartMs: 2000 }
    onFirst = GuideRestOn({ rested: invalid, pending: invalid }, first)
    again = GuideRestOn(onFirst, first)
    check("rest: a new cell hides its description and starts the wait, which a redraw does not restart", not onFirst.show and onFirst.timer = "start" and not again.show and again.timer = "")
    rested = { rested: onFirst.pending, pending: invalid }
    moved2 = GuideRestOn(rested, second)
    check("rest: a rested cell shows at once, and coming back to it cancels the other's wait", GuideRestOn(rested, first).show and moved2.timer = "start" and GuideRestOn(moved2, first).show and GuideRestOn(moved2, first).timer = "stop")
    check("rest: the channel box never waits", GuideRestOn(moved2, invalid).show and GuideRestOn(moved2, invalid).rested = invalid)
    check("hint: away from the playing cell", GuideHints(demoModel, moved.state, "synthetic-channel-3", demoNow).back = "Back  To what's playing")
    check("hint: on the playing cell Back opens the menu (Fire: guide_hint_open_menu)", GuideHints(demoModel, state, "synthetic-channel-3", demoNow).back = "Back  Open the menu")
    ' Fire's back hints (GuideHints.kt backHintOf, strings guide_hint_*): "To what's playing" away from the playing cell, "Open the menu" on it, "Exit live TV" from the menu, "Back to programmes" from the channel column (Fire's key cap is the right arrow: Right or Back).
    check("hint words: Fire's", GuideHintBackPlaying() = "Back  To what's playing" and GuideHintBackOpenMenu() = "Back  Open the menu" and GuideHintBackExit() = "Back  Exit live TV" and GuideHintBackPrograms() = "Right  Back to programmes")
    check("hint: on the menu", GuideHints(demoModel, backTwo.state, "synthetic-channel-3", demoNow).back = "Back  Exit live TV")
    check("hint: OK on the cell on air now watches", GuideHints(demoModel, state, "synthetic-channel-3", demoNow).ok = "OK  Watch")
    ' The menu: Channels, Settings, then Exit (where Back lands); Settings opens the sheet of its rows (Fire's GuideMenu.kt and GuideSettingsSheet.kt).
    menu = exitMenu
    check("menu: Back lands on Channels (Fire), and the Exit entry is the last one", GuideMenuItem(backTwo.state) = "channels" and GuideMenuItem(menu) = "exit")
    toSettings = GuideStateKey(demoModel, menu, "up", "synthetic-channel-3", demoNow)
    check("menu: Up moves to Settings", toSettings.state.onMenu and GuideMenuItem(toSettings.state) = "settings" and toSettings.action.kind = "none" and not GuideSettingsOpen(toSettings.state))
    check("menu: the hint says nothing for OK on Settings", GuideHints(demoModel, toSettings.state, "synthetic-channel-3", demoNow).ok = "")
    check("menu: Back on Settings still exits", GuideStateKey(demoModel, toSettings.state, "back", "synthetic-channel-3", demoNow).action.kind = "exit")
    backToExit = GuideStateKey(demoModel, toSettings.state, "down", "synthetic-channel-3", demoNow)
    check("menu: Down moves on to Exit, and OK exits", GuideMenuItem(backToExit.state) = "exit" and GuideStateKey(demoModel, backToExit.state, "OK", "synthetic-channel-3", demoNow).action.kind = "exit")
    check("menu: Right on Settings returns to the grid", not GuideStateKey(demoModel, toSettings.state, "right", "synthetic-channel-3", demoNow).state.onMenu)
    ' The Settings sheet: Libraries, Update library, User guide, Sign out.
    sheet = GuideStateKey(demoModel, toSettings.state, "OK", "synthetic-channel-3", demoNow)
    check("settings: OK on Settings opens the sheet on Libraries, and the guide stays", GuideSettingsOpen(sheet.state) and GuideMenuItem(sheet.state) = "libraries" and sheet.action.kind = "none")
    check("settings: OK on Libraries opens the Libraries screen", GuideStateKey(demoModel, sheet.state, "OK", "synthetic-channel-3", demoNow).action.kind = "libraries")
    check("settings: the hints say OK opens and Back closes, as Fire's", GuideHints(demoModel, sheet.state, "synthetic-channel-3", demoNow).ok = "OK  Open" and GuideHints(demoModel, sheet.state, "synthetic-channel-3", demoNow).back = "Back  Close")
    sheetBack = GuideStateKey(demoModel, sheet.state, "back", "synthetic-channel-3", demoNow)
    check("settings: Back returns to the menu on Settings, with no action", sheetBack.state.onMenu and not GuideSettingsOpen(sheetBack.state) and GuideMenuItem(sheetBack.state) = "settings" and sheetBack.action.kind = "none")
    check("settings: three Ups from Libraries reach Changing channel, Right returns to the grid", GuideMenuItem(upFrom(demoModel, sheet.state, 3, demoNow)) = "channelChange" and not GuideStateKey(demoModel, sheet.state, "right", "synthetic-channel-3", demoNow).state.onMenu)
    toUpdate = GuideStateKey(demoModel, sheet.state, "down", "synthetic-channel-3", demoNow)
    check("settings: Down from Libraries moves to Update library", GuideMenuItem(toUpdate.state) = "update" and GuideSettingsOpen(toUpdate.state) and toUpdate.action.kind = "none")
    check("settings: OK on Update library asks for an update and the sheet stays", GuideStateKey(demoModel, toUpdate.state, "OK", "synthetic-channel-3", demoNow).action.kind = "update" and GuideStateKey(demoModel, toUpdate.state, "OK", "synthetic-channel-3", demoNow).state.onMenu)
    check("settings: the hint says OK updates the library on Update library", GuideHints(demoModel, toUpdate.state, "synthetic-channel-3", demoNow).ok = "OK  Update")
    toSignOut = GuideStateKey(demoModel, toUpdate.state, "down", "synthetic-channel-3", demoNow)
    check("settings: Down from Update library moves to Sign out", GuideMenuItem(toSignOut.state) = "signOut" and toSignOut.action.kind = "none")
    check("settings: OK on Sign out asks to sign out", GuideStateKey(demoModel, toSignOut.state, "OK", "synthetic-channel-3", demoNow).action.kind = "signOut")
    check("settings: the hint says OK signs out on Sign out", GuideHints(demoModel, toSignOut.state, "synthetic-channel-3", demoNow).ok = "OK  Sign out")
    toGuide = GuideStateKey(demoModel, toSignOut.state, "down", "synthetic-channel-3", demoNow)
    check("settings: Down from Sign out moves to User guide", GuideMenuItem(toGuide.state) = "userGuide" and toGuide.action.kind = "none")
    check("settings: the hint says OK opens the user guide on User guide", GuideHints(demoModel, toGuide.state, "synthetic-channel-3", demoNow).ok = "OK  Open")
    check("settings: Back on User guide goes back to the menu", GuideMenuItem(GuideStateKey(demoModel, toGuide.state, "back", "synthetic-channel-3", demoNow).state) = "settings")
    guideOpen = GuideStateKey(demoModel, toGuide.state, "OK", "synthetic-channel-3", demoNow)
    check("settings: OK on User guide shows the QR screen and no action leaves the guide", GuideUserGuideShown(guideOpen.state) and guideOpen.action.kind = "none" and not GuideUserGuideShown(toGuide.state))
    check("user guide: every key but OK and Back is kept and does nothing", GuideUserGuideShown(GuideStateKey(demoModel, guideOpen.state, "down", "synthetic-channel-3", demoNow).state) and GuideUserGuideShown(GuideStateKey(demoModel, guideOpen.state, "right", "synthetic-channel-3", demoNow).state) and GuideStateKey(demoModel, guideOpen.state, "up", "synthetic-channel-3", demoNow).action.kind = "none")
    guideBack = GuideStateKey(demoModel, guideOpen.state, "back", "synthetic-channel-3", demoNow)
    guideOk = GuideStateKey(demoModel, guideOpen.state, "OK", "synthetic-channel-3", demoNow)
    check("user guide: Back and OK return to the sheet on its row, with no action", not GuideUserGuideShown(guideBack.state) and GuideSettingsOpen(guideBack.state) and GuideMenuItem(guideBack.state) = "userGuide" and guideBack.action.kind = "none" and GuideMenuItem(guideOk.state) = "userGuide" and not GuideUserGuideShown(guideOk.state))
    check("user guide: the screen survives a model refresh, and the hints say how to leave", GuideUserGuideShown(GuideStateRefresh(demoModel, guideOpen.state, "synthetic-channel-3", demoNow)) and GuideHints(demoModel, guideOpen.state, "synthetic-channel-3", demoNow).back = "Back  Back to the menu")
    check("settings: Down on User guide stays (no wrap)", GuideMenuItem(GuideStateKey(demoModel, toGuide.state, "down", "synthetic-channel-3", demoNow).state) = "userGuide")
    ' The model is refreshed every minute and by every lineup rebuild: the focused entry (and an open sheet) must survive it (the device showed the focus fall back to Exit when an update ended).
    refreshedMenu = GuideStateRefresh(demoModel, toUpdate.state, "synthetic-channel-3", demoNow)
    check("refresh: the focused Settings row (Update library) survives a model refresh, with the sheet open", refreshedMenu.onMenu and GuideSettingsOpen(refreshedMenu) and GuideMenuItem(refreshedMenu) = "update")
    check("refresh: every entry of the menu survives it", GuideMenuItem(GuideStateRefresh(demoModel, toSettings.state, "synthetic-channel-3", demoNow)) = "settings" and GuideMenuItem(GuideStateRefresh(demoModel, menu, "synthetic-channel-3", demoNow)) = "exit" and not GuideSettingsOpen(GuideStateRefresh(demoModel, toSettings.state, "synthetic-channel-3", demoNow)))
    brokenOnMenu = GuideStateOf({ channelId: "gone-channel", cellStartMs: 1# }, toUpdate.state.viewportStartMs, 0, true)
    brokenOnMenu.menuItem = "settings"
    check("refresh: a menu entry survives a refresh whose cell has vanished too", GuideMenuItem(GuideStateRefresh(demoModel, brokenOnMenu, "synthetic-channel-3", demoNow)) = "settings")
    check("refresh: a state that is not on the menu gains no menu entry", not GuideStateRefresh(demoModel, state, "synthetic-channel-3", demoNow).doesExist("menuItem"))
    staleItem = GuideStateWithChannel(state, false)
    staleItem.menuItem = "update"
    staleItem.settings = true
    check("refresh: a leftover menu entry on a state that is off the menu is not carried", not GuideStateRefresh(demoModel, staleItem, "synthetic-channel-3", demoNow).doesExist("menuItem") and not GuideStateRefresh(demoModel, staleItem, "synthetic-channel-3", demoNow).doesExist("settings"))
    check("band: Fire's four bands at their edges, none below 1", GuideBandOf(0) = invalid and GuideBandOf(1).role = "bandTots" and GuideBandOf(33).role = "bandTots" and GuideBandOf(34).role = "bandKids" and GuideBandOf(66).role = "bandKids" and GuideBandOf(67).role = "bandTeens" and GuideBandOf(99).role = "bandTeens" and GuideBandOf(100).flag = "ADULTS " + Chr(183) + " 100+" and GuideBandOf(950).role = "bandAdults")
    check("band: Adults has no stripe", GuideBandStripe(12) = "bandTots" and GuideBandStripe(120) = "" and GuideBandStripe(invalid) = "")
    banded = [{ number: 33 }, { number: 34 }, { number: 35 }, { number: 101 }]
    check("band: a rule where a band starts between two visible rows", GuideBandDivider(banded, 1, 0) = "bandKids" and GuideBandDivider(banded, 2, 0) = "" and GuideBandDivider(banded, 3, 0) = "bandAdults" and GuideBandDivider(banded, 1, 1) = "")
    check("menu: the menu is About, Channels, Settings, Exit, and the sheet Appearance, Changing channel, Family Mode and its cap, Libraries, Update library, Sign out, User guide", GuideUpdateChipOn() and GuideMenuItems().count() = 4 and GuideMenuItems()[2] = "settings" and GuideSettingsItems().count() = 8 and GuideSettingsItems()[2] = "familyMode" and GuideSettingsItems()[3] = "familyCap" and GuideSettingsItems()[4] = "libraries" and GuideSettingsItems()[7] = "userGuide")
    check("channel change: the filled dot is the stored choice's", GuideChannelChangeIndex("stan") = 0 and GuideChannelChangeIndex("snow") = 1)
    check("channel change: the row's words and the next value", GuideChannelChangeLabel("stan") = "Stand-by card" and GuideChannelChangeLabel("snow") = "Static" and GuideChannelChangeNext("stan", "OK") = "snow" and GuideChannelChangeNext("snow", "OK") = "stan" and GuideChannelChangeNext("stan", "left") = "stan" and GuideChannelChangeNext("snow", "left") = "stan" and GuideChannelChangeNext("stan", "right") = "snow" and GuideChannelChangeNext("snow", "right") = "snow")
    laid = GuideSettingsLayout(GuideSettingsItems(), false)
    check("settings: the rows sit under Fire's flags, in order", laid.flags.count() = 5 and laid.flags[0].text = "PICTURE" and laid.flags[1].text = "PLAYBACK" and laid.flags[2].text = "FAMILY MODE" and laid.flags[3].text = "LIBRARY" and laid.flags[4].text = "ACCOUNT" and laid.rows.appearance = 200 and laid.rows.channelChange = 308 and laid.rows.familyMode = 416 and laid.rows.familyCap = 484 and laid.rows.libraries = 592 and laid.rows.update = 660 and laid.rows.signOut = 768 and laid.hidden.doesExist("userGuide") and laid.syncY = invalid)
    updating = GuideSettingsLayout(GuideSettingsItems(), true)
    check("settings: the Update library line takes its own room under its row", updating.syncY = 724 and updating.rows.signOut = 876 and updating.hidden.doesExist("signOut"))
    scrolled = GuideSettingsLayout(GuideSettingsItems(), false, "userGuide")
    check("settings: a row below the room scrolls into it, and what leaves the top is not drawn", scrolled.rows.userGuide = 776 and not scrolled.hidden.doesExist("userGuide") and scrolled.hidden.doesExist("appearance") and scrolled.flags[0].text <> "PICTURE")
    locked = { on: true, cap: "tots", pinSet: true }
    open = { on: false, cap: "tots", pinSet: true }
    check("family: Change PIN shows only with a PIN set and the lock off", GuideSettingsItems(open)[4] = "changePin" and GuideSettingsItems(locked).count() = 8)
    check("family: on, the rows that could sidestep it are switched off and say why", GuideFamilyLocks(locked, "libraries") and GuideFamilyLocks(locked, "signOut") and GuideFamilyLocks(locked, "channels") and not GuideFamilyLocks(locked, "appearance") and not GuideFamilyLocks(open, "libraries") and GuideSettingsHelp("update", locked) = "Turn off Family Mode first")
    check("family: the Cap row's help leads with the channels the cap keeps", GuideSettingsHelp("familyCap", { on: false, cap: "kids", pinSet: true }) = "Channels 1 to 66: Tots and Kids. Changing the cap while Family Mode is on needs your PIN." and GuideFamilyCapChannels("tots") = "Channels 1 to 33." and GuideFamilyCapChannels("teens") = "Channels 1 to 99: Tots, Kids and Teens.")
    onColumn = GuideStateKey(demoModel, GuideStateOpen(demoModel, "synthetic-channel-3", demoNow), "left", "synthetic-channel-3", demoNow).state
    offered = GuideHints(demoModel, onColumn, "synthetic-channel-3", demoNow).ok
    onColumn.family = locked
    check("family: on, the channel column offers no About", offered = "OK  About this channel" and GuideHints(demoModel, onColumn, "synthetic-channel-3", demoNow).ok = "")
    lockedSheet = {}
    lockedSheet.append(sheet.state)
    lockedSheet.family = locked
    check("family: on, OK on Libraries does nothing", GuideStateKey(demoModel, lockedSheet, "OK", "synthetic-channel-3", demoNow).action.kind = "none")
    lockedSheet.menuItem = "familyMode"
    check("family: OK on its row asks for the change", GuideStateKey(demoModel, lockedSheet, "OK", "synthetic-channel-3", demoNow).action.kind = "familyMode")
    check("family: the cap moves without wrapping, and OK goes round", GuideFamilyCapNext("tots", "left") = "tots" and GuideFamilyCapNext("tots", "right") = "kids" and GuideFamilyCapNext("teens", "right") = "teens" and GuideFamilyCapNext("teens", "OK") = "tots" and GuideFamilyCapLabel("teens") = "Teens")
    helped = true
    for each row in GuideSettingsItems()
        helped = helped and GuideSettingsHelp(row) <> ""
    end for
    check("settings: every row has help, and the menu's entries none", helped and GuideSettingsHelp("about") = "")
    changeRow = upFrom(demoModel, sheet.state, 3, demoNow)
    for each key in ["OK", "left", "right"]
        changed = GuideStateKey(demoModel, changeRow, key, "synthetic-channel-3", demoNow)
        check("channel change: " + key + " on the row asks for the change and stays", changed.action.kind = "channelChange" and changed.action.key = key and GuideMenuItem(changed.state) = "channelChange" and GuideSettingsOpen(changed.state))
    end for
    check("menu: with the chip off the sheet is Appearance, Changing channel, Libraries, Sign out, User guide", GuideSettingsItemsFor(false).count() = 5 and GuideSettingsItemsFor(false)[3] = "signOut" and GuideSettingsItemsFor(true).count() = 6)
    onChange = upFrom(demoModel, sheet.state, 3, demoNow)
    onLook = GuideStateKey(demoModel, onChange, "up", "synthetic-channel-3", demoNow).state
    asked = GuideStateKey(demoModel, onLook, "OK", "synthetic-channel-3", demoNow)
    check("appearance: Up from Changing channel reaches it, and OK asks for the change and stays", GuideMenuItem(onLook) = "appearance" and asked.action.kind = "appearance" and GuideMenuItem(asked.state) = "appearance" and GuideSettingsOpen(asked.state))
    check("appearance: OK goes round, Left is Dark, Right is Light", GuideAppearanceNext("Dark", "OK") = "Light" and GuideAppearanceNext("Light", "OK") = "Dark" and GuideAppearanceNext("Light", "left") = "Dark" and GuideAppearanceNext("Dark", "right") = "Light")
    toChannels = GuideStateKey(demoModel, toSettings.state, "up", "synthetic-channel-3", demoNow)
    check("menu: Up from Settings moves to Channels", GuideMenuItem(toChannels.state) = "channels" and toChannels.action.kind = "none")
    check("menu: Down on Exit stays (no wrap)", GuideMenuItem(GuideStateKey(demoModel, menu, "down", "synthetic-channel-3", demoNow).state) = "exit")
    check("hint: OK on a later programme says Watch channel", GuideHints(demoModel, moved.state, "synthetic-channel-3", demoNow).ok = "OK  Watch channel")

    ' ---------------------------------------------------------------- the channel column and the channel box (reference ea9c698b, #777)
    boxNow = base + minutes(610)
    boxA = channelOf("ca", 5, base, [[600, 630, 1], [630, 660, 2], [660, 700, invalid]])
    boxA.identity = { kind: "starter", kid: true, ceiling: "G", personality: Chr(8220) + "Synthetic cartoons, all morning." + Chr(8221) }
    boxB = channelOf("cb", 6, base, [[600, 700, 3]])
    boxModel = GuideBuildModel(lineupOf(base, boxNow, [boxA, boxB]), boxNow, span)
    onA = GuideStateShowing(boxModel, GuideFocusOf("ca", base + minutes(600), boxNow, boxModel.originMs))
    check("column: the guide opens on the grid", not GuideIsOnChannel(onA))
    check("column: a state without the field is on the grid", not GuideIsOnChannel({ focus: invalid }))
    toColumn = GuideStateKey(boxModel, onA, "left", "ca", boxNow)
    check("column: Left from a row's first cell reaches the channel column", GuideIsOnChannel(toColumn.state) and toColumn.action.kind = "none")
    check("column: the focus keeps its row and cell", sameFocus(toColumn.state.focus, onA.focus))
    check("column: Left on the column stays", GuideIsOnChannel(GuideStateKey(boxModel, toColumn.state, "left", "ca", boxNow).state))
    check("column: Right returns to the cell", not GuideIsOnChannel(GuideStateKey(boxModel, toColumn.state, "right", "ca", boxNow).state))
    check("column: Back returns to the cell first", not GuideIsOnChannel(GuideStateKey(boxModel, toColumn.state, "back", "ca", boxNow).state) and not GuideStateKey(boxModel, toColumn.state, "back", "ca", boxNow).state.onMenu)
    tuned = GuideStateKey(boxModel, toColumn.state, "OK", "cb", boxNow)
    check("column: OK opens About this channel, as Fire", tuned.action.kind = "about" and tuned.action.channelId = "ca")
    down = GuideStateKey(boxModel, toColumn.state, "down", "ca", boxNow)
    check("column: Down moves to the next channel and stays on the column", GuideIsOnChannel(down.state) and down.state.focus.channelId = "cb")
    check("column: a refresh keeps the column", GuideIsOnChannel(GuideStateRefresh(boxModel, toColumn.state, "ca", boxNow)))
    onSecond = GuideStateKey(boxModel, onA, "right", "ca", boxNow)
    check("column: Left from a later cell moves to the cell before", not GuideIsOnChannel(GuideStateKey(boxModel, onSecond.state, "left", "ca", boxNow).state))
    columnHints = GuideHints(boxModel, toColumn.state, "cb", boxNow)
    check("column: the hints say OK opens About and Back returns", columnHints.ok = "OK  About this channel" and columnHints.back = "Right  Back to programmes")

    check("tag line: a personality without its quotation marks", GuideTagLine(boxA.identity) = "Synthetic cartoons, all morning.")
    check("tag line: a leftovers channel in the sheet's words", GuideTagLine({ kind: "leftovers", kid: false, ceiling: invalid, personality: invalid }) = "Plays what has no channel of its own")
    own = { kind: "custom", kid: false, ceiling: "PG", personality: invalid, rules: { sources: [{ kind: "genre", name: "Western" }, { kind: "genre", name: "Noir" }] } }
    check("tag line: a custom channel says its first What it plays row", GuideTagLine(own) = "Genres: Western, Noir")
    own.rules = { sources: [{ kind: "series", id: "s1" }] }
    check("tag line: picked shows are counted, never an ID", GuideTagLine(own) = "Shows: 1 chosen")
    own.delete("rules")
    check("tag line: a custom channel with no rules held says nothing", GuideTagLine(own) = "")
    film = { kind: "movie", year: 1984, runtimeMs: 5520000#, genres: ["Comedy", " ", "Crime", "Drama"] }
    check("facts: the first two genres follow the runtime", GuideMetaLine(film) = "1984 " + Chr(183) + " 1 h 32 min " + Chr(183) + " Comedy, Crime")
    check("facts: genres stand alone, and none adds nothing", GuideMetaLine({ kind: "episode", genres: ["Drama"] }) = "Drama" and GuideMetaLine({ kind: "episode", genres: [] }) = "")
    check("tag line: nothing to say", GuideTagLine({ kind: "custom", kid: false, ceiling: invalid, personality: invalid }) = "" and GuideTagLine(invalid) = "" and GuideTagLine({ kind: "starter", personality: " "" "" " }) = "")
    kidTags = GuideChannelTags(boxA.identity)
    check("tags: a kids channel leads with its ceiling, then the kind", kidTags.count() = 2 and kidTags[0] = "TOTS " + Chr(183) + " UP TO G" and kidTags[1] = "BUILT-IN")
    plainKid = GuideChannelTags({ kind: "starter", kid: true, ceiling: invalid })
    check("tags: TOTS alone with no ceiling", plainKid.count() = 2 and plainKid[0] = "TOTS")
    grownTags = GuideChannelTags({ kind: "leftovers", kid: false, ceiling: invalid })
    check("tags: a grown-up channel names its kind only", grownTags.count() = 1 and grownTags[0] = "EVERYTHING ELSE" and GuideChannelTags(invalid).count() = 0)
    check("minutes until: cut to the minute", GuideMinutesUntil(base + minutes(22) + 40000#, base + 59000#) = 22)
    check("minutes until: at least 1 before the end, 0 from it", GuideMinutesUntil(base + 10000#, base) = 1 and GuideMinutesUntil(base, base) = 0)

    sep = " " + Chr(183) + " "
    lineA = GuideOnNowLine(boxModel.rows[0], boxNow, -300)
    check("on now: the cell on air, the minutes left and what is next", GuideOnNowText(lineA) = "On now: Synthetic Movie" + sep + "20 min left" + sep + "Next: Synthetic Show at " + GuideClockText(base + minutes(630), -300))
    check("on now: a slate next reads Off air", GuideOnNowLine(boxModel.rows[0], base + minutes(640), -300).next = "Next: Off the air at " + GuideClockText(base + minutes(660), -300))
    check("on now: nothing follows, no Next", GuideOnNowLine(boxModel.rows[1], boxNow, -300).next = "")
    check("on now: nothing airs, no line", GuideOnNowLine(boxModel.rows[0], base + minutes(800), -300) = invalid and GuideOnNowText(invalid) = "")
    longLine = { onNow: "On now: " + String(70, "x"), minutesLeft: "5 min left", next: "Next: y at 1:00 PM" }
    longText = GuideOnNowText(longLine)
    check("on now: a long line drops Next and cuts the title, keeping the minutes", len(longText) <= GuideOnNowRoom() and longText.mid(len(longText) - 10) = "5 min left" and longText.instr("Next") = -1)
    breakB = blockOf(base + minutes(600), base + minutes(620), invalid, 0#)
    breakB.isBreak = true
    breakRow = GuideBuildModel(lineupOf(base, boxNow, [{ id: "cx", number: 9, name: "Synthetic cx", hidden: invalid, days: [{ n: 1#, startMs: base, endMs: base + 86400000#, blocks: [breakB, blockOf(base + minutes(620), base + minutes(625), invalid, 0#), blockOf(base + minutes(625), base + minutes(700), 1, 0#)] }] }]), boxNow, span).rows[0]
    check("on now: a break reads Station break", GuideOnNowLine(breakRow, boxNow, -300).onNow = "On now: Station break")

    channelBox = GuideChannelBoxFor(boxModel, toColumn.state.focus, boxNow, -300)
    check("box: CHANNEL n and the name", channelBox.channelLine = "CHANNEL 5" and channelBox.title = "Synthetic ca")
    ' The panel's tags, Fire's panelTagsOf: order, sizes by either side, the named sound layouts, and the two scores.
    bare = GuidePanelTags("PG", invalid)
    full = GuidePanelTags("PG", { videoWidth: 1920, videoHeight: 800, audioChannels: 6, hasSubtitles: true, criticRating: 85, communityRating: 7.45 })
    words = []
    for each tag in full
        words.push(tag.label + "|" + tag.text)
    end for
    check("panel tags: the rating alone until the server answers", bare.count() = 1 and bare[0].text = "PG" and GuidePanelTags("", invalid).count() = 0)
    check("panel tags: rating, picture, sound, CC, critics, audience", words.join(",") = "|PG,|HD,|5.1,|CC,Critics|85%,Audience|7.5")
    check("panel tags: a size class by either side", GuideResolutionTag(3840, 1600) = "4K" and GuideResolutionTag(1440, 1080) = "HD" and GuideResolutionTag(720, 480) = "SD" and GuideResolutionTag(invalid, invalid) = "")
    check("panel tags: an unnamed channel count and no subtitles draw nothing", GuidePanelTags("", { audioChannels: 3, hasSubtitles: false }).count() = 0)
    check("box: the tag line and the tags", channelBox.subtitle = "Synthetic cartoons, all morning." and channelBox.timeLine = "" and channelBox.boxTags.count() = 2 and channelBox.boxTags[0] = "TOTS " + Chr(183) + " UP TO G" and channelBox.boxTags[1] = "BUILT-IN")
    check("box: On now / Next", channelBox.overview = GuideOnNowText(lineA))
    plainBox = GuideChannelBoxFor(boxModel, GuideFocusOf("cb", base + minutes(600), boxNow, boxModel.originMs), boxNow, -300)
    check("box: a row with no identity has the name and what is on only", plainBox.subtitle = "" and plainBox.timeLine = "" and plainBox.overview <> "")

    ' ---------------------------------------------------------------- text
    clockRows = [
        ["4:55:23.457 (the old test moment)", 1760003723457#, -300, "4:55 AM"],
        ["4:55:45.457: rounding would say 4:56", 1760003745457#, -300, "4:55 AM"],
        ["4:55:59.999 is still 4:55", 1760003759999#, -300, "4:55 AM"],
        ["4:55:30.000 exactly (the rounding edge)", 1760003730000#, -300, "4:55 AM"],
        ["23:59:45 local: rounding made hour 24 and read 12:00 PM", 1760072385000#, -300, "11:59 PM"],
        ["23:59:59", 1760072399000#, -300, "11:59 PM"],
        ["23:59:59.999: a Float would round up to 1440 (hour 24, 12:00 PM)", 1760072399999#, -300, "11:59 PM"],
        ["11:59:59.999 AM", 1760115599999#, -300, "11:59 AM"],
        ["23:59:30 exactly", 1760072370000#, -300, "11:59 PM"],
        ["00:00:00 exactly", 1760072400000#, -300, "12:00 AM"],
        ["00:00:45", 1760072445000#, -300, "12:00 AM"],
        ["11:59:45 AM: rounding would say 12:00 PM", 1760115585000#, -300, "11:59 AM"],
        ["11:59:30 AM exactly", 1760115570000#, -300, "11:59 AM"],
        ["12:00:30 PM: rounding would say 12:01 PM", 1760115630000#, -300, "12:00 PM"],
        ["23:59:45 at +330", 1760120985000#, 330, "11:59 PM"],
        ["11:59:45 AM at +840", 1760133585000#, 840, "11:59 AM"]
    ]
    for each row in clockRows
        check("clock floors to the minute: " + row[0], GuideClockText(row[1], row[2]) = row[3])
    end for
    ' ---- the minute-aligned tick of the open guide's clock (a timer fires at the next minute boundary; the delay is 1 to 60000 ms, never 0) ----
    check("the guide clock tick is on", GuideClockTimerOn())
    delayRows = [["exactly on a minute: a whole minute, never 0", 1760003700000#, 60000#], ["1 ms past a minute", 1760003700001#, 59999#], ["30 s in", 1760003730000#, 30000#], ["59.999 s in: 1 ms", 1760003759999#, 1#], ["the next whole minute", 1760003760000#, 60000#], ["23:59:59.999 local", 1760072399999#, 1#], ["a fraction is not floored away: 4:55:23.457", 1760003723457#, 36543#]]
    for each row in delayRows
        check("next minute delay: " + row[0], GuideNextMinuteDelayMs(row[1]) = row[2])
    end for
    sweepOk = true
    sweepLands = true
    for stepMs = 0 to 130000 step 997
        probe = 1760003700000# + stepMs
        delay = GuideNextMinuteDelayMs(probe)
        if delay < 1# or delay > 60000#
            sweepOk = false
        end if
        if GuideFloorMod(probe + delay, 60000#) <> 0#
            sweepLands = false
        end if
    end for
    ' The timer's delay: the delay to the next minute with a 20 ms margin (GuideNextMinuteDelayMs is already at least 1 ms; the margin keeps a fire from landing back to back).
    clockDelayRows = [["on a boundary: a whole minute", 1760003700000#, 60000#], ["1 ms to go becomes the margin", 1760003759999#, 20#], ["19 ms to go becomes the margin", 1760003759981#, 20#], ["20 ms to go is 20", 1760003759980#, 20#], ["21 ms to go is 21", 1760003759979#, 21#], ["30 s in", 1760003730000#, 30000#]]
    for each row in clockDelayRows
        check("timer delay: " + row[0], GuideClockDelayMs(row[1]) = row[2])
    end for
    ' The tick of the open guide (Fire's nextTickDelayMs): the next minute, or the end of the nearest block in the viewport if that comes first, so a programme ending is seen when it ends; never under the 20 ms margin.
    tickNow = 1760000000000# - GuideFloorMod(1760000000000#, 60000#) + 10000#
    tickCell = { channelId: "t", startMs: tickNow - 600000#, endMs: tickNow + 30000#, kind: "program" }
    tickLater = { channelId: "t", startMs: tickNow + 30000#, endMs: tickNow + 2400000#, kind: "program" }
    tickModel = { originMs: tickNow - 600000#, endMs: tickNow + 7# * 3600000#, rows: [{ channelId: "t", number: 1, name: "T", cells: [tickCell, tickLater] }] }
    tickRows = [["a block ends 30 s ahead, before the minute (50 s): the block end", tickModel, tickNow - 600000#, tickNow, 30020#], ["the block ends after the minute: the minute", { originMs: tickNow, endMs: tickNow + 3600000#, rows: [{ channelId: "t", number: 1, name: "T", cells: [{ channelId: "t", startMs: tickNow - 1000#, endMs: tickNow + 600000#, kind: "program" }] }] }, tickNow, tickNow, 50000#], ["a block ending beyond the viewport does not count (viewport 90 min)", { originMs: tickNow, endMs: tickNow + 8# * 3600000#, rows: [{ channelId: "t", number: 1, name: "T", cells: [{ channelId: "t", startMs: tickNow + 2# * 3600000#, endMs: tickNow + 2# * 3600000# + 1000#, kind: "program" }] }] }, tickNow, tickNow, 50000#], ["a block that ended already does not count", tickModel, tickNow - 600000#, tickNow + 40000#, 10000#], ["a block ending in 5 ms is ticked 20 ms after its end (the margin is added, not only a floor)", tickModel, tickNow - 600000#, tickNow + 29995#, 25#], ["a block ending 700 ms into a second is ticked at the next whole second (the build reads whole seconds) and 20 ms after", { originMs: tickNow, endMs: tickNow + 3600000#, rows: [{ channelId: "t", number: 1, name: "T", cells: [{ channelId: "t", startMs: tickNow - 1000#, endMs: tickNow + 20700#, kind: "program" }] }] }, tickNow, tickNow, 21020#], ["no model: the minute", invalid, 0#, tickNow, 50000#], ["a model with no rows: the minute", { originMs: tickNow, endMs: tickNow + 3600000#, rows: [] }, tickNow, tickNow, 50000#]]
    for each row in tickRows
        check("tick delay: " + row[0], GuideNextTickDelayMs(row[1], row[2], row[3]) = row[4])
    end for
    ' A model that missed a block end (the tick woke early, or the task was busy): stale when a cell ended after the model's own moment and a build that reads whole seconds, at the clock's second, can already see it (the end rounded UP to a whole second). Seconds are built by Integer arithmetic.
    tickSeconds = 1759999990
    check("tick moment: the literal seconds are the moment's", tickNow = 1759999990000# and tickSeconds = 1759999990)
    staleOf = function(endOffsetMs as double) as object
        return { originMs: 1759999990000#, endMs: 1759999990000# + 3600000#, nowMs: 1759999990000#, rows: [{ channelId: "t", number: 1, name: "T", cells: [{ channelId: "t", startMs: 1759999990000# - 1000#, endMs: 1759999990000# + endOffsetMs, kind: "program" }] }] }
    end function
    staleRows = [["an end at 5 s: not stale at second 4", staleOf(5000#), 4, false], ["an end at 5 s: stale at second 5", staleOf(5000#), 5, true], ["only a 7.5 s end: not stale at second 7 (the end rounds up to 8)", staleOf(7500#), 7, false], ["only a 7.5 s end: stale at second 8", staleOf(7500#), 8, true], ["only an end at exactly 8000 ms: not stale at second 7", staleOf(8000#), 7, false], ["only an end at exactly 8000 ms: stale at second 8", staleOf(8000#), 8, true], ["an end at 7.001 s: stale only from second 8", staleOf(7001#), 7, false], ["a block that ended before the model's own moment is never stale", staleOf(-1000#), 20, false], ["a model with no nowMs is never stale", { rows: [] }, 20, false], ["no model", invalid, 20, false]]
    for each row in staleRows
        check("model stale: " + row[0], GuideModelStale(row[1], tickSeconds + row[2]) = row[3])
    end for
    ' The stale retry is capped (Fire has no retry; a task that never lands, or a result the gate drops, must not build the whole lineup every second): a second each, 5 tries, then the normal minute tick.
    retryRows = [["not stale: no retry", false, 0, 0#], ["stale, first try", true, 0, 1000#], ["stale, fourth try", true, 3, 1000#], ["stale, fifth try", true, 4, 1000#], ["stale, after 5 tries: stop", true, 5, 0#], ["stale, far past the cap: stop", true, 50, 0#], ["not stale after 5: no retry", false, 5, 0#]]
    for each row in retryRows
        check("stale retry: " + row[0], GuideStaleRetryDelayMs(row[1], row[2]) = row[3])
    end for
    ' The gate refuses a retry 20 ms after a rebuild (why the early-wake retry must come from the staleness check with no gap), and lets a gap of 0 through.
    check("rebuild due: a retry 20 ms after a rebuild is refused with the 5 s gap and let through with none", GuideRebuildDue(100000#, 100020#, 5000#) = false and GuideRebuildDue(100000#, 100020#, 0#) = true)
    check("tick delay: a clock that is not a time is a whole minute", GuideNextTickDelayMs(tickModel, 0#, 0# / 0#) = 60000#)
    ' Whether the model is rebuilt now: nothing before, a clock gone back, or at least the gap since the last rebuild (a guide tick 5 s, the 60 s timer's tick 50 s, so the two never rebuild twice together).
    rebuildRows = [["never rebuilt", invalid, 100000#, 5000#, true], ["4.999 s ago, gap 5 s", 95001#, 100000#, 5000#, false], ["exactly the gap ago", 95000#, 100000#, 5000#, true], ["10 s ago, gap 50 s", 90000#, 100000#, 50000#, false], ["60 s ago, gap 50 s", 40000#, 100000#, 50000#, true], ["the monotonic clock is behind the last rebuild", 200000#, 100000#, 5000#, true], ["a last rebuild that is not a time", "x", 100000#, 5000#, true]]
    for each row in rebuildRows
        check("rebuild due: " + row[0], GuideRebuildDue(row[1], row[2], row[3]) = row[4])
    end for
    ' The 60 s timer stops while the guide is open (the guide's tick rebuilds) and restarts when it closes so the next rebuild comes 60 s after the last one, never later: the time left of the 60 s, between 1 s and the whole 60 s.
    restartRows = [["never rebuilt", invalid, 100000#, 60000#], ["a rebuild 10 s ago", 90000#, 100000#, 50000#], ["a rebuild 59.5 s ago is not asked to fire at once", 40500#, 100000#, 1000#], ["a rebuild over 60 s ago", 30000#, 100000#, 1000#], ["the monotonic clock is behind the last rebuild", 200000#, 100000#, 60000#], ["not a time", "x", 100000#, 60000#]]
    for each row in restartRows
        check("tick restart: " + row[0], GuideTickRestartMs(row[1], row[2]) = row[3])
    end for
    check("rebuild due: the type name of a time may be roFloat (a Double read back from the scene) and is read by value, an unboxed Float is not a time", GuideIsTimeKind("roFloat") and GuideIsTimeKind("Double") and not GuideIsTimeKind("Float") and not GuideIsTimeKind("Integer") and not GuideIsTimeKind("String"))
    check("timer delay: a clock that is not a time is a whole minute", GuideClockDelayMs(0# / 0#) = 60000#)
    ' The scene sets the clock's seconds BEFORE the model: a state whose cell is gone re-opens on the cell on air at the NEW now (a stale now would land on the cell that just ended).
    rolloverAt = GuideIndexOf(demoModel, GuidePlayingFocus(demoModel, "synthetic-channel-3", demoNow))
    rolloverCell = demoModel.rows[rolloverAt.row].cells[rolloverAt.cell]
    vanished = GuideStateOf({ channelId: "synthetic-channel-3", cellStartMs: 5#, anchorMs: 5# }, demoModel.originMs, 0, false)
    afterEnd = rolloverCell.endMs + 1000#
    check("refresh with the new now re-opens on the cell on air then (the order onLineup sets seconds first)", GuideStateRefresh(demoModel, vanished, "synthetic-channel-3", afterEnd).focus.cellStartMs = rolloverCell.endMs)
    check("refresh with a stale now would stay on the cell that ended (why the seconds must come first)", GuideStateRefresh(demoModel, vanished, "synthetic-channel-3", demoNow).focus.cellStartMs = rolloverCell.startMs)
    check("next minute delay: always 1 to 60000 and always lands on a minute boundary (a sweep over 130 s in 997 ms steps)", sweepOk and sweepLands)
    big = 1000000000000000000#
    inf = big * big * big * big * big * big * big * big * big * big * big * big * big * big * big * big * big * big * big * big
    check("next minute delay: a clock that is not a time (infinity, NaN, a finite 1e144, 2^53) gives a whole minute, never 0 and never a stall", GuideNextMinuteDelayMs(inf) = 60000# and GuideNextMinuteDelayMs(inf - inf) = 60000# and GuideNextMinuteDelayMs(0# - inf) = 60000# and GuideNextMinuteDelayMs(big * big * big * big * big * big * big * big) = 60000# and GuideNextMinuteDelayMs(9007199254740992#) = 60000# and GuideNextMinuteDelayMs(9007199254740991#) = 59009#)
    check("clock: 10:05 PM", GuideClockText(base + minutes(22 * 60 + 5), -300) = "10:05 PM")
    check("clock: midnight is 12:00 AM", GuideClockText(base + minutes(1440), -300) = "12:00 AM")
    check("clock: noon is 12:00 PM", GuideClockText(base + minutes(12 * 60), -300) = "12:00 PM")
    check("clock: 12:59 AM", GuideClockText(base + minutes(59), -300) = "12:59 AM")
    check("clock: 1:00 AM has no leading zero", GuideClockText(base + minutes(60), -300) = "1:00 AM")
    check("clock: follows the offset", GuideClockText(base + minutes(22 * 60), 60) = "4:00 AM")
    ' Fire's ProgramText.slot: an en dash with spaces, the meridiem on the first time only when the two halves of the day differ (hour < 12 against not), always on the second.
    dash = " " + Chr(8211) + " "
    slotRows = [["both PM", 22 * 60, 23 * 60, "10:00" + dash + "11:00 PM"], ["both AM", 9 * 60, 9 * 60 + 30, "9:00" + dash + "9:30 AM"], ["AM into PM", 11 * 60 + 30, 12 * 60, "11:30 AM" + dash + "12:00 PM"], ["PM into the next AM", 23 * 60 + 30, 24 * 60, "11:30 PM" + dash + "12:00 AM"], ["midnight hour", 0, 30, "12:00" + dash + "12:30 AM"], ["noon hour", 12 * 60, 12 * 60 + 30, "12:00" + dash + "12:30 PM"], ["11:30 PM to 12:30 AM", 23 * 60 + 30, 24 * 60 + 30, "11:30 PM" + dash + "12:30 AM"]]
    for each row in slotRows
        check("range: " + row[0], GuideRangeText(base + minutes(row[1]), base + minutes(row[2]), -300) = row[3])
    end for
    ' Fire's slotOn: the weekday in front when the programme starts on another local day than now ("Tue 1:00 – 1:30 AM").
    check("range on: the same day has no weekday", GuideSlotOn(base + minutes(22 * 60), base + minutes(23 * 60), base + minutes(21 * 60), -300) = "10:00" + dash + "11:00 PM")
    check("range on: the next day names the weekday", GuideSlotOn(base + minutes(25 * 60), base + minutes(25 * 60 + 30), base + minutes(21 * 60), -300) = "Sun 1:00" + dash + "1:30 AM")
    check("range on: an earlier day names its weekday too", GuideSlotOn(base + minutes(-23 * 60), base + minutes(-23 * 60 + 30), base + minutes(21 * 60), -300) = "Fri 1:00" + dash + "1:30 AM")
    ' The episode line, as Fire's ProgramText.episodeLine: "S2 E5 · Title", "S2 · Title", "E5 · Title", the title alone with neither; none for a movie and for an episode with no series name.
    midDot = " " + Chr(183) + " "
    episodeRows = [["season and episode", { kind: "episode", seriesName: "Show", season: 2, episode: 5, title: "Title" }, "S2 E5" + midDot + "Title"], ["season only", { kind: "episode", seriesName: "Show", season: 2, episode: invalid, title: "Title" }, "S2" + midDot + "Title"], ["episode only", { kind: "episode", seriesName: "Show", season: invalid, episode: 5, title: "Title" }, "E5" + midDot + "Title"], ["neither number", { kind: "episode", seriesName: "Show", season: invalid, episode: invalid, title: "Title" }, "Title"], ["a movie", { kind: "movie", seriesName: invalid, season: invalid, episode: invalid, title: "Title" }, ""], ["an episode with no series name", { kind: "episode", seriesName: invalid, season: 1, episode: 1, title: "Title" }, ""], ["a double-digit season and episode", { kind: "episode", seriesName: "Show", season: 12, episode: 103, title: "Title" }, "S12 E103" + midDot + "Title"]]
    for each row in episodeRows
        check("episode line: " + row[0], GuideEpisodeLine(row[1]) = row[2])
    end for
    check("weekday: 2025-11-08 is a Saturday", GuideWeekdayText(base + minutes(60), -300) = "Sat")
    check("weekday: a day later is Sunday", GuideWeekdayText(base + minutes(1500), -300) = "Sun")
    check("weekday: epoch day 0 is Thursday", GuideWeekdayText(0#, 0) = "Thu")
    check("day delta: same day", GuideDayDelta(base + minutes(1400), base + minutes(100), -300) = 0)
    check("day delta: next day", GuideDayDelta(base + minutes(1441), base + minutes(100), -300) = 1)
    ticks = GuideTicks(origin, span90, -300)
    check("ticks: three for 90 minutes", ticks.count() = 3)
    check("ticks: text of the first", ticks[0].text = "10:00 PM" and ticks[0].atMs = origin)
    midTicks = GuideTicks(base + minutes(1410), span90, -300)
    check("ticks: the first after midnight names the day", midTicks[1].text = "Sun 12:00 AM" and midTicks[0].text = "11:30 PM" and midTicks[2].text = "12:30 AM")

    ' Banner for the playing channel.
    banner = GuideBannerFor(demo, demo.channels[2], demoNow, -300)
    ' The first visit's note (Fire's first_visit_title and first_visit_body, shown in the panel's place until the first key press; GuideFirstVisit.kt dismissesFirstVisitNote).
    check("first visit: the note's words are Fire's", GuideFirstVisitTitle() = "Here are your channels" and GuideFirstVisitBody() = "Choose one to watch, or press OK to keep watching this one.")
    check("first visit: a press dismisses the note, a release does not", GuideFirstVisitDismisses(true) and not GuideFirstVisitDismisses(false))
    notePanel = GuideFirstVisitPanel()
    check("first visit: the note replaces the panel: its title, the body in the overview, and nothing else", notePanel.title = GuideFirstVisitTitle() and notePanel.overview = GuideFirstVisitBody() and notePanel.channelLine = "" and notePanel.subtitle = "" and notePanel.timeLine = "" and not notePanel.onNow and not GuideHasProgress(notePanel.progress) and notePanel.timeStart = "" and notePanel.timeLeft = "" and notePanel.timeEnd = "")
    check("banner: number and name", banner.numberText = "03" and banner.name = "Synthetic Three")
    ' the banner's mark (Fire's ChannelMarkBox): the recipe key of a starter, the initials of the name alone; the number and name start 112 px further right
    markedChannel = channelOf("starter:sing-along", 8, base, [[0, 60, 1]])
    markedChannel.name = "Sing-Along Station"
    markedChannel.identity = { kind: "starter", kid: false, ceiling: invalid, personality: invalid }
    markedBanner = GuideBannerFor(lineupOf(base, now, [markedChannel]), markedChannel, base + minutes(10), -300)
    oddA = channelOf("odd-a", 8, base, [[0, 60, 1]])
    oddA.number = invalid
    oddB = channelOf("odd-b", 9, base, [[0, 60, 1]])
    oddB.number = "x"
    oddC = channelOf("odd-c", 10, base, [[0, 60, 1]])
    oddC.number = 8.5
    oddModel = GuideBuildModel(lineupOf(base, now, [oddC, oddB, oddA]), now, span)
    check("rows: a number that is not an integer is a whole number at the guide's boundary, so the model builds and sorts", oddModel.rows.count() = 3 and oddModel.rows[0].number = 0 and oddModel.rows[1].number = 0 and oddModel.rows[2].number = 8)
    check("banner: a starter's mark key and the initials of its name", markedBanner.markKey = "sing-along" and markedBanner.initials = "SS")
    check("banner: a channel with no identity has no mark key and still has initials", banner.markKey = invalid and banner.initials <> "")
    check("banner: the mark's shift is its 100 px box and the gap", GuideBannerMarkShift() = 112)
    plainLines = GuideDetailLines(0)
    shiftedLines = GuideDetailLines(GuideBannerMarkShift())
    check("detail lines: without the mark the channel line follows the station bug and ends at 916, the others at 1136", plainLines.channelLine.x = 296 and plainLines.channelLine.x + plainLines.channelLine.width = 916 and plainLines.title.x = 96 and plainLines.title.x + plainLines.title.width = 1136 and plainLines.subtitle.x + plainLines.subtitle.width = 1136)
    check("detail lines: with the mark they start 112 px right and keep the same right edges (the channel line stays clear of the clock at 936)", shiftedLines.channelLine.x = 208 and shiftedLines.channelLine.x + shiftedLines.channelLine.width = 916 and shiftedLines.title.x + shiftedLines.title.width = 1136 and shiftedLines.subtitle.x + shiftedLines.subtitle.width = 1136 and shiftedLines.channelLine.x + shiftedLines.channelLine.width < 936)
    check("banner: what is on", banner.title <> "" and instr(1, banner.title, "Synthetic") > 0)
    check("banner: a time range with Fire's en dash", instr(1, banner.rangeText, " " + Chr(8211) + " ") > 0)
    check("banner: progress is a fraction", banner.progress >= 0# and banner.progress < 1#)
    check("banner: says what is next, as Fire (Up next: title at time)", left(banner.nextText, 9) = "Up next: ")
    ' A programme exactly halfway: progress 0.5.
    halfway = channelOf("half", 1, base, [[1320, 1380, 1], [1380, 1440, 2]])
    halfBanner = GuideBannerFor(lineupOf(base, now, [halfway]), halfway, base + minutes(1350), -300)
    check("banner: progress at the halfway point", halfBanner.progress = 0.5)
    gapped = channelOf("gap", 1, base, [[1320, 1350, 1], [1380, 1410, 2]])
    coming = GuideUpNextBanner(lineupOf(base, now, [gapped]), gapped, base + minutes(1360), -300)
    check("up next: the programme after the break, with its slot and no minutes or progress", coming.label = "UP NEXT" and coming.title = "Synthetic Show" and coming.rangeText = GuideRangeText(base + minutes(1380), base + minutes(1410), -300) and coming.minutesLeft = "" and coming.progress = 0 and coming.nextText = "")
    check("up next: held until it begins", coming.holdMs = minutes(20))
    check("up next: nothing further, no banner", GuideUpNextBanner(lineupOf(base, now, [gapped]), gapped, base + minutes(1390), -300) = invalid)
    detail = GuideOffAirDetail(lineupOf(base, now, [gapped]), gapped, base + minutes(1360), -300)
    check("off air: the channel and its return time", detail = UCase(gapped.name) + " RETURNS AT " + GuideClockText(base + minutes(1360) + coming.holdMs, -300))
    check("off air: nothing further, no line", GuideOffAirDetail(lineupOf(base, now, [gapped]), gapped, base + minutes(1390), -300) = "")
    picked = lineupOf(base, now, [gapped])
    playingLabel = GuidePictureLabel(picked, gapped, base + minutes(1330), -300, "playing", invalid)
    check("picture label: now playing, with the number, name and title", playingLabel.lead = "Now playing:" and playingLabel.title = "Synthetic Movie" and playingLabel.number = "01" and playingLabel.name = gapped.name)
    check("picture label: a tune says Tuning in", GuidePictureLabel(picked, gapped, base + minutes(1330), -300, "tuning", invalid).lead = "Tuning in:")
    cardLabel = GuidePictureLabel(picked, gapped, base + minutes(1360), -300, "card", invalid)
    check("picture label: a card names what is up next", cardLabel.lead = "Up next:" and cardLabel.title = "Synthetic Show")
    alone = GuidePictureLabel(picked, gapped, base + minutes(1390), -300, "card", invalid)
    check("picture label: with nothing further the channel stands alone", alone.lead = "" and alone.title = "" and alone.name = gapped.name)
    ' On the air is a break: no show to name, so no lead either.
    breakLabel = GuidePictureLabel(picked, gapped, base + minutes(1360), -300, "playing", invalid)
    check("picture label: a slate names the channel alone", breakLabel.lead = "" and breakLabel.title = "")
    check("logo: the address, and none without a logo", GuideLogoUri("http://h:1/base", { owner: "o1", tag: "t1" }) = "http://h:1/base/Items/o1/Images/Logo?tag=t1&maxHeight=64" and GuideLogoUri("http://h:1", invalid) = "")
    wide = GuideLogoSize(2000, 50, false)
    small = GuideLogoSize(100, 30, false)
    plated = GuideLogoSize(128, 64, true)
    check("logo: shrunk to the box, never up, plated in Light", wide.width = 728 and wide.height = 18 and small.width = 100 and small.height = 30 and small.y = 17 and plated.height = 40 and plated.width = 80 and plated.plateWidth = 104 and plated.plateHeight = 64)
    check("banner: the next programme and its start", halfBanner.nextText = "Up next: Synthetic Show at 11:00 PM")
    check("banner: a title of 56 characters is whole in the Up next line", GuideNextTitle(String(56, "a")) = String(56, "a"))
    check("banner: a longer one is cut so the time stays", GuideNextTitle(String(55, "a") + " bc") = String(55, "a") + Chr(8230) and GuideNextTitle(String(54, "a") + " bcd") = String(54, "a") + Chr(8230))
    ' Fire's bannerFor passes every airing's slot unchanged and the banner always draws the slot, the minutes and the progress bar (BannerStrip / MetaLine / ProgressLine have no slate or break case); it titles only a programme with its info
    ' (titleOf(null) is null), so a slate, a station break and a removed programme have no banner title.
    slateBanner = GuideBannerFor(lineupOf(base, now, [slates]), slates, base + minutes(1450), -300)
    check("banner: a slate has no title, shows its slot and progress like any cell", slateBanner.title = "" and slateBanner.rangeText = GuideRangeText(base + minutes(1400), base + minutes(1470), -300) and Abs(slateBanner.progress - (minutes(1450) - minutes(1400)) / (minutes(1470) - minutes(1400))) < 0.000001)
    breakBanner = GuideBannerFor(lineupOf(base, now, [breaking]), breaking, base + minutes(1405), -300)
    check("banner: a station break has no title, shows its slot, and is halfway", breakBanner.title = "" and breakBanner.subtitle = "" and breakBanner.rangeText = GuideRangeText(base + minutes(1400), base + minutes(1410), -300) and Abs(breakBanner.progress - 0.5) < 0.000001)
    removedBanner = GuideBannerFor(lineupOf(base, now, [missing]), missing, base + minutes(1340), -300)
    check("banner: a removed programme has no title, shows its slot and progress", removedBanner.title = "" and removedBanner.subtitle = "" and removedBanner.rangeText = GuideRangeText(base + minutes(1320), base + minutes(1380), -300) and Abs(removedBanner.progress - 1# / 3#) < 0.000001)
    ' Fire's banner (BannerText.kt, CableBanner.kt): the channel number is two digits (channelNumber: %02d), the slot is followed by the minutes left counted by the clock's minutes (BannerText.minutesLeft: minutesUntil(end, max(now, start)), 1 min at the least), and
    ' the next line is "Up next: <title> at <time>" (program_next). Every airing has the minutes, a slate and a break too.
    numberRows = [[1, "01"], [3, "03"], [10, "10"], [99, "99"], [123, "123"]]
    for each row in numberRows
        check("banner number " + row[0].toStr() + " reads " + row[1], GuideBannerNumberText(row[0]) = row[1])
    end for
    check("banner: the halfway programme has 30 min left", halfBanner.minutesLeft = "30 min left")
    check("banner: a slate and a station break on air have their minutes left too", slateBanner.minutesLeft = "20 min left" and breakBanner.minutesLeft = "5 min left")
    endingBanner = GuideBannerFor(lineupOf(base, now, [halfway]), halfway, base + minutes(1380) - 30000#, -300)
    check("banner: 30 s before the end still says 1 min left (the at-least-1 rule)", endingBanner.minutesLeft = "1 min left")
    check("banner: how far in the viewer joined, in whole minutes, as Fire's BannerText.joined", GuideJoinedText(0#) = "Just started" and GuideJoinedText(59999#) = "Just started" and GuideJoinedText(60000#) = "1 min in" and GuideJoinedText(725000#) = "12 min in")
    check("banner: a slate and a station break have no joined text", slateBanner.joinedText = "" and breakBanner.joinedText = "" and markedBanner.joinedText = "10 min in")
    midBanner = GuideBannerFor(lineupOf(base, now, [halfway]), halfway, base + minutes(1320 + 10) + 40000#, -300)
    check("banner: a mid-minute now counts the clock's minutes (22:10:40 to 23:00 is 50 min left)", midBanner.minutesLeft = "50 min left")
    ' Fire collapses the title row when there is no title (the banner of a slate, a break or a removed programme): the subtitle moves up into it.
    ' A programme with a blank title and an episode line (a blank series name): the one case where the subtitle taking the title's place shows (a slate, a break and a removed cell have an empty subtitle).
    blankSeries = channelOf("blank", 12, base, [[1320, 1380, 4]])
    blankItems = testItems()
    blankItems[hid(4)] = { title: "An Episode", kind: "episode", seriesName: "", season: 1, episode: 2, runtimeMs: 0#, overview: "" }
    blankBanner = GuideBannerFor({ channels: [blankSeries], items: blankItems }, blankSeries, base + minutes(1340), -300)
    check("banner: a blank title with an episode line has no title row and a subtitle", blankBanner.title = "" and blankBanner.subtitle = "S1 E2 " + Chr(183) + " An Episode" and not GuideBannerHasTitle(blankBanner.title) and blankBanner.label = "NOW")
    ' A film's year stands where an episode line would (Fire's yearLine); an episode keeps its line.
    filmChannel = channelOf("film", 13, base, [[1320, 1380, 4]])
    filmItems = testItems()
    filmItems[hid(4)] = { title: "A Film", kind: "movie", seriesName: invalid, season: invalid, episode: invalid, year: 1984, runtimeMs: 0#, overview: "" }
    filmBanner = GuideBannerFor({ channels: [filmChannel], items: filmItems }, filmChannel, base + minutes(1340), -300)
    check("banner: a film's year takes the episode line's place", filmBanner.title = "A Film" and filmBanner.subtitle = "1984")
    check("banner: a film with no year has no second line, and an episode ignores a year", GuideBannerSubtitle({ kind: "movie", title: "A Film", year: invalid }) = "" and GuideBannerSubtitle({ kind: "episode", title: "Pilot", seriesName: "A Show", season: 1, episode: 1, year: 1984 }) = "S1 E1 " + Chr(183) + " Pilot")
    ' The panel's facts line and row places (Fire's metaLine and PanelSlot order).
    dot = " " + Chr(183) + " "
    check("facts: a film's year and runtime", GuideMetaLine({ kind: "movie", year: 1984, runtimeMs: 5520000# }) = "1984" + dot + "1 h 32 min")
    check("facts: an episode says its runtime only; whole hours and no runtime", GuideMetaLine({ kind: "episode", year: 1984, runtimeMs: 1320000# }) = "22 min" and GuideMetaLine({ kind: "movie", year: invalid, runtimeMs: 7200000# }) = "2 h" and GuideMetaLine({ kind: "movie", year: invalid, runtimeMs: 0# }) = "")
    episodeRows = GuidePanelRows(true, true, true)
    filmRows = GuidePanelRows(false, true, false)
    bareRows = GuidePanelRows(true, false, false)
    check("panel rows: the facts follow the episode line, take its place without one, and an absent row collapses", episodeRows.metaY = 216 and episodeRows.top = 260 and filmRows.metaY = 172 and filmRows.top = 216 and bareRows.top = 216)
    unlocked = { on: false, cap: "kids", pinSet: true }
    locked = { on: true, cap: "kids", pinSet: true }
    bare = { on: false, cap: "kids", pinSet: false }
    modeRow = function(family as object, key as string) as string
        todo = GuideFamilyRowStep(family, { kind: "familyMode", key: key })
        if todo.step = "pad" then return todo.purpose
        return todo.step
    end function
    check("family row: turning on needs a PIN to be set first, else none", modeRow(unlocked, "OK") = "on" and modeRow(unlocked, "right") = "on" and modeRow(unlocked, "left") = "none" and modeRow(bare, "OK") = "set" and modeRow(bare, "right") = "set")
    check("family row: turning off asks for the PIN, on OK and Left only", modeRow(locked, "OK") = "off" and modeRow(locked, "left") = "off" and modeRow(locked, "right") = "none")
    capOff = GuideFamilyRowStep(unlocked, { kind: "familyCap", key: "right" })
    capOn = GuideFamilyRowStep(locked, { kind: "familyCap", key: "right" })
    check("family row: a new cap is stored at once when off and asks for the PIN when on", capOff.step = "cap" and capOff.cap = "teens" and capOn.step = "pad" and capOn.purpose = "cap" and capOn.cap = "teens")
    check("family row: a cap that would not change does nothing", GuideFamilyRowStep({ on: true, cap: "teens", pinSet: true }, { kind: "familyCap", key: "right" }).step = "none")
    changing = GuideFamilyRowStep(locked, { kind: "changePin", key: "OK" })
    check("family row: Change PIN opens the pad", changing.step = "pad" and changing.purpose = "change")
    tagged = GuidePanelRows(true, true, true, true)
    check("panel rows: the rating tag sits under the facts and moves the rows below it", tagged.tagY = 260 and tagged.top = 300 and episodeRows.tagY = episodeRows.top)
    rated = GuideCellOf({ startMs: 0#, endMs: 10#, itemId: "a", isBreak: false }, "c", { a: { kind: "movie", title: "T", rating: "PG" } }, 0#, 10#)
    unrated = GuideCellOf({ startMs: 0#, endMs: 10#, itemId: "a", isBreak: false }, "c", { a: { kind: "movie", title: "T", rating: invalid } }, 0#, 10#)
    check("facts: a cell carries its item's rating, empty without one", rated.rating = "PG" and unrated.rating = "")
    ' The row is placed over measured widths (Fire's BannerRow and MetaLine at 2 px a dp).
    widths = { number: 40, name: 500, label: 60, episode: 300, tail: 250 }
    named = GuideBannerLayout(widths, true, true, true)
    check("banner layout: the name follows the number, at most 280 wide, and the column follows the name", named.nameX = 304 and named.nameWidth = 280 and named.titleX = 612)
    check("banner layout: Next keeps the right 560, the column stops before it", named.titleX + named.titleWidth = 1200)
    check("banner layout: label, episode, then slot and minutes on one line", named.episodeX = 672 and named.episodeWidth = 278 and named.tailX = 950 and named.tailWidth = 250)
    short = GuideBannerLayout({ number: 40, name: 100, label: 60, episode: 300, tail: 250 }, true, true, true)
    check("banner layout: a short name takes its own width", short.nameWidth = 100 and short.titleX = 432)
    logo = GuideBannerLayout(widths, false, true, false)
    check("banner layout: with a logo the column follows the number, and with no Next it runs to the edge", logo.titleX = 316 and logo.titleX + logo.titleWidth = 1792 and logo.episodeWidth = 300)
    long = GuideBannerLayout({ number: 40, name: 0, label: 60, episode: 2000, tail: 250 }, false, true, true)
    check("banner layout: the episode gives way first", long.tailWidth = 250 and long.tailX + long.tailWidth = 1200)
    untitled = GuideBannerLayout(widths, false, false, false)
    check("banner layout: no title, the meta line takes the middle", logo.metaY = 982 and untitled.metaY = 956)
    unmeasured = GuideBannerLayout({ number: invalid, name: "x", label: -1, episode: 0, tail: 0# / 0# }, true, true, false)
    check("banner layout: a width not laid out yet is its fallback", unmeasured.nameX = 296 and unmeasured.nameWidth = 280 and unmeasured.episodeX = unmeasured.titleX and unmeasured.tailWidth = 0 and GuideBannerWidth(10.2!, 0) = 11)
    unlaid = GuideBannerLayout({ number: 40, name: 0, label: 0, episode: 0, tail: 250 }, false, true, false, "NOW")
    check("banner layout: an unmeasured NOW still keeps the meta line off it", unlaid.tailX = unlaid.titleX + 37)
    check("banner layout: an unmeasured TUNING IN too", GuideBannerLayout({ number: 40, name: 0, label: 0, episode: 0, tail: 250 }, false, true, false, GuideTuningInLabel()).tailX = unlaid.titleX + 111)
    piece = { id: "p1", startMs: base, endMs: base + minutes(30) }
    change = GuideProgrammeChangeBanner({ numberText: "01", nextText: "Up next: X", title: "Dead", subtitle: "S1 E1" }, { p1: { title: "Cover" } }, piece, base + minutes(10), 0)
    check("programme change: the stand-in's title and label, the channel and Up next kept", change.label = "PROGRAMME CHANGE" and change.title = "Cover" and change.subtitle = "" and change.numberText = "01" and change.nextText = "Up next: X")
    check("programme change: the piece's own times", change.joinedText = "10 min in" and change.minutesLeft = "20 min left" and change.rangeText = GuideRangeText(piece.startMs, piece.endMs, 0) and change.progress > 0.33 and change.progress < 0.34)
    unknown = GuideProgrammeChangeBanner({ title: "Dead", subtitle: "S1 E1" }, invalid, piece, base, 0)
    check("programme change: a piece with no info has no title, never the dead programme's", unknown.title = "" and unknown.subtitle = "")
    block = { startMs: base, endMs: base + minutes(30), itemId: "p1" }
    keptOver = GuideKeptBlockBanner({ numberText: "01", nextText: "Up next: X", title: "Now on" }, { p1: { title: "Kept" } }, block, base + minutes(45), 0)
    check("kept banner: the block's own title and slot after it is over", keptOver.title = "Kept" and keptOver.label = "NOW" and keptOver.rangeText = GuideRangeText(block.startMs, block.endMs, 0) and keptOver.minutesLeft = "0 min left" and keptOver.progress = 1 and keptOver.numberText = "01" and keptOver.nextText = "Up next: X")
    keptOn = GuideKeptBlockBanner({ title: "Now on" }, invalid, block, base + minutes(10), 0)
    check("kept banner: a block still on counts down, and one with no info has no title", keptOn.title = "" and keptOn.minutesLeft = "20 min left")
    onCell = { kind: "program", startMs: base, endMs: base + minutes(30) }
    shown = { fromMs: base, toMs: base + minutes(30) }
    check("cell progress: filled up to now", GuideCellProgressPx(onCell, shown, base + minutes(10), 300) = 100 and GuideCellProgressPx(onCell, shown, base, 300) = 0)
    check("cell progress: none before it starts or once it ends", GuideCellProgressPx(onCell, shown, base - 1#, 300) = -1 and GuideCellProgressPx(onCell, shown, base + minutes(30), 300) = -1)
    check("cell progress: a paged grid shows an empty line", GuideCellProgressPx(onCell, { fromMs: base + minutes(20), toMs: base + minutes(30) }, base + minutes(10), 100) = 0)
    check("cell progress: a removed programme has one, a slate and a break none", GuideCellProgressPx({ kind: "unavailable", startMs: base, endMs: base + minutes(30) }, shown, base + minutes(15), 300) = 150 and GuideCellProgressPx({ kind: "slate", startMs: base, endMs: base + minutes(30) }, shown, base + minutes(15), 300) = -1 and GuideCellProgressPx({ kind: "break", startMs: base, endMs: base + minutes(30) }, shown, base + minutes(15), 300) = -1)
    check("now line: the see-through role by theme", GuideNowRailSpec("Dark") = "accent/59" and GuideNowRailSpec("Light") = "accent/99")
    up = GuideBannerPictureUp({ label: GuideTuningInLabel(), title: "T" })
    check("banner: the picture turns Tuning in to Now", up.label = "NOW" and up.title = "T")
    check("banner: any other label is left alone", GuideBannerPictureUp({ label: "NOW" }) = invalid and GuideBannerPictureUp({ label: "" }) = invalid and GuideBannerPictureUp(invalid) = invalid)
    check("banner title rule: only a non-empty text is a title (invalid and other types are not); Fire does not trim, so a whitespace-only title is a title", GuideBannerHasTitle("T") and not GuideBannerHasTitle("") and not GuideBannerHasTitle(invalid) and not GuideBannerHasTitle(5) and GuideBannerHasTitle(" "))
    ' The banner's bar fill is read defensively: a number from 0 to 1 is a fraction of the track, anything else (missing, a string, out of range, NaN) is no fill.
    fillRows = [["half", 0.5#, 832], ["empty", 0#, 0], ["full", 1#, 1664], ["a Float fraction", 0.25!, 416], ["above 1 is none", 1.5#, 0], ["below 0 is none", -0.5#, 0], ["invalid is none", invalid, 0], ["a string is none", "0.5", 0], ["NaN is none", 0# / 0#, 0]]
    for each row in fillRows
        check("banner fill: " + row[0], GuideBannerFill(row[1], 1664) = row[2])
    end for
    check("banner: nothing next when nothing follows", GuideBannerFor(lineupOf(base, now, [halfway]), halfway, base + minutes(1400), -300).nextText = "")
    nothing = GuideBannerFor(lineupOf(base, now, [halfway]), halfway, base + minutes(100), -300)
    check("banner: no block now is a blank card", nothing.title = "" and nothing.label = "" and nothing.numberText = "01" and nothing.minutesLeft = "")
    check("banner linger is 4 seconds (the reference's LiveTimings.bannerLinger)", GuideBannerLingerMs() = 4000)
    check("flip settle is 400 ms (the reference's LiveTimings.flipSettle)", GuideFlipSettleMs() = 400)

    ' Details of the focused cell.
    details = GuideDetailsFor(demoModel, state.focus, demoNow, -300)
    check("details: the overview of the item", GuideDetailsFor(demoModel, state.focus, demoNow, -300).overview = "A synthetic episode for the stand-in lineup.")
    check("details: a programme on now has its three-part time row, not a time line", details.onNow and details.timeLine = "" and details.timeStart <> "" and details.timeEnd <> "" and instr(1, details.timeLeft, " min left") > 0)
    check("details: channel line", instr(1, details.channelLine, "Synthetic Three") > 0 and left(details.channelLine, 1) = "3" and not details.channelLine.endsWith("Playing"))
    playingDetails = GuideDetailsFor(demoModel, state.focus, demoNow, -300, "synthetic-channel-3")
    check("details: the playing channel's line ends with Playing", playingDetails.channelLine.endsWith(Chr(183) + " Playing"))
    futureFocus = moved.state.focus
    futureDetails = GuideDetailsFor(demoModel, futureFocus, demoNow, -300)
    check("details: a later programme shows its slot, then Starts in N min (Fire's LaterTimes)", instr(1, futureDetails.timeLine, " " + Chr(8211) + " ") > 0 and instr(1, futureDetails.timeLine, "Starts in ") > 0 and instr(1, futureDetails.timeLine, "Starts in ") > instr(1, futureDetails.timeLine, Chr(8211)))
    gap = "  "
    check("details: a later programme today: the slot, then Starts in 60 min", detailsTimeLine("program", base + minutes(22 * 60), base + minutes(22 * 60 + 30), base + minutes(21 * 60)) = "10:00" + dash + "10:30 PM" + gap + "Starts in 60 min")
    check("details: tomorrow's programme leads with the weekday and counts past an hour", detailsTimeLine("program", base + minutes(25 * 60), base + minutes(25 * 60 + 30), base + minutes(21 * 60)) = "Sun 1:00" + dash + "1:30 AM" + gap + "Starts in 240 min")
    onNowDetails = detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", "one")
    check("panel: a programme on now has NOW, a progress fraction and the start, the minutes left and the end", onNowDetails.onNow and Abs(onNowDetails.progress - 0.5) < 0.000001 and onNowDetails.timeStart = "9:00 PM" and onNowDetails.timeLeft = "30 min left" and onNowDetails.timeEnd = "10:00 PM" and onNowDetails.timeLine = "")
    ' Fire gates the bar and the three-part row on a PROGRAMME on now (GuidePanel.kt 239 `onNow && cell.kind == CellKind.Program` for Progress, 315 for NowTimes); any other cell on air (a break, a removed programme) is LaterTimes: its slot, then "N min left".
    breakNowDetails = detailsOf("break", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", "one")
    check("panel: a station break on now says NOW, has no bar and no three-part row, and shows its slot then the minutes left", breakNowDetails.onNow and not GuideHasProgress(breakNowDetails.progress) and breakNowDetails.timeStart = "" and breakNowDetails.timeLine = GuideRangeText(base + minutes(21 * 60), base + minutes(22 * 60), -300) + "  30 min left")
    removedNowDetails = detailsOf("unavailable", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", "one")
    check("panel: a removed programme on now says NOW, has no bar and no three-part row, and shows its slot then the minutes left", removedNowDetails.onNow and not GuideHasProgress(removedNowDetails.progress) and removedNowDetails.timeStart = "" and removedNowDetails.timeLine = GuideRangeText(base + minutes(21 * 60), base + minutes(22 * 60), -300) + "  30 min left")
    ' The progress and the minutes left across the hour of a 21:00 to 22:00 programme.
    atStart = detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60), "one", "one")
    check("panel: at the start (now == startMs) the progress is 0 and 60 min are left", atStart.onNow and atStart.progress = 0# and atStart.timeLeft = "60 min left")
    nearEnd = detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(22 * 60) - 30000#, "one", "one")
    check("panel: 30 s before the end is still on now, almost full, and says 1 min left (the at-least-1 rule)", nearEnd.onNow and nearEnd.progress > 0.99# and nearEnd.progress < 1# and nearEnd.timeLeft = "1 min left")
    midMinute = detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 10) + 40000#, "one", "one")
    check("panel: a mid-minute now counts the clock's minutes (21:10:40 to 22:00 is 50 min left) and its progress is the exact fraction", midMinute.timeLeft = "50 min left" and Abs(midMinute.progress - (minutes(10) + 40000#) / minutes(60)) < 0.000001)
    ' The bar: the sentinel for "no bar" has a name, and the fill width is clamped to the track.
    check("progress: -1 is no bar, 0 to 1 is a bar", GuideNoProgress() = -1# and not GuideHasProgress(GuideNoProgress()) and GuideHasProgress(0#) and GuideHasProgress(1#) and not GuideHasProgress(-0.5#) and not GuideHasProgress(1.5#))
    check("progress: the fill width is the fraction of the track, clamped to 0 and the track", GuideProgressWidth(0.5#, 1040) = 520 and GuideProgressWidth(0#, 1040) = 0 and GuideProgressWidth(1#, 1040) = 1040 and GuideProgressWidth(-3#, 1040) = 0 and GuideProgressWidth(7#, 1040) = 1040 and GuideProgressWidth(0.999#, 1040) = 1038)
    check("panel: a programme on now is not 'Now:' text any more", instr(1, onNowDetails.timeLine, "Now") = 0)
    laterDetails = detailsOf("program", base + minutes(22 * 60), base + minutes(23 * 60), base + minutes(21 * 60), "one", "one")
    check("panel: a later programme is not on now, has no progress and no three-part row", not laterDetails.onNow and laterDetails.progress < 0# and laterDetails.timeStart = "" and laterDetails.timeLeft = "" and laterDetails.timeEnd = "")
    slateNowDetails = detailsOf("slate", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", "one")
    check("panel: a slate on now says NOW but has no progress bar and no three-part row (Fire: progress and times only for a programme)", slateNowDetails.onNow and slateNowDetails.progress < 0# and slateNowDetails.timeStart = "" and instr(1, slateNowDetails.timeLine, "30 min left") > 0)
    endedDetails = detailsOf("program", base + minutes(20 * 60), base + minutes(20 * 60 + 30), base + minutes(21 * 60), "one", "one")
    check("panel: an ended programme is not on now", not endedDetails.onNow and endedDetails.progress < 0#)
    atEndDetails = detailsOf("program", base + minutes(20 * 60), base + minutes(21 * 60), base + minutes(21 * 60), "one", "one")
    check("panel: a programme whose end is exactly now is not on now", not atEndDetails.onNow)
    ' Fire's channelLine: "3 · Name", and " · Playing" for the channel live TV is on.
    check("panel: the channel line is number, middle dot, name; Playing when it is the tuned channel", onNowDetails.channelLine = "1 " + Chr(183) + " One " + Chr(183) + " Playing" and detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", "other").channelLine = "1 " + Chr(183) + " One" and detailsOf("program", base + minutes(21 * 60), base + minutes(22 * 60), base + minutes(21 * 60 + 30), "one", invalid).channelLine = "1 " + Chr(183) + " One")
    check("panel: the channel box carries the same fields, all empty", GuideChannelBoxFor(demoModel, { channelId: "synthetic-channel-3", cellStartMs: 1#, anchorMs: 1# }, demoNow, -300).doesExist("onNow") = true and GuideChannelBoxFor(demoModel, invalid, demoNow, -300).progress < 0#)
    check("details: an ended programme still on the grid shows its slot alone", detailsTimeLine("program", base + minutes(20 * 60), base + minutes(20 * 60 + 30), base + minutes(21 * 60)) = "8:00" + dash + "8:30 PM")
    ' "Starts in N min" counts as Fire's ProgramText.minutesUntil does: both times cut to the minute, at least 1 (not the seconds rounded up).
    startAt = 1760000000000# - GuideFloorMod(1760000000000#, 60000#) + 30# * 60000# + 40000#
    startCell = { channelId: "starts", startMs: startAt, endMs: startAt + 1800000#, shownStartMs: startAt, shownEndMs: startAt + 1800000#, clippedStart: false, clippedEnd: false, kind: "program", itemId: "i", title: "T", subtitle: "", overview: "" }
    startModel = { originMs: startAt, endMs: startAt + 7# * 3600000#, rows: [{ channelId: "starts", number: 1, name: "S", cells: [startCell] }] }
    startFocus = { channelId: "starts", cellStartMs: startAt, anchorMs: startAt }
    startRows = [["10 s past the minute, 30 min 30 s away: the clock minute difference is 30 (ceil would say 31)", startAt - 30# * 60000# - 30000#, "Starts in 30 min"], ["same minute, 5 s away: at least 1", startAt - 5000#, "Starts in 1 min"], ["next minute, 50 s away: 1", startAt - 50000#, "Starts in 1 min"], ["exactly 10 minutes before a slot that starts 40 s into its minute: 10", startAt - 10# * 60000#, "Starts in 10 min"], ["50 min 40 s away: the clock minute difference is 50 (ceil would say 51)", startAt - 50# * 60000# - 40000#, "Starts in 50 min"]]
    for each row in startRows
        check("starts in: " + row[0], GuideTimeLineEnd(GuideDetailsFor(startModel, startFocus, row[1], -300).timeLine, len(row[2])) = row[2])
    end for
    ' Fire's words for a slate, a break and a removed programme (strings guide_off_air, guide_station_break, guide_unavailable, program_off_air_until, guide_empty).
    check("words: off the air, station break, removed, and the empty guide", GuideOffAirText() = "Off the air" and GuideStationBreak() = "Station break" and GuideRemovedText() = "Removed" and GuideEmptyText() = "Nothing on the guide yet")
    slateCell = { channelId: "one", startMs: base + minutes(22 * 60), endMs: base + minutes(23 * 60), shownStartMs: base + minutes(22 * 60), shownEndMs: base + minutes(23 * 60), clippedStart: false, clippedEnd: false, kind: "slate", itemId: invalid, title: "OFF THE AIR", subtitle: "", overview: "" }
    slateModel2 = { originMs: slateCell.startMs, endMs: slateCell.endMs + 3600000#, rows: [{ channelId: "one", number: 1, name: "One", cells: [slateCell] }] }
    slateFocus2 = { channelId: "one", cellStartMs: slateCell.startMs, anchorMs: slateCell.startMs }
    slateOn = GuideDetailsFor(slateModel2, slateFocus2, base + minutes(22 * 60 + 20), -300)
    check("details: a slate's title is Off the air until its end (Fire's cellTitle)", slateOn.title = "Off the air until 11:00 PM")
    check("details: a slate on now shows its slot then the minutes left", slateOn.timeLine = GuideRangeText(slateCell.startMs, slateCell.endMs, -300) + "  40 min left")
    slateLater = GuideDetailsFor(slateModel2, slateFocus2, base + minutes(21 * 60), -300)
    check("details: a later slate shows its slot then Starts in N min", slateLater.timeLine = GuideRangeText(slateCell.startMs, slateCell.endMs, -300) + "  Starts in 60 min")
    slateEnded = GuideDetailsFor(slateModel2, slateFocus2, base + minutes(23 * 60 + 5), -300)
    check("details: a slate that ended shows its slot alone", slateEnded.timeLine = GuideRangeText(slateCell.startMs, slateCell.endMs, -300))
    slateAtEnd = GuideDetailsFor(slateModel2, slateFocus2, slateCell.endMs, -300)
    check("details: a slate whose end is exactly now has ended: its slot alone, no minutes left", slateAtEnd.timeLine = GuideRangeText(slateCell.startMs, slateCell.endMs, -300))
    removedCell = { channelId: "two", startMs: slateCell.startMs, endMs: slateCell.endMs, shownStartMs: slateCell.startMs, shownEndMs: slateCell.endMs, clippedStart: false, clippedEnd: false, kind: "unavailable", itemId: "gone", title: "Removed", subtitle: "", overview: "" }
    removedModel = { originMs: slateCell.startMs, endMs: slateCell.endMs + 3600000#, rows: [{ channelId: "two", number: 2, name: "Two", cells: [removedCell] }] }
    check("details: a removed programme's title is Removed", GuideDetailsFor(removedModel, { channelId: "two", cellStartMs: removedCell.startMs, anchorMs: removedCell.startMs }, base + minutes(22 * 60 + 20), -300).title = "Removed")
    check("details: no focus is an empty panel", GuideDetailsFor(demoModel, invalid, demoNow, -300).title = "")
    ' ---- the guide over an empty lineup (a refused load): no cell to focus, and the menu row still reaches Libraries and Sign out ----
    emptyModel = GuideBuildModel({ channels: [], items: {} }, demoNow, GuideWindowSpanMs())
    emptyOpen = GuideStateOpen(emptyModel, "", demoNow)
    check("an empty lineup builds a model with no rows and opens with nothing focused", emptyModel.rows.count() = 0 and emptyOpen.focus = invalid and emptyOpen.onMenu = false)
    emptyMenu = GuideStateKey(emptyModel, emptyOpen, "back", "", demoNow)
    check("empty: the first Back goes to the menu, exits nothing", emptyMenu.state.onMenu = true and emptyMenu.action.kind = "none")
    emptyHints = GuideHints(emptyModel, GuideStateOpen(emptyModel, "", demoNow), "", demoNow)
    goneColumn = GuideStateOf({ channelId: "gone-channel", cellStartMs: 1#, anchorMs: 1# }, demoModel.originMs, 0, false)
    goneColumn.onChannel = true
    check("hint: on the channel column whose focus is not on the grid, Back still goes to the programmes (Fire's backHintOf keys on the column alone) and OK says nothing", GuideHints(demoModel, goneColumn, "synthetic-channel-3", demoNow).back = "Right  Back to programmes" and GuideHints(demoModel, goneColumn, "synthetic-channel-3", demoNow).ok = "")
    check("hint: the empty guide (nothing focused) says Back opens the menu", emptyHints.back = "Back  Open the menu" and emptyHints.ok = "")
    ' With no grid Fire's Back opens its menu on Settings, where the libraries are chosen again: here Settings, never Exit.
    check("empty: the menu opens on Settings, and OK there opens the sheet instead of leaving", GuideMenuItem(emptyMenu.state) = "settings" and GuideSettingsOpen(GuideStateKey(emptyModel, emptyMenu.state, "OK", "", demoNow).state))
    check("fresh empty menu: the hint says nothing for OK, and a refresh keeps it on Settings", GuideHints(emptyModel, emptyMenu.state, "", demoNow).ok = "" and GuideMenuItem(GuideStateRefresh(emptyModel, emptyMenu.state, "", demoNow)) = "settings")
    check("hint text: a sheet joins only what it says, without the guide key; the grid keeps its three pairs", GuideHintText({ ok: "", back: "Back  Exit live TV", close: "" }) = "Back  Exit live TV" and GuideHintText({ ok: "OK  Next", back: "Back  Close", close: "" }) = "OK  Next    Back  Close" and GuideHintText({ ok: "OK  Watch", back: "Back  Open the menu", close: "*  Hide guide" }) = "OK  Watch          Back  Open the menu          *  Hide guide")
    emptySheet = GuideStateKey(emptyModel, emptyMenu.state, "OK", "", demoNow)
    emptySign = GuideStateKey(emptyModel, GuideStateKey(emptyModel, emptySheet.state, "down", "", demoNow).state, "down", "", demoNow)
    check("empty: the sheet opens on Libraries, and Down reaches Sign out", GuideMenuItem(emptySheet.state) = "libraries" and GuideMenuItem(emptySign.state) = "signOut")
    check("empty: OK on Libraries and on Sign out do those", GuideStateKey(emptyModel, emptySheet.state, "OK", "", demoNow).action.kind = "libraries" and GuideStateKey(emptyModel, emptySign.state, "OK", "", demoNow).action.kind = "signOut")
    check("empty: Back on the menu exits, and Back on the sheet returns to the menu", GuideStateKey(emptyModel, emptyMenu.state, "back", "", demoNow).action.kind = "exit" and GuideMenuItem(GuideStateKey(emptyModel, emptySheet.state, "back", "", demoNow).state) = "settings")

    ' ---------------------------------------------------------------- the marks on the rows (Fire GuideRow.markKey and initials)
    starterCh = channelOf("starter:sing-along", 8, base, [[0, 60, 1]])
    starterCh.name = "Sing-Along Station"
    starterCh.identity = { kind: "starter", kid: false, ceiling: invalid, personality: invalid }
    twinCh = channelOf("starter:spooky", 76, base, [[0, 60, 1]])
    twinCh.name = "Spooky Sleepover"
    twinCh.identity = { kind: "starter", kid: false, ceiling: invalid, personality: invalid }
    leftCh = channelOf("leftovers:odds-and-ends", 199, base, [[0, 60, 1]])
    leftCh.name = "Odds & Ends"
    leftCh.identity = { kind: "leftovers", kid: false, ceiling: invalid, personality: invalid }
    plainCh = channelOf("custom-1", 650, base, [[0, 60, 1]])
    plainCh.name = "My Mix"
    markModel = GuideBuildModel(lineupOf(base, base, [twinCh, plainCh, leftCh, starterCh]), base, span)
    check("marks: a starter row's key is its recipe key", markModel.rows[0].markKey = "sing-along" and markModel.rows[1].markKey = "spooky")
    check("marks: a leftovers row's key is its recipe key", markModel.rows[2].markKey = "odds-and-ends")
    check("marks: a row with no identity has no key (it shows initials)", markModel.rows[3].markKey = invalid)
    check("marks: the initials are worked out over the whole model (the clash goes to the higher number)", markModel.rows[0].initials = "SS" and markModel.rows[1].initials = "Sp")
    check("marks: every row has initials", markModel.rows[2].initials = "OE" and markModel.rows[3].initials = "MM")
    hiddenModel = GuideBuildModel(lineupOf(base, base, [starterCh, { id: "x", number: 4, name: "Sing Song", hidden: "EmptyToday", days: [] }]), base, span)
    check("marks: a hidden channel with a LOWER number is no row and takes no initials (the visible one keeps SS)", hiddenModel.rows.count() = 1 and hiddenModel.rows[0].initials = "SS")

    ' Short runs: ten-minute shorts are 164 px each at 90 minutes across 1476 px.
    px = GuideGridWidthPx() / GuideViewportSpanMs()
    name = "A Synthetic Cartoon Hour"
    shorts = []
    for n = 0 to 5
        shorts.push(runCell(base, n * 5, n * 5 + 5, name))
    end for
    shorts.append([runCell(base, 30, 60, name), runCell(base, 65, 70, "Other Short Film"), runCell(base, 75, 80, "Other Short Film")])
    runs = GuideShortRuns(shorts, px)
    check("runs: cut titles back to back are one run; a cell wide enough, another title or a gap ends it", runs.count() = 1 and runs[0].first = 0 and runs[0].last = 5 and runs[0].count = 6)
    check("runs: a short title that fits is left alone", GuideShortRuns([runCell(base, 0, 20, "Short"), runCell(base, 20, 40, "Short")], px).count() = 0)
    lined = [runCell(base, 0, 20, "A Very Long Synthetic Series Name"), runCell(base, 20, 40, "A Very Long Synthetic Series Name")]
    lined[0].subtitle = "S1 E1"
    lined[1].subtitle = "S1 E2"
    check("runs: cells that draw an episode line keep their own titles", GuideShortRuns(lined, px).count() = 0)
    span = GuideViewportSpanMs()
    label = GuideRunLabel(runs[0], shorts, base, span, px, invalid)
    check("runs: the label spans the run", Abs(label.x - 14) < 1 and Abs(label.room - 460) < 1 and label.title = name and label.count = " " + Chr(183) + " 6" and label.titleWidth = 0)
    label = GuideRunLabel(runs[0], shorts, base, span, px, shorts[3].startMs)
    check("runs: a focused cell leaves the label the wider side, the title cut to keep the count whole", Abs(label.x - 14) < 1 and Abs(label.room - 214) < 1 and Abs(label.titleWidth - (214 - 52)) < 1)
    label = GuideRunLabel(runs[0], shorts, base, span, px, shorts[1].startMs)
    check("runs: and the side after it when that is wider", Abs(label.x - 178) < 1)
    label = GuideRunLabel(runs[0], shorts, base + minutes(5), span, px, invalid)
    check("runs: a run that began before the view says so", label <> invalid and label.title = "< " + name)
    check("runs: a part with no room for the count and some title has no label", GuideRunLabel(runs[0], shorts, base + minutes(20), span, px, invalid) = invalid)
    check("runs: out of view, no label", GuideRunLabel(runs[0], shorts, base + minutes(45), span, px, invalid) = invalid)

    ' The guide with no libraries (GuideOverlay's shownModel): an empty model, on which no key tunes, opens a channel or names About.
    bare = GuideBuildModel({ channels: [], items: {} }, demoNow, GuideWindowSpanMs())
    bareState = GuideStateOpen(bare, "synthetic-channel-3", demoNow)
    check("an empty model opens with no row", bare.rows.count() = 0)
    check("OK and the arrows do nothing on it", GuideStateKey(bare, bareState, "OK", "synthetic-channel-3", demoNow).action.kind = "none" and GuideStateKey(bare, bareState, "up", "synthetic-channel-3", demoNow).action.kind = "none" and GuideStateKey(bare, bareState, "right", "synthetic-channel-3", demoNow).action.kind = "none")
    ' A watched channel that left the lineup (Fire's departure).
    left = [{ id: "a", number: 3 }, { id: "b", number: 7 }]
    check("neighbour: the next higher number", GuideNeighbourOf(left, 5).id = "b")
    check("neighbour: else the next lower, not the lowest", GuideNeighbourOf(left, 9).id = "b")
    check("neighbour: none with nothing left", GuideNeighbourOf([], 9) = invalid)
    check("neighbour: only a lower or only a higher one", GuideNeighbourOf([left[0]], 9).id = "a" and GuideNeighbourOf([left[1]], 1).id = "b")
    check("neighbour: a channel that took the number, when it is the only one", GuideNeighbourOf([left[1]], 7).id = "b")
    check("a listed channel is found", GuideListsChannel(left, "a") and not GuideListsChannel(left, "c"))
    gone = { id: "c", shown: false }
    onAir = { channelId: "c", blockEndMs: 5000# }
    check("departure: another channel is not held", GuideDepartStep(gone, "a", onAir, 1000#) = "none" and GuideDepartStep(invalid, "c", onAir, 1000#) = "none")
    check("departure: its show plays out", GuideDepartStep(gone, "c", onAir, 4999#) = "none")
    check("departure: then the card", GuideDepartStep(gone, "c", onAir, 5000#) = "card" and GuideDepartStep(gone, "c", invalid, 0#) = "card")
    check("departure: after the card, the move", GuideDepartStep({ id: "c", shown: true }, "c", invalid, 0#) = "move")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' A programme cell of `title` from `fromMin` to `toMin` after `base`.
function runCell(base as double, fromMin as integer, toMin as integer, title as string) as object
    startMs = base + minutes(fromMin)
    endMs = base + minutes(toMin)
    return { startMs: startMs, endMs: endMs, shownStartMs: startMs, shownEndMs: endMs, kind: "program", title: title, subtitle: "" }
end function

' The state `count` Up presses above `state`.
function upFrom(model as object, state as object, count as integer, nowMs as double) as object
    for i = 1 to count
        state = GuideStateKey(model, state, "up", "synthetic-channel-3", nowMs).state
    end for
    return state
end function

' The details panel's time line of a one-cell model (a hand-built cell of `kind`) at `nowMs`, local offset -300.
function detailsTimeLine(kind as string, startMs as double, endMs as double, nowMs as double) as string
    cell = { channelId: "one", startMs: startMs, endMs: endMs, shownStartMs: startMs, shownEndMs: endMs, clippedStart: false, clippedEnd: false, kind: kind, itemId: "i", title: "T", subtitle: "", overview: "" }
    model = { originMs: startMs, endMs: endMs + 3600000#, rows: [{ channelId: "one", number: 1, name: "One", cells: [cell] }] }
    return GuideDetailsFor(model, { channelId: "one", cellStartMs: startMs, anchorMs: startMs }, nowMs, -300).timeLine
end function

' The last `count` characters of `text`.
function GuideTimeLineEnd(text as string, count as integer) as string
    return text.mid(len(text) - count)
end function

' The details of a one-cell model (a hand-built cell of `kind`) at `nowMs`, local offset -300, with `playingId` the tuned channel (or invalid).
function detailsOf(kind as string, startMs as double, endMs as double, nowMs as double, channelId as string, playingId as dynamic) as object
    cell = { channelId: channelId, startMs: startMs, endMs: endMs, shownStartMs: startMs, shownEndMs: endMs, clippedStart: false, clippedEnd: false, kind: kind, itemId: "i", title: "T", subtitle: "", overview: "" }
    model = { originMs: startMs, endMs: endMs + 3600000#, rows: [{ channelId: channelId, number: 1, name: "One", cells: [cell] }] }
    return GuideDetailsFor(model, { channelId: channelId, cellStartMs: startMs, anchorMs: startMs }, nowMs, -300, playingId)
end function
