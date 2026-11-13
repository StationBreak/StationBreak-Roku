' Headless test for src/source/ui/DemoLineup.bs: the deterministic stand-in lineup. Real-sized timestamps (about 1.76e12 ms, far past
' 32 bits) are used throughout. Prints one FAIL line per failed check and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function channelNumbered(lineup as object, number as integer) as object
    for each channel in lineup.channels
        if channel.number = number
            return channel
        end if
    end for
    return invalid
end function

' Every block of a channel, days in order.
function allBlocks(channel as object) as object
    blocks = []
    for each day in channel.days
        for each block in day.blocks
            blocks.push(block)
        end for
    end for
    return blocks
end function

function contiguous(channel as object) as boolean
    blocks = allBlocks(channel)
    for index = 1 to blocks.count() - 1
        if blocks[index].startMs <> blocks[index - 1].endMs
            return false
        end if
    end for
    return true
end function

sub main()
    m.total = 0
    m.failed = 0
    ' 2025-11-08 22:17 at UTC-5: local midnight is 1762578000000, and now is 22 h 17 min after it.
    midnight = 1762578000000#
    nowMs = midnight + 80220000#
    lineup = DemoLineup(nowMs, -300)
    again = DemoLineup(nowMs, -300)
    check("deterministic: the same input gives the same lineup", FormatJson(lineup) = FormatJson(again))
    check("five channels, numbered 1 to 5", lineup.channels.count() = 5)
    check("the lineup carries nowMs", lineup.nowMs = nowMs)

    ' The days start at the local midnight of the day holding now, and cover two days (the window crosses midnight).
    first = channelNumbered(lineup, 1)
    check("two days per channel", first.days.count() = 2)
    check("day 1 starts at local midnight", first.days[0].startMs = midnight)
    check("day 1 ends where day 2 starts", first.days[0].endMs = first.days[1].startMs)
    check("day 2 is 24 hours", first.days[1].endMs - first.days[1].startMs = 86400000#)
    check("the first day is 24 hours", first.days[0].endMs - first.days[0].startMs = 86400000#)

    ' The same wall clock on another day gives the same shape, shifted by whole days.
    nextDay = DemoLineup(nowMs + 86400000#, -300)
    check("a day later the days move by one day", channelNumbered(nextDay, 1).days[0].startMs = midnight + 86400000#)
    check("a day later the first block has the same length", channelNumbered(nextDay, 1).days[0].blocks[0].endMs - channelNumbered(nextDay, 1).days[0].blocks[0].startMs = first.days[0].blocks[0].endMs - first.days[0].blocks[0].startMs)
    ' A different offset moves the local midnight.
    east = DemoLineup(nowMs, 60)
    check("the offset picks the local midnight", channelNumbered(east, 1).days[0].startMs = 1762560000000# + 86400000# - 3600000#)

    for each channel in lineup.channels
        if type(channel.hidden) = "Invalid"
            check("channel " + channel.number.toStr() + " blocks are contiguous", contiguous(channel))
            check("channel " + channel.number.toStr() + " covers both days", allBlocks(channel)[0].startMs = midnight and allBlocks(channel).peek().endMs = midnight + 172800000#)
        end if
    end for

    ' Mixed lengths: at least a 15 minute, a 30 minute and a 150 minute programme.
    lengths = {}
    for each channel in lineup.channels
        for each block in allBlocks(channel)
            if type(block.itemId) <> "Invalid"
                lengths[((block.endMs - block.startMs) \ 60000#).toStr()] = true
            end if
        end for
    end for
    check("a 15 minute programme", lengths.doesExist("15"))
    check("a 30 minute programme", lengths.doesExist("30"))
    check("a 150 minute programme", lengths.doesExist("150"))

    ' Started before the guide window: window starts at 22:00, channel 1 has a programme from 20:30 to 23:00.
    origin = midnight + 79200000#
    startedBefore = false
    for each block in allBlocks(first)
        if block.startMs < origin and block.endMs > origin and type(block.itemId) <> "Invalid"
            startedBefore = true
        end if
    end for
    check("a programme started before the window", startedBefore)

    ' Crossing midnight: channel 2 has one programme in two blocks (end of day 1, start of day 2) of the same item, the second
    ' picking the media up where the first stopped.
    second = channelNumbered(lineup, 2)
    lastOfDayOne = second.days[0].blocks.peek()
    firstOfDayTwo = second.days[1].blocks[0]
    check("midnight: same item across the day edge", type(lastOfDayOne.itemId) <> "Invalid" and lastOfDayOne.itemId = firstOfDayTwo.itemId)
    check("midnight: the second block continues the media", firstOfDayTwo.mediaStartOffsetMs = lastOfDayOne.mediaStartOffsetMs + (lastOfDayOne.endMs - lastOfDayOne.startMs))
    check("midnight: the first block ends exactly at midnight", lastOfDayOne.endMs = midnight + 86400000#)

    ' A slate gap on channel 3, and a slate that itself crosses midnight.
    third = channelNumbered(lineup, 3)
    slates = 0
    for each block in allBlocks(third)
        if type(block.itemId) = "Invalid"
            slates = slates + 1
            check("a slate has offset 0", block.mediaStartOffsetMs = 0)
        end if
    end for
    check("channel 3 has slate blocks", slates >= 2)

    ' The empty channel: hidden, with no blocks, as the engine hands one over.
    empty = channelNumbered(lineup, 4)
    check("channel 4 is hidden", (type(empty.hidden) = "String" or type(empty.hidden) = "roString") and empty.hidden = "EmptyToday")
    check("channel 4 has no blocks", allBlocks(empty).count() = 0)

    ' A programme running past the 7 hour window end: channel 5 has a block spanning origin + 7 h.
    windowEnd = origin + 25200000#
    spansEnd = false
    for each block in allBlocks(channelNumbered(lineup, 5))
        if block.startMs < windowEnd and block.endMs > windowEnd
            spansEnd = true
        end if
    end for
    check("a programme runs past the window end", spansEnd)

    ' Every block's item is in the items table, and the titles are plainly synthetic.
    for each channel in lineup.channels
        for each block in allBlocks(channel)
            if type(block.itemId) <> "Invalid"
                check("item known: " + block.itemId, lineup.items.doesExist(block.itemId))
            end if
        end for
    end for
    synthetic = true
    for each id in lineup.items
        if instr(1, lineup.items[id].title, "Synthetic") = 0
            synthetic = false
        end if
    end for
    check("every title says Synthetic", synthetic)
    names = true
    for each channel in lineup.channels
        if instr(1, channel.name, "Synthetic") = 0
            names = false
        end if
    end for
    check("every channel name says Synthetic", names)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
