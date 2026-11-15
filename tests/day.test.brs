' Headless test for the whole days of the scheduler (issue #6, part 2): the golden vectors lineup.json, lineup-v2.json,
' lineup-v3.json and lineup-v5.json (the spread day end; generated into out/ by scripts/gen-vectors.js as LineupV1/V2/V3/V5, read from the reference checkout at test time),
' then the named tests: the worked examples 1 and 2 and "Verify your client" items 14, 15, 21 and 22, the trim window, the
' tail of a day, the settings and item checks, and the mapping from the pool.
' Prints one FAIL line per failed check, a GENERATED line (how many checks the vectors made) and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' A check the vectors make: also counted, so the test can say every one the generator promised ran.
sub vcheck(name as string, ok as boolean)
    m.generated = m.generated + 1
    check(name, ok)
end sub

function sameOrBothMissing(a as dynamic, b as dynamic) as boolean
    if a = invalid
        return b = invalid
    end if
    if b = invalid
        return false
    end if
    return a = b
end function

' A flat [key, value, key, value, ...] list as an associative array (the IDs are lower-case, so safe as keys).
function mapOfFlat(flat as object) as object
    result = {}
    for i = 0 to flat.count() - 2 step 2
        result[flat[i]] = flat[i + 1]
    end for
    return result
end function

function sameBlock(a as object, b as object) as boolean
    return a.startMs = b.startMs and a.endMs = b.endMs and sameOrBothMissing(a.itemId, b.itemId) and SchedIsBreak(a) = SchedIsBreak(b)
end function

function sameBlocks(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if not sameBlock(a[i], b[i])
            return false
        end if
    end for
    return true
end function

' ---- building from a vector case ----

' The settings of a case through the core's builders: the caps and the runtime filter are built (and checked) first, as a reader
' of the rules would.
function settingsOfCase(c as object) as object
    raw = {}
    for each key in c.settings
        raw[key] = c.settings[key]
    end for
    if raw.caps <> invalid
        capsResult = SchedCapsOf(raw.caps.series, raw.caps.film)
        if not capsResult.ok
            return capsResult
        end if
        raw.caps = capsResult.value
    end if
    if raw.runtimeFilter <> invalid
        f = raw.runtimeFilter
        filterResult = SchedRuntimeFilterOf(f.minMinutes, f.maxMinutes, f.episodeMin, f.episodeMax, f.movieMin, f.movieMax)
        if not filterResult.ok
            return filterResult
        end if
        raw.runtimeFilter = filterResult.value
    end if
    return SchedSettingsOf(raw)
end function

' Every item of a case through the core's builder: { ok, value: items } or the first refusal.
function itemsOfCase(c as object) as object
    items = []
    for each it in c.items
        made = SchedDayItemOf(it.id, it.kind, it.seriesId, it.premiere, it.year, it.season, it.episode, it.runtimeMs, it.createdAtMs, it.deletedAtMs)
        if not made.ok
            return made
        end if
        items.push(made.value)
    end for
    return { ok: true, value: items }
end function

' The day of a case: { ok: true, value: { day, settings } } or { ok: false, reason }, whichever stage refused.
function dayOfCase(c as object) as object
    settings = settingsOfCase(c)
    if not settings.ok
        return settings
    end if
    items = itemsOfCase(c)
    if not items.ok
        return items
    end if
    weights = SchedWeightsOf(mapOfFlat(c.weights))
    if not weights.ok
        return weights
    end if
    keeps = SchedKeepsOf(mapOfFlat(c.keeps))
    if not keeps.ok
        return keeps
    end if
    built = SchedBuildDay(settings.value, items.value, c.n, mapOfFlat(c.films), weights.value, keeps.value)
    if not built.ok
        return built
    end if
    return { ok: true, value: { day: built.value, settings: settings.value } }
end function

sub runCase(c as object, label as string)
    made = dayOfCase(c)
    if c.inputError
        vcheck(label + ": the input is rejected and nothing is built", not made.ok)
        return
    end if
    if not made.ok
        check(label + ": the day builds (" + made.reason + ")", false)
        return
    end if
    day = made.value.day
    settings = made.value.settings
    vcheck(label + ": blocks", sameBlocks(day.blocks, c.blocks))
    tiles = day.blocks.count() > 0 and day.startMs = SchedEpochStart(settings, c.n) and day.endMs = day.startMs + settings.epochMs
    if tiles
        tiles = day.blocks[0].startMs = day.startMs and day.blocks[day.blocks.count() - 1].endMs = day.endMs
        for i = 1 to day.blocks.count() - 1
            if day.blocks[i - 1].endMs <> day.blocks[i].startMs
                tiles = false
            end if
        end for
    end if
    vcheck(label + ": the day tiles its epoch", tiles)
    for each q in c.queries
        text = label + ": whatsOn(" + SchedWholeText(q.t) + ", " + q.k.toStr() + ")"
        at = SchedWhatsOn(day, q.t, q.k)
        if not at.ok
            vcheck(text + " block", false)
            vcheck(text + " offset", false)
            vcheck(text + " next", false)
        else
            vcheck(text + " block", sameBlock(at.value.block, c.blocks[q.blockIndex]))
            vcheck(text + " offset", sameOrBothMissing(at.value.offsetMs, q.offsetMs))
            expectedNext = []
            for each index in q.nextIndexes
                expectedNext.push(c.blocks[index])
            end for
            vcheck(text + " next", sameBlocks(at.value.next, expectedNext))
        end if
    end for
    for each t in c.errorTimes
        vcheck(label + ": whatsOn(" + SchedWholeText(t) + ") outside the day is an error", not SchedWhatsOn(day, t, 0).ok)
    end for
    for each k in c.errorKs
        vcheck(label + ": whatsOn(k = " + k.toStr() + ") is an error", not SchedWhatsOn(day, day.startMs, k).ok)
    end for
end sub

sub runFile(file as string, cases as object)
    for i = 0 to cases.count() - 1
        runCase(cases[i], file + " #" + i.toStr() + " [" + cases[i].name + "]")
    end for
end sub

' ---- helpers for the hand-written cases ----

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

' A settings value from the common fields; the test fails when the builder refuses it.
function mkSettings(mode as string, seedText as string, blockLength as integer, align as boolean, grid as integer, epochHours as integer, offset as integer, startMinute as integer) as object
    result = SchedSettingsOf({
        mode: mode, seedText: seedText, blockLength: blockLength, alignToGrid: align, gridMinutes: grid, epochHours: epochHours,
        utcOffsetMinutes: offset, startMinuteOfDay: startMinute, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid,
        repeatGapMs: invalid, pairUpToMs: invalid
    })
    if not result.ok
        check("the test settings build: " + result.reason, false)
        return {}
    end if
    return result.value
end function

' A day item; the test fails when the builder refuses it. `minutes` is the runtime.
function mkItem(id as integer, kind as string, minutes as integer, premiere as dynamic, seriesId as dynamic, season as dynamic, episode as dynamic) as object
    result = SchedDayItemOf(hid(id), kind, seriesId, premiere, invalid, season, episode, (0# + minutes) * 60000#, -1000000000000#, invalid)
    if not result.ok
        check("the test item builds: " + result.reason, false)
        return {}
    end if
    return result.value
end function

function mkDay(settings as object, items as object, n as double) as object
    built = SchedBuildDay(settings, items, n, {}, {}, {})
    if not built.ok
        check("the test day builds: " + built.reason, false)
        return SchedDayOf(n, 0#, 0#, [], [], 0, 0, 0)
    end if
    return built.value
end function

' The blocks of a day as text: "name [start,end)" in minutes, a slate as "slate", the names from `names` (item ID to text).
function blockTexts(day as object, names as object) as object
    texts = []
    for each block in day.blocks
        label = "slate"
        if block.itemId <> invalid
            label = names[block.itemId]
        end if
        texts.push(label + " [" + SchedWholeText(block.startMs / 60000#) + "," + SchedWholeText(block.endMs / 60000#) + ")")
    end for
    return texts
end function

function textsEqual(a as object, b as object) as boolean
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

function joinTexts(texts as object) as string
    out = ""
    for each text in texts
        out = out + text + "; "
    end for
    return out
end function

sub checkTexts(name as string, got as object, want as object)
    if not textsEqual(got, want)
        print "     got:  " + joinTexts(got)
        print "     want: " + joinTexts(want)
    end if
    check(name, textsEqual(got, want))
end sub

' ---- Verify your client, item 14: worked examples 1 and 2 ----

' Worked example 1: a chronological channel on UTC, start 00:30, 4-hour epochs, a 30-minute grid, three 90-minute movies M1 to M3.
function workedExample1Items() as object
    return [
        mkItem(1, "movie", 90, "2020-01-01", invalid, invalid, invalid),
        mkItem(2, "movie", 90, "2020-01-02", invalid, invalid, invalid),
        mkItem(3, "movie", 90, "2020-01-03", invalid, invalid, invalid)
    ]
end function

sub runWorkedExample1()
    settings = mkSettings("chronological", "8", 1, true, 30, 4, 0, 30)
    items = workedExample1Items()
    names = {}
    names[hid(1)] = "M1"
    names[hid(2)] = "M2"
    names[hid(3)] = "M3"
    want = [
        ["M1 [30,120)", "M2 [120,210)", "slate [210,270)"],
        ["M1 [270,360)", "M2 [360,450)", "slate [450,510)"],
        ["M3 [510,600)", "M1 [600,690)", "slate [690,750)"],
        ["M3 [750,840)", "M1 [840,930)", "slate [930,990)"]
    ]
    startRuns = [0, 0, 2, 2]
    ' The table of the continuity guarantee: K = floorDiv(S + offsetMs, C) * B + j (C = 270 minutes, B = 3), r the runs started.
    ks = [0#, 3#, 5#, 8#]
    cycleMs = 270# * 60000#
    for n = 0 to 3
        day = mkDay(settings, items, 0# + n)
        label = "worked example 1, day " + n.toStr()
        checkTexts(label + ": the blocks", blockTexts(day, names), want[n])
        check(label + ": starts at run " + startRuns[n].toStr() + " (j of the table)", day.startRun = startRuns[n])
        check(label + ": the cycle has 3 runs and the regular layout started 2", day.cycleRuns = 3 and day.regularRuns = 2)
        k = SchedFloorDiv(day.startMs, cycleMs) * 3# + day.startRun
        check(label + ": K of the continuity table is " + SchedWholeText(ks[n]), k = ks[n])
    end for
    ' Day 0 skips run 2 (u = 2, the next day starts at K = 3); day 1 skips none (u = 5 = next K); day 2 skips run 7 (u = 7, next K = 8).
    check("worked example 1: the seam skips run 2 after day 0, none after day 1 and run 7 after day 2", ks[0] + 2# = 2# and ks[1] = 3# and ks[1] + 2# = ks[2] and ks[2] + 2# = 7# and ks[3] = 8#)
    ' The dates and times are plain: day 0 is [30, 270) minutes.
    day0 = mkDay(settings, items, 0#)
    check("worked example 1: day 0 is the window [1800000, 16200000)", day0.startMs = 1800000# and day0.endMs = 16200000#)
    check("worked example 1: the pool of day 0 is the three movies", day0.pool.count() = 3)
end sub

' Worked example 2: UTC, start 00:00, 2-hour epochs, a 30-minute grid, items P (75 min), A1 (45), A2 (20) of series ...63, B (25).
function workedExample2Items() as object
    seriesId = hid(63)
    return [
        mkItem(1, "movie", 75, "2020-02-01", invalid, invalid, invalid),
        mkItem(2, "episode", 45, "2020-02-02", seriesId, 1, 1),
        mkItem(3, "episode", 20, "2020-02-03", seriesId, 1, 2),
        mkItem(4, "movie", 25, "2020-02-04", invalid, invalid, invalid)
    ]
end function

sub runWorkedExample2()
    items = workedExample2Items()
    names = {}
    names[hid(1)] = "P"
    names[hid(2)] = "A1"
    names[hid(3)] = "A2"
    names[hid(4)] = "B"
    chronological = mkDay(mkSettings("chronological", "8", 1, true, 30, 2, 0, 0), items, 0#)
    checkTexts("worked example 2, chronological (seed 8): P, slate, B, slate (A1 passed over, A2 not eligible)", blockTexts(chronological, names), ["P [0,75)", "slate [75,90)", "B [90,115)", "slate [115,120)"])
    check("worked example 2, chronological: the regular layout started 1 run of 4", chronological.startRun = 0 and chronological.regularRuns = 1 and chronological.cycleRuns = 4)
    shuffled = mkDay(mkSettings("shuffle", "4", 1, true, 30, 2, 0, 0), items, 0#)
    checkTexts("worked example 2, shuffle (seed 4): P, slate, A2, slate (A1 does not fit, B would end after the day)", blockTexts(shuffled, names), ["P [0,75)", "slate [75,90)", "A2 [90,110)", "slate [110,120)"])
    check("worked example 2, shuffle: the order of day 0 is P A1 A2 B, as the spec says", sameOrder(SchedShuffle(shuffled.pool, SchedSeedN(mkSettings("shuffle", "4", 1, true, 30, 2, 0, 0).seed, 0#)), [hid(1), hid(2), hid(3), hid(4)]))
end sub

function sameOrder(items as object, ids as object) as boolean
    if items.count() <> ids.count()
        return false
    end if
    for i = 0 to ids.count() - 1
        if items[i].id <> ids[i]
            return false
        end if
    end for
    return true
end function

' ---- Verify your client, item 15: whatsOn ----

sub runItem15WhatsOn()
    settings = mkSettings("chronological", "8", 1, true, 30, 4, 0, 30)
    items = workedExample1Items()
    day = mkDay(settings, items, 0#)
    minute = 60000#
    at = SchedWhatsOn(day, 120# * minute, 2)
    check("item 15: t at minute 120 is M2 at offset 0", at.ok and at.value.block.itemId = hid(2) and at.value.offsetMs = 0#)
    at = SchedWhatsOn(day, 120# * minute - 1#, 1)
    check("item 15: t one millisecond earlier is M1 at offset 5399999 ms", at.ok and at.value.block.itemId = hid(1) and at.value.offsetMs = 5399999#)
    at = SchedWhatsOn(day, 240# * minute, 1)
    check("item 15: t at minute 240 is a slate with no offset", at.ok and at.value.block.itemId = invalid and at.value.offsetMs = invalid and at.value.next.count() = 0)
    check("item 15: t at minute 270 is an error for day 0", not SchedWhatsOn(day, 270# * minute, 0).ok)
    check("item 15: t one millisecond before the day is an error", not SchedWhatsOn(day, 30# * minute - 1#, 0).ok)
    check("item 15: a negative k is an error", not SchedWhatsOn(day, 30# * minute, -1).ok)
    at = SchedWhatsOn(day, 30# * minute, 2)
    check("item 15: whatsOn(day 0, t = 30, k = 2) is M1 at offset 0, next M2 then the slate", at.ok and at.value.block.itemId = hid(1) and at.value.offsetMs = 0# and at.value.next.count() = 2 and at.value.next[0].itemId = hid(2) and at.value.next[1].itemId = invalid)
    at = SchedWhatsOn(day, 30# * minute, 100)
    check("item 15: next holds fewer blocks at the end of the day", at.ok and at.value.next.count() = 2)
    at = SchedWhatsOn(day, 269# * minute, 0)
    check("item 15: the last minute of the day is the slate, with k = 0 no next", at.ok and at.value.block.itemId = invalid and at.value.next.count() = 0)
    ' Day 1 holds the time that is an error for day 0.
    day1 = mkDay(settings, items, 1#)
    at = SchedWhatsOn(day1, 270# * minute, 0)
    check("item 15: minute 270 is M1 at offset 0 in day 1", at.ok and at.value.block.itemId = hid(1) and at.value.offsetMs = 0#)
    ' A program block mid-way: the offset is the time since the block started.
    at = SchedWhatsOn(day, 150# * minute, 0)
    check("item 15: minute 150 is M2 at offset 30 minutes", at.ok and at.value.block.itemId = hid(2) and at.value.offsetMs = 1800000#)
end sub

' ---- Verify your client, item 21: the trim window ----

function trimSeriesItems() as object
    seriesId = hid(900)
    return [
        mkItem(901, "episode", 22, "2000-01-01", seriesId, 1, 1),
        mkItem(902, "episode", 22, "2000-01-02", seriesId, 1, 2),
        mkItem(903, "episode", 44, "2000-01-03", seriesId, 1, 3),
        mkItem(904, "episode", 22, "2000-01-04", seriesId, 1, 4)
    ]
end function

function idsOfItems(items as object) as object
    ids = []
    for each item in items
        ids.push(item.id)
    end for
    return ids
end function

function idsEqual(items as object, ids as object) as boolean
    return textsEqual(idsOfItems(items), ids)
end function

sub runItem21TrimWindow()
    items = trimSeriesItems()
    keeps = { }
    keeps[hid(900)] = 3600000#
    first = [hid(901), hid(902)]
    last = [hid(903), hid(904)]
    check("item 21: day 0 keeps the first two episodes", idsEqual(SchedTrimWindow(items, 0#, keeps), first))
    check("item 21: day 1 keeps the last two", idsEqual(SchedTrimWindow(items, 1#, keeps), last))
    check("item 21: day 2 keeps the first two", idsEqual(SchedTrimWindow(items, 2#, keeps), first))
    check("item 21: day -1 keeps the last two", idsEqual(SchedTrimWindow(items, -1#, keeps), last))
    check("item 21: k is 2 (22 + 22 = 44 <= 60, plus 44 is over)", SchedTrimPrefixCount(items, 3600000#) = 2)

    ' Through the day builder: the day's pool is the window, and the vector files do the same through `keeps`.
    settings = mkSettings("chronological", "8", 1, true, 30, 24, 0, 0)
    for each pair in [{ n: 0#, want: first }, { n: 1#, want: last }, { n: 2#, want: first }, { n: -1#, want: last }]
        built = SchedBuildDay(settings, items, pair.n, {}, {}, keeps)
        check("item 21: the day " + SchedWholeText(pair.n) + " pool after the window", built.ok and idsEqual(built.value.pool, pair.want))
    end for

    ' Other cases of the window. A cap under the first runtime keeps one episode; a cap over the whole series keeps all of it.
    keeps[hid(900)] = 1#
    check("trim window: a cap below the first episode keeps one episode (day 0 the first, day 1 the second)", idsEqual(SchedTrimWindow(items, 0#, keeps), [hid(901)]) and idsEqual(SchedTrimWindow(items, 1#, keeps), [hid(902)]))
    keeps[hid(900)] = 999999999#
    check("trim window: a cap over the whole series changes nothing", idsEqual(SchedTrimWindow(items, 1#, keeps), idsOfItems(items)))
    keeps[hid(900)] = 3600000#
    ' A film, an episode with no series and a series with no cap are untouched; the result is in canonical ID order.
    others = [
        mkItem(910, "movie", 30, "2001-01-01", invalid, invalid, invalid),
        mkItem(911, "episode", 30, "2001-01-02", invalid, invalid, invalid),
        mkItem(912, "episode", 30, "2001-01-03", hid(950), 1, 1),
        mkItem(913, "episode", 30, "2001-01-04", hid(950), 1, 2)
    ]
    mixed = []
    for each item in others
        mixed.push(item)
    end for
    for each item in items
        mixed.push(item)
    end for
    sorted = SchedSort(mixed, EpochPoolCompareById)
    trimmed = SchedTrimWindow(mixed, 0#, keeps)
    check("trim window: films, loose episodes and uncapped series are untouched, and a pool out of order comes back in ID order", idsEqual(trimmed, [hid(901), hid(902), hid(910), hid(911), hid(912), hid(913)]))
    check("trim window: no keeps gives the same pool, untouched", SchedTrimWindow(mixed, 0#, {}).count() = 8 and SchedTrimWindow(sorted, 0#, {}).count() = 8)
    ' The window works on the pool of the day, not on the input: the same day from the same items on two days.
    wide = []
    for k = 1 to 5
        wide.push(mkItem(960 + k, "episode", 30, "2002-01-0" + k.toStr(), hid(960), 1, k))
    end for
    keeps2 = {}
    keeps2[hid(960)] = 3600000#
    ' k = 2 of 5: the starts are floorMod(floorMod(n, 5) * 2, 5): 0, 2, 4, 1, 3 for n = 0 .. 4, wrapping at the end.
    wants = [[961, 962], [963, 964], [965, 961], [962, 963], [964, 965]]
    for n = 0 to 4
        got = SchedTrimWindow(wide, 0# + n, keeps2)
        want = []
        for each number in wants[n]
            want.push(hid(number))
        end for
        check("trim window: 2 of 5 on day " + n.toStr() + " wraps through the series", idsEqual(got, SchedSort(want, SchedCompareIds)))
    end for
end sub

' ---- Verify your client, item 22: the remaining sentence of curated ----

sub runItem22CuratedDays()
    ' A curated channel (24-hour epochs from 06:00 at UTC-5, a 3-hour repeat gap) with the pool of the worked example: series A of four
    ' 22-minute episodes, B of two 45-minute episodes, the franchise C of two 100-minute films and the single D of 90 minutes.
    result = SchedSettingsOf({
        mode: "curated", seedText: "201", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 24, utcOffsetMinutes: -300,
        startMinuteOfDay: 360, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid,
        repeatGapMs: 10800000#, pairUpToMs: 2100000#
    })
    check("item 22: the curated settings build", result.ok)
    settings = result.value
    items = []
    for k = 1 to 4
        items.push(mkItem(100 + k, "episode", 22, "2003-01-0" + k.toStr(), hid(31), 1, k))
    end for
    items.push(mkItem(111, "episode", 45, "2004-01-01", hid(32), 1, 1))
    items.push(mkItem(112, "episode", 45, "2004-01-02", hid(32), 1, 2))
    items.push(mkItem(121, "movie", 100, "2005-01-01", invalid, invalid, invalid))
    items.push(mkItem(122, "movie", 100, "2005-01-02", invalid, invalid, invalid))
    items.push(mkItem(131, "movie", 90, "2006-01-01", invalid, invalid, invalid))
    franchises = {}
    franchises[hid(121)] = hid(33)
    franchises[hid(122)] = hid(33)
    rules = SchedGroupRules(franchises, {})
    tuning = { repeatGapMs: 10800000#, pairUpToMs: 2100000#, alignToGrid: true, gridMs: 1800000# }
    for n = -1 to 3
        built = SchedBuildDay(settings, items, 0# + n, franchises, {}, {})
        label = "item 22: curated day " + n.toStr()
        if not built.ok
            check(label + " builds", false)
        else
            day = built.value
            seedN = SchedSeedN(settings.seed, 0# + n)
            trace = []
            runs = SchedCuratedRuns(day.pool, seedN, rules, tuning, trace)
            check(label + ": the day starts at run 0", day.startRun = 0)
            ' The day begins with the first run of its own walk, on the dot at the start of the day.
            first = runs[0].items
            begins = day.blocks.count() >= first.count()
            if begins
                for i = 0 to first.count() - 1
                    if day.blocks[i].itemId <> first[i].id
                        begins = false
                    end if
                end for
                if day.blocks[0].startMs <> day.startMs
                    begins = false
                end if
            end if
            check(label + ": the first blocks are the first run of the day's walk, from the start of the day", begins)
            ' The repeat gap restarts: the walk's clock is 0 at its first step and every group is ready then, whatever the day before did.
            check(label + ": the walk's clock restarts at 0 with every group ready (the gap restarts each day)", trace[0].clock = 0# and trace[0].ready.count() = 4 and not trace[0].relaxed)
        end if
    end for
    ' Nothing carries over from the day before: the walk of a seed gives the same first step whatever was built before it.
    seed1 = SchedSeedN(settings.seed, 1#)
    before = []
    SchedCuratedRuns(items, SchedSeedN(settings.seed, 0#), rules, tuning, before)
    after = []
    SchedCuratedRuns(items, seed1, rules, tuning, after)
    alone = []
    SchedCuratedRuns(items, seed1, rules, tuning, alone)
    check("item 22: a day's walk does not depend on the day built before it", after[0].chosen = alone[0].chosen and after.count() = alone.count() and after[0].clock = 0#)
end sub

' ---- the tail of a day ----

sub runDayTail()
    settings = mkSettings("chronological", "8", 1, true, 30, 4, 0, 30)
    items = workedExample1Items()
    names = {}
    names[hid(1)] = "M1"
    names[hid(2)] = "M2"
    names[hid(3)] = "M3"
    minute = 60000#
    day = mkDay(settings, items, 0#)
    pool = day.pool
    whole = SchedLayoutTail(settings, pool, 0#, {}, {}, day.startMs, {}, [])
    check("tail: from the start of the day with nothing aired is the whole day", whole.ok and sameBlocks(whole.value, day.blocks))
    ended = SchedLayoutTail(settings, pool, 0#, {}, {}, day.endMs, {}, [])
    check("tail: at the end of the day is an empty list", ended.ok and ended.value.count() = 0)
    check("tail: before the day is an error", not SchedLayoutTail(settings, pool, 0#, {}, {}, day.startMs - 1#, {}, []).ok)
    check("tail: after the end of the day is an error", not SchedLayoutTail(settings, pool, 0#, {}, {}, day.endMs + 1#, {}, []).ok)
    aired = {}
    aired[hid(1)] = true
    tail = SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, [])
    check("tail: with M1 aired, from minute 120 the cycle is M2 M3 and M3 starts again from its beginning (M3 [120,210), slate [210,270))", tail.ok and sameBlocks(tail.value, [SchedProgramBlock(120# * minute, 210# * minute, hid(3)), SchedSlateBlock(210# * minute, 270# * minute)]))
    allAired = { }
    for each item in items
        allAired[item.id] = true
    end for
    everything = SchedLayoutTail(settings, pool, 0#, {}, {}, day.startMs, allAired, [])
    check("tail: when every run has aired the cycle is not emptied", everything.ok and sameBlocks(everything.value, day.blocks))
    empty = SchedLayoutTail(settings, [], 0#, {}, {}, 60# * minute, {}, [])
    check("tail: an empty pool gives one slate from the moment to the end", empty.ok and sameBlocks(empty.value, [SchedSlateBlock(60# * minute, 270# * minute)]))
    ' The run that is mid-air at the moment starts again from its beginning: from minute 150 (inside M2) the day continues with M2 at 150.
    mid = SchedLayoutTail(settings, pool, 0#, {}, {}, 150# * minute, {}, [])
    check("tail: a run mid-air at the moment is laid from its beginning on the next mark (M2 at 150)", mid.ok and mid.value[0].startMs = 150# * minute and mid.value[0].itemId = hid(2))

    ' The past airings (read by rules format version 5 only): each must be in aired and end by the start of the tail, and the pool
    ' must be the day's airable pool. A version 1 to 4 day ignores them otherwise.
    m1 = invalid
    for each item in pool
        if item.id = hid(1)
            m1 = item
        end if
    end for
    seen = [{ item: m1, endMs: 90# * minute }]
    withPast = SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, seen)
    check("tail: past airings in aired, ended before the tail, leave a gathered day as it was", withPast.ok and sameBlocks(withPast.value, tail.value))
    check("tail: a past airing that is not in aired is an error", not SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, {}, seen).ok)
    late = [{ item: m1, endMs: 121# * minute }]
    check("tail: a past airing that ends after the start of the tail is an error", not SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, late).ok)
    check("tail: a past airing that is not an object is an error, not a crash", not SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, [invalid]).ok)
    check("tail: a past airing with no end is an error, not a crash", not SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, [{ item: m1 }]).ok)
    check("tail: a past airing with no item is an error, not a crash", not SchedLayoutTail(settings, pool, 0#, {}, {}, 120# * minute, aired, [{ endMs: 0# }]).ok)
    tooLong = []
    for each item in pool
        tooLong.push(item)
    end for
    tooLong.push(mkItem(9, "movie", 300, invalid, invalid, invalid, invalid))
    check("tail: a pool with an item longer than the epoch is an error", not SchedLayoutTail(settings, tooLong, 0#, {}, {}, 120# * minute, aired, []).ok)

    ' A composed day.
    kept = [SchedProgramBlock(day.startMs, 120# * minute, hid(1))]
    for each block in tail.value
        kept.push(block)
    end for
    kept[1] = SchedProgramBlock(120# * minute, 210# * minute, hid(3))
    composed = SchedComposedDay(0#, day.startMs, day.endMs, kept, pool)
    check("composed: contiguous blocks that cover the day make a day", composed.ok and composed.value.startRun = 0 and composed.value.regularRuns = 0 and composed.value.cycleRuns = 0)
    if composed.ok
        at = SchedWhatsOn(composed.value, 130# * minute, 1)
        check("composed: whatsOn works on it", at.ok and at.value.block.itemId = hid(3) and at.value.offsetMs = 600000#)
    end if
    check("composed: no blocks is refused", not SchedComposedDay(0#, day.startMs, day.endMs, [], pool).ok)
    check("composed: a first block that starts late is refused", not SchedComposedDay(0#, day.startMs, day.endMs, [SchedSlateBlock(day.startMs + 1#, day.endMs)], pool).ok)
    check("composed: a last block that ends early is refused", not SchedComposedDay(0#, day.startMs, day.endMs, [SchedSlateBlock(day.startMs, day.endMs - 1#)], pool).ok)
    check("composed: a gap is refused", not SchedComposedDay(0#, day.startMs, day.endMs, [SchedSlateBlock(day.startMs, 100# * minute), SchedSlateBlock(101# * minute, day.endMs)], pool).ok)
    check("composed: an empty block is refused", not SchedComposedDay(0#, day.startMs, day.endMs, [SchedSlateBlock(day.startMs, day.startMs), SchedSlateBlock(day.startMs, day.endMs)], pool).ok)
    check("composed: one slate for the whole day is a day", SchedComposedDay(0#, day.startMs, day.endMs, [SchedSlateBlock(day.startMs, day.endMs)], pool).ok)
end sub

' ---- settings, items and side inputs ----

function rawSettings() as object
    return {
        mode: "chronological", seedText: "8", blockLength: 1, alignToGrid: true, gridMinutes: 30, epochHours: 24, utcOffsetMinutes: 0,
        startMinuteOfDay: 0, graceHours: 6, minRuntimeSeconds: 60, caps: invalid, runtimeFilter: invalid, repeatGapMs: invalid, pairUpToMs: invalid
    }
end function

function rawWith(key as string, value as dynamic) as object
    raw = rawSettings()
    raw[key] = value
    return raw
end function

sub runSettings()
    check("settings: the plain settings build", SchedSettingsOf(rawSettings()).ok)
    check("settings: derived numbers", SchedSettingsOf(rawSettings()).value.epochMs = 86400000# and SchedSettingsOf(rawSettings()).value.gridMs = 1800000#)
    check("settings: an unknown ordering mode is refused", not SchedSettingsOf(rawWith("mode", "alphabetical")).ok)
    check("settings: an ordering mode in the wrong case is refused", not SchedSettingsOf(rawWith("mode", "Shuffle")).ok)
    check("settings: a seed of 2^64 is refused", not SchedSettingsOf(rawWith("seedText", "18446744073709551616")).ok)
    check("settings: a seed of 2^64 - 1 is accepted", SchedSettingsOf(rawWith("seedText", "18446744073709551615")).ok)
    check("settings: a seed with a leading zero is refused", not SchedSettingsOf(rawWith("seedText", "007")).ok)
    check("settings: blockLength 0 and 101 are refused, 1 and 100 accepted", not SchedSettingsOf(rawWith("blockLength", 0)).ok and not SchedSettingsOf(rawWith("blockLength", 101)).ok and SchedSettingsOf(rawWith("blockLength", 1)).ok and SchedSettingsOf(rawWith("blockLength", 100)).ok)
    check("settings: a 20-minute grid is refused", not SchedSettingsOf(rawWith("gridMinutes", 20)).ok)
    check("settings: an epoch of 5 hours is refused", not SchedSettingsOf(rawWith("epochHours", 5)).ok)
    check("settings: grace 49 is refused, 48 accepted", not SchedSettingsOf(rawWith("graceHours", 49)).ok and SchedSettingsOf(rawWith("graceHours", 48)).ok)
    check("settings: an offset of 841 or -721 or 10 is refused", not SchedSettingsOf(rawWith("utcOffsetMinutes", 841)).ok and not SchedSettingsOf(rawWith("utcOffsetMinutes", -721)).ok and not SchedSettingsOf(rawWith("utcOffsetMinutes", 10)).ok)
    check("settings: offsets -300 and 345 are accepted", SchedSettingsOf(rawWith("utcOffsetMinutes", -300)).ok and SchedSettingsOf(rawWith("utcOffsetMinutes", 345)).ok)
    check("settings: a start of 06:30 on the default 30-minute grid is accepted", SchedSettingsOf(rawWith("startMinuteOfDay", 390)).ok)
    raw = rawWith("startMinuteOfDay", 390)
    raw.gridMinutes = 60
    check("settings: a start off the grid is refused (06:30 with a 60-minute grid)", not SchedSettingsOf(raw).ok)
    check("settings: a start of 1440 is refused", not SchedSettingsOf(rawWith("startMinuteOfDay", 1440)).ok)
    check("settings: a minimum runtime of 0 and 3601 seconds is refused", not SchedSettingsOf(rawWith("minRuntimeSeconds", 0)).ok and not SchedSettingsOf(rawWith("minRuntimeSeconds", 3601)).ok)
    check("settings: rotation without caps is refused", not SchedSettingsOf(rawWith("mode", "rotation")).ok)
    raw = rawWith("mode", "rotation")
    raw.caps = SchedCapsOf(3, 1).value
    check("settings: rotation with caps on a 24-hour epoch is accepted", SchedSettingsOf(raw).ok)
    raw.epochHours = 12
    check("settings: caps with a 12-hour epoch are refused", not SchedSettingsOf(raw).ok)
    check("settings: a cap of 0 or 11 is refused, 1 and 10 accepted", not SchedCapsOf(0, 1).ok and not SchedCapsOf(3, 11).ok and SchedCapsOf(1, 10).ok)
    check("settings: curated takes the default tunables when none are given", SchedSettingsOf(rawWith("mode", "curated")).value.curated.repeatGapMs = 10800000# and SchedSettingsOf(rawWith("mode", "curated")).value.curated.pairUpToMs = 2100000#)
    raw = rawWith("mode", "curated")
    raw.repeatGapMs = 86460000#
    check("settings: curated with a repeat gap of 1441 minutes is refused", not SchedSettingsOf(raw).ok)
    raw.repeatGapMs = 86400000#
    check("settings: curated with a repeat gap of 1440 minutes is accepted", SchedSettingsOf(raw).ok)
    raw.repeatGapMs = 0#
    check("settings: curated with a repeat gap of 0 is accepted", SchedSettingsOf(raw).ok)
    raw.pairUpToMs = 0#
    check("settings: curated with pairUpToMs 0 is refused", not SchedSettingsOf(raw).ok)
    raw.pairUpToMs = 60000#
    check("settings: curated with pairUpToMs of one minute is accepted", SchedSettingsOf(raw).ok)
    check("settings: a mode that is not curated has no tunables", type(SchedSettingsOf(rawSettings()).value.curated) = "Invalid")

    check("runtime filter: no bound is refused", not SchedRuntimeFilterOf(invalid, invalid, invalid, invalid, invalid, invalid).ok)
    check("runtime filter: a minimum above its maximum is refused", not SchedRuntimeFilterOf(10, 5, invalid, invalid, invalid, invalid).ok and not SchedRuntimeFilterOf(invalid, invalid, 30, 20, invalid, invalid).ok)
    check("runtime filter: a bound of 0 is refused", not SchedRuntimeFilterOf(0, invalid, invalid, invalid, invalid, invalid).ok)
    filter = SchedRuntimeFilterOf(10, 90, invalid, invalid, invalid, 100)
    check("runtime filter: bounds in minutes become milliseconds", filter.ok and filter.value.minMs = 600000# and filter.value.maxMs = 5400000# and filter.value.episodeMinMs = invalid and filter.value.movieMaxMs = 6000000#)

    check("weights: 1 to 3 accepted", SchedWeightsOf({ "00000000000000000000000000000001": 3 }).ok)
    check("weights: 4 and 0 refused", not SchedWeightsOf({ "00000000000000000000000000000001": 4 }).ok and not SchedWeightsOf({ "00000000000000000000000000000001": 0 }).ok)
    check("weights: a title that is not a canonical ID is refused", not SchedWeightsOf({ "abc": 1 }).ok)
    check("keeps: a cap of 1 accepted, 0 refused", SchedKeepsOf({ "00000000000000000000000000000001": 1# }).ok and not SchedKeepsOf({ "00000000000000000000000000000001": 0# }).ok)
end sub

sub runItemChecks()
    id = hid(1)
    check("item: a plain movie is accepted", SchedDayItemOf(id, "movie", invalid, "2020-01-01", invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a third kind is refused", not SchedDayItemOf(id, "series", invalid, invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a kind in the wrong case is refused", not SchedDayItemOf(id, "Movie", invalid, invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: an upper-case ID, a short ID and a hyphenated ID are refused", not SchedDayItemOf("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", "movie", invalid, invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf(Right(id, 31), "movie", invalid, invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf("00000000-0000-0000-0000-000000000001", "movie", invalid, invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a series ID that is not canonical is refused", not SchedDayItemOf(id, "episode", "ABC", invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    dates = ["2020-1-01", "2020-13-01", "2020-01-00", "2020-01-32", "2020-01-01T00:00", "202-01-01", "0000-01-01", " 2020-01-01", "2020-01-01 ", "2020/01/01"]
    refused = true
    for each text in dates
        if SchedDayItemOf(id, "movie", invalid, text, invalid, invalid, invalid, 60000#, 0#, invalid).ok
            refused = false
            print "     accepted " + text
        end if
    end for
    check("item: ill-formed premiere dates are refused", refused)
    check("item: the dates 0001-01-01, 9999-12-31 and 2020-02-31 (a day 01 to 31 is all the format checks) are accepted", SchedDayItemOf(id, "movie", invalid, "0001-01-01", invalid, invalid, invalid, 60000#, 0#, invalid).ok and SchedDayItemOf(id, "movie", invalid, "9999-12-31", invalid, invalid, invalid, 60000#, 0#, invalid).ok and SchedDayItemOf(id, "movie", invalid, "2020-02-31", invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a date with non-ASCII digits is refused", not SchedDayItemOf(id, "movie", invalid, "2020-0" + Chr(1633) + "-01", invalid, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a production year of 0 and 10000 is refused, 1 and 9999 accepted", not SchedDayItemOf(id, "movie", invalid, invalid, 0, invalid, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf(id, "movie", invalid, invalid, 10000, invalid, invalid, 60000#, 0#, invalid).ok and SchedDayItemOf(id, "movie", invalid, invalid, 1, invalid, invalid, 60000#, 0#, invalid).ok and SchedDayItemOf(id, "movie", invalid, invalid, 9999, invalid, invalid, 60000#, 0#, invalid).ok)
    check("item: a negative season or episode is refused, 0 accepted", not SchedDayItemOf(id, "episode", invalid, invalid, invalid, -1, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf(id, "episode", invalid, invalid, invalid, invalid, -1, 60000#, 0#, invalid).ok and SchedDayItemOf(id, "episode", invalid, invalid, invalid, 0, 0, 60000#, 0#, invalid).ok)
    check("item: a movie with a series ID, a season or an episode is refused", not SchedDayItemOf(id, "movie", hid(2), invalid, invalid, invalid, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf(id, "movie", invalid, invalid, invalid, 1, invalid, 60000#, 0#, invalid).ok and not SchedDayItemOf(id, "movie", invalid, invalid, invalid, invalid, 1, 60000#, 0#, invalid).ok)
    made = SchedDayItemOf(id, "episode", hid(2), invalid, 1999, 1, 2, 60000#, 5#, 7#)
    check("item: a day item carries the scheduler item's fields and the pool's times", made.ok and made.value.dateText = "1999-01-01" and made.value.createdAtMs = 5# and made.value.deletedAtMs = 7# and made.value.isEpisode and made.value.seriesId = hid(2))

    ' Two items with one ID are refused whether or not either is kept; out-of-range times are refused for an item the pool leaves out.
    settings = mkSettings("chronological", "8", 1, true, 30, 24, 0, 0)
    one = mkItem(1, "movie", 30, invalid, invalid, invalid, invalid)
    short = mkItem(1, "movie", 0, invalid, invalid, invalid, invalid)
    check("day: duplicate IDs are refused", not SchedBuildDay(settings, [one, one], 0#, {}, {}, {}).ok)
    check("day: duplicate IDs are refused when one copy would be left out", not SchedBuildDay(settings, [one, short], 0#, {}, {}, {}).ok)
    late = SchedDayItemOf(hid(2), "movie", invalid, invalid, invalid, invalid, invalid, 1000#, 4503599627370497#, invalid).value
    check("day: a createdAt of 2^52 + 1 is refused, even for an item the pool leaves out", not SchedBuildDay(settings, [one, late], 0#, {}, {}, {}).ok)
    deleted = SchedDayItemOf(hid(2), "movie", invalid, invalid, invalid, invalid, invalid, 1800000#, 0#, 4503599627370497#).value
    check("day: a deletedAt of 2^52 + 1 is refused", not SchedBuildDay(settings, [one, deleted], 0#, {}, {}, {}).ok)
    edge = SchedDayItemOf(hid(2), "movie", invalid, invalid, invalid, invalid, invalid, 1800000#, -4503599627370496#, 4503599627370496#).value
    check("day: a createdAt of -2^52 and a deletedAt of 2^52 are in range", SchedBuildDay(settings, [one, edge], 0#, {}, {}, {}).ok)
    hourly = mkSettings("chronological", "8", 1, true, 30, 1, 0, 0)
    check("day: a day whose end is past 2^52 is refused, and so is one whose start is before -2^52", not SchedBuildDay(hourly, [one], 1300000000#, {}, {}, {}).ok and not SchedBuildDay(hourly, [one], -1300000000#, {}, {}, {}).ok)
    check("day: no items is one slate for the whole day", SchedBuildDay(settings, [], 0#, {}, {}, {}).value.blocks.count() = 1)
    check("day: an item too long for the epoch is left out (an empty cycle is one slate)", SchedBuildDay(hourly, [mkItem(1, "movie", 61, invalid, invalid, invalid, invalid)], 0#, {}, {}, {}).value.blocks.count() = 1)
end sub

sub runPoolMapping()
    ' The mapping layer: a pool item (RuleSnapshot.bs) and the three fields the snapshot does not carry become a day item.
    made = PoolItemOf({ id: hid(5), kind: "episode", libraryId: hid(1), seriesId: hid(6), productionYear: 1999, genres: [], tags: [], studios: [], runtimeMs: 1500000, createdAtMs: 10, deletedAtMs: 20 })
    check("mapping: the pool item builds", made.ok and type(made.value) = "roAssociativeArray")
    mapped = SchedDayItemFromPool(made.value, "1999-03-04", 2, 3)
    check("mapping: the day item has the pool item's ID, series, runtime and times", mapped.ok and mapped.value.id = hid(5) and mapped.value.seriesId = hid(6) and mapped.value.runtimeMs = 1500000# and mapped.value.createdAtMs = 10# and mapped.value.deletedAtMs = 20# and mapped.value.isEpisode)
    check("mapping: the premiere, season and episode are the caller's", mapped.value.dateText = "1999-03-04" and mapped.value.season = 2 and mapped.value.episode = 3)
    film = PoolItemOf({ id: hid(7), kind: "movie", libraryId: hid(1), productionYear: 2001, genres: [], tags: [], studios: [], runtimeMs: 5400000, createdAtMs: 0 })
    filmMapped = SchedDayItemFromPool(film.value, invalid, invalid, invalid)
    check("mapping: a film with no premiere is dated by its production year", filmMapped.ok and filmMapped.value.dateText = "2001-01-01" and not filmMapped.value.isEpisode and filmMapped.value.deletedAtMs = invalid)
    check("mapping: the mapping refuses what the item checks refuse (a film with a season)", not SchedDayItemFromPool(film.value, invalid, 1, invalid).ok)

    ' Settings from rules read by the reader.
    text = "{" + Chr(34) + "formatVersion" + Chr(34) + ":3," + Chr(34) + "seed" + Chr(34) + ":" + Chr(34) + "21" + Chr(34) + "," + Chr(34) + "sources" + Chr(34) + ":[{" + Chr(34) + "type" + Chr(34) + ":" + Chr(34) + "library" + Chr(34) + "," + Chr(34) + "id" + Chr(34) + ":" + Chr(34) + String(32, "a") + Chr(34) + "}]," + Chr(34) + "ordering" + Chr(34) + ":{" + Chr(34) + "mode" + Chr(34) + ":" + Chr(34) + "rotation" + Chr(34) + "}," + Chr(34) + "filters" + Chr(34) + ":{" + Chr(34) + "runtime" + Chr(34) + ":{" + Chr(34) + "minMinutes" + Chr(34) + ":10}}," + Chr(34) + "timing" + Chr(34) + ":{" + Chr(34) + "gridMinutes" + Chr(34) + ":60," + Chr(34) + "graceHours" + Chr(34) + ":3," + Chr(34) + "broadcastDay" + Chr(34) + ":{" + Chr(34) + "utcOffsetMinutes" + Chr(34) + ":-300," + Chr(34) + "start" + Chr(34) + ":" + Chr(34) + "06:00" + Chr(34) + "}}}"
    read = RulesReadText(text)
    check("rules: the example reads", read.kind = "ok")
    if read.kind = "ok"
        settings = SchedSettingsOfRules(read.rules)
        check("rules: the settings come from the rules, with the defaults", settings.ok and settings.value.orderingMode = "rotation" and settings.value.gridMinutes = 60 and settings.value.graceHours = 3 and settings.value.epochHours = 24 and settings.value.blockLength = 1 and settings.value.alignToGrid and settings.value.startMinuteOfDay = 360 and settings.value.utcOffsetMinutes = -300 and settings.value.minRuntimeMs = 60000#)
        check("rules: rotation gets the default caps (series 3, film 1) and the runtime filter in milliseconds", settings.ok and settings.value.caps.series = 3 and settings.value.caps.film = 1 and settings.value.runtimeFilter.minMs = 600000#)
        check("rules: the seed is the file's", settings.ok and U64ToHex(settings.value.seed) = "0000000000000015")
    end if
end sub

sub runFloorMath()
    check("floor division: 7 / 2 is 3 and -7 / 2 is -4", SchedFloorDiv(7#, 2#) = 3# and SchedFloorDiv(-7#, 2#) = -4#)
    check("floor division: an exact multiple stays and a negative exact multiple stays", SchedFloorDiv(1800000#, 1800000#) = 1# and SchedFloorDiv(-1800000#, 1800000#) = -1# and SchedFloorDiv(0#, 1800000#) = 0#)
    check("floor mod: from 0 up to b - 1", SchedFloorMod(-1#, 1800000#) = 1799999# and SchedFloorMod(1800000#, 1800000#) = 0# and SchedFloorMod(-1800000#, 1800000#) = 0#)
    check("floor mod: a quotient past 32 bits (2^52 - 1 over 900,000)", SchedFloorMod(4503599627370495#, 900000#) = 870495#)
    check("floor mod: -1000000000000001 mod 1800000 is 799999", SchedFloorMod(-1000000000000001#, 1800000#) = 799999#)
    check("whole text: -1, 0, 20760 and a number past 10^8", SchedWholeText(-1#) = "-1" and SchedWholeText(0#) = "0" and SchedWholeText(20760#) = "20760" and SchedWholeText(1300000000#) = "1300000000" and SchedWholeText(-4503599627370496#) = "-4503599627370496" and SchedWholeText(100000007#) = "100000007")
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.generated = 0
    runFile("lineup.json", LineupV1())
    runFile("lineup-v2.json", LineupV2())
    runFile("lineup-v3.json", LineupV3())
    runFile("lineup-v5.json", LineupV5())
    print "GENERATED " + m.generated.toStr()
    check("every check the generator promised ran (" + m.generated.toStr() + " of " + LineupCheckCount().toStr() + ")", m.generated = LineupCheckCount())
    runWorkedExample1()
    runWorkedExample2()
    runItem15WhatsOn()
    runItem21TrimWindow()
    runItem22CuratedDays()
    runDayTail()
    runFloorMath()
    runSettings()
    runItemChecks()
    runPoolMapping()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
