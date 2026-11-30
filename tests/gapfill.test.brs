' Headless tests of source/core/GapFill.bs, against the reference's GapFillTest (94c4c413): the longest programme that fits, never excluded or repeated, the same pieces whatever the pool's order, the tie broken by channel and
' slot start, the exclusions, and the reference's pinned order for a fixed channel and slot. Synthetic ids only.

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

function entry(n as integer, mins as integer) as object
    return { id: hid(n), runtimeMs: minutes(mins) }
end function

function ids(pieces as object) as object
    out = []
    for each piece in pieces
        out.push(piece.itemId)
    end for
    return out
end function

function sameList(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if a[i] <> b[i]
            return false
        end if
    end for
    return true
end function

function pickFrom(pool as object, gapMinutes as integer, exclude as object, channel as string, at as double) as object
    return GapFillPick(channel, pool, at, at + minutes(gapMinutes), exclude)
end function

sub main()
    m.total = 0
    m.failed = 0
    start = 1760000000000#
    channel = "laughs"

    ' ---- the reference's tests ----
    pool = [entry(1, 50), entry(2, 45), entry(3, 30), entry(4, 10)]
    pieces = pickFrom(pool, 60, [], channel, start)
    check("the longest that fits, then the next longest that fits what is left", sameList(ids(pieces), [hid(1), hid(4)]))
    check("the pieces lie end to end from the slot's start and end with the gap", pieces[0].startMs = start and pieces[0].endMs = start + minutes(50) and pieces[1].startMs = pieces[0].endMs and pieces[1].endMs = start + minutes(60))
    check("nothing fits: no pieces", pickFrom([entry(1, 22), entry(2, 45)], 20, [], channel, start).count() = 0)
    four = [entry(1, 10), entry(2, 10), entry(3, 10), entry(4, 10)]
    excluded = pickFrom(four, 120, [hid(2), hid(3)], channel, start)
    check("never an excluded item, never one twice, though more time is left", excluded.count() = 2 and GapFillHas(ids(excluded), hid(1)) and GapFillHas(ids(excluded), hid(4)))
    nine = []
    for n = 1 to 9
        nine.push(entry(n, 20))
    end for
    reversed = []
    for n = 9 to 1 step -1
        reversed.push(entry(n, 20))
    end for
    rotated = []
    for n = 5 to 9
        rotated.push(entry(n, 20))
    end for
    for n = 1 to 4
        rotated.push(entry(n, 20))
    end for
    check("the same inputs give the same pieces whatever the pool's order", sameList(ids(pickFrom(nine, 60, [], channel, start)), ids(pickFrom(reversed, 60, [], channel, start))) and sameList(ids(pickFrom(nine, 60, [], channel, start)), ids(pickFrom(rotated, 60, [], channel, start))) and sameList(ids(pickFrom(nine, 60, [], channel, start)), ids(pickFrom(nine, 60, [], channel, start))))
    twenty = []
    for n = 1 to 20
        twenty.push(entry(n, 30))
    end for
    byChannel = {}
    for each letter in ["a", "b", "c", "d", "e", "f", "g", "h"]
        byChannel[pickFrom(twenty, 30, [], "ch-" + letter, start)[0].itemId] = true
    end for
    bySlot = {}
    for i = 0 to 7
        bySlot[pickFrom(twenty, 30, [], channel, start + minutes(30 * i))[0].itemId] = true
    end for
    check("another channel breaks a tie another way", byChannel.count() > 1)
    check("another slot start breaks a tie another way", bySlot.count() > 1)
    five = [entry(1, 30), entry(2, 30), entry(3, 30), entry(4, 30), entry(5, 30)]
    exclusions = GapFillExclusions(five, [hid(1), hid(2), hid(3), hid(4)], hid(9), [hid(2)])
    check("the exclusions are the gone id, the items with no row and the fix's pieces", exclusions.count() = 3 and GapFillHas(exclusions, hid(9)) and GapFillHas(exclusions, hid(5)) and GapFillHas(exclusions, hid(2)))

    ' ---- the reference's pinned order: channel "pinned-channel", slot 1760000000000, eight 30-minute items, a 90-minute gap ----
    eight = []
    for n = 1 to 8
        eight.push(entry(n, 30))
    end for
    pinned = pickFrom(eight, 90, [], "pinned-channel", 1760000000000#)
    check("the pinned order is the reference's (4, 7, 1)", sameList(ids(pinned), [hid(4), hid(7), hid(1)]))

    ' ---- edges ----
    check("a gap of 0 or less, a pool that is not a list, and runtimes of 0 give nothing", GapFillPick(channel, pool, start, start, []).count() = 0 and GapFillPick(channel, pool, start, start - 5#, []).count() = 0 and GapFillPick(channel, invalid, start, start + 60000#, []).count() = 0 and pickFrom([{ id: hid(1), runtimeMs: 0# }], 60, [], channel, start).count() = 0)
    exact = pickFrom([entry(1, 60)], 60, [], channel, start)
    check("a programme that exactly fills the gap fits, and one a millisecond over does not", exact.count() = 1 and GapFillPick(channel, [{ id: hid(1), runtimeMs: minutes(60) + 1# }], start, start + minutes(60), []).count() = 0)
    check("the ms of a slot start become the 8 bytes the hash takes, least significant first", GapFillMsToU64(0#)[0] = 0 and GapFillMsToU64(255#)[0] = 255 and GapFillMsToU64(256#)[1] = 1 and GapFillMsToU64(16777216#)[3] = 1 and GapFillMsToU64(4294967296#)[4] = 1 and GapFillMsToU64(1760000000000#)[0] = 0 and GapFillMsToU64(1760000000000#)[5] = 1)
    check("a channel id that is ASCII is its own bytes and a non-ASCII one is UTF-8", GapFillUtf8("ab")[0] = 97 and GapFillUtf8("ab").count() = 2 and GapFillUtf8("é").count() = 2)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
