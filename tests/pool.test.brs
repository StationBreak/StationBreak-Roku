' Headless test for the channel pool (issue #5): the golden vectors pool.json, pool-v2.json and pool-v3.json (generated into
' out/ by scripts/gen-vectors.js, PoolVectorsV1/V2/V3/V4, and V4AsV3), then hand-written cases for "Verify your client" item 16 (an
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
    if (type(a) <> "String" and type(a) <> "roString") and (type(a) <> "String" and type(a) <> "roString")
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

' The IDs of the items, in the order given.
function idsInOrder(items as object) as object
    ids = []
    for each entry in items
        ids.push(entry.id)
    end for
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
    return TestSnapshotOf(c.items, c.series, c.collections)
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
    ' The snapshot is in canonical ID order whatever order the server sent: the same pool, in ascending ID order, from the reversed items.
    reversed = []
    for i = c.items.count() - 1 to 0 step -1
        reversed.push(c.items[i])
    end for
    again = PoolEvaluate(rules, TestSnapshotOf(reversed, c.series, c.collections))
    check(name + ": the reversed server order gives the same pool, in ID order", again.ok and sameList(idsInOrder(again.value.items), idsInOrder(pool.items)) and sameList(idsInOrder(pool.items), sortedIds(pool.items)))
    if c.films <> invalid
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
    if c.afterRuntime <> invalid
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

function failClosedItems() as object
    library = idOf(1001)
    return [
        { id: idOf(101), kind: "movie", libraryId: library, seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: ["Drama"], tags: [], studios: [] },
        ' 201: its series 399 is NOT in the snapshot; its own genre is Comedy, not Horror.
        { id: idOf(201), kind: "episode", libraryId: library, seriesId: idOf(399), seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: ["Comedy"], tags: [], studios: [] },
        ' 202: its series 301 is in the snapshot, with no genres.
        { id: idOf(202), kind: "episode", libraryId: library, seriesId: idOf(301), seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] },
        ' 203: a loose episode, no series ID.
        { id: idOf(203), kind: "episode", libraryId: library, seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] }
    ]
end function

function failClosedSnapshot() as object
    return TestSnapshotOf(failClosedItems(), [{ id: idOf(301), officialRating: invalid, genres: [], tags: [], studios: [] }], [])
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
    withSeries = TestSnapshotOf(failClosedItems(), [{ id: idOf(301), officialRating: invalid, genres: [], tags: [], studios: [] }, { id: idOf(399), officialRating: invalid, genres: [], tags: [], studios: [] }], [])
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
            { id: idOf(101), kind: "movie", libraryId: library, officialRating: "PG", genres: [], tags: [] },
            { id: idOf(201), kind: "episode", libraryId: library, seriesId: idOf(399), officialRating: "PG", genres: [], tags: [] },
            { id: idOf(202), kind: "episode", libraryId: library, seriesId: idOf(301), officialRating: "PG", genres: [], tags: [] },
            { id: idOf(203), kind: "episode", libraryId: library, officialRating: "PG", genres: [], tags: [] }
        ]
        ratedSnapshot = TestSnapshotOf(rated, [{ id: idOf(301), officialRating: "PG", genres: [], tags: [], studios: [] }], [])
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
        result = PoolEvaluate(rules, TestSnapshotOf([], [], []))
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
        result = PoolEvaluate(plain, TestSnapshotOf([movie, movie], [], []))
        check("a duplicate ID in order fails, and the reason names no ID", not result.ok and same(result.reason, "Duplicate item ID: an item may be given only once"))
        result = PoolEvaluate(plain, TestSnapshotOf([other, movie, other], [], []))
        check("a duplicate ID out of order fails, and the reason names no ID", not result.ok and same(result.reason, "Duplicate item ID: an item may be given only once"))
        result = PoolEvaluate(plain, TestSnapshotOf([other, movie], [], []))
        check("items out of order but unique are accepted", result.ok and result.value.items.count() = 2)
    end if
end sub


' --- Hostile data: the snapshot builders are the boundary for server data (RuleSnapshot.bs) ------------------------------------

function goodItem() as object
    return { id: idOf(101), kind: "movie", libraryId: idOf(1001), genres: ["Drama"], tags: [], studios: [], runtimeMs: 1800000#, createdAtMs: 0# }
end function

' A copy of `o` with `key` set to `value`.
function withKey(o as object, key as string, value as dynamic) as object
    out = {}
    for each name in o
        out[name] = o[name]
    end for
    out[key] = value
    return out
end function

' The item built from `o`: failed (the snapshot must fail), dropped (left out) or built.
function verdictOf(o as dynamic) as string
    result = PoolItemOf(o)
    if not result.ok
        return "failed"
    end if
    if result.value = invalid
        return "dropped"
    end if
    return "built"
end function

sub expectVerdict(label as string, o as dynamic, wanted as string)
    check(label + ": " + wanted, same(verdictOf(o), wanted))
end sub

sub runHostile()
    hexId = "ABCDEF00000000000000000000000001"

    ' Mixed-case and braced IDs are repaired as the reference's normaliseId does, so every ID in the snapshot is canonical.
    built = PoolItemOf(withKey(goodItem(), "id", hexId))
    check("a capitalised ID is normalised to lower case", built.ok and same(built.value.id, "abcdef00000000000000000000000001"))
    built = PoolItemOf(withKey(goodItem(), "id", "{ABCDEF00-0000-0000-0000-000000000001}"))
    check("a braced, hyphenated ID is normalised", built.ok and same(built.value.id, "abcdef00000000000000000000000001"))
    built = PoolItemOf(withKey(goodItem(), "libraryId", String(32, "A")))
    check("a capitalised library ID is normalised", built.ok and same(built.value.libraryId, String(32, "a")))
    both = PoolSnapshotOf([TestWithDefaults(withKey(goodItem(), "id", hexId)), TestWithDefaults(withKey(goodItem(), "id", LCase(hexId)))], [], [])
    check("IDs that differ only in case build", both.ok)
    if both.ok
        rules = readRules("hostile", docWith(""))
        result = PoolEvaluate(rules, both.value)
        check("IDs that differ only in case are the same ID, so a duplicate", not result.ok and same(result.reason, "Duplicate item ID: an item may be given only once"))
    end if
    rules = readRules("hostile library", jq("{`formatVersion`:1,`seed`:`0`,`sources`:[{`type`:`library`,`id`:`" + String(32, "a") + "`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    upperLibrary = PoolSnapshotOf([TestWithDefaults(withKey(goodItem(), "libraryId", String(32, "A")))], [], [])
    if type(rules) = "roAssociativeArray" and upperLibrary.ok
        result = PoolEvaluate(rules, upperLibrary.value)
        check("an item of a capitalised library ID is in the pool of that library", result.ok and result.value.items.count() = 1)
    end if

    ' An ID that is not text, or not an ID, fails the snapshot, whatever the field (item, library, series, season).
    notIds = [5, 1.5, invalid, {}, [], true, "", "xyz", String(31, "a"), String(33, "a"), String(32, "g"), String(5000, "a"), "{" + String(32, "a"), Chr(0) + String(31, "a")]
    for each bad in notIds
        expectVerdict("an item ID of type " + type(bad), withKey(goodItem(), "id", bad), "failed")
        expectVerdict("a library ID of type " + type(bad), withKey(goodItem(), "libraryId", bad), "failed")
    end for
    for each bad in [5, 1.5, {}, [], true, "", "xyz", String(33, "a"), String(5000, "a")]
        expectVerdict("a series ID of type " + type(bad), withKey(goodItem(), "seriesId", bad), "failed")
        expectVerdict("a season ID of type " + type(bad), withKey(goodItem(), "seasonId", bad), "failed")
    end for
    expectVerdict("a null series ID is a loose episode", withKey(withKey(goodItem(), "kind", "episode"), "seriesId", invalid), "built")
    expectVerdict("a null season ID is none", withKey(goodItem(), "seasonId", invalid), "built")

    ' Not an item at all, and keys that are not the keys: no crash, and the snapshot fails.
    for each bad in [invalid, 5, "text", [], true]
        expectVerdict("an item that is a " + type(bad), bad, "failed")
        check("a snapshot with an item that is a " + type(bad) + " fails", not PoolSnapshotOf([bad], [], []).ok)
        check("a snapshot with a series that is a " + type(bad) + " fails", not PoolSnapshotOf([], [bad], []).ok)
        check("a snapshot with a collection that is a " + type(bad) + " fails", not PoolSnapshotOf([], [], [bad]).ok)
    end for
    expectVerdict("an item with no keys", {}, "failed")
    expectVerdict("an item whose key is not id", { "id ": idOf(101), kind: "movie", libraryId: idOf(1001), runtimeMs: 1#, createdAtMs: 0# }, "failed")
    expectVerdict("an item with odd extra keys is read, the keys ignored", withKey(withKey(goodItem(), "", 1), "  x ", [invalid]), "built")
    expectVerdict("an item with no library", { id: idOf(101), kind: "movie", runtimeMs: 1#, createdAtMs: 0# }, "failed")
    check("a snapshot made of values that are not lists fails", not PoolSnapshotOf(5, [], []).ok and not PoolSnapshotOf([], "x", []).ok and not PoolSnapshotOf([], [], invalid).ok)

    ' kind: text "movie" or "episode", exactly; any other type or spelling leaves the item out.
    for each bad in [5, invalid, [], {}, true, "", "Movie", "MOVIE", "episode ", "series", "season", "collection"]
        expectVerdict("a kind of type " + type(bad), withKey(goodItem(), "kind", bad), "dropped")
    end for
    expectVerdict("an item with no kind", { id: idOf(101), libraryId: idOf(1001), runtimeMs: 1#, createdAtMs: 0# }, "dropped")

    ' genres, tags, studios: the entries that are text are kept; a list that is not a list leaves the item out.
    mixed = PoolItemOf(withKey(goodItem(), "genres", [5, invalid, "Drama", {}, [], "FUN", 1.5]))
    check("a genre list keeps only its text entries", mixed.ok and mixed.value.genres.count() = 2 and same(mixed.value.genres[0], "Drama") and same(mixed.value.genres[1], "FUN"))
    check("the folded genres are the folded text entries", mixed.ok and mixed.value.foldedGenres.count() = 2 and same(mixed.value.foldedGenres[1], "fun"))
    mixed = PoolItemOf(withKey(goodItem(), "tags", [5, "Tag"]))
    check("a tag list keeps only its text entries", mixed.ok and mixed.value.tags.count() = 1)
    mixed = PoolItemOf(withKey(goodItem(), "studios", [5, invalid, "Studio A"]))
    check("a studio list keeps only its text entries", mixed.ok and mixed.value.studios.count() = 1 and mixed.value.foldedStudios.count() = 1)
    for each key in ["genres", "tags", "studios"]
        for each bad in ["Drama", 5, {}, true]
            expectVerdict("a " + key + " member of type " + type(bad), withKey(goodItem(), key, bad), "dropped")
        end for
        expectVerdict("a null " + key + " member is an empty list", withKey(goodItem(), key, invalid), "built")
    end for

    ' productionYear: a whole number or none.
    for each bad in ["1999", 1999.5, {}, [], true, "", 1.0E+30]
        expectVerdict("a year of type " + type(bad), withKey(goodItem(), "productionYear", bad), "dropped")
    end for
    expectVerdict("a whole year", withKey(goodItem(), "productionYear", 1999), "built")
    built = PoolItemOf(withKey(goodItem(), "productionYear", 1999.0))
    check("a whole-number Float year is accepted as an Integer", built.ok and (type(built.value.productionYear) = "Integer" or type(built.value.productionYear) = "roInt" or type(built.value.productionYear) = "roInteger") and built.value.productionYear = 1999)
    expectVerdict("a LongInteger time past 2^53 is left out", withKey(goodItem(), "createdAtMs", 9223372036854775807&), "dropped")
    expectVerdict("an Integer time is read", withKey(goodItem(), "createdAtMs", 2147483647), "built")
    expectVerdict("a null year is none", withKey(goodItem(), "productionYear", invalid), "built")

    ' officialRating: text or none ("" and " " are ratings of their own).
    for each bad in [5, {}, [], true]
        expectVerdict("a rating of type " + type(bad), withKey(goodItem(), "officialRating", bad), "dropped")
    end for
    expectVerdict("a rating that is blank text", withKey(goodItem(), "officialRating", " "), "built")
    expectVerdict("a null rating is none", withKey(goodItem(), "officialRating", invalid), "built")

    ' Times: runtimeMs and createdAtMs are required numbers, deletedAtMs a number or none. Text, null and absent are not numbers.
    for each bad in ["1800000", invalid, {}, [], true, (4000000000# * 4000000000#)]
        expectVerdict("a runtime of type " + type(bad), withKey(goodItem(), "runtimeMs", bad), "dropped")
        expectVerdict("a creation time of type " + type(bad), withKey(goodItem(), "createdAtMs", bad), "dropped")
    end for
    for each bad in ["5", {}, [], true, (4000000000# * 4000000000#)]
        expectVerdict("a deletion time of type " + type(bad), withKey(goodItem(), "deletedAtMs", bad), "dropped")
    end for
    expectVerdict("an item with no runtime is left out (no default is invented)", { id: idOf(101), kind: "movie", libraryId: idOf(1001), createdAtMs: 0# }, "dropped")
    expectVerdict("an item with no creation time is left out", { id: idOf(101), kind: "movie", libraryId: idOf(1001), runtimeMs: 1# }, "dropped")
    expectVerdict("a null deletion time is none", withKey(goodItem(), "deletedAtMs", invalid), "built")
    for each good in [5, 5&, 5.5, 0# + 5.5]
        expectVerdict("a deletion time of type " + type(good), withKey(goodItem(), "deletedAtMs", good), "built")
    end for
    built = PoolItemOf(withKey(goodItem(), "runtimeMs", 90000))
    check("a whole runtime becomes a double", built.ok and (type(built.value.runtimeMs) = "Double" or type(built.value.runtimeMs) = "roDouble" or type(built.value.runtimeMs) = "Float" or type(built.value.runtimeMs) = "roFloat") and built.value.runtimeMs = 90000#)

    ' A name that can never match is not folded: it is longer than a rules file's name can be.
    built = PoolItemOf(withKey(goodItem(), "genres", [String(257, "A"), String(256, "B"), "c"]))
    check("a genre over 256 characters is left out of the folded list, the others kept", built.ok and built.value.foldedGenres.count() = 2 and same(built.value.foldedGenres[0], String(256, "b")))
    built = PoolItemOf(withKey(goodItem(), "studios", [String(257, "A"), "Studio"]))
    check("a studio over 256 characters is dropped, as the sync does", built.ok and built.value.studios.count() = 1 and built.value.foldedStudios.count() = 1)

    ' Members of a collection: IDs only. A member that is not text, or not an ID, fails the snapshot; capitals are repaired.
    for each bad in [5, invalid, {}, [], true, "", "nope", String(5000, "b")]
        check("a collection member of type " + type(bad) + " fails", not PoolCollectionOf({ id: idOf(401), movies: [bad], episodes: [], series: [], seasons: [] }).ok)
        check("a collection ID of type " + type(bad) + " fails", not PoolCollectionOf({ id: bad, movies: [], episodes: [], series: [], seasons: [] }).ok)
    end for
    for each key in ["movies", "episodes", "series", "seasons"]
        check("a collection's " + key + " that is not a list fails", not PoolCollectionOf(withKey({ id: idOf(401) }, key, "text")).ok)
        check("a collection's " + key + " that is null is empty", PoolCollectionOf(withKey({ id: idOf(401) }, key, invalid)).ok)
    end for
    collection = PoolCollectionOf({ id: String(32, "C"), name: 5, movies: [String(32, "D")], episodes: [], series: [], seasons: [] })
    check("a collection's capitalised IDs are normalised and a name that is not text is no name", collection.ok and same(collection.value.id, String(32, "c")) and same(collection.value.movies[0], String(32, "d")) and collection.value.name = invalid)
    check("two collections with one ID fail the snapshot", not PoolSnapshotOf([], [], [{ id: String(32, "c") }, { id: String(32, "C") }]).ok)

    ' A series with the wrong type is left out; its episode then fails closed under a genre exclusion, like one with a missing series.
    badSeries = PoolSnapshotOf([TestWithDefaults({ id: idOf(201), kind: "episode", libraryId: idOf(1001), seriesId: idOf(301), genres: [], tags: [] })], [{ id: idOf(301), officialRating: 5, genres: [], tags: [] }], [])
    check("a series with a rating that is not text is left out and counted", badSeries.ok and badSeries.value.droppedSeries = 1 and badSeries.value.series.count() = 0)
    horror = readRules("hostile series", docWith("`exclusions`:[{`type`:`genre`,`name`:`Horror`}],"))
    if type(horror) = "roAssociativeArray" and badSeries.ok
        result = PoolEvaluate(horror, badSeries.value)
        check("the episode of a series that was left out is removed under a genre exclusion", result.ok and result.value.items.count() = 0)
    end if
    check("a series with no canonical ID fails the snapshot", not PoolSnapshotOf([], [{ id: "zz", genres: [] }], []).ok)
    check("two series with one ID fail the snapshot", not PoolSnapshotOf([], [{ id: String(32, "a") }, { id: String(32, "A") }], []).ok)

    ' Items that were left out are counted, never named.
    counted = PoolSnapshotOf([TestWithDefaults(goodItem()), withKey(goodItem(), "kind", 5), withKey(goodItem(), "runtimeMs", "x")], [], [])
    check("items left out are counted", counted.ok and counted.value.items.count() = 1 and counted.value.droppedItems = 2)
    reasons = [PoolItemOf(withKey(goodItem(), "id", "SECRET-" + String(5, "x"))).reason, PoolCollectionOf({ id: idOf(401), movies: ["SECRET-yyy"] }).reason, PoolSnapshotOf([], [], [{ id: String(32, "c") }, { id: String(32, "c") }]).reason]
    clean = true
    for each reason in reasons
        if not PoolIsText(reason) or Instr(1, reason, "SECRET") > 0
            clean = false
        end if
    end for
    check("a failure's reason holds no server text", clean)
end sub

' --- The series side is answered once per series (SourceMatcher.bs, PoolNamesMatch) ------------------------------------------

' `count` episodes of one series (ID 301) in library 1001, with the series' genres `seriesGenres`.
function manyEpisodes(count as integer, seriesGenres as object) as object
    items = []
    for i = 1 to count
        items.push({ id: idOf(10000 + i), kind: "episode", libraryId: idOf(1001), seriesId: idOf(301), genres: [], tags: [] })
    end for
    return TestSnapshotOf(items, [{ id: idOf(301), genres: seriesGenres, tags: [] }], [])
end function

function numberedGenres(count as integer, prefix as string) as object
    names = []
    for i = 1 to count
        names.push(prefix + i.toStr())
    end for
    return names
end function

' A genre source for each name, as the JSON text of `sources`.
function genreSources(names as object) as string
    out = "[{`type`:`library`,`id`:`" + idOf(1002) + "`}"
    for each name in names
        out = out + ",{`type`:`genre`,`name`:`" + name + "`}"
    end for
    return out + "]"
end function

function rulesOver(sourcesJson as string, more as string) as dynamic
    return readRules("series cache", jq("{`formatVersion`:1,`seed`:`0`,`sources`:" + sourcesJson + "," + more + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
end function

' Milliseconds of one evaluation, the best of five (a shared or loaded machine only ever makes a pass slower, so more passes find the quiet one).
function evaluationTime(rules as object, snapshot as object) as integer
    best = 2147483647
    for pass = 1 to 5
        timer = CreateObject("roTimespan")
        result = PoolEvaluate(rules, snapshot)
        elapsed = timer.TotalMilliseconds()
        check("the timed evaluation succeeds", result.ok)
        if elapsed < best
            best = elapsed
        end if
    end for
    return best
end function

sub runSeriesCache()
    genres = numberedGenres(100, "g")
    withHit = numberedGenres(100, "g")
    withHit.push("Horror")
    ' The same pool with or without the cache's help: every episode takes its series' genre; none takes a genre it lacks.
    snapshot = manyEpisodes(20, withHit)
    names = numberedGenres(20, "other")
    names.push("HORROR")
    hit = rulesOver(genreSources(names), "")
    miss = rulesOver(genreSources(numberedGenres(20, "other")), "")
    if type(hit) = "roAssociativeArray" and type(miss) = "roAssociativeArray"
        result = PoolEvaluate(hit, snapshot)
        check("every episode matches the genre only its series has", result.ok and result.value.items.count() = 20)
        result = PoolEvaluate(miss, snapshot)
        check("no episode matches a genre its series lacks", result.ok and result.value.items.count() = 0)
    end if
    ' A tag/genre exclusion asks the same question of each episode's series: the cached answer is the same for all of them.
    exclude = rulesOver("[{`type`:`library`,`id`:`" + idOf(1001) + "`}]", "`exclusions`:[{`type`:`genre`,`name`:`horror`}],")
    if type(exclude) = "roAssociativeArray"
        result = PoolEvaluate(exclude, snapshot)
        check("a genre exclusion removes every episode of a series that has the genre", result.ok and result.value.items.count() = 0)
        result = PoolEvaluate(exclude, manyEpisodes(20, genres))
        check("and keeps every episode of one that does not", result.ok and result.value.items.count() = 20)
    end if

    ' The cost does not grow with episodes x series names: 8 times the episodes, a series of 100 genres against 40 rules. Uncached,
    ' the series scan repeats for each episode (about 7 times the time); cached, it is paid once, so the time stays near the same.
    big = numberedGenres(100, "s")
    rules = rulesOver(genreSources(numberedGenres(40, "r")), "")
    if type(rules) = "roAssociativeArray"
        small = evaluationTime(rules, manyEpisodes(5, big))
        large = evaluationTime(rules, manyEpisodes(40, big))
        ' The ratio is the intent: cached the time stays near the same (about 1 to 2 times on a quiet machine, and the pass that failed CI under load read 3.6), uncached it is about 7.4 times (measured by switching the
        ' cache off: 1671 ms and 12360 ms). Under 5 times separates the two with room on both sides; the old bound of 3 sat inside the noise of a loaded runner.
        check("8 times the episodes costs under 5 times the time (" + small.toStr() + " ms, " + large.toStr() + " ms)", large < 5 * small + 50)
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0

    runFile("pool.json", PoolVectorsV1(), 1)
    runFile("pool-v2.json", PoolVectorsV2(), 2)
    runFile("pool-v3.json", PoolVectorsV3(), 3)
    ' Format 4 (ADR-0026): pool-v4.json as a file that says 4 (studio fold 2), then as one that says 3 (fold 1, expectedV3). The version
    ' given is not 3, so the pool-v3.json extras are not run on them.
    runFile("pool-v4.json", PoolVectorsV4(), 4)
    runFile("pool-v4.json (as 3)", PoolVectorsV4AsV3(), 0)
    vectorChecks = m.total
    check("every vector check ran: " + vectorChecks.toStr() + " of " + PoolVectorCheckCount().toStr(), vectorChecks = PoolVectorCheckCount())

    runFailClosed()
    runPreconditions()
    runHostile()
    runSeriesCache()

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
