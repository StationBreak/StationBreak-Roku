' Headless tests of source/core/StandIn.bs, against the reference's StandInTest.kt (REFERENCE_COMMIT 9bac16f66aa764778542c390c5fb87a025e0f07b,
' core/domain/src/test/kotlin/tv/stationbreak/core/domain/lineup/StandInTest.kt): the same settings (shuffle, seed 42, one-hour items, day 20000, block start
' 1_760_000_000_000) and the same cases. The golden order [5, 2, 3, 1, 4] is the reference's own, derived there by running the pinned formula. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' id(n): 32 hex digits, the number in hex, as the reference's id(n) (n.toString(16).padStart(32, '0')).
function sid(n as integer) as string
    return Right(String(32, "0") + StrI(n, 16), 32)
end function

function hourMs() as double
    return 3600000#
end function

function itemOf(n as integer, runtimeMs as double) as object
    return { id: sid(n), runtimeMs: runtimeMs, isEpisode: false }
end function

function poolOf(count as integer) as object
    pool = []
    for n = 1 to count
        pool.push(itemOf(n, hourMs()))
    end for
    return pool
end function

function settingsOf() as object
    return SchedSettingsOf({
        mode: "shuffle", seedText: "42", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 24, utcOffsetMinutes: 0,
        startMinuteOfDay: 360, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid
    }).value
end function

function idsOf(items as object) as object
    out = []
    for each item in items
        out.push(item.id)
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

function reversedOf(items as object) as object
    out = []
    for i = items.count() - 1 to 0 step -1
        out.push(items[i])
    end for
    return out
end function

sub Main()
    m.total = 0
    m.failed = 0
    settings = settingsOf()
    blockStart = 1760000000000#
    pool = poolOf(12)
    none = {}

    first = idsOf(StandInPick(settings, 20000#, pool, blockStart, 3# * hourMs(), none))
    check("pick is the same for the same inputs", sameList(first, idsOf(StandInPick(settings, 20000#, pool, blockStart, 3# * hourMs(), none))))
    check("the order of the pool does not matter", sameList(first, idsOf(StandInPick(settings, 20000#, reversedOf(pool), blockStart, 3# * hourMs(), none))))
    check("three one-hour items cover three hours", first.count() = 3)

    differs = false
    for step30 = 1 to 4
        other = idsOf(StandInPick(settings, 20000#, pool, blockStart + (0# + step30) * 1800000#, 3# * hourMs(), none))
        if not sameList(other, first)
            differs = true
        end if
    end for
    check("pick differs for another block start", differs)
    check("pick differs for another day", not sameList(first, idsOf(StandInPick(settings, 20001#, pool, blockStart, 3# * hourMs(), none))))

    long = idsOf(StandInPick(settings, 20000#, pool, blockStart, 12# * hourMs(), none))
    banned = {}
    for i = 0 to 3
        banned[long[i]] = true
    end for
    again = idsOf(StandInPick(settings, 20000#, pool, blockStart, 12# * hourMs(), banned))
    neverBanned = true
    for each id in again
        if banned.doesExist(id)
            neverBanned = false
        end if
    end for
    check("pick never returns an excluded id", neverBanned)
    check("eight are left when four of twelve are excluded", again.count() = 8)

    covered = StandInPick(settings, 1#, pool, blockStart, 2# * hourMs() + 1#, none)
    check("two hours and a millisecond needs a third one-hour item", covered.count() = 3)
    check("exactly two hours takes two", StandInPick(settings, 1#, pool, blockStart, 2# * hourMs(), none).count() = 2)

    mixed = [itemOf(1, 59999#), itemOf(2, 25# * hourMs()), itemOf(3, hourMs())]
    check("pick skips unairable runtimes (under the minimum, over the epoch)", sameList(idsOf(StandInPick(settings, 20000#, mixed, blockStart, hourMs(), none)), [sid(3)]))
    onlyBarred = {}
    onlyBarred[sid(1)] = true
    check("a pool holding only the excluded item is empty", StandInPick(settings, 20000#, [itemOf(1, hourMs())], blockStart, 3# * hourMs(), onlyBarred).count() = 0)
    check("an empty pool is empty", StandInPick(settings, 20000#, [], blockStart, 3# * hourMs(), none).count() = 0)
    check("a pool that runs out gives what it has", StandInPick(settings, 20000#, pool, blockStart, 100# * hourMs(), none).count() = 12)

    golden = idsOf(StandInPick(settings, 20000#, poolOf(5), blockStart, 5# * hourMs(), none))
    check("the golden order is the reference's [5, 2, 3, 1, 4]", sameList(golden, [sid(5), sid(2), sid(3), sid(1), sid(4)]))
    check("the golden order does not depend on the pool's order", sameList(idsOf(StandInPick(settings, 20000#, reversedOf(poolOf(5)), blockStart, 5# * hourMs(), none)), golden))

    ' The result is items of the pool (their runtimes are the layout's input), never a copy with other fields.
    check("a picked item is the pool's own entry", StandInPick(settings, 20000#, poolOf(5), blockStart, hourMs(), none)[0].runtimeMs = hourMs())

    ' The pool may be the snapshot's own entries (more fields than the pick reads): the same pick, and the entry handed back is the one given.
    rich = []
    for each entry in poolOf(5)
        rich.push({ id: entry.id, runtimeMs: entry.runtimeMs, isEpisode: entry.isEpisode, name: "x" + entry.id, seriesId: invalid, libraryId: "lib" })
    end for
    richPick = StandInPick(settings, 20000#, rich, blockStart, 5# * hourMs(), none)
    check("extra fields on pool entries change nothing", sameList(idsOf(richPick), golden))
    check("the entry handed back is the one given", richPick[0].name = "x" + sid(5))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
