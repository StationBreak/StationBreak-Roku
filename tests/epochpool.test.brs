' Headless test for the pool of an epoch (src/source/core/EpochPool.bs): "Verify your client" item 13 (grace hours and the
' minimum runtime) and the rest of the conditions of "The pool of an epoch". Time is in milliseconds. A backtick stands for
' a double quote.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function same(a as dynamic, b as string) as boolean
    if (type(a) <> "String" and type(a) <> "roString") and (type(a) <> "String" and type(a) <> "roString")
        return false
    end if
    return RulesStrEq(a, b)
end function

function jq(text as string) as string
    out = ""
    for i = 1 to len(text)
        c = mid(text, i, 1)
        if c = "`"
            out = out + Chr(34)
        else
            out = out + c
        end if
    end for
    return out
end function

' The rules of a version 3 file whose timing is `timing` (JSON members of `timing`, after the broadcast day) and which has
' `more` (JSON members, each ending in a comma) before it.
function rulesOf(more as string, timing as string) as object
    id = String(32, "a")
    text = "{`formatVersion`:3,`seed`:`0`,`sources`:[{`type`:`library`,`id`:`" + id + "`}]," + more + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:-300,`start`:`06:00`}" + timing + "}}"
    result = RulesReadText(jq(text))
    if not same(result.kind, "ok")
        print "FAIL the rules did not read: " + jq(text)
        m.failed = m.failed + 1
        m.total = m.total + 1
    end if
    return result.rules
end function

function itemOf(createdAt as double, deletedAt as dynamic, runtimeMs as double) as object
    return TestItemOf({ id: String(32, "1"), kind: "movie", libraryId: String(32, "a"), genres: [], tags: [], createdAtMs: createdAt, deletedAtMs: deletedAt, runtimeMs: runtimeMs })
end function

function episodeOf(runtimeMs as double) as object
    return TestItemOf({ id: String(32, "2"), kind: "episode", libraryId: String(32, "a"), seriesId: invalid, genres: [], tags: [], runtimeMs: runtimeMs })
end function

sub main()
    m.total = 0
    m.failed = 0

    ' Item 6 of Verify your client: offset -300, start 06:00, 24-hour epochs. t = 46800000 is in epoch 0, which starts at 39600000.
    found = EpochOf(46800000#, -300, 6, 0, 24)
    start = found.epochStart
    check("epoch 0 starts at 39600000", start = 39600000#)

    rules = rulesOf("", "")
    inputs = EpochPoolInputsOf(rules)
    check("the default grace is 6 hours", inputs.graceHours = 6)
    check("the default minimum runtime is 60000 ms", inputs.minRuntimeMs = 60000#)
    check("the default epoch is 86400000 ms", inputs.epochMs = 86400000#)
    check("no runtime filter by default", type(inputs.runtimeFilter) = "Invalid")
    check("the cut-off is S - 21600000", EpochPoolCutoff(start, 6) = start - 21600000#)

    ' Item 13: created at S - 21600001 is in, at S - 21600000 is not.
    check("created at S - 21600001 is in the pool", EpochPoolHas(inputs, itemOf(start - 21600001#, invalid, 1800000#), start))
    check("created at S - 21600000 is not in the pool", not EpochPoolHas(inputs, itemOf(start - 21600000#, invalid, 1800000#), start))
    check("created long before is in the pool", EpochPoolHas(inputs, itemOf(0#, invalid, 1800000#), start))
    check("created after S is not in the pool", not EpochPoolHas(inputs, itemOf(start + 1#, invalid, 1800000#), start))

    ' Item 13: deleted at S - 21600000 is in, at S - 21600001 is not.
    check("deleted at S - 21600000 is in the pool", EpochPoolHas(inputs, itemOf(0#, start - 21600000#, 1800000#), start))
    check("deleted at S - 21600001 is not in the pool", not EpochPoolHas(inputs, itemOf(0#, start - 21600001#, 1800000#), start))
    check("deleted after the cut-off is in the pool", EpochPoolHas(inputs, itemOf(0#, start + 1000#, 1800000#), start))

    ' Item 13: a runtime of 59999 is out and 60000 is in; 86400000 is in and 86400001 is out.
    check("a runtime of 59999 ms is out", not EpochPoolHas(inputs, itemOf(0#, invalid, 59999#), start))
    check("a runtime of 60000 ms is in", EpochPoolHas(inputs, itemOf(0#, invalid, 60000#), start))
    check("a runtime of 86400000 ms is in", EpochPoolHas(inputs, itemOf(0#, invalid, 86400000#), start))
    check("a runtime of 86400001 ms is out", not EpochPoolHas(inputs, itemOf(0#, invalid, 86400001#), start))

    ' The grace hours and the minimum runtime come from the rules.
    custom = EpochPoolInputsOf(rulesOf("", ",`graceHours`:0,`minRuntimeSeconds`:300,`epochHours`:12"))
    check("grace 0: created at S - 1 is in", EpochPoolHas(custom, itemOf(start - 1#, invalid, 1800000#), start))
    check("grace 0: created at S is not", not EpochPoolHas(custom, itemOf(start, invalid, 1800000#), start))
    check("minimum runtime 300 s: 299999 ms is out", not EpochPoolHas(custom, itemOf(0#, invalid, 299999#), start))
    check("minimum runtime 300 s: 300000 ms is in", EpochPoolHas(custom, itemOf(0#, invalid, 300000#), start))
    check("12-hour epochs: 43200000 ms is in", EpochPoolHas(custom, itemOf(0#, invalid, 43200000#), start))
    check("12-hour epochs: 43200001 ms is out", not EpochPoolHas(custom, itemOf(0#, invalid, 43200001#), start))
    wide = EpochPoolInputsOf(rulesOf("", ",`graceHours`:48"))
    check("grace 48: created at S - 172800001 is in", EpochPoolHas(wide, itemOf(start - 172800001#, invalid, 1800000#), start))
    check("grace 48: created at S - 172800000 is not", not EpochPoolHas(wide, itemOf(start - 172800000#, invalid, 1800000#), start))

    ' The runtime filter: the general window and the window of the item's kind, both ends included, in minutes.
    general = EpochPoolInputsOf(rulesOf("`filters`:{`runtime`:{`minMinutes`:20,`maxMinutes`:40}},", ""))
    check("a general window is read in ms", general.runtimeFilter.minMs = 1200000# and general.runtimeFilter.maxMs = 2400000#)
    check("a window not given is open", type(general.runtimeFilter.episodeMinMs) = "Invalid" and type(general.runtimeFilter.movieMaxMs) = "Invalid")
    check("runtime filter: 1199999 is out", not EpochPoolHas(general, itemOf(0#, invalid, 1199999#), start))
    check("runtime filter: 1200000 is in", EpochPoolHas(general, itemOf(0#, invalid, 1200000#), start))
    check("runtime filter: 2400000 is in", EpochPoolHas(general, itemOf(0#, invalid, 2400000#), start))
    check("runtime filter: 2400001 is out", not EpochPoolHas(general, itemOf(0#, invalid, 2400001#), start))

    perKind = EpochPoolInputsOf(rulesOf("`filters`:{`runtime`:{`episode`:{`minMinutes`:10,`maxMinutes`:30},`movie`:{`minMinutes`:80}}},", ""))
    check("a window for one kind alone is a runtime filter", type(perKind.runtimeFilter) <> "Invalid")
    check("an episode of 9 minutes is out", not EpochPoolHas(perKind, episodeOf(540000#), start))
    check("an episode of 10 minutes is in", EpochPoolHas(perKind, episodeOf(600000#), start))
    check("an episode of 31 minutes is out", not EpochPoolHas(perKind, episodeOf(1860000#), start))
    check("a movie of 79 minutes is out", not EpochPoolHas(perKind, itemOf(0#, invalid, 4740000#), start))
    check("a movie of 80 minutes is in; the episode window never touches it", EpochPoolHas(perKind, itemOf(0#, invalid, 4800000#), start))

    ' EpochPoolBuild keeps the order given.
    inPool = itemOf(0#, invalid, 1800000#)
    outOfPool = itemOf(0#, invalid, 59999#)
    built = EpochPoolBuild(inputs, [outOfPool, inPool, outOfPool], start)
    check("the pool of the epoch keeps only the items that are in it", built.count() = 1)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
