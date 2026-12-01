' Headless tests of source/core/GapFill.bs. The Kotlin-sourced vector is the reference's pinned order (GapFillTest.kt lines 95 to 104 at 94c4c413). The base and key vectors, the UTF-8 bytes and the pre-1970 case were computed by an INDEPENDENT Python
' implementation of the same formulas (FNV-1a 64, SplitMix64, UTF-8): there is no JVM here, so they check this arithmetic and are NOT Kotlin-sourced. The rest follows the reference's tests: the longest programme that fits, never excluded or repeated, the
' same pieces whatever the pool's order, the tie broken by channel and slot start, the exclusions. Synthetic ids only.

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

function allBytes(list as object) as boolean
    for each b in list
        if b < 0 or b > 255
            return false
        end if
    end for
    return true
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
    return GapFillPick(channel, pool, at, at + minutes(gapMinutes), GapFillSet(exclude))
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
    check("never an excluded item, never one twice, though more time is left", excluded.count() = 2 and GapFillSet(ids(excluded)).doesExist(hid(1)) and GapFillSet(ids(excluded)).doesExist(hid(4)))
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
    exclusions = GapFillExclusions(five, GapFillSet([hid(1), hid(2), hid(3), hid(4)]), hid(9), GapFillSet([hid(2)]))
    check("the exclusions are the gone id, the items with no row and the fix's pieces", exclusions.count() = 3 and exclusions.doesExist(hid(9)) and exclusions.doesExist(hid(5)) and exclusions.doesExist(hid(2)))

    ' ---- the reference's pinned order: channel "pinned-channel", slot 1760000000000, eight 30-minute items, a 90-minute gap ----
    eight = []
    for n = 1 to 8
        eight.push(entry(n, 30))
    end for
    pinned = pickFrom(eight, 90, [], "pinned-channel", 1760000000000#)
    check("the pinned order is the reference's (4, 7, 1)", sameList(ids(pinned), [hid(4), hid(7), hid(1)]))

    ' ---- edges ----
    check("a gap of 0 or less, a pool that is not a list, and runtimes of 0 give nothing", GapFillPick(channel, pool, start, start, {}).count() = 0 and GapFillPick(channel, pool, start, start - 5#, {}).count() = 0 and GapFillPick(channel, invalid, start, start + 60000#, {}).count() = 0 and pickFrom([{ id: hid(1), runtimeMs: 0# }], 60, [], channel, start).count() = 0)
    exact = pickFrom([entry(1, 60)], 60, [], channel, start)
    check("a programme that exactly fills the gap fits, and one a millisecond over does not", exact.count() = 1 and GapFillPick(channel, [{ id: hid(1), runtimeMs: minutes(60) + 1# }], start, start + minutes(60), {}).count() = 0)
    ' ---- the arithmetic, against an independent Python computation (not Kotlin-sourced) ----
    vectors = [
        ["pinned-channel", 1760000000000#, "99f02d2fde07aeec", "4ab1d299df179a96", "c7b7e337f93c43c4"],
        ["laughs", 1760003723457#, "a4ea725cfedb343e", "3ebca1aa1f2daa97", "c323524d1b768046"],
        ["chaîne-é", 1760003723457#, "4467a305efe39bbf", "1d2488984c84c813", "67f0bdf15a6f9600"],
        ["emoji-" + Chr(55357) + Chr(56832), 1760003723457#, "d84239d39366868f", "3d424809c82ec65c", "582df2f3158ff857"],
        ["日本-ch", 1759999999999#, "ab360502f26800ed", "35a1a04a2fbbe355", "0b78176289bf183e"],
        ["neg", -1#, "27529401728b3fca", "8a81e361e0b85510", "762d52ce038261cd"]
    ]
    for each row in vectors
        vbase = GapFillBase(row[0], row[1])
        check("base for " + row[0].len().toStr() + " chars at " + Str(row[1]).trim() + " is " + row[2], U64ToHex(vbase) = row[2])
        check("key of the first id for the same base is " + row[3], U64ToHex(GapFillKey(vbase, hid(1))) = row[3])
        check("key of id 12345 for the same base is " + row[4], U64ToHex(GapFillKey(vbase, hid(12345))) = row[4])
    end for

    ' ---- the slot start as 8 bytes, least significant first (the low 24 bits matter: 1760003723457 has non-zero low bytes) ----
    check("small whole numbers", GapFillMsToU64(0#)[0] = 0 and GapFillMsToU64(255#)[0] = 255 and GapFillMsToU64(256#)[1] = 1 and GapFillMsToU64(16777216#)[3] = 1 and GapFillMsToU64(4294967296#)[4] = 1)
    stamp = GapFillMsToU64(1760003723457#)
    check("1760003723457 is the bytes 193, 144, 101, 200, 153, 1, 0, 0 (non-zero low 24 bits)", sameList(stamp, [193, 144, 101, 200, 153, 1, 0, 0]))
    check("a fraction is floored: 5.9 is 5 and 1760003723457.75 is 1760003723457", GapFillFloor(5.9#) = 5# and GapFillFloor(1760003723457.75#) = 1760003723457# and GapFillFloor(0#) = 0# and GapFillFloor(-0.5#) = -1# and GapFillFloor(-3#) = -3#)
    check("a fractional slot start gives the same base as its floor", U64ToHex(GapFillBase("laughs", 1760003723457.9#)) = U64ToHex(GapFillBase("laughs", 1760003723457#)))
    check("a fractional runtime does not leave a sliver: 30.9 minutes in a gap of exactly its floor fits", GapFillPick("laughs", [{ id: hid(1), runtimeMs: minutes(30) + 0.9# }], start, start + minutes(30), {}).count() = 1 and GapFillPick("laughs", [{ id: hid(1), runtimeMs: minutes(30) + 0.9# }], start, start + minutes(30), {})[0].endMs = start + minutes(30))
    check("a pre-1970 slot start wraps like Long.toULong: -1 is all ones", GapFillMsToU64(-1#)[0] = 255 and GapFillMsToU64(-1#)[7] = 255 and GapFillMsToU64(-256#)[0] = 0 and GapFillMsToU64(-256#)[1] = 255)
    ' ---- the 2^24 neighbourhood: a device takes a Float (24 bits) for Int()/CInt() of a Double, so 16777217 would read 16777216 (the exact floor and byte split never go through one) ----
    u64Rows = [[16777215#, [255, 255, 255, 0, 0, 0, 0, 0]], [16777216#, [0, 0, 0, 1, 0, 0, 0, 0]], [16777217#, [1, 0, 0, 1, 0, 0, 0, 0]], [16777218#, [2, 0, 0, 1, 0, 0, 0, 0]], [33554431#, [255, 255, 255, 1, 0, 0, 0, 0]], [33554433#, [1, 0, 0, 2, 0, 0, 0, 0]], [4294967295#, [255, 255, 255, 255, 0, 0, 0, 0]], [4294967296#, [0, 0, 0, 0, 1, 0, 0, 0]], [4294967297#, [1, 0, 0, 0, 1, 0, 0, 0]], [1760003723457#, [193, 144, 101, 200, 153, 1, 0, 0]], [1760003723458#, [194, 144, 101, 200, 153, 1, 0, 0]], [4503599627370495#, [255, 255, 255, 255, 255, 255, 15, 0]], [-16777217#, [255, 255, 255, 254, 255, 255, 255, 255]], [-16777218#, [254, 255, 255, 254, 255, 255, 255, 255]]]
    for each row in u64Rows
        check("the bytes of " + Str(row[0]).trim() + " are exact", sameList(GapFillMsToU64(row[0]), row[1]))
    end for
    floorRows = [[16777215.9#, 16777215#], [16777216.5#, 16777216#], [16777217.5#, 16777217#], [33554431.99#, 33554431#], [4294967297.5#, 4294967297#], [1760003723457.99#, 1760003723457#], [-16777216.5#, -16777217#], [-16777217#, -16777217#], [-0.001#, -1#]]
    for each row in floorRows
        check("floor of " + Str(row[0]).trim() + " is " + Str(row[1]).trim(), GapFillFloor(row[0]) = row[1])
    end for
    huge = 1000000000000000000# * 1000000000000000000# * 1000000000000000000#
    inf = huge * huge * huge * huge * huge * huge * huge
    nan = inf - inf
    zeros = [0, 0, 0, 0, 0, 0, 0, 0]
    check("a number that is not a time gives eight zero bytes, and never stalls: NaN, infinity, minus infinity, 1e54, 2^53, -2^53", sameList(GapFillMsToU64(nan), zeros) and sameList(GapFillMsToU64(inf), zeros) and sameList(GapFillMsToU64(0# - inf), zeros) and sameList(GapFillMsToU64(huge), zeros) and sameList(GapFillMsToU64(9007199254740992#), zeros) and sameList(GapFillMsToU64(-9007199254740992#), zeros))
    check("the largest accepted slot start, 2^53 - 1, is its exact eight bytes", sameList(GapFillMsToU64(9007199254740991#), [255, 255, 255, 255, 255, 255, 31, 0]))

    ' ---- the UTF-8 bytes of a channel id, as the reference's encodeToByteArray gives them (actual bytes, not a count) ----
    check("ASCII is its own bytes", sameList(GapFillUtf8("ab"), [97, 98]))
    check("two bytes: é is 195, 169", sameList(GapFillUtf8("é"), [195, 169]))
    check("three bytes: the euro sign is 226, 130, 172", sameList(GapFillUtf8("€"), [226, 130, 172]))
    check("four bytes: the code point U+1F600 is 240, 159, 152, 128 (the branch a device uses: one character)", sameList(GapFillUtf8OfCodes([128512]), [240, 159, 152, 128]))
    check("four bytes: the same emoji spelled as a UTF-16 surrogate pair (the headless interpreter) is the same bytes", sameList(GapFillUtf8(Chr(55357) + Chr(56832)), [240, 159, 152, 128]))
    check("every byte of a mixed id is 0 to 255", allBytes(GapFillUtf8("a" + Chr(233) + Chr(8364) + Chr(55357) + Chr(56832) + "z")) and allBytes(GapFillUtf8OfCodes([97, 233, 8364, 128512, 1114111])))
    check("a lone surrogate is replaced by U+FFFD (239, 191, 189), as encodeToByteArray replaces it (stated from its documentation, not run)", sameList(GapFillUtf8(Chr(55357)), [239, 191, 189]))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
