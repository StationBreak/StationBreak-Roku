' Headless test for src/source/jellyfin/JfSnapshotFetch.bs: the snapshot fetch state machine, driven with synthetic recorded answers
' through the real parsers (JfParseAnswer) and into the pool (PoolSnapshotOf, PoolEvaluate). No network: `serve` plays the server.
' Nothing here is a real server's data. A backtick in a fixture is a double quote.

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

function id32(c as string) as string
    return String(32, c)
end function

' A 32-hex id for the number n (unique for n < 65536), with `lead` as the first character.
function numId(lead as string, n as integer) as string
    hex = "0123456789abcdef"
    text = ""
    v = n
    for i = 1 to 4
        d = v mod 16
        text = mid(hex, d + 1, 1) + text
        v = v \ 16
    end for
    return lead + String(27, "0") + text
end function

function LIB1() as string
    return id32("1")
end function

function LIB2() as string
    return id32("2")
end function

function itemJson(id as string, kind as string, extra as string) as string
    return "{`Id`:`" + id + "`,`Type`:`" + kind + "`,`DateCreated`:`2024-01-01T00:00:00Z`,`RunTimeTicks`:36000000000" + extra + "}"
end function

function ok200(body as string) as object
    return { status: 200, headers: {}, body: jq(body) }
end function

function status(code as integer) as object
    return { status: code, headers: {}, body: "" }
end function

function page(items as object, total as dynamic, start as integer) as object
    text = "{`Items`:[" + items.join(",") + "],`StartIndex`:" + start.toStr()
    if total <> invalid
        text = text + ",`TotalRecordCount`:" + total.toStr()
    end if
    return ok200(text + "}")
end function

function qv(request as object, name as string) as string
    for each pair in request.query
        if pair[0] = name
            return pair[1]
        end if
    end for
    return ""
end function

' The server: m.libs = [{ id, items: [json], series: [json] }], m.boxes = [{ id, members: [json] }], m.hiddenSeries = { id: json },
' m.fail = { "<path-ish key>": response } to break one call. m.log counts calls by kind.
function serve(request as object) as object
    path = request.path
    if m.fail.doesExist(path + "|" + qv(request, "parentId") + "|" + qv(request, "startIndex"))
        return m.fail[path + "|" + qv(request, "parentId") + "|" + qv(request, "startIndex")]
    end if
    ' m.pageCap > 0: a library page with fields asking for more entries than that comes back too large.
    if m.pageCap > 0 and val(qv(request, "limit")) > m.pageCap and qv(request, "fields") <> ""
        for each lib in m.libs
            if lib.id = qv(request, "parentId")
                return { status: 200, headers: {}, body: "", tooLarge: true }
            end if
        end for
    end if
    if path = "UserViews"
        views = []
        for each lib in m.libs
            kind = lib.lookup("kind")
            if kind = invalid
                kind = "movies"
            end if
            views.push("{`Id`:`" + lib.id + "`,`Name`:`L`,`CollectionType`:`" + kind + "`}")
        end for
        return ok200("{`Items`:[" + views.join(",") + "]}")
    end if
    types = qv(request, "includeItemTypes")
    start = val(qv(request, "startIndex"))
    limit = val(qv(request, "limit"))
    if path = "Items" and types = "BoxSet"
        ' m.boxReads queues what the next box set listings answer in place of m.boxes.
        queued = m.lookup("boxReads")
        if queued <> invalid
            if queued.count() > 0
                boxes = []
                for each one in queued.shift()
                    boxes.push("{`Id`:`" + one.id + "`,`Name`:`B`}")
                end for
                return sliceList(boxes, start, limit)
            end if
        end if
        return slice(m.boxes.count(), function(i) as string
            return "{`Id`:`" + m.boxes[i].id + "`,`Name`:`B`}"
        end function, start, limit)
    end if
    if path = "Items" and qv(request, "parentId") <> ""
        parent = qv(request, "parentId")
        ' m.emptyOnce names a box set whose next member listing comes back empty.
        if m.lookup("emptyOnce") = parent
            m.emptyOnce = invalid
            return page([], 0, 0)
        end if
        ' A changed-since page holds only the entries named in m.changed.
        if qv(request, "minDateLastSaved") <> ""
            for each lib in m.libs
                if lib.id = parent
                    all = lib.items
                    if types = "Series"
                        all = lib.series
                    end if
                    some = []
                    for each text in all
                        for each id in m.changed
                            ' m.badChanged: the changed entry that will not decode; any window holding it is unreadable.
                            if m.lookup("badChanged") = id and Instr(1, text, id) > 0 and some.count() >= start and some.count() < start + limit
                                return ok200("{")
                            end if
                            if Instr(1, text, "`Id`:`" + id + "`") > 0 or Instr(1, text, Chr(34) + "Id" + Chr(34) + ":" + Chr(34) + id + Chr(34)) > 0
                                some.push(text)
                                exit for
                            end if
                        end for
                    end for
                    return sliceList(some, start, limit)
                end if
            end for
        end if
        m.seen[parent] = 1
        ' m.reads queues what the next item listings answer in place of the library's own items: a listing that shifted while it was read.
        queued = m.lookup("reads")
        if queued <> invalid and types <> "Series"
            if queued.count() > 0
                return sliceList(queued.shift(), start, limit)
            end if
        end if
        for each entry in m.boxes
            if entry.id = parent
                return sliceList(entry.members, start, limit)
            end if
        end for
        for each lib in m.libs
            if lib.id = parent
                if types = "Series"
                    return sliceList(lib.series, start, limit)
                end if
                return sliceList(lib.items, start, limit)
            end if
        end for
        return status(404)
    end if
    if left(path, 6) = "Items/"
        sid = mid(path, 7)
        if m.hiddenSeries.doesExist(sid)
            return ok200(m.hiddenSeries[sid])
        end if
        return status(404)
    end if
    return status(500)
end function

function sliceList(list as object, start as integer, limit as integer) as object
    out = []
    i = start
    while i < list.count() and out.count() < limit
        out.push(list[i])
        i = i + 1
    end while
    first = invalid
    if start = 0
        first = list.count()
    end if
    return page(out, first, start)
end function

function slice(count as integer, make as function, start as integer, limit as integer) as object
    list = []
    for i = 0 to count - 1
        list.push(make(i))
    end for
    return sliceList(list, start, limit)
end function

' Runs the machine to its end against `serve`. Returns the last current; m.calls is the number of requests made.
function absentChoice() as object
    return { state: "absent", ids: [] }
end function

function chosenOf(ids as object) as object
    return { state: "chosen", ids: ids }
end function

function walk(session as object) as object
    return walkChosen(session, absentChoice())
end function

' The walk with a stored library choice `choice` ({ state, ids }). m.seen names every library asked for.
function walkChosen(session as object, choice as dynamic) as object
    m.calls = 0
    m.kinds = {}
    m.seen = {}
    current = JfSnapshotStart(session, choice)
    while current.kind = "request"
        m.calls = m.calls + 1
        if m.calls > 3000
            return { kind: "failed", failure: { ok: false, reason: "TestLoop", causes: [] } }
        end if
        m.kinds[current.parser] = 1
        response = serve(current.request)
        typed = JfParseAnswer(current.parser, response, current.args)
        current = JfSnapshotStep(current.state, typed, len(response.body))
        if current.kind = "request"
            m.titles = current.state.titles.count()
        end if
    end while
    return current
end function

' A refresh over `kept` (the raw lists of an earlier walk). Kind "rewalk" ends it.
function walkDelta(kept as object, atMs = invalid as dynamic) as object
    m.calls = 0
    m.kinds = {}
    m.seen = {}
    since% = 1798000000
    current = JfSnapshotStart(sessionOf(), absentChoice(), kept, since%)
    current.state.delta.atMs = atMs
    while current.kind = "request"
        m.calls = m.calls + 1
        if m.calls > 3000
            return { kind: "failed", failure: { ok: false, reason: "TestLoop", causes: [] } }
        end if
        m.kinds[current.parser] = 1
        m.declared = current.state.declaredItems
        m.titles = current.state.titles.count()
        response = serve(current.request)
        typed = JfParseAnswer(current.parser, response, current.args)
        current = JfSnapshotStep(current.state, typed, len(response.body))
    end while
    return current
end function

' The same snapshot, whatever order its lists came in.
function sameSnapshot(a as object, b as object) as boolean
    if a.kind <> "done" or b.kind <> "done"
        return false
    end if
    return FormatJson(a.snapshot.items) = FormatJson(b.snapshot.items) and a.snapshot.series.count() = b.snapshot.series.count() and FormatJson(a.snapshot.collections) = FormatJson(b.snapshot.collections)
end function

' A page too large for the response cap is asked for again at half the size, as Fire's page loop does.
sub pageSizeTests()
    films = []
    for n = 1 to 130
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    libs = [{ id: LIB1(), items: films, series: [] }, { id: LIB2(), items: [itemJson(numId("2", 1), "Movie", "")], series: [] }]
    world(libs, [], {})
    m.changed = []
    whole = walk(sessionOf())
    wholeCalls = m.calls
    m.pageCap = 60
    r = walk(sessionOf())
    check("page size: too-large pages are halved and the library is read in full", r.kind = "done" and sameSnapshot(r, whole))
    ' 200 and 100 refused, then three pages of 50; the next library starts at 200 again (two refused for its series).
    check("page size: the smaller size is kept for the rest of its library only", m.calls = wholeCalls + 6)

    for n = 1 to 130
        m.changed.push(numId("1", n))
    end for
    check("page size: a refresh halves too, with no full walk", sameSnapshot(walkDelta(whole.raw), whole))

    world(libs, [], {})
    m.fail["Items|" + LIB1() + "|0"] = status(500)
    check("page size: a server that always errors still fails, after eight sizes", failedWith(walk(sessionOf()), "ServerError") and m.calls = 9)
end sub

' One collection the server cannot return does not stop the others or the library, as Fire's collection pass.
sub brokenCollectionTests()
    films = [itemJson(id32("1"), "Movie", ""), itemJson(id32("2"), "Movie", "")]
    good = { id: id32("b"), members: ["{`Id`:`" + id32("1") + "`,`Type`:`Movie`}"] }
    bad = { id: id32("c"), members: ["{`Id`:`" + id32("2") + "`,`Type`:`Movie`}"] }
    world([{ id: LIB1(), items: films, series: [] }], [bad, good], {})
    m.changed = []
    whole = walk(sessionOf())
    for each code in [500, 404, 403]
        m.fail["Items|" + id32("c") + "|0"] = status(code)
        r = walk(sessionOf())
        check("broken collection: " + stri(code) + " leaves it out and reads the rest", r.kind = "done" and r.snapshot.items.count() = 2 and not r.snapshot.collections.doesExist(id32("c")) and r.snapshot.collections.doesExist(id32("b")))
        r = walkDelta(whole.raw)
        check("broken collection: " + stri(code) + " on a refresh keeps what was kept", sameSnapshot(r, whole))
    end for
    m.fail["Items|" + id32("c") + "|0"] = page([], 3, 0)
    r = walk(sessionOf())
    check("broken collection: a member list that does not add up is left out too", r.kind = "done" and r.snapshot.collections.count() = 1)
    m.fail["Items|" + id32("c") + "|0"] = status(401)
    check("broken collection: an expired sign-in still ends the walk", failedWith(walk(sessionOf()), "SessionExpired"))
end sub

' One series the server cannot return, as Fire's HiddenSeries: it does not stop the others or the library.
sub brokenSeriesTests()
    one = {}
    one[id32("7")] = "{`Id`:`" + id32("7") + "`,`Name`:`H`,`Type`:`Series`}"
    world([{ id: LIB1(), items: [itemJson(numId("1", 1), "Episode", ",`SeriesId`:`" + id32("7") + "`")], series: [] }], [], one)
    m.changed = []
    whole = walk(sessionOf())
    for each code in [500, 403]
        m.fail["Items/" + id32("7") + "||"] = status(code)
        r = walk(sessionOf())
        check("broken series: " + stri(code) + " leaves it out and finishes", r.kind = "done" and r.snapshot.series.count() = 0)
        r = walkDelta(whole.raw)
        check("broken series: " + stri(code) + " on a refresh keeps what was kept", r.kind = "done" and sameSnapshot(r, whole))
    end for
    m.fail["Items/" + id32("7") + "||"] = status(401)
    check("broken series: an expired sign-in still ends the walk", failedWith(walk(sessionOf()), "SessionExpired"))
    m.fail = {}
end sub

' A refresh does not drop a kept collection on one listing's word, as Fire's CollectionPass.
sub missingLibraryTests()
    show = "{`Id`:`" + id32("5") + "`,`Name`:`S`,`Type`:`Series`}"
    films = [itemJson(id32("1"), "Movie", "")]
    episodes = [itemJson(id32("2"), "Episode", ",`SeriesId`:`" + id32("5") + "`")]
    both = [{ id: LIB1(), items: films, series: [] }, { id: LIB2(), items: episodes, series: [show] }]
    one = [both[0]]
    world(both, [], {})
    m.changed = []
    whole = walk(sessionOf())
    start# = 1798000000000#

    world(one, [], {})
    r = walkDelta(whole.raw, start#)
    check("missing library: one listing without it drops nothing", r.kind = "done" and sameSnapshot(r, whole) and r.raw.missing[LIB2()] = start#)
    held = walkDelta(r.raw, start# + 10799999#)
    check("missing library: nor does a second one under three hours later", held.kind = "done" and sameSnapshot(held, whole) and held.raw.missing[LIB2()] = start#)
    check("missing library: one three hours later walks in full", walkDelta(held.raw, start# + 10800000#).kind = "rewalk")
    early = walkDelta(held.raw, start# - 1000#)
    check("missing library: a clock that went back counts again", early.kind = "done" and early.raw.missing[LIB2()] = start# - 1000#)

    world(both, [], {})
    r = walkDelta(held.raw, start# + 20000000#)
    check("missing library: listed again, the miss is forgotten", r.kind = "done" and sameSnapshot(r, whole) and r.raw.missing = invalid)
end sub

sub collectionListingTests()
    films = [itemJson(id32("1"), "Movie", ""), itemJson(id32("2"), "Movie", "")]
    one = { id: id32("b"), members: ["{`Id`:`" + id32("1") + "`,`Type`:`Movie`}"] }
    two = { id: id32("c"), members: ["{`Id`:`" + id32("2") + "`,`Type`:`Movie`}"] }
    library = [{ id: LIB1(), items: films, series: [] }]
    world(library, [one, two], {})
    m.changed = []
    whole = walk(sessionOf())

    world(library, [], {})
    r = walkDelta(whole.raw)
    check("listing: an empty one where collections are kept leaves them", sameSnapshot(r, whole))
    check("listing: a first walk takes an empty one as it is", walk(sessionOf()).snapshot.collections.count() = 0)

    world(library, [one, two], {})
    m.boxReads = [[one]]
    r = walkDelta(whole.raw)
    check("listing: a collection the second read has is not dropped", sameSnapshot(r, whole) and m.boxReads.count() = 0)
    m.boxReads = [[one], []]
    r = walkDelta(whole.raw)
    check("listing: an empty second read leaves them too", sameSnapshot(r, whole) and m.boxReads.count() = 0)

    world(library, [one], {})
    r = walkDelta(whole.raw)
    check("listing: a collection both reads lack is dropped", sameSnapshot(r, walk(sessionOf())) and r.snapshot.collections.count() = 1)

    world(library, [one, two], {})
    m.emptyOnce = one.id
    r = walkDelta(whole.raw)
    check("members: an empty answer for a collection that had some is read again", sameSnapshot(r, whole) and m.emptyOnce = invalid)
    world(library, [{ id: one.id, members: [] }, two], {})
    r = walkDelta(whole.raw)
    check("members: empty twice is believed", sameSnapshot(r, walk(sessionOf())))

    world(library, [one, two, one], {})
    r = walkDelta(whole.raw)
    check("listing: a collection listed twice is held once", sameSnapshot(r, whole))
end sub

' A library the server is still scanning changes length under the walk; that is not a failed sync (as Fire).
sub movingLibraryTests()
    films = []
    for n = 1 to 210
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    later = []
    for n = 201 to 230
        later.push(itemJson(numId("1", n), "Movie", ""))
    end for
    m.fail["Items|" + LIB1() + "|200"] = page(later, invalid, 200)
    r = walk(sessionOf())
    check("a library that grew while it was read is read to its last page", r.kind = "done" and r.snapshot.items.count() = 230)
    m.fail = {}
    before = walk(sessionOf())
    for n = 211 to 230
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    m.changed = []
    for n = 1 to 230
        m.changed.push(numId("1", n))
    end for
    r = walkDelta(before.raw)
    check("a refresh over a grown library holds every item", r.kind = "done" and r.snapshot.items.count() = 230)
    m.fail["Items|" + LIB1() + "|200"] = page([], invalid, 200)
    check("a refresh whose changed listing came back short walks in full", walkDelta(before.raw).kind = "rewalk")
end sub

' A page the server answers with something that is not JSON is narrowed to the entry at fault, which is left out.
sub badPageTests()
    for each spot in [1, 150, 210]
        films = []
        for n = 1 to 210
            films.push(itemJson(numId("1", n), "Movie", ""))
        end for
        films[spot - 1] = "{`Id`:"
        world([{ id: LIB1(), items: films, series: [] }], [], {})
        r = walk(sessionOf())
        check("an entry that will not decode (" + spot.toStr() + ") is left out alone", r.kind = "done" and r.snapshot.items.count() = 209)
    end for
    films = []
    for n = 1 to 10
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    before = walk(sessionOf())
    films[0] = "{`Id`:"
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    check("refresh: an entry that will not decode hands over to the full walk", walkDelta(before.raw).kind = "rewalk")
    ' Size is back after a skip: one bad entry costs a handful of requests, not one per entry after it.
    films = []
    for n = 1 to 450
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    films[0] = "{`Id`:"
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    r = walk(sessionOf())
    check("pages are whole again after the bad entry", r.kind = "done" and r.snapshot.items.count() = 449 and m.calls < 30)
    ' Skipped entries count toward the 20.
    for each bad in [20, 21]
        films = []
        for n = 1 to 450
            films.push(itemJson(numId("1", n), "Movie", ""))
        end for
        for n = 1 to bad
            films[n - 1] = "{`Id`:"
        end for
        world([{ id: LIB1(), items: films, series: [] }], [], {})
        r = walk(sessionOf())
        if bad = 20
            check("twenty entries that will not decode are left out, then whole pages again", r.kind = "done" and r.snapshot.items.count() = 430)
        else
            check("a twenty-first fails NotJellyfin", failedWith(r, "NotJellyfin"))
        end if
    end for
    films = []
    for n = 1 to 10
        films.push(itemJson(numId("1", n), "Movie", ""))
    end for
    shows = ["{`Id`:`" + id32("a") + "`,`Name`:`One`}", "{`Id`:"]
    world([{ id: LIB1(), items: films, series: shows }], [], {})
    r = walk(sessionOf())
    check("a series that will not decode is left out alone", r.kind = "done" and r.snapshot.series.count() = 1)
    shows = ["{`Id`:`" + id32("a") + "`,`Name`:`One`}", "{`Id`:`" + id32("b") + "`,`Name`:`Two`}"]
    world([{ id: LIB1(), items: films, series: shows }], [], {})
    before = walk(sessionOf())
    for each bad in [numId("1", 3), id32("b")]
        m.changed = [numId("1", 1), numId("1", 3), id32("a"), id32("b")]
        m.badChanged = bad
        r = walkDelta(before.raw)
        check("refresh: a changed entry that will not decode hands over to the full walk", r.kind = "rewalk")
    end for
    m.badChanged = invalid
    films = []
    for n = 1 to 60
        films.push("{`Id`:")
    end for
    world([{ id: LIB1(), items: films, series: [] }], [], {})
    check("a library of pages that will not decode still fails NotJellyfin", failedWith(walk(sessionOf()), "NotJellyfin"))
end sub

' The order past the cap: never-read ids first, then the kept ones in turns from `since mod count`; those left out are spared (kept as they are).
function cappedAt(since as integer, held as integer) as object
    keptSeries = []
    ids = []
    for i = 1 to held
        keptSeries.push({ id: numId("b", i) })
        ids.push(numId("b", i))
    end for
    ids.push(numId("a", 1))
    state = { hidden: ids, delta: { kept: { series: keptSeries }, since: since, spared: {} } }
    JfSnapCapHidden(state)
    return state
end function

sub capOrderTests()
    at0 = cappedAt(0, 201)
    check("cap: the one never read goes first", at0.hidden[0] = numId("a", 1) and at0.hidden.count() = JfSnapshotHiddenLookups())
    check("cap: the kept ones follow in order", at0.hidden[1] = numId("b", 1) and at0.hidden[199] = numId("b", 199))
    check("cap: the rest are spared", at0.delta.spared.count() = 2 and at0.delta.spared.doesExist(numId("b", 200)) and at0.delta.spared.doesExist(numId("b", 201)))
    at2 = cappedAt(203, 201)
    check("cap: a later read starts further on", at2.hidden[0] = numId("a", 1) and at2.hidden[1] = numId("b", 3) and at2.delta.spared.doesExist(numId("b", 1)) and at2.delta.spared.doesExist(numId("b", 2)))
end sub

sub refreshTests()
    sh = id32("5")
    films = [itemJson(id32("1"), "Movie", ""), itemJson(id32("2"), "Movie", ""), itemJson(id32("3"), "Episode", ",`SeriesId`:`" + sh + "`")]
    lib = { id: LIB1(), items: films, series: [] }
    holder = { id: id32("b"), members: ["{`Id`:`" + id32("1") + "`,`Type`:`Movie`}", "{`Id`:`" + id32("2") + "`,`Type`:`Movie`}"] }
    hidden = {}
    hidden[sh] = "{`Id`:`" + sh + "`,`Name`:`S`,`Type`:`Series`}"
    world([lib], [holder], hidden)
    m.changed = []
    before = walk(sessionOf())
    check("refresh: the starting walk reads", before.kind = "done")

    r = walkDelta(before.raw)
    check("refresh: nothing changed gives the same snapshot, the by-id series read again", sameSnapshot(r, before) and m.kinds.doesExist("idsPage") and m.kinds.doesExist("series"))

    ' One added, one renamed, one deleted.
    films = [itemJson(id32("1"), "Movie", ",`ProductionYear`:1984"), itemJson(id32("3"), "Episode", ",`SeriesId`:`" + sh + "`"), itemJson(id32("4"), "Movie", "")]
    lib = { id: LIB1(), items: films, series: [] }
    holder = { id: id32("b"), members: ["{`Id`:`" + id32("1") + "`,`Type`:`Movie`}"] }
    world([lib], [holder], hidden)
    m.changed = [id32("1"), id32("4")]
    r = walkDelta(before.raw)
    full = walk(sessionOf())
    check("refresh: an added, a changed and a deleted item give what a full walk gives", sameSnapshot(r, full))

    m.changed = [id32("1")]
    r = walkDelta(before.raw)
    check("refresh: an id listed and never read asks for the full walk", r.kind = "rewalk")

    world([lib], [holder], {})
    m.changed = [id32("1"), id32("4")]
    r = walkDelta(before.raw)
    check("refresh: every by-id series answered gone is more likely a server fault: the kept one stays", r.kind = "done" and r.snapshot.series.count() = 1)

    ' With another one found, the one answered gone twice goes.
    gone = id32("8")
    stays = "{`Id`:`" + sh + "`,`Name`:`S`,`Type`:`Series`}"
    pair = { id: LIB1(), items: [itemJson(id32("3"), "Episode", ",`SeriesId`:`" + sh + "`"), itemJson(id32("9"), "Episode", ",`SeriesId`:`" + gone + "`")], series: [] }
    two = {}
    two[sh] = stays
    two[gone] = "{`Id`:`" + gone + "`,`Name`:`G`,`Type`:`Series`}"
    world([pair], [], two)
    m.changed = []
    twoBefore = walk(sessionOf())
    two.delete(gone)
    world([pair], [], two)
    r = walkDelta(twoBefore.raw)
    check("refresh: a by-id series the server no longer has is dropped, as a full walk leaves it out", sameSnapshot(r, walk(sessionOf())) and r.snapshot.series.count() = 1)

    ' A listed series that changed, then the same id listed in a second library.
    tv = id32("6")
    show = "{`Id`:`" + tv + "`,`Name`:`T`,`OfficialRating`:`TV-G`}"
    films = [itemJson(id32("1"), "Episode", ",`SeriesId`:`" + tv + "`")]
    world([{ id: LIB1(), items: films, series: [show] }], [], {})
    m.changed = []
    seriesBefore = walk(sessionOf())
    world([{ id: LIB1(), items: films, series: ["{`Id`:`" + tv + "`,`Name`:`T`,`OfficialRating`:`TV-MA`}"] }], [], {})
    m.changed = [tv]
    r = walkDelta(seriesBefore.raw)
    check("refresh: a changed series rating is taken", sameSnapshot(r, walk(sessionOf())) and FormatJson(r.snapshot.series) = FormatJson(walk(sessionOf()).snapshot.series) and FormatJson(r.snapshot.series) <> FormatJson(seriesBefore.snapshot.series))
    ' Two chosen libraries over one folder: the server lists the same item and series under both. As Fire, the first library that lists them owns them.
    world([{ id: LIB1(), items: films, series: [show] }, { id: LIB2(), items: films, series: [show] }], [], {})
    m.changed = []
    both = walk(sessionOf())
    owned = both.kind = "done"
    if owned
        owned = both.snapshot.items.count() = 1 and both.snapshot.series.count() = 1 and both.snapshot.items[0].libraryId = LIB1() and both.raw.items.count() = 1 and both.raw.series.count() = 1
    end if
    check("walk: a title in two libraries is taken once, by the first", owned)
    check("walk: and counts once against the item limit", m.titles = 1)
    m.changed = [id32("1"), tv]
    r = walkDelta(seriesBefore.raw)
    check("refresh: a title newly listed in a second library gives what a full walk gives, with no full walk", r.kind <> "rewalk" and sameSnapshot(r, both))
    check("refresh: two listings of one title count once against the item limit", m.titles = 1)

    ' Kept under the second library, then listed by the first too, with nothing saved: the first owns it, as in a full walk.
    world([{ id: LIB1(), items: [], series: [] }, { id: LIB2(), items: films, series: [show] }], [], {})
    m.changed = []
    second = walk(sessionOf())
    world([{ id: LIB1(), items: films, series: [show] }, { id: LIB2(), items: films, series: [show] }], [], {})
    r = walkDelta(second.raw)
    check("refresh: a title the first library now lists moves to it, as in a full walk", r.kind <> "rewalk" and sameSnapshot(r, walk(sessionOf())))

    ' A kept file written before titles were held once.
    raw = both.raw
    twice = JfSnapBuild([raw.items[0], raw.items[0]], [raw.series[0], raw.series[0]], [])
    held = twice.ok
    if held
        held = twice.value.items.count() = 1 and twice.value.series.count() = 1
    end if
    check("a kept read that repeats a title and a series builds with each once", held)

    world([{ id: LIB1(), items: [films[0], films[0]], series: [show] }], [], {})
    m.changed = [id32("1")]
    r = walkDelta(seriesBefore.raw)
    check("refresh: a changed page that repeats an entry asks for the full walk", r.kind = "rewalk")

    two = [{ id: LIB1(), items: [films[0]], series: [show] }, { id: LIB2(), items: [itemJson(id32("2"), "Movie", "")], series: [] }]
    world(two, [], {})
    m.changed = []
    twoBefore = walk(sessionOf())
    m.changed = [id32("1")]
    r = walkDelta(twoBefore.raw)
    check("refresh: a change in the first of two libraries needs no full walk", r.kind <> "rewalk" and sameSnapshot(r, walk(sessionOf())))

    repeated = walk(sessionOf()).raw
    repeated.items.push(repeated.items[0])
    r = walkDelta(repeated)
    check("refresh: a kept read that repeats an item asks for the full walk", r.kind = "rewalk")

    m.changed = []
    pair = [films[0], itemJson(id32("5"), "Movie", "")]
    world([{ id: LIB1(), items: pair, series: [show] }, two[1]], [], {})
    m.reads = invalid
    pairBefore = walk(sessionOf())
    m.reads = [[pair[0]], pair]
    r = walkDelta(pairBefore.raw)
    check("refresh: an item one read leaves out and the next has is kept", r.kind <> "rewalk" and m.reads.count() = 0 and sameSnapshot(r, pairBefore))
    m.reads = [[pair[0], pair[0], pair[1]]]
    r = walkDelta(pairBefore.raw)
    check("refresh: an id twice in one library's listing asks for the full walk", r.kind = "rewalk")
    m.reads = [[pair[0]], []]
    r = walkDelta(pairBefore.raw)
    check("refresh: an empty second read asks for the full walk", r.kind = "rewalk")
    m.reads = [[], pair]
    r = walkDelta(pairBefore.raw)
    check("refresh: an empty first read asks for the full walk", r.kind = "rewalk")
    m.reads = [[pair[0]], [pair[0], pair[0]]]
    r = walkDelta(pairBefore.raw)
    check("refresh: a second read that repeats an id asks for the full walk", r.kind = "rewalk")
    m.reads = invalid
    world([{ id: LIB1(), items: [films[0]], series: [show] }, { id: LIB2(), items: [], series: [] }], [], {})
    r = walkDelta(twoBefore.raw)
    check("refresh: an emptied second library asks for the full walk", r.kind = "rewalk")

    trio = [itemJson(id32("1"), "Movie", ""), itemJson(id32("5"), "Movie", ""), itemJson(id32("7"), "Movie", "")]
    world([{ id: LIB1(), items: trio, series: [show] }], [], {})
    m.changed = []
    m.reads = invalid
    trioBefore = walk(sessionOf())
    m.reads = [[trio[0], trio[2]], [trio[0], trio[1]]]
    r = walkDelta(trioBefore.raw)
    check("refresh: each read lacks a different item and both stay", r.kind <> "rewalk" and sameSnapshot(r, trioBefore))
    check("refresh: a second read adds nothing to the listed total", m.declared = 2)
    m.reads = invalid

    ' A listed series deleted with its episode, and a box set whose members changed.
    episode = itemJson(id32("3"), "Episode", ",`SeriesId`:`" + tv + "`")
    shelf = id32("b")
    stays = "{`Id`:`" + id32("8") + "`,`Name`:`S`,`OfficialRating`:`TV-G`}"
    staying = itemJson(id32("9"), "Episode", ",`SeriesId`:`" + id32("8") + "`")
    world([{ id: LIB1(), items: [trio[0], trio[1], episode, staying], series: [show, stays] }], [{ id: shelf, members: [trio[0]] }], {})
    boxed = walk(sessionOf())
    world([{ id: LIB1(), items: [trio[0], trio[1], staying], series: [stays] }], [{ id: shelf, members: [trio[1]] }], {})
    r = walkDelta(boxed.raw)
    full = walk(sessionOf())
    check("refresh: a deleted series and a changed box set give what a full walk gives", r.kind <> "rewalk" and sameSnapshot(r, full) and FormatJson(r.snapshot.collections) = FormatJson(full.snapshot.collections) and FormatJson(r.snapshot.collections) <> FormatJson(boxed.snapshot.collections) and r.snapshot.series.count() = 1)

    ' The memory guard counts the listed total, and a limit hit inside a refresh reads in full.
    since% = 1798000000
    begun = JfSnapshotStart(sessionOf(), absentChoice(), before.raw, since%)
    begun.state.titles = { a: true, b: true, c: true }
    check("refresh: the item limit is judged on the titles listed", JfSnapOverCap(begun.state, 2) and not JfSnapOverCap(begun.state, 3))
    begun.state.requests = JfSnapshotMaxRequests()
    stepped = JfSnapshotStep(begun.state, { ok: true, value: [{ id: LIB1(), kind: "movies" }] }, 1)
    check("refresh: a limit inside a refresh asks for the full walk", stepped.kind = "rewalk")
    now# = 1798000000000#
    check("refresh: since is ten minutes before the kept read began", SnapshotCacheSince(now#, now# + 5000#) = 1797999400)
    check("refresh: a clock that went back counts from now", SnapshotCacheSince(now# + 3600000#, now#) = 1797999400)
    check("refresh: no usable time, no since", SnapshotCacheSince(invalid, now#) = invalid and SnapshotCacheSince(1000#, now#) = invalid)
    check("refresh: it starts over the kept read, else in full", JfSnapshotBegin(sessionOf(), absentChoice(), { ok: true, savedAtMs: now#, items: [], series: [], collections: [] }, now#).state.delta <> invalid and JfSnapshotBegin(sessionOf(), absentChoice(), { ok: false }, now#).state.delta = invalid)

    world([{ id: LIB1(), items: [], series: [] }], [holder], hidden)
    r = walkDelta(before.raw)
    check("refresh: an emptied listing asks for the full walk", r.kind = "rewalk")

    ' ---- Listings over one page (200) ----
    many = []
    for i = 1 to 250
        many.push(itemJson(numId("a", i), "Movie", ""))
    end for
    world([{ id: LIB1(), items: many, series: [] }], [], {})
    m.changed = []
    manyBefore = walk(sessionOf())
    fewer = []
    for i = 1 to 249
        fewer.push(many[i])
    end for
    fewer.push(itemJson(numId("a", 251), "Movie", ""))
    world([{ id: LIB1(), items: fewer, series: [] }], [], {})
    m.changed = [numId("a", 251)]
    r = walkDelta(manyBefore.raw)
    check("refresh: a removal and an addition in a listing of two pages give what a full walk gives", r.kind <> "rewalk" and sameSnapshot(r, walk(sessionOf())))

    ' The first read, both its pages, lacks one title; the second read, two pages too, has it.
    world([{ id: LIB1(), items: many, series: [] }], [], {})
    m.changed = []
    short = []
    for i = 1 to 249
        short.push(many[i])
    end for
    m.reads = [short, short]
    r = walkDelta(manyBefore.raw)
    check("refresh: a title a read of two pages leaves out and the next read of two pages has is kept", r.kind <> "rewalk" and m.reads.count() = 0 and r.snapshot.items.count() = 250 and m.declared = 249)
    m.reads = invalid

    ' ---- Over 200 series that only episodes name ----
    episodes = []
    hiddenMany = {}
    for i = 1 to 201
        sid = numId("b", i)
        episodes.push(itemJson(numId("c", i), "Episode", ",`SeriesId`:`" + sid + "`"))
        hiddenMany[sid] = "{`Id`:`" + sid + "`,`Name`:`S`,`Type`:`Series`}"
    end for
    world([{ id: LIB1(), items: episodes, series: [] }], [], hiddenMany)
    capped = walk(sessionOf())
    check("walk: series only episodes name are read by id up to the cap", capped.kind = "done" and capped.snapshot.series.count() = JfSnapshotHiddenLookups())
    r = walkDelta(capped.raw)
    check("refresh: past the cap the one never read is read and one already held waits, with no full walk", r.kind = "done" and r.snapshot.series.count() = 201)
    again = walkDelta(r.raw)
    check("refresh: and all of them stay on the next one", again.kind = "done" and again.snapshot.series.count() = 201)
end sub

sub world(libs as object, boxes as object, hidden as object)
    m.libs = libs
    m.boxes = boxes
    m.hiddenSeries = hidden
    m.fail = {}
    m.pageCap = 0
    m.boxReads = invalid
    m.emptyOnce = invalid
end sub

function sessionOf() as object
    return { address: invalid, userId: id32("a"), token: "tok-secret-0001", deviceId: id32("d") }
end function

function failedWith(current as object, reason as string) as boolean
    return current.kind = "failed" and not current.failure.ok and current.failure.reason = reason
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- A library over several pages, a second small one, a series, a collection, and a series no listing returned ----
    big = []
    for n = 1 to 250
        big.push(itemJson(numId("1", n), "Movie", ",`Genres`:[`Drama`]"))
    end for
    big.push(itemJson(numId("1", 900), "Episode", ",`Name`:`Made-up episode`,`ParentIndexNumber`:2,`IndexNumber`:7,`PremiereDate`:`2001-02-03T00:00:00Z`,`SeriesId`:`" + id32("5") + "`,`SeasonId`:`" + id32("6") + "`"))
    big.push(itemJson(numId("1", 901), "Episode", ",`SeriesId`:`" + id32("7") + "`"))
    big.push(itemJson(numId("1", 902), "Episode", ",`SeriesId`:`" + id32("8") + "`"))
    small = [itemJson(numId("2", 1), "Movie", "")]
    seriesJson = ["{`Id`:`" + id32("5") + "`,`Name`:`S`,`OfficialRating`:`TV-14`}"]
    hidden = {}
    hidden[id32("7")] = "{`Id`:`" + id32("7") + "`,`Name`:`H`,`Type`:`Series`,`OfficialRating`:`TV-G`}"
    world([{ id: LIB1(), items: big, series: seriesJson }, { id: LIB2(), items: small, series: [] }], [{ id: id32("b"), members: ["{`Id`:`" + numId("1", 1) + "`,`Type`:`Movie`}", "{`Id`:`" + id32("5") + "`,`Type`:`Series`}"] }], hidden)
    done = walk(sessionOf())
    check("the fetch finishes", done.kind = "done")
    if done.kind = "done"
        snap = done.snapshot
        check("every page was read: 253 + 1 items", snap.items.count() + snap.droppedItems = 254)
        check("the items of both libraries are there", snap.items.count() = 254)
        check("the series that was listed and the one read by id are there, the absent one is not", snap.series.doesExist(id32("5")) and snap.series.doesExist(id32("7")) and not snap.series.doesExist(id32("8")))
        check("the collection is read with its members", snap.collections.doesExist(id32("b")) and snap.collections[id32("b")].movies.count() = 1 and snap.collections[id32("b")].series.count() = 1)
        check("the machine used every parser it needs", m.kinds.doesExist("libraries") and m.kinds.doesExist("itemsPage") and m.kinds.doesExist("seriesPage") and m.kinds.doesExist("collectionsPage") and m.kinds.doesExist("collectionMembersPage") and m.kinds.doesExist("series"))
        ' 1 views + 2 libs * (series + items pages) + collections + members + 3 hidden lookups
        check("the request count is what the walk needs", m.calls = 1 + (1 + 2) + (1 + 1) + 1 + 1 + 2)
        check("the summary carries the total the server declared on each first page, for the loading screen's bar", done.counts.declaredItems = 254)
        check("counts only in the summary", done.counts.items = 254 and done.counts.libraries = 2 and done.counts.requests = m.calls)
        check("details carry season, episode and premiere for the episode that has them, and nothing for one that has none", type(snap.details[numId("1", 900)]) = "roAssociativeArray" and snap.details[numId("1", 900)].season = 2 and snap.details[numId("1", 900)].episode = 7 and snap.details[numId("1", 900)].premiere <> invalid and not snap.details.doesExist(numId("1", 901)))
        named = snap.items.count() > 0
        for each entry in snap.items
            if entry.id = numId("1", 900)
                named = JfSame(entry.name, "Made-up episode")
            end if
        end for
        check("the snapshot's item keeps its name", named)
        check("no name is in the counts the task reports as progress", instr(1, FormatJson(done.counts), "Made-up") = 0)
        rules = RulesReadText(jq("{`formatVersion`:3,`seed`:`1`,`sources`:[{`type`:`library`,`id`:`" + LIB1() + "`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
        check("the rules read", rules.kind = "ok")
        if rules.kind = "ok"
            pool = PoolEvaluate(rules.rules, snap)
            check("the fetched snapshot feeds the pool: library one's items are in it", pool.ok and pool.value.items.count() = 253)
        end if
    end if

    ' ---- Item ids reach the lineup as PlaybackContent wants them: 32 lower-case hex, whatever form the server wrote ----
    world([{ id: LIB1(), items: [itemJson("AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE", "Movie", ",`Name`:`Made-up film`,`PremiereDate`:`1999-01-02T00:00:00Z`")], series: [] }], [], {})
    dashed = walk(sessionOf())
    check("a dashed upper-case item id is read", dashed.kind = "done" and dashed.snapshot.items.count() = 1)
    if dashed.kind = "done" and dashed.snapshot.items.count() = 1
        wanted = "aaaaaaaabbbbccccddddeeeeeeeeeeee"
        check("the snapshot's item id is the canonical 32 lower-case hex", dashed.snapshot.items[0].id = wanted and StrictId(dashed.snapshot.items[0].id) <> invalid)
        check("its details are keyed by that same id", dashed.snapshot.details.doesExist(wanted))
        playable = PlaybackContent({ baseUrl: "http://192.168.1.10:8096", itemId: dashed.snapshot.items[0].id, deviceId: "dev-1", token: "tok-1" }, 0#)
        check("PlaybackContent accepts it", playable.ok)
    end if

    ' ---- Empty ----
    world([{ id: LIB1(), items: [], series: [] }], [], {})
    emptyRun = walk(sessionOf())
    check("an empty library gives an empty snapshot", emptyRun.kind = "done" and emptyRun.snapshot.items.count() = 0)
    world([], [], {})
    check("a server that lists no libraries is NoLibraries, no longer an empty snapshot", failedWith(walk(sessionOf()), "NoLibraries"))

    ' ---- A page that does not advance ----
    world([{ id: LIB1(), items: [itemJson(numId("1", 1), "Movie", "")], series: [] }], [], {})
    m.fail["Items|" + LIB1() + "|0"] = page([], 400, 0)
    check("an empty first page that claims items fails, no loop", failedWith(walk(sessionOf()), "ServerError") or walk(sessionOf()).kind = "failed")
    lots = []
    for n = 1 to 300
        lots.push(itemJson(numId("1", n), "Movie", ""))
    end for
    world([{ id: LIB1(), items: lots, series: [] }], [], {})
    m.fail["Items|" + LIB1() + "|200"] = page([], invalid, 200)
    r = walk(sessionOf())
    check("a library that got shorter while it was read ends at the empty page", r.kind = "done" and r.snapshot.items.count() = 200)
    m.fail["Items|" + LIB1() + "|200"] = page([itemJson(numId("1", 1), "Movie", "")], invalid, 0)
    check("a page that echoes the wrong start fails", walk(sessionOf()).kind = "failed")

    ' ---- Over the cap ----
    world([{ id: LIB1(), items: [], series: [] }], [], {})
    m.fail["Items|" + LIB1() + "|0"] = page([], JfMaxTotalItems() + 1, 0)
    check("a library over the cap is refused up front", failedWith(walk(sessionOf()), "ServerError"))
    world([{ id: LIB1(), items: [], series: [] }, { id: LIB2(), items: [], series: [] }], [], {})
    m.fail["Items|" + LIB1() + "|0"] = page([], 30000, 0)
    m.fail["Items|" + LIB2() + "|0"] = page([], 30000, 0)
    check("libraries that add up over the cap are refused", walk(sessionOf()).kind = "failed")
    state = JfSnapshotStart(sessionOf(), absentChoice()).state
    state.requests = JfSnapshotMaxRequests()
    check("a request past the cap fails ServerError", failedWith(JfSnapAsk(state, JfReqLibraries(), "libraries", {}), "ServerError"))

    ' ---- Errors pass through unchanged ----
    world([{ id: LIB1(), items: [itemJson(numId("1", 1), "Movie", "")], series: [] }], [], {})
    m.fail["UserViews||"] = status(401)
    expired = walk(sessionOf())
    check("an expired session is SessionExpired", failedWith(expired, "SessionExpired"))
    m.fail = {}
    m.fail["Items|" + LIB1() + "|0"] = status(401)
    check("an expired session mid-way is SessionExpired", failedWith(walk(sessionOf()), "SessionExpired"))
    m.fail = {}
    m.fail["Items||0"] = status(503)
    check("a server error on the collections is passed through", walk(sessionOf()).kind = "failed")
    world([{ id: LIB1(), items: [itemJson(numId("1", 1), "Movie", ",`Name`:`Made-up named movie`")], series: [] }], [], {})
    m.fail["Items||0"] = status(503)
    late = walk(sessionOf())
    check("a failure after names were read carries no name, no id and only the fixed fields", late.kind = "failed" and instr(1, FormatJson(late.failure), "Made-up") = 0 and instr(1, FormatJson(late.failure), numId("1", 1)) = 0 and late.failure.count() = 3 and late.failure.doesExist("ok") and late.failure.doesExist("reason") and late.failure.doesExist("causes") and not late.doesExist("snapshot"))
    check("the failed step as a whole carries no name", instr(1, FormatJson(late), "Made-up") = 0 and late.count() = 2)
    direct = JfSnapshotStep(JfSnapshotStart(sessionOf(), absentChoice()).state, { ok: false, reason: "Timeout", causes: ["timeout", "x", "http://leak.example/secret"], extra: "text" }, 0)
    check("a typed failure keeps its kind and its fixed-name causes only", direct.kind = "failed" and direct.failure.reason = "Timeout" and direct.failure.causes.count() = 1 and direct.failure.causes[0] = "timeout" and not direct.failure.doesExist("extra"))
    odd = JfSnapshotStep(JfSnapshotStart(sessionOf(), absentChoice()).state, { ok: false, reason: "Not A Kind http://leak.example", causes: [1, "dns"] }, 0)
    check("an unknown reason is Unknown and a non-name cause is dropped", odd.kind = "failed" and odd.failure.reason = "Unknown" and odd.failure.causes.count() = 1 and odd.failure.causes[0] = "dns")
    check("bad inputs fail Unknown, not crash", failedWith(JfSnapshotStart(invalid, absentChoice()), "Unknown") and failedWith(JfSnapshotStep(invalid, invalid, 0), "Unknown") and failedWith(JfSnapshotStart({ userId: "x" }, absentChoice()), "Unknown"))

    ' ---- A hostile series by id ----
    hostile = {}
    hostile[id32("7")] = "{`Id`:`" + id32("9") + "`,`Name`:`H`,`Type`:`Series`}"
    world([{ id: LIB1(), items: [itemJson(numId("1", 1), "Episode", ",`SeriesId`:`" + id32("7") + "`")], series: [] }], [], hostile)
    check("a series answered for another id fails NotJellyfin", failedWith(walk(sessionOf()), "NotJellyfin"))
    brokenSeriesTests()
    ' ---- One series listed by two libraries ----
    world([{ id: LIB1(), items: [], series: ["{`Id`:`" + id32("5") + "`,`Name`:`S`}"] }, { id: LIB2(), items: [], series: ["{`Id`:`" + id32("5") + "`,`Name`:`S`}"] }], [], {})
    shared = walk(sessionOf())
    once = shared.kind = "done"
    if once
        once = shared.snapshot.series.count() = 1
    end if
    check("a series two libraries list is held once", once)
    ' ---- The token is not in the state ----
    s0 = JfSnapshotStart(sessionOf(), absentChoice())
    check("the state holds no token", instr(1, FormatJson(s0.state), "tok-secret") = 0)


    ' ---- Collections and members are capped in all ----
    many = []
    for n = 1 to 200
        many.push("{`Id`:`" + numId("c", n) + "`,`Name`:`B`}")
    end for
    world([{ id: LIB1(), items: [], series: [] }], [], {})
    m.fail["Items||0"] = page(many, JfMaxTotalItems() + 1, 0)
    check("a collections listing that declares more than the cap fails ServerError", failedWith(walk(sessionOf()), "ServerError"))
    memberPage = { ok: true, value: { members: [], totalCount: 20000 } }
    for n = 1 to JfMaxPageSize()
        memberPage.value.members.push({ id: numId("e", n), isSeries: false })
    end for
    ms = JfSnapshotStart(sessionOf(), absentChoice()).state
    ms.phase = "members"
    ms.boxes = [{ id: id32("b") }]
    ms.boxIndex = 0
    ms.page = { start: 0, total: invalid }
    first = JfSnapshotStep(ms, memberPage, 10)
    check("control: one collection declaring 20000 members is read on", first.kind = "request")
    ms2 = JfSnapshotStart(sessionOf(), absentChoice()).state
    ms2.phase = "members"
    ms2.boxes = [{ id: id32("b") }]
    ms2.boxIndex = 0
    ms2.page = { start: 0, total: invalid }
    ms2.declaredMembers = 40000
    check("members declared over several collections add up past the cap: ServerError", failedWith(JfSnapshotStep(ms2, memberPage, 10), "ServerError"))
    ms3 = JfSnapshotStart(sessionOf(), absentChoice()).state
    ms3.phase = "members"
    ms3.boxes = [{ id: id32("b") }]
    ms3.boxIndex = 0
    ms3.page = { start: 200, total: 20000 }
    ms3.declaredMembers = 40000
    check("only a collection's first page declares: a later page adds nothing", JfSnapshotStep(ms3, memberPage, 10).kind = "request")

    ' ---- A byte budget over all the answers ----
    bs = JfSnapshotStart(sessionOf(), absentChoice()).state
    libs = { ok: true, value: [{ id: LIB1(), name: "L", kind: "movies" }] }
    bs.bytes = JfSnapshotMaxBytes() - 5
    check("an answer that keeps the sum within the budget is read", JfSnapshotStep(bs, libs, 5).kind = "request")
    bs2 = JfSnapshotStart(sessionOf(), absentChoice()).state
    bs2.bytes = JfSnapshotMaxBytes() - 5
    check("an answer that takes the sum past the budget fails ServerError", failedWith(JfSnapshotStep(bs2, libs, 6), "ServerError"))
    bs3 = JfSnapshotStart(sessionOf(), absentChoice()).state
    first = JfSnapshotStep(bs3, libs, 1000)
    check("the sizes add up in the state", first.kind = "request" and first.state.bytes = 1000)
    bs5 = JfSnapshotStart(sessionOf(), absentChoice()).state
    bs5.bytes = JfSnapshotMaxBytes() - 5
    second = JfSnapshotStep(bs5, libs, 3)
    check("the budget is spent across answers: the second one tips it over", second.kind = "request" and failedWith(JfSnapshotStep(second.state, { ok: true, value: { collections: [], totalCount: 0 } }, 3), "ServerError"))
    bs4 = JfSnapshotStart(sessionOf(), absentChoice()).state
    check("a size that is not a number fails", failedWith(JfSnapshotStep(bs4, libs, "9"), "ServerError"))
    check("a negative size fails", failedWith(JfSnapshotStep(JfSnapshotStart(sessionOf(), absentChoice()).state, libs, -1), "ServerError"))
    check("a size over the whole budget alone fails", failedWith(JfSnapshotStep(JfSnapshotStart(sessionOf(), absentChoice()).state, libs, JfSnapshotMaxBytes() + 1), "ServerError"))
    check("the budget has a name and is a whole number of bytes", JfSnapshotMaxBytes() = 64 * 1024 * 1024)
    check("sizes: text length, or a plain-digits Content-Length when larger", JfSentBytes("abc", invalid) = 3 and JfSentBytes("abc", "1000") = 1000 and JfSentBytes("abcd", "2") = 4 and JfSentBytes("abc", "12x") = 3 and JfSentBytes(invalid, "7") = 7 and JfSentBytes(invalid, invalid) = 0 and JfSentBytes("", "9999999999") = 0)

    ' ---- The same session, or stop ----
    held = { address: JfServerAddress("https", "192.0.2.10", 443, "", false).value, acknowledgement: invalid, userId: id32("a"), token: "tok-secret-0001", deviceId: id32("d"), bound: true }
    other = { address: held.address, acknowledgement: invalid, userId: id32("a"), token: "tok-secret-0002", deviceId: id32("d"), bound: true }
    check("the same session is the same", JfSessionSame(held, { address: held.address, acknowledgement: invalid, userId: held.userId, token: held.token, deviceId: held.deviceId, bound: true }))
    check("another token is not", not JfSessionSame(held, other))
    other2 = { address: JfServerAddress("https", "192.0.2.11", 443, "", false).value, acknowledgement: invalid, userId: id32("a"), token: "tok-secret-0001", deviceId: id32("d"), bound: true }
    other3 = { address: held.address, acknowledgement: invalid, userId: id32("e"), token: "tok-secret-0001", deviceId: id32("d"), bound: true }
    other4 = { address: held.address, acknowledgement: invalid, userId: id32("a"), token: "tok-secret-0001", deviceId: id32("f"), bound: true }
    check("another address, user or device is not", not JfSessionSame(held, other2) and not JfSessionSame(held, other3) and not JfSessionSame(held, other4))
    check("no session (invalid) is not the same", not JfSessionSame(held, invalid) and not JfSessionSame(invalid, held))

    ' ---- Only invalid means no such series ----
    hs = JfSnapshotStart(sessionOf(), absentChoice()).state
    hs.phase = "hidden"
    hs.hidden = [id32("7")]
    hs.hiddenIndex = 0
    check("invalid is no such series: the fetch goes on to the end", JfSnapshotStep(hs, { ok: true, value: invalid }, 1).kind = "done")
    hs2 = JfSnapshotStart(sessionOf(), absentChoice()).state
    hs2.phase = "hidden"
    hs2.hidden = [id32("7")]
    hs2.hiddenIndex = 0
    check("a text where a series should be fails NotJellyfin", failedWith(JfSnapshotStep(hs2, { ok: true, value: "series" }, 1), "NotJellyfin"))
    hs3 = JfSnapshotStart(sessionOf(), absentChoice()).state
    hs3.phase = "hidden"
    hs3.hidden = [id32("7")]
    hs3.hiddenIndex = 0
    check("an array where a series should be fails NotJellyfin", failedWith(JfSnapshotStep(hs3, { ok: true, value: [] }, 1), "NotJellyfin"))

    ' ---- The library choice (slice 3): only the chosen libraries are read; none left is NoLibraries, never every library ----
    lone = [itemJson(numId("1", 1), "Movie", "")]
    other = [itemJson(numId("2", 1), "Movie", "")]
    home = [itemJson(numId("3", 1), "Movie", "")]
    world([{ id: LIB1(), items: lone, series: [], kind: "movies" }, { id: id32("3"), items: home, series: [], kind: "homevideos" }, { id: LIB2(), items: other, series: [], kind: "tvshows" }], [], {})
    none = walkChosen(sessionOf(), absentChoice())
    check("no stored choice reads the defaults and finishes", none.kind = "done")
    check("no stored choice never reads home videos", m.seen.doesExist(LIB1()) and m.seen.doesExist(LIB2()) and not m.seen.doesExist(id32("3")))
    check("no stored choice: the home video item is not in the snapshot", none.kind = "done" and none.snapshot.items.count() = 2)
    picked = walkChosen(sessionOf(), chosenOf([id32("3")]))
    check("a chosen home videos library IS read", picked.kind = "done" and m.seen.doesExist(id32("3")) and not m.seen.doesExist(LIB1()) and not m.seen.doesExist(LIB2()))
    check("and only its items are in the snapshot", picked.kind = "done" and picked.snapshot.items.count() = 1)
    ' The device batch's seed: [Movies, Shows, Home videos] listed, Movies alone chosen: only Movies is walked and its items are counted (never zero titles, never the other libraries).
    moviesOnly = walkChosen(sessionOf(), chosenOf([LIB1()]))
    check("a Movies-only choice walks only Movies", moviesOnly.kind = "done" and m.seen.doesExist(LIB1()) and not m.seen.doesExist(LIB2()) and not m.seen.doesExist(id32("3")))
    check("and its items are in the snapshot and the counts", moviesOnly.kind = "done" and moviesOnly.snapshot.items.count() = 1 and moviesOnly.counts.items = 1 and moviesOnly.counts.libraries = 1)
    partly = walkChosen(sessionOf(), chosenOf([id32("9"), LIB2(), LIB2()]))
    check("a chosen library the server does not list is dropped, the rest is read once", partly.kind = "done" and m.seen.doesExist(LIB2()) and not m.seen.doesExist(LIB1()) and not m.seen.doesExist(id32("9")) and partly.snapshot.items.count() = 1)
    gone = walkChosen(sessionOf(), chosenOf([id32("9")]))
    check("nothing chosen is listed: NoLibraries, why chosenGone", failedWith(gone, "NoLibraries") and gone.failure.why = "chosenGone")
    check("and nothing was read but the listing (never every library)", m.calls = 1 and m.seen.count() = 0)
    check("the failure is typed: not ok, no causes, exactly four fixed fields", gone.kind = "failed" and not gone.failure.ok and gone.failure.causes.count() = 0 and gone.failure.count() = 4 and gone.failure.doesExist("why"))
    check("the reason has an accessor", JfSnapNoLibrariesReason() = "NoLibraries" and gone.failure.reason = JfSnapNoLibrariesReason())
    check("an empty chosen list is unreadable, not everything", failedWith(walkChosen(sessionOf(), chosenOf([])), "NoLibraries") and m.seen.count() = 0)
    unreadable = walkChosen(sessionOf(), { state: "unreadable", ids: [] })
    check("an unreadable stored choice is NoLibraries, why choiceUnreadable, never the defaults", failedWith(unreadable, "NoLibraries") and unreadable.failure.why = "choiceUnreadable" and m.calls = 1 and m.seen.count() = 0)
    for each odd in [invalid, 7, "x", {}, { state: "chosen", ids: [7] }, { state: "chosen", ids: ["nope"] }, { state: "chosen", ids: [ucase(id32("a"))] }, { state: "weird", ids: [] }, { ids: [LIB1()] }]
        r = walkChosen(sessionOf(), odd)
        check("a choice that is not a choice is unreadable and reads nothing: " + FormatJson(odd), failedWith(r, "NoLibraries") and r.failure.why = "choiceUnreadable" and m.seen.count() = 0)
    end for
    world([{ id: id32("3"), items: home, series: [], kind: "homevideos" }], [], {})
    onlyHome = walkChosen(sessionOf(), absentChoice())
    check("only home videos listed and no choice: NoLibraries, why onlyHomeVideos", failedWith(onlyHome, "NoLibraries") and onlyHome.failure.why = "onlyHomeVideos" and m.seen.count() = 0)
    world([], [], {})
    check("no library listed: NoLibraries, why noVideoLibraries, for a choice or none", walkChosen(sessionOf(), absentChoice()).failure.why = "noVideoLibraries" and walkChosen(sessionOf(), chosenOf([LIB1()])).failure.why = "noVideoLibraries")
    check("a made-up why is read as unreadable", JfSnapNoLibraries("made up").failure.why = "choiceUnreadable" and JfSnapNoLibraries(7).failure.why = "choiceUnreadable")
    forged = JfSnapshotStep(JfSnapshotStart(sessionOf(), absentChoice()).state, { ok: false, reason: "NoLibraries", causes: [], why: "chosenGone" }, 0)
    check("an answer cannot claim NoLibraries: it is rebuilt as Unknown, with no why", failedWith(forged, "Unknown") and not forged.failure.doesExist("why"))
    check("the state keeps ids only", instr(1, FormatJson(JfSnapshotStart(sessionOf(), chosenOf([LIB1()])).state.choice), "tok-secret") = 0)

    ' ---- a stored session that changed under a walk: a foreground load signs out, a background refresh only cancels ----
    check("a foreground load answers SessionExpired when the stored session is gone or changed", JfSnapSessionChangedFailure(false).reason = "SessionExpired" and JfSnapSessionChangedFailure(invalid).reason = "SessionExpired" and JfSnapSessionChangedFailure("yes").reason = "SessionExpired")
    check("a background refresh answers Cancelled, which the scene drops and never signs out for", JfSnapSessionChangedFailure(true).reason = JfCancelled().reason and JfSnapSessionChangedFailure(true).reason <> "SessionExpired")

    ' ---- the walk's item limit (a background refresh stops early instead of building a result far over the guard) ----
    limitRows = [["under", 3, 5, false], ["at the limit", 5, 5, false], ["one over", 6, 5, true], ["no limit (0)", 99, 0, false], ["a negative limit is no limit", 99, -1, false], ["a limit that is not a whole number is none", 99, "5", false], ["an unset limit is none", 99, invalid, false]]
    for each row in limitRows
        fakeTitles = {}
        for i = 1 to row[1]
            fakeTitles[i.toStr()] = true
        end for
        check("item limit: " + row[0], JfSnapOverCap({ titles: fakeTitles }, row[2]) = row[3])
    end for
    check("item limit: a state that is not a state, or with no titles, is never over", not JfSnapOverCap(invalid, 5) and not JfSnapOverCap({}, 5) and not JfSnapOverCap({ titles: "x" }, 5))

    ' ---- An entry that does not decode is left out, up to 20 in all (Fire's LibraryPass) ----
    bad = "{`Id`:`nope`,`Type`:`Movie`}"
    mixedItems = [bad]
    for i = 1 to 200
        mixedItems.push(itemJson(numId("a", i), "Movie", ""))
    end for
    world([{ id: LIB1(), items: mixedItems, series: ["{`Id`:`x`}"] }], [], {})
    done = walk(sessionOf())
    check("walk: a bad item and a bad series are left out, and the second page is still read", done.kind = "done" and done.snapshot.items.count() = 200)
    worst = []
    for i = 1 to JfSnapshotMaxSkipped()
        worst.push(bad)
    end for
    worst.push(itemJson(id32("1"), "Movie", ""))
    world([{ id: LIB1(), items: worst, series: [] }], [], {})
    done = walk(sessionOf())
    check("walk: as many bad entries as the budget still read", done.kind = "done" and done.snapshot.items.count() = 1)
    world([{ id: LIB1(), items: worst, series: ["{`Id`:`x`}"] }], [], {})
    check("walk: one over the budget fails, counted across series and items", failedWith(walk(sessionOf()), "NotJellyfin"))
    half = []
    for i = 1 to 11
        half.push(bad)
    end for
    world([{ id: LIB1(), items: half, series: [] }, { id: LIB2(), items: half, series: [] }], [], {})
    check("walk: the budget is for all the libraries together", failedWith(walk(sessionOf()), "NotJellyfin"))

    ' The refresh: an entry that does not decode is left out there too, with no full walk.
    good = itemJson(id32("1"), "Movie", "")
    tv = "{`Id`:`" + id32("6") + "`,`Name`:`T`}"
    world([{ id: LIB1(), items: [good], series: [tv] }], [], {})
    m.changed = []
    beforeBad = walk(sessionOf())
    world([{ id: LIB1(), items: [itemJson(id32("1"), "Movie", ",`OfficialRating`:5")], series: [tv] }], [], {})
    m.changed = [id32("1")]
    r = walkDelta(beforeBad.raw)
    check("refresh: a changed item that no longer decodes goes, as in a full walk", sameSnapshot(r, walk(sessionOf())) and r.snapshot.items.count() = 0 and r.raw.unread.count() = 1)
    world([{ id: LIB1(), items: [good], series: ["{`Id`:`" + id32("6") + "`,`Genres`:5}"] }], [], {})
    m.changed = [id32("6")]
    r = walkDelta(beforeBad.raw)
    check("refresh: a changed series that no longer decodes goes too", r.kind = "done" and r.raw.series.count() = 0 and r.raw.unread.count() = 1)
    world([{ id: LIB1(), items: [good, itemJson(id32("2"), "Movie", ",`OfficialRating`:5")], series: [tv] }], [], {})
    m.changed = []
    held = walk(sessionOf())
    r = walkDelta(held.raw)
    check("refresh: a library holding an entry that does not decode needs no full walk", held.raw.unread.count() = 1 and sameSnapshot(r, held) and r.raw.unread.count() = 1)
    back = SnapshotCacheDecode(SnapshotCacheEncode("k", 1780000000000#, held.raw), "k")
    check("kept: the unread ids are stored with the library", back.ok and back.unread.count() = 1 and sameSnapshot(walkDelta(back), held))
    world([{ id: LIB1(), items: [good, itemJson(id32("2"), "Movie", "")], series: [tv] }], [], {})
    m.changed = [id32("2")]
    r = walkDelta(held.raw)
    check("refresh: an entry mended on the server is read and forgotten as unread", r.kind = "done" and r.snapshot.items.count() = 2 and r.raw.unread = invalid)
    world([{ id: LIB1(), items: [good], series: [tv] }], [], {})
    m.changed = []
    r = walkDelta(held.raw)
    check("refresh: an unread entry the server removed is forgotten", r.kind = "done" and r.raw.unread = invalid)

    pageSizeTests()
    movingLibraryTests()
    badPageTests()
    brokenCollectionTests()
    collectionListingTests()
    missingLibraryTests()
    refreshTests()
    capOrderTests()

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
