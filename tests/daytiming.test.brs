' Timing test for the day builder (issue #6, part 2): one whole day of a synthetic pool of 10,000 items, built headlessly. The
' interpreter's time is printed (TIMING lines); it is NOT the device's: the device figure is a device-only check (see
' docs/spikes/device-checklist.md). The checks are about the result, so a day that is built wrongly cannot pass by being fast.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

' The synthetic pool: TimingSeries() series of 30 episodes and TimingFilms() films (300 and 1,000, 10,000 items, when the
' runner is run with SB_DAY_TIMING=1; 30 and 100 otherwise, so CI checks every mode's day without the minutes-long run), runtimes from a small fixed cycle. The IDs are in
' ascending order (the pool of a snapshot is), the premiere dates are made from the index.
function syntheticPool() as object
    items = []
    runtimes = [20, 22, 25, 30, 45]
    index = 0
    for series = 1 to TimingSeries()
        for episode = 1 to 30
            index = index + 1
            minutes = runtimes[index mod 5]
            premiere = (1980 + (index mod 40)).toStr() + "-0" + (1 + (index mod 9)).toStr() + "-1" + (index mod 10).toStr()
            made = SchedDayItemOf(hid(index), "episode", hid(100000 + series), premiere, invalid, 1 + (episode - 1) \ 10, episode, (0# + minutes) * 60000#, -1000000000000#, invalid)
            items.push(made.value)
        end for
    end for
    for film = 1 to TimingFilms()
        index = index + 1
        minutes = 80 + (index mod 50)
        made = SchedDayItemOf(hid(index), "movie", invalid, (1960 + (index mod 60)).toStr() + "-05-0" + (1 + (index mod 9)).toStr(), invalid, invalid, invalid, (0# + minutes) * 60000#, -1000000000000#, invalid)
        items.push(made.value)
    end for
    return items
end function

sub timeMode(label as string, mode as string, items as object, films as object, caps as dynamic)
    settings = SchedSettingsOf({
        mode: mode, seedText: "12345", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 24, utcOffsetMinutes: -300,
        startMinuteOfDay: 360, graceHours: 6, minRuntimeSeconds: 60, caps: caps, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid
    })
    check(label + ": the settings build", settings.ok)
    clock = CreateObject("roTimespan")
    clock.mark()
    built = SchedBuildDay(settings.value, items, 20760#, films, {}, {})
    elapsed = clock.totalMilliseconds()
    check(label + ": the day of " + TimingPoolSize().toStr() + " items builds", built.ok)
    if built.ok
        day = built.value
        check(label + ": the pool of the day is all " + TimingPoolSize().toStr() + " items", day.pool.count() = TimingPoolSize())
        tiles = day.blocks.count() > 0 and day.blocks[0].startMs = day.startMs and day.blocks[day.blocks.count() - 1].endMs = day.endMs
        for i = 1 to day.blocks.count() - 1
            if day.blocks[i - 1].endMs <> day.blocks[i].startMs
                tiles = false
            end if
        end for
        check(label + ": the day tiles its epoch", tiles)
        check(label + ": the day holds more than 20 blocks", day.blocks.count() > 20)
        print "TIMING " + label + " one day of " + TimingPoolSize().toStr() + " items: " + elapsed.toStr() + " ms, " + day.blocks.count().toStr() + " blocks"
    end if
end sub

' The mode is given by a generated file (the runner times the modes in separate processes, side by side): TimingMode() is the
' ordering mode and TimingCaps() is true when the caps (series 3, film 1) and the film collections of version 2 are in force.
sub main()
    m.total = 0
    m.failed = 0
    items = syntheticPool()
    check("the synthetic pool has " + TimingPoolSize().toStr() + " items", items.count() = TimingPoolSize())
    ' Version 2 films in collections of three, for the group rules of the capped orders and the franchises of curated.
    films = {}
    for film = 0 to 999
        films[hid(9001 + film)] = hid(200000 + film \ 3)
    end for
    mode = TimingMode()
    if TimingCaps()
        timeMode(mode + " with caps", mode, items, films, { series: 3, film: 1 })
    else if mode = "curated"
        timeMode(mode, mode, items, films, invalid)
    else
        timeMode(mode, mode, items, {}, invalid)
    end if
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
