' Headless end-to-end test of the Jellyfin client's network-free half against the pool (issue #8, "done when"): synthetic recorded
' answers (item pages, a series page, a collection and its members) go through the parsers into a snapshot (RuleSnapshot.bs
' PoolSnapshotOf), and rules read by the rules reader are evaluated over it (PoolEvaluate). Nothing here is a real server's data.
' A backtick in a fixture is a double quote.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function jq(text as string) as string
    return text.replace("`", chr(34))
end function

function resp(body as string) as object
    return { status: 200, headers: {}, body: jq(body) }
end function

function LIB() as string
    return "0123456789abcdef0123456789abcdef"
end function

function LIB2() as string
    return "fedcba9876543210fedcba9876543210"
end function

function SYNTH_SERIES() as string
    return "5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e5e"
end function

function BOXID() as string
    return "b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0"
end function

function itemJson(id as string, kind as string, ticks as string, extra as string) as string
    text = "{`Id`:`" + id + "`,`Type`:`" + kind + "`,`DateCreated`:`2024-01-01T00:00:00Z`"
    if ticks <> ""
        text = text + ",`RunTimeTicks`:" + ticks
    end if
    return text + extra + "}"
end function

function id32(c as string) as string
    return String(32, c)
end function

function rulesOf(sources as string) as object
    r = RulesReadText(jq("{`formatVersion`:3,`seed`:`1`,`sources`:[" + sources + "],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    if r.kind <> "ok"
        check("the rules read: " + r.kind, false)
        return {}
    end if
    return r.rules
end function

' The ids of a pool as one text, sorted.
function poolIds(result as object) as string
    ids = []
    for each item in result.value.items
        ids.push(item.id)
    end for
    ids.sort()
    return ids.join(",")
end function

sub main()
    m.total = 0
    m.failed = 0

    ' Two pages of library one (limit 3, total 5) and one page of library two.
    p1 = "{`Items`:[" + itemJson(id32("1"), "Movie", "36000000000", ",`Genres`:[`Drama`],`ProductionYear`:1999,`OfficialRating`:`PG`,`Studios`:[{`Name`:`Acme`}]") + "," + itemJson(id32("2"), "Movie", "54000000000", ",`Genres`:[`Comedy`],`OfficialRating`:`R`") + "," + itemJson(id32("3"), "Episode", "18000000000", ",`SeriesId`:`" + SYNTH_SERIES() + "`,`SeasonId`:`" + id32("a") + "`,`ParentIndexNumber`:1,`IndexNumber`:1") + "],`TotalRecordCount`:5,`StartIndex`:0}"
    p2 = "{`Items`:[" + itemJson(id32("4"), "Episode", "18000000000", ",`SeriesId`:`" + SYNTH_SERIES() + "`,`SeasonId`:`" + id32("a") + "`,`ParentIndexNumber`:1,`IndexNumber`:2") + "," + itemJson(id32("5"), "Movie", "", ",`Genres`:[`Drama`]") + "],`StartIndex`:3}"
    p3 = "{`Items`:[" + itemJson(id32("6"), "Movie", "36000000000", ",`Genres`:[`drama`]") + "],`TotalRecordCount`:1,`StartIndex`:0}"
    first = JfParseItemsPage(resp(p1), LIB(), 0, 3)
    check("the first page parses", first.ok and first.value.items.count() = 3 and first.value.totalCount = 5)
    walk = JfNextPage(0, first.value.items.count(), first.value.totalCount, 3)
    check("the walk asks for the second page", walk.ok and walk.value.startIndex = 3 and walk.value.limit = 3)
    second = JfParseItemsPage(resp(p2), LIB(), walk.value.startIndex, walk.value.limit)
    check("the second page parses", second.ok and second.value.items.count() = 2 and second.value.totalCount = invalid)
    done = JfNextPage(3, second.value.items.count(), first.value.totalCount, 3)
    check("the walk is complete after the second page", done.ok and done.value = invalid)
    other = JfParseItemsPage(resp(p3), LIB2(), 0, 200)
    check("a second library parses", other.ok and JfSame(other.value.items[0].libraryId, LIB2()))

    raw = []
    for each item in first.value.items
        raw.push(item)
    end for
    for each item in second.value.items
        raw.push(item)
    end for
    for each item in other.value.items
        raw.push(item)
    end for

    seriesPage = JfParseSeriesPage(resp("{`Items`:[{`Id`:`" + SYNTH_SERIES() + "`,`Name`:`n`,`OfficialRating`:`TV-14`,`Genres`:[`Anime`],`Studios`:[{`Name`:`Net`}]}],`TotalRecordCount`:1,`StartIndex`:0}"), 0, 200)
    check("the series page parses", seriesPage.ok)
    boxes = JfParseCollectionsPage(resp("{`Items`:[{`Id`:`" + BOXID() + "`,`Name`:`Box`}],`TotalRecordCount`:1,`StartIndex`:0}"), 0, 100)
    members = JfParseCollectionMembersPage(resp("{`Items`:[{`Id`:`" + id32("2") + "`,`Type`:`Movie`},{`Id`:`" + id32("6") + "`,`Type`:`Movie`},{`Id`:`" + SYNTH_SERIES() + "`,`Type`:`Series`}],`TotalRecordCount`:3,`StartIndex`:0}"), 0, 100)
    check("the collection pages parse", boxes.ok and members.ok)
    collection = JfCollectionFromMembers(boxes.value.collections[0], members.value.members)

    built = PoolSnapshotOf(raw, seriesPage.value.series, [collection])
    check("the pool accepts the parsed answers as a snapshot", built.ok)
    snapshot = built.value
    check("the snapshot holds the movies and episodes with a runtime", snapshot.items.count() = 5 and snapshot.droppedItems = 1 and snapshot.droppedSeries = 0)
    check("the item with no runtime is left out, as the spec says", snapshot.droppedItems = 1)
    check("the series is in the snapshot, keyed by its canonical id", snapshot.series.doesExist(SYNTH_SERIES()) and JfSame(snapshot.series[SYNTH_SERIES()].officialRating, "TV-14"))
    check("the collection is in the snapshot", snapshot.collections.doesExist(BOXID()) and snapshot.collections[BOXID()].movies.count() = 2 and snapshot.collections[BOXID()].series.count() = 1)
    check("the items are in canonical id order", snapshot.items[0].id = id32("1") and snapshot.items[4].id = id32("6"))
    check("a snapshot item carries what the parser read", snapshot.items[0].runtimeMs = 3600000# and snapshot.items[0].createdAtMs = 1704067200000# and snapshot.items[0].productionYear = 1999 and JfSame(snapshot.items[0].officialRating, "PG"))
    check("an episode carries its series and library", snapshot.items[2].isEpisode and JfSame(snapshot.items[2].seriesId, SYNTH_SERIES()) and JfSame(snapshot.items[2].libraryId, LIB()))
    check("the studio fold is done by the snapshot", snapshot.items[0].foldedStudios.count() = 1 and JfSame(snapshot.items[0].foldedStudios[0], "acme"))

    ' Rules over it.
    byLibrary = PoolEvaluate(rulesOf("{`type`:`library`,`id`:`" + LIB() + "`}"), snapshot)
    check("a library source gives that library's items with a runtime", byLibrary.ok and poolIds(byLibrary) = id32("1") + "," + id32("2") + "," + id32("3") + "," + id32("4"))
    byOther = PoolEvaluate(rulesOf("{`type`:`library`,`id`:`" + LIB2() + "`}"), snapshot)
    check("the other library gives its own", byOther.ok and poolIds(byOther) = id32("6"))
    byGenre = PoolEvaluate(rulesOf("{`type`:`genre`,`name`:`DRAMA`}"), snapshot)
    check("a genre source matches through the fold, over both libraries", byGenre.ok and poolIds(byGenre) = id32("1") + "," + id32("6"))
    byCollection = PoolEvaluate(rulesOf("{`type`:`collection`,`id`:`" + BOXID() + "`}"), snapshot)
    check("a collection source takes its members, and the episodes of a member series", byCollection.ok and poolIds(byCollection) = id32("2") + "," + id32("3") + "," + id32("4") + "," + id32("6"))
    check("the collection resolved", byCollection.ok and byCollection.value.unresolvedSources.count() = 0)
    ceiling = PoolEvaluate(rulesOf("{`type`:`library`,`id`:`" + LIB() + "`}"), snapshot)
    check("the pool counts what it left out", ceiling.ok and ceiling.value.items.count() = 4)
    withCeiling = RulesReadText(jq("{`formatVersion`:3,`seed`:`1`,`maxRating`:`PG`,`sources`:[{`type`:`library`,`id`:`" + LIB() + "`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    if withCeiling.kind = "ok"
        capped = PoolEvaluate(withCeiling.rules, snapshot)
        check("a rating ceiling uses the rating the wire carried (an episode takes its series' TV-14: blocked)", capped.ok and poolIds(capped) = id32("1"))
    else
        check("the ceiling rules read: " + withCeiling.reason, false)
    end if

    ' An entry that does not decode never becomes a snapshot input: the page leaves it out.
    badPage = JfParseItemsPage(resp("{`Items`:[" + itemJson(id32("1"), "Movie", "36000000000", ",`SeriesId`:`oops`") + "],`TotalRecordCount`:1,`StartIndex`:0}"), LIB(), 0, 200)
    check("an item with a series id that is not an id is left out, as the snapshot would fail on it", badPage.ok and badPage.value.items.count() = 0 and badPage.value.skipped = 1)
    direct = PoolSnapshotOf([{ id: id32("1"), kind: "movie", libraryId: LIB(), seriesId: "oops", runtimeMs: 1#, createdAtMs: 1# }], [], [])
    check("and the snapshot itself refuses the same item", not direct.ok)

    ' Item kinds the pool does not take, and an item with no creation time.
    mixed = JfParseItemsPage(resp("{`Items`:[" + itemJson(id32("7"), "Video", "36000000000", "") + ",{`Id`:`" + id32("8") + "`,`Type`:`Movie`,`RunTimeTicks`:36000000000}],`TotalRecordCount`:2,`StartIndex`:0}"), LIB(), 0, 200)
    snap2 = PoolSnapshotOf(mixed.value.items, [], [])
    check("a Video and an item with no creation time are left out, not failed", snap2.ok and snap2.value.items.count() = 0 and snap2.value.droppedItems = 2)

    ' Duplicates and hostile text reach the pool's own checks.
    dupPage = JfParseItemsPage(resp("{`Items`:[" + itemJson(id32("1"), "Movie", "36000000000", "") + "," + itemJson(id32("1"), "Movie", "36000000000", "") + "],`TotalRecordCount`:2,`StartIndex`:0}"), LIB(), 0, 200)
    dupSnap = PoolSnapshotOf(dupPage.value.items, [], [])
    check("two items with one id are refused by the pool, not hidden by the client", dupSnap.ok and not PoolEvaluate(rulesOf("{`type`:`library`,`id`:`" + LIB() + "`}"), dupSnap.value).ok)
    longGenre = JfParseItemsPage(resp("{`Items`:[" + itemJson(id32("9"), "Movie", "36000000000", ",`Genres`:[`" + String(5000, "g") + "`]") + "],`TotalRecordCount`:1,`StartIndex`:0}"), LIB(), 0, 200)
    snap3 = PoolSnapshotOf(longGenre.value.items, [], [])
    check("a genre too long to match anything is not folded", snap3.ok and snap3.value.items[0].foldedGenres.count() = 0)

    ' A build cleans and folds each genre, tag and studio name once (#278). Sharing that work changes nothing: the same items built one at a time give the same records,
    ' and names that differ only in case, or in the spaces the cleaning removes, stay apart or come together as before.
    shared = []
    for each pair in [["1", "Drama"], ["2", "drama"], ["3", "Drama"], ["4", "DRAMA"]]
        shared.push({ id: id32(pair[0]), kind: "movie", libraryId: LIB(), genres: [pair[1], ""], tags: [pair[1], "Kids"], studios: ["  Acme ", pair[1], " "], runtimeMs: 1#, createdAtMs: 1# })
    end for
    ' Names that are also an associative array's own members.
    shared.push({ id: id32("5"), kind: "movie", libraryId: LIB(), genres: ["count", "items"], tags: ["keys", "append"], studios: ["delete", "count"], runtimeMs: 1#, createdAtMs: 1# })
    together = PoolSnapshotOf(shared, [], [])
    alone = []
    for each raw in shared
        alone.push(PoolItemOf(raw).value)
    end for
    check("shared names give the same records as one build per item", together.ok and FormatJson(together.value.items) = FormatJson(alone))
    show = { id: id32("e"), genres: ["Drama", "count"], tags: ["keys"], studios: ["delete"] }
    withSeries = PoolSnapshotOf(shared, [show], [])
    check("a series reads the shared work as it would alone", withSeries.ok and FormatJson(withSeries.value.series[id32("e")]) = FormatJson(PoolSeriesOf(show).value))
    check("shared names keep what they are", FormatJson(together.value.items[1].tidyTags) = FormatJson(["drama", "kids"]) and FormatJson(together.value.items[3].foldedStudios) = FormatJson(["acme", "drama"]) and FormatJson(together.value.items[0].foldedStudios2) = FormatJson(["acme", "drama"]))
    ' Outside ASCII the fold keeps the case, so a memo that folded its keys would hand the second name the first one's record.
    memo = PoolNameMemoNew()
    check("the shared work is kept by the exact name", PoolTagNames([Chr(201), Chr(233)], memo).folded[1] = Chr(233) and PoolStudioNames([Chr(201), Chr(233)], memo).folded[1] = Chr(233))
    check("an id with a newline after it is not canonical", NormaliseId(id32("1") + Chr(10)) = invalid and NormaliseId(id32("1")) = id32("1") and StrictId(id32("1") + Chr(10)) = invalid)

    ' kid-hold-7: the provider ids the Jellyfin lane cleans and the ones the snapshot re-checks follow one rule, and a series answer reaches the bump list.
    check("the two engine key lists agree", FormatJson(JfProviderIdKeys()) = FormatJson(ProviderIdKeysEngine()))
    ' The two checks agree on every single character (Chr(0) to Chr(255)) and on the lengths 0, 1, 64 and 65. On purpose the Jellyfin lane LOWER-CASES a key it reads
    ' (JfLowerAscii) while the snapshot matches an engine key EXACTLY (PoolProviderIdsOf: the keys it is given are already lower case): the two copies agree on the
    ' id, and differ on the key by design, so nobody should "fix" the snapshot to fold case.
    for code = 0 to 255
        probe = Chr(code)
        check("the usable-id checks agree on character " + code.toStr(), JfProviderIdUsable(probe) = PoolProviderIdUsable(probe))
    end for
    for each size in [0, 1, 64, 65]
        probe = String(size, "a")
        check("the usable-id checks agree on a text of " + size.toStr() + " characters", JfProviderIdUsable(probe) = PoolProviderIdUsable(probe))
    end for
    for each probe in ["tt0101178", "504", "76088", " a", "a ", "a;b", "a=b", "a b", "caf" + Chr(233)]
        check("the usable-id checks agree on [" + probe + "]", JfProviderIdUsable(probe) = PoolProviderIdUsable(probe))
    end for
    check("neither accepts a value that is not text", not JfProviderIdUsable(7) and not PoolProviderIdUsable(7) and not JfProviderIdUsable(invalid) and not PoolProviderIdUsable(invalid))
    answer = JfParseSeriesPage(resp("{`Items`:[{`Id`:`" + SYNTH_SERIES() + "`,`Name`:`n`,`OfficialRating`:`TV-Y7`,`Genres`:[`Animation`,`Family`],`ProviderIds`:{`Tvdb`:`76088`,`Zap2It`:`x`}}],`TotalRecordCount`:1,`StartIndex`:0}"), 0, 200)
    check("a series answer with the listed id parses", answer.ok and answer.value.series.count() = 1)
    if answer.ok
        made = PoolSeriesOf(answer.value.series[0])
        check("the snapshot keeps the id", made.ok and made.value.providerIds.count() = 2)
        check("and the bump list reads it", made.ok and KidBumpListLists(made.value))
    end if
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
