' Headless test for the channel pool (issue #5): the golden vectors pool.json, pool-v2.json and pool-v3.json (generated into
' out/ by scripts/gen-vectors.js, PoolVectorsV1/V2/V3), then hand-written cases for "Verify your client" item 16 (an
' episode of a series missing from the snapshot is removed under a genre exclusion). scripts/test-runner.js runs this with
' the compiled core files and the generated data. Prints one FAIL line per failed check and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Exact string equality for a value that may not be a string.
function same(a as dynamic, b as string) as boolean
    if type(a) <> "roString" and type(a) <> "String"
        return false
    end if
    return RulesStrEq(a, b)
end function

' True when the two lists of strings are equal, in order, comparing code points.
function sameList(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if not RulesStrEq(a[i], b[i])
            return false
        end if
    end for
    return true
end function

' The IDs of the items, sorted ascending.
function sortedIds(items as object) as object
    ids = []
    for each entry in items
        ids.push(entry.id)
    end for
    ids.sort()
    return ids
end function

' The film or franchise map restricted to the pool, as a flat [item, collection, item, collection...] sorted by item.
function flatMapOf(map as object, items as object) as object
    flat = []
    for each id in sortedIds(items)
        if map.doesExist(id)
            flat.push(id)
            flat.push(map[id])
        end if
    end for
    return flat
end function

function readRules(label as string, text as string) as dynamic
    result = RulesReadText(text)
    check(label + ": the rules read", same(result.kind, "ok"))
    if not same(result.kind, "ok")
        return invalid
    end if
    return result.rules
end function

function snapshotOfCase(c as object) as object
    items = []
    for each o in c.items
        items.push(PoolItemOf(o))
    end for
    seriesList = []
    for each o in c.series
        seriesList.push(PoolSeriesOf(o))
    end for
    collections = []
    for each o in c.collections
        collections.push(PoolCollectionOf(o))
    end for
    return PoolSnapshotOf(items, seriesList, collections)
end function

sub runCase(label as string, c as object, version as integer)
    name = label + ": " + c.name
    rules = readRules(name, c.rulesText)
    if type(rules) <> "roAssociativeArray"
        return
    end if
    snapshot = snapshotOfCase(c)
    result = PoolEvaluate(rules, snapshot)
    if not result.ok
        check(name + ": the pool", false)
        return
    end if
    pool = result.value
    check(name + ": the pool", sameList(sortedIds(pool.items), c.expected))
    if type(c.films) <> "Invalid"
        films = PoolFilmCollections(rules, snapshot, pool.items)
        check(name + ": films", sameList(flatMapOf(films, pool.items), c.films))
    end if
    if version <> 3
        return
    end if
    curated = readRules(name + " (curated)", c.curatedText)
    if type(curated) = "roAssociativeArray"
        franchises = PoolFilmCollections(curated, snapshot, pool.items)
        check(name + ": franchises", sameList(flatMapOf(franchises, pool.items), c.franchises))
    else
        check(name + ": franchises", false)
    end if
    if type(c.afterRuntime) <> "Invalid"
        window = EpochPoolRuntimeFilterOf(rules.filters)
        kept = []
        for each entry in pool.items
            if EpochPoolRuntimeAdmits(window, entry.runtimeMs, entry.isEpisode)
                kept.push(entry)
            end if
        end for
        check(name + ": after the runtime filter", sameList(sortedIds(kept), c.afterRuntime))
    end if
end sub

sub runFile(label as string, cases as object, version as integer)
    for each c in cases
        runCase(label, c, version)
    end for
end sub

' --- Verify your client, item 16: the fail-closed case written out by hand ---------------------------------------------

function idOf(n as integer) as string
    text = n.toStr()
    return String(32 - len(text), "0") + text
end function

function failClosedSnapshot() as object
    library = idOf(1001)
    items = [
        PoolItemOf({ id: idOf(101), kind: "movie", libraryId: library, seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: ["Drama"], tags: [], studios: [] }),
        ' 201: its series 399 is NOT in the snapshot; its own genre is Comedy, not Horror.
        PoolItemOf({ id: idOf(201), kind: "episode", libraryId: library, seriesId: idOf(399), seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: ["Comedy"], tags: [], studios: [] }),
        ' 202: its series 301 is in the snapshot, with no genres.
        PoolItemOf({ id: idOf(202), kind: "episode", libraryId: library, seriesId: idOf(301), seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] }),
        ' 203: a loose episode, no series ID.
        PoolItemOf({ id: idOf(203), kind: "episode", libraryId: library, seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] })
    ]
    series = [PoolSeriesOf({ id: idOf(301), officialRating: invalid, genres: [], tags: [], studios: [] })]
    return PoolSnapshotOf(items, series, [])
end function

' A version 1 document over library 1001 with `members` (JSON members, each ending in a comma) before `timing`. A backtick
' stands for a double quote.
function docWith(members as string) as string
    text = "{`formatVersion`:1,`seed`:`0`,`sources`:[{`type`:`library`,`id`:`" + idOf(1001) + "`}]," + members + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"
    return jq(text)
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

sub runFailClosed()
    snapshot = failClosedSnapshot()
    rules = readRules("item 16", docWith("`exclusions`:[{`type`:`genre`,`name`:`Horror`}],"))
    if type(rules) = "roAssociativeArray"
        result = PoolEvaluate(rules, snapshot)
        check("item 16: the evaluation succeeds", result.ok)
        if result.ok
            check("item 16: the pool is 101, 202 and 203; 201 is removed with its series missing", sameList(sortedIds(result.value.items), [idOf(101), idOf(202), idOf(203)]))
        end if
    end if

    ' Control: with the series present, the same episode stays, so it is the missing series that removes it.
    withSeries = PoolSnapshotOf(snapshot.items, [PoolSeriesOf({ id: idOf(301), officialRating: invalid, genres: [], tags: [], studios: [] }), PoolSeriesOf({ id: idOf(399), officialRating: invalid, genres: [], tags: [], studios: [] })], [])
    if type(rules) = "roAssociativeArray"
        result = PoolEvaluate(rules, withSeries)
        check("item 16 control: with series 399 present, episode 201 stays", result.ok and sameList(sortedIds(result.value.items), [idOf(101), idOf(201), idOf(202), idOf(203)]))
    end if

    ' The same under a tag exclusion, and with no exclusion at all the episode is in the pool.
    tagRules = readRules("item 16 tag", docWith("`exclusions`:[{`type`:`tag`,`name`:`Horror`}],"))
    if type(tagRules) = "roAssociativeArray"
        result = PoolEvaluate(tagRules, snapshot)
        check("item 16 tag: episode 201 is removed", result.ok and sameList(sortedIds(result.value.items), [idOf(101), idOf(202), idOf(203)]))
    end if
    plain = readRules("item 16 none", docWith(""))
    if type(plain) = "roAssociativeArray"
        result = PoolEvaluate(plain, snapshot)
        check("item 16 none: with no exclusion all four are in the pool", result.ok and sameList(sortedIds(result.value.items), [idOf(101), idOf(201), idOf(202), idOf(203)]))
    end if

    ' Under a ceiling the missing series fails closed as well (rule 4), though no exclusion is involved. Every item is rated PG
    ' (an unrated item is blocked under any ceiling), so only the missing series tells 201 apart from 202.
    ceiling = readRules("item 16 ceiling", docWith("`maxRating`:`R`,"))
    if type(ceiling) = "roAssociativeArray"
        library = idOf(1001)
        rated = [
            PoolItemOf({ id: idOf(101), kind: "movie", libraryId: library, officialRating: "PG", genres: [], tags: [] }),
            PoolItemOf({ id: idOf(201), kind: "episode", libraryId: library, seriesId: idOf(399), officialRating: "PG", genres: [], tags: [] }),
            PoolItemOf({ id: idOf(202), kind: "episode", libraryId: library, seriesId: idOf(301), officialRating: "PG", genres: [], tags: [] }),
            PoolItemOf({ id: idOf(203), kind: "episode", libraryId: library, officialRating: "PG", genres: [], tags: [] })
        ]
        ratedSnapshot = PoolSnapshotOf(rated, [PoolSeriesOf({ id: idOf(301), officialRating: "PG", genres: [], tags: [], studios: [] })], [])
        result = PoolEvaluate(ceiling, ratedSnapshot)
        check("item 16 ceiling: episode 201 is blocked by the ceiling", result.ok and sameList(sortedIds(result.value.items), [idOf(101), idOf(202), idOf(203)]))
        result = PoolEvaluate(ceiling, snapshot)
        check("item 16 ceiling: unrated items are blocked under any ceiling", result.ok and result.value.items.count() = 0)
    end if
end sub

' --- The preconditions -----------------------------------------------------------------------------------------------

sub runPreconditions()
    snapshot = failClosedSnapshot()
    ' A ceiling that is not on the ladder fails, whatever the items (an empty snapshot too).
    rules = readRules("precondition", docWith("`maxRating`:`R`,"))
    if type(rules) = "roAssociativeArray"
        rules.maxRating = "PG-17"
        result = PoolEvaluate(rules, PoolSnapshotOf([], [], []))
        check("a ceiling off the ladder fails even with no items", not result.ok and same(result.reason, "The rating ceiling is not on the ladder"))
        rules.maxRating = "pg-13"
        result = PoolEvaluate(rules, snapshot)
        check("a ceiling is spelled exactly: pg-13 is not on the ladder", not result.ok)
        rules.maxRating = "PG-13"
        result = PoolEvaluate(rules, snapshot)
        check("a ceiling on the ladder is accepted", result.ok)
    end if
    ' A duplicate ID fails, naming the ID, in or out of order.
    plain = readRules("precondition plain", docWith(""))
    if type(plain) = "roAssociativeArray"
        movie = { id: idOf(101), kind: "movie", libraryId: idOf(1001), seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] }
        other = { id: idOf(102), kind: "movie", libraryId: idOf(1001), seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] }
        result = PoolEvaluate(plain, PoolSnapshotOf([PoolItemOf(movie), PoolItemOf(movie)], [], []))
        check("a duplicate ID in order fails and names the ID", not result.ok and same(result.reason, "Duplicate item ID " + idOf(101) + ": an item may be given only once"))
        result = PoolEvaluate(plain, PoolSnapshotOf([PoolItemOf(other), PoolItemOf(movie), PoolItemOf(other)], [], []))
        check("a duplicate ID out of order fails and names the ID", not result.ok and same(result.reason, "Duplicate item ID " + idOf(102) + ": an item may be given only once"))
        result = PoolEvaluate(plain, PoolSnapshotOf([PoolItemOf(other), PoolItemOf(movie)], [], []))
        check("items out of order but unique are accepted", result.ok and result.value.items.count() = 2)
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0

    runFile("pool.json", PoolVectorsV1(), 1)
    runFile("pool-v2.json", PoolVectorsV2(), 2)
    runFile("pool-v3.json", PoolVectorsV3(), 3)
    vectorChecks = m.total
    check("every vector check ran: " + vectorChecks.toStr() + " of " + PoolVectorCheckCount().toStr(), vectorChecks = PoolVectorCheckCount())

    runFailClosed()
    runPreconditions()

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
