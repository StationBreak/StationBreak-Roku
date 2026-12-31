' Headless test for src/source/jellyfin/JfItemsWire.bs: item, series, collection and playback-info answers, and the dates and ticks they
' carry. Ported from the Vega itemWire, seriesWire, detailsWire-free playbackWire tests and the reference's decode tests, on synthetic
' recorded answers. Every id, name and token is made up. A backtick in a fixture is a double quote.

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

' The page reads, and the one entry it could not decode is counted, not taken.
sub leftOut(name as string, result as object, list as string)
    ok = result.ok
    if ok
        ok = result.value[list].count() = 0 and result.value.skipped = 1
    end if
    check(name, ok)
end sub

sub fails(name as string, r as object, kind as string)
    good = not r.ok and JfSame(r.reason, kind)
    if good
        text = FormatJson(r)
        for each leak in ["TOKENSHAPED", "SECRETNAME", "0123456789abcdef", "media.example"]
            if instr(1, text, leak) > 0
                good = false
            end if
        end for
    end if
    check(name, good)
end sub

function LIB() as string
    return "0123456789abcdef0123456789abcdef"
end function

function pageOf(items as string, total as string, start as string) as object
    body = "{`Items`:[" + items + "]"
    if total <> ""
        body = body + ",`TotalRecordCount`:" + total
    end if
    if start <> ""
        body = body + ",`StartIndex`:" + start
    end if
    return resp(body + "}")
end function

function movie1() as string
    return "{`Id`:`AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE`,`Name`:`SECRETNAME one`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`,`Type`:`Movie`,`RunTimeTicks`:54000000000,`DateCreated`:`2024-03-05T10:20:30.1234567Z`,`PremiereDate`:`1999-12-31T23:00:00-02:00`,`ProductionYear`:1999,`OfficialRating`:`PG-13`,`Genres`:[`Drama`,`Comedy`],`Tags`:[`x`],`Studios`:[{`Name`:` Acme `},{`Name`:null},null,{`Id`:`s`},{`Name`:`B`}]}"
end function

function episode1() as string
    return "{`Id`:`11111111111111111111111111111111`,`Type`:`Episode`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`,`SeriesId`:`22222222-2222-2222-2222-222222222222`,`SeasonId`:`33333333333333333333333333333333`,`ParentIndexNumber`:2,`IndexNumber`:5,`RunTimeTicks`:18000000000,`DateCreated`:`2024-03-05T10:20:30+05:30`,`OfficialRating`:``}"
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- Dates and ticks ----
    check("created at, with a fraction of seven digits", JfEpochMsOf("2024-03-05T10:20:30.1234567Z") = 1709634030123#)
    check("created at, no zone is UTC", JfEpochMsOf("2024-03-05T10:20:30") = 1709634030000#)
    check("created at, a short fraction is padded", JfEpochMsOf("2024-03-05T10:20:30.5Z") = 1709634030500#)
    check("created at, an offset is honoured", JfEpochMsOf("2024-03-05T10:20:30+05:30") = 1709614230000#)
    check("created at, a negative offset", JfEpochMsOf("2024-03-05T10:20:30-05:30") = 1709653830000#)
    check("created at, before 1970", JfEpochMsOf("1969-12-31T23:59:59Z") = -1000#)
    check("created at, 1970", JfEpochMsOf("1970-01-01T00:00:00Z") = 0#)
    check("created at, a leap day", JfEpochMsOf("2000-02-29T00:00:00Z") = 951782400000#)
    check("created at, year 1", JfEpochMsOf("0001-01-01T00:00:00Z") = -62135596800000#)
    check("created at, year 9999", JfEpochMsOf("9999-12-31T23:59:59Z") = 253402300799000#)
    for each bad in ["", "garbage", "2024-03-05", "2024-03-05T10:20", "2023-02-29T00:00:00Z", "1900-02-29T00:00:00Z", "2024-13-01T00:00:00Z", "2024-00-10T00:00:00Z", "2024-04-31T00:00:00Z", "2024-03-05T24:00:00Z", "2024-03-05T10:60:00Z", "2024-03-05T10:20:60Z", "2024-03-05T10:20:30+19:00", "2024-03-05T10:20:30+18:30", "2024-03-05T10:20:30+05:60", "2024-03-05 10:20:30Z", "2024-03-05T10:20:30.Z", "2024-03-05T10:20:30.1234567890Z", "2024-03-05T10:20:30ZZ", "  2024-03-05T10:20:30Z", "2024-03-05T10:20:30z"]
        check("not a date: [" + bad + "]", JfEpochMsOf(bad) = invalid)
    end for
    check("a date that is not text is none", JfEpochMsOf(5) = invalid and JfEpochMsOf(invalid) = invalid)
    check("a date over 40 characters is none", type(JfEpochMsOf("2024-03-05T10:20:30Z" + String(30, " "))) = "Invalid")
    check("a leap year", JfEpochMsOf("2024-02-29T00:00:00Z") = 1709164800000#)
    check("an offset of 18:00 is the largest", JfEpochMsOf("2024-03-05T10:20:30+18:00") <> invalid)
    check("premiere date, UTC", JfSame(JfPremiereDateOf("2020-06-15T00:00:00Z"), "2020-06-15"))
    check("premiere date, an offset moves the day forward", JfSame(JfPremiereDateOf("1999-12-31T23:00:00-02:00"), "2000-01-01"))
    check("premiere date, an offset moves the day back", JfSame(JfPremiereDateOf("2000-01-01T01:00:00+02:00"), "1999-12-31"))
    check("premiere date, before 1970", JfSame(JfPremiereDateOf("1950-07-04T12:00:00Z"), "1950-07-04"))
    check("premiere date, year 1 is allowed", JfSame(JfPremiereDateOf("0001-01-01T00:00:00Z"), "0001-01-01"))
    check("premiere date, an offset out of year 1 is none", JfPremiereDateOf("0001-01-01T00:00:00+01:00") = invalid)
    check("premiere date, year 9999 is allowed", JfSame(JfPremiereDateOf("9999-12-31T00:00:00Z"), "9999-12-31"))
    check("premiere date, an offset out of year 9999 is none", JfPremiereDateOf("9999-12-31T23:00:00-02:00") = invalid)
    check("premiere date of nothing", JfPremiereDateOf(invalid) = invalid and JfPremiereDateOf("x") = invalid)
    check("every month's last day round trips", JfSame(JfPremiereDateOf("2023-02-28T00:00:00Z"), "2023-02-28") and JfSame(JfPremiereDateOf("2024-02-29T23:59:59Z"), "2024-02-29") and JfSame(JfPremiereDateOf("2023-12-31T00:00:00Z"), "2023-12-31"))
    n = 0
    for each d in ["1900-03-01", "1970-01-01", "1999-12-31", "2000-02-29", "2038-01-19", "2100-03-01", "0400-02-29", "1582-10-15"]
        if JfSame(JfPremiereDateOf(d + "T00:00:00Z"), d)
            n = n + 1
        end if
    end for
    check("dates round trip through the epoch", n = 8)

    ' ---- An items page ----
    r = JfParseItemsPage(pageOf(movie1() + "," + episode1() + ",{`Id`:`44444444444444444444444444444444`,`Type`:`Movie`,`DateCreated`:`2024-03-05T10:20:30Z`},{`Id`:`55555555555555555555555555555555`,`Type`:`Video`,`RunTimeTicks`:10000}", "4", "0"), "{" + UCase(LIB()) + "}", 0, 200)
    check("an items page", r.ok and r.value.items.count() = 4 and r.value.totalCount = 4 and r.value.startIndex = 0)
    a = r.value.items[0]
    check("a movie: id, kind, library", JfSame(a.id, "aaaaaaaabbbbccccddddeeeeeeeeeeee") and a.kind = "movie" and JfSame(a.libraryId, LIB()))
    check("a movie: no series", a.seriesId = invalid and a.seasonId = invalid)
    check("a movie: year, rating, lists", a.productionYear = 1999 and JfSame(a.officialRating, "PG-13") and a.genres.count() = 2 and JfSame(a.genres[0], "Drama") and a.tags.count() = 1)
    check("a movie: studios are cleaned and the empty ones dropped", a.studios.count() = 2 and JfSame(a.studios[0], "Acme") and JfSame(a.studios[1], "B"))
    check("a movie: runtime is floorDiv(ticks, 10000)", a.runtimeMs = 5400000#)
    check("a movie: created at", a.createdAtMs = 1709634030123#)
    check("a movie: premiere date", JfSame(a.premiere, "2000-01-01"))
    check("a movie: no season or episode number", a.season = invalid and a.episode = invalid)
    check("a movie: the name is kept as `name` (a made-up one)", JfSame(a.name, "SECRETNAME one"))
    check("a movie: no deletedAt", not a.doesExist("deletedAtMs"))
    check("canary: Overview, Path, SortName and OriginalTitle are never kept", instr(1, FormatJson(r.value), "CANARYTEXT") = 0)
    e = r.value.items[1]
    check("canary: the episode fixture carries the same fields and none is kept", instr(1, FormatJson(e), "CANARYTEXT") = 0)
    check("an episode", e.kind = "episode" and JfSame(e.seriesId, "22222222222222222222222222222222") and JfSame(e.seasonId, "33333333333333333333333333333333") and e.season = 2 and e.episode = 5 and e.runtimeMs = 1800000#)
    check("an episode: the empty rating is a value of its own", JfSame(e.officialRating, "") and JfIsText(e.officialRating))
    check("an episode: created at honours the offset", e.createdAtMs = 1709614230000#)
    check("an episode: no premiere date", e.premiere = invalid)
    check("an item with no runtime has none (so it is left out of the pool)", r.value.items[2].runtimeMs = invalid)
    check("another kind is other", r.value.items[3].kind = "other")
    check("a list of nothing is nothing", a.genres.count() = 2 and e.genres.count() = 0 and e.tags.count() = 0 and e.studios.count() = 0)

    check("an empty page", JfParseItemsPage(pageOf("", "0", "0"), LIB(), 0, 200).value.items.count() = 0)
    check("a page with no StartIndex", JfParseItemsPage(pageOf(movie1(), "1", ""), LIB(), 0, 200).ok)
    r = JfParseItemsPage(pageOf(movie1(), "", "400"), LIB(), 400, 50)
    check("a later page carries no total", r.ok and r.value.totalCount = invalid and r.value.startIndex = 400)
    check("a later page is not asked to carry one, and one is not kept", JfParseItemsPage(pageOf(movie1(), "9", "400"), LIB(), 400, 50).value.totalCount = invalid)
    fails("a first page with no total", JfParseItemsPage(pageOf(movie1(), "", "0"), LIB(), 0, 200), "ServerError")
    fails("a total over the cap", JfParseItemsPage(pageOf(movie1(), stri(JfMaxTotalItems() + 1), "0"), LIB(), 0, 200), "ServerError")
    check("a total at the cap", JfParseItemsPage(pageOf(movie1(), stri(JfMaxTotalItems()), "0"), LIB(), 0, 200).ok)
    fails("a page with more items than asked for", JfParseItemsPage(pageOf(movie1() + "," + movie1(), "2", "0"), LIB(), 0, 1), "NotJellyfin")
    fails("a page that is for another window", JfParseItemsPage(pageOf(movie1(), "1", "0"), LIB(), 200, 200), "NotJellyfin")
    fails("a negative total", JfParseItemsPage(pageOf(movie1(), "-1", "0"), LIB(), 0, 200), "NotJellyfin")
    fails("a total that is a fraction", JfParseItemsPage(pageOf(movie1(), "1.5", "0"), LIB(), 0, 200), "NotJellyfin")
    fails("a total that is text", JfParseItemsPage(pageOf(movie1(), "`1`", "0"), LIB(), 0, 200), "NotJellyfin")
    fails("a start that is text", JfParseItemsPage(pageOf(movie1(), "1", "`0`"), LIB(), 0, 200), "NotJellyfin")
    fails("a total outside 32 bits", JfParseItemsPage(pageOf(movie1(), "99999999999", "0"), LIB(), 0, 200), "NotJellyfin")
    fails("no Items", JfParseItemsPage(resp("{`TotalRecordCount`:0}"), LIB(), 0, 200), "NotJellyfin")
    fails("Items that is an object", JfParseItemsPage(resp("{`Items`:{},`TotalRecordCount`:0}"), LIB(), 0, 200), "NotJellyfin")
    fails("a root that is a list", JfParseItemsPage(resp("[]"), LIB(), 0, 200), "NotJellyfin")
    fails("a body that is not JSON", JfParseItemsPage(resp("TOKENSHAPED"), LIB(), 0, 200), "NotJellyfin")
    fails("an empty body", JfParseItemsPage(resp(""), LIB(), 0, 200), "NotJellyfin")
    fails("a 401 is an expired session", JfParseItemsPage({ status: 401, headers: {}, body: "" }, LIB(), 0, 200), "SessionExpired")
    fails("a body over the cap", JfParseItemsPage({ status: 200, headers: {}, body: "", tooLarge: true }, LIB(), 0, 200), "ServerError")
    fails("a body over the cap by its byte count", JfParseItemsPage({ status: 200, headers: {}, body: "{}", bodyBytes: 1048577 }, LIB(), 0, 200), "ServerError")
    fails("a bad library id", JfParseItemsPage(pageOf(movie1(), "1", "0"), "nope", 0, 200), "Unknown")
    fails("a bad window", JfParseItemsPage(pageOf(movie1(), "1", "0"), LIB(), 0, 201), "Unknown")
    fails("a window of text", JfParseItemsPage(pageOf(movie1(), "1", "0"), LIB(), "0", 200), "Unknown")

    ' A page whose single item is hostile.
    hostile = [
        "5", "null", "[]", "`x`", "{}", "{`Id`:5,`Type`:`Movie`}", "{`Id`:null}", "{`Id`:`nope`}", "{`Id`:`" + LIB() + "0`}", "{`Id`:`" + String(65, "a") + "`}", "{`Id`:`" + String(5000, "a") + "`}",
        "{`Id`:`" + LIB() + "`,`SeriesId`:`not-an-id`}", "{`Id`:`" + LIB() + "`,`SeasonId`:5}", "{`Id`:`" + LIB() + "`,`ParentId`:`nope`}",
        "{`Id`:`" + LIB() + "`,`Type`:5}", "{`Id`:`" + LIB() + "`,`OfficialRating`:5}", "{`Id`:`" + LIB() + "`,`DateCreated`:5}", "{`Id`:`" + LIB() + "`,`PremiereDate`:[]}",
        "{`Id`:`" + LIB() + "`,`Genres`:`Drama`}", "{`Id`:`" + LIB() + "`,`Genres`:[5]}", "{`Id`:`" + LIB() + "`,`Genres`:[null]}", "{`Id`:`" + LIB() + "`,`Tags`:{}}", "{`Id`:`" + LIB() + "`,`Tags`:[[`x`]]}",
        "{`Id`:`" + LIB() + "`,`Studios`:{}}", "{`Id`:`" + LIB() + "`,`Studios`:[5]}", "{`Id`:`" + LIB() + "`,`Studios`:[`x`]}", "{`Id`:`" + LIB() + "`,`Studios`:[{`Name`:5}]}",
        "{`Id`:`" + LIB() + "`,`ProductionYear`:`1999`}", "{`Id`:`" + LIB() + "`,`ProductionYear`:1.5}", "{`Id`:`" + LIB() + "`,`ProductionYear`:3000000000}", "{`Id`:`" + LIB() + "`,`ProductionYear`:true}",
        "{`Id`:`" + LIB() + "`,`ParentIndexNumber`:`2`}", "{`Id`:`" + LIB() + "`,`IndexNumber`:2.5}", "{`Id`:`" + LIB() + "`,`IndexNumber`:99999999999}",
        "{`Id`:`" + LIB() + "`,`RunTimeTicks`:`36000000000`}", "{`Id`:`" + LIB() + "`,`RunTimeTicks`:1.5}", "{`Id`:`" + LIB() + "`,`RunTimeTicks`:true}", "{`Id`:`" + LIB() + "`,`RunTimeTicks`:[1]}"
    ]
    for each h in hostile
        leftOut("a hostile item is left out: " + left(h, 44), JfParseItemsPage(pageOf(h, "1", "0"), LIB(), 0, 200), "items")
    end for
    ok1 = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Type`:`Movie`,`ProductionYear`:null,`Genres`:null,`Tags`:null,`Studios`:null,`SeriesId`:null,`RunTimeTicks`:null,`OfficialRating`:null,`DateCreated`:null,`IndexNumber`:null}", "1", "0"), LIB(), 0, 200)
    check("null fields are none", ok1.ok and ok1.value.items[0].genres.count() = 0 and ok1.value.items[0].productionYear = invalid and ok1.value.items[0].officialRating = invalid and ok1.value.items[0].runtimeMs = invalid and ok1.value.items[0].createdAtMs = invalid)
    odd = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`DateCreated`:`garbage`,`PremiereDate`:`garbage`}", "1", "0"), LIB(), 0, 200)
    check("an unreadable date is none, not a failure", odd.ok and odd.value.items[0].createdAtMs = invalid and odd.value.items[0].premiere = invalid)
    check("an unknown field of any shape is ignored", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Mystery`:{`a`:[1,{`b`:null}]},`__proto__`:{}}", "1", "0"), LIB(), 0, 200).ok)
    check("a year written as 1999.0 is accepted", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`ProductionYear`:1999.0}", "1", "0"), LIB(), 0, 200).value.items[0].productionYear = 1999)
    check("a tick count past 32 bits is read exactly", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`RunTimeTicks`:36000009999}", "1", "0"), LIB(), 0, 200).value.items[0].runtimeMs = 3600000#)
    check("a tick count of zero is no runtime", type(JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`RunTimeTicks`:0}", "1", "0"), LIB(), 0, 200).value.items[0].runtimeMs) = "Invalid")
    check("a negative tick count is no runtime", type(JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`RunTimeTicks`:-5}", "1", "0"), LIB(), 0, 200).value.items[0].runtimeMs) = "Invalid")
    check("the largest tick count is a runtime", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`RunTimeTicks`:9223372036854775807}", "1", "0"), LIB(), 0, 200).value.items[0].runtimeMs = 922337203685477#)
    check("a tick count under 10000 is a runtime of zero", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`RunTimeTicks`:9999}", "1", "0"), LIB(), 0, 200).value.items[0].runtimeMs = 0#)
    check("a Double tick count is read exactly", JfFloorDiv10000(36000009999#) = 3600000# and JfFloorDiv10000(9007199254740991#) = 900719925474# and JfFloorDiv10000(99999999#) = 9999# and JfFloorDiv10000(100000000#) = 10000# and JfFloorDiv10000(123456789012345#) = 12345678901#)

    many = []
    for i = 1 to 20
        many.push("{`Name`:`Studio" + stri(i) + "`}")
    end for
    sm = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Studios`:[" + many.join(",") + "]}", "1", "0"), LIB(), 0, 200)
    check("at most 16 studios are kept, in order", sm.ok and sm.value.items[0].studios.count() = 16 and JfSame(sm.value.items[0].studios[0], "Studio 1") and JfSame(sm.value.items[0].studios[15], "Studio 16"))
    sm = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Studios`:[{`Name`:`" + String(257, "s") + "`},{`Name`:`" + String(256, "t") + "`},{`Name`:`​`},{`Name`:`  `}]}", "1", "0"), LIB(), 0, 200)
    check("a studio name over 256 is dropped, one of 256 is kept, nothing-left names are dropped", sm.value.items[0].studios.count() = 1 and len(sm.value.items[0].studios[0]) = 256)

    ' ---- Series ----
    sp = JfParseSeriesPage(pageOf("{`Id`:`66666666-6666-6666-6666-666666666666`,`Name`:`SECRETNAME`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`,`OfficialRating`:`TV-14`,`Genres`:[`Drama`],`Tags`:[],`Studios`:[{`Name`:`Net`}]},{`Id`:`77777777777777777777777777777777`,`OfficialRating`:` `}", "2", "0"), 0, 200)
    check("a series page", sp.ok and sp.value.series.count() = 2 and JfSame(sp.value.series[0].id, "66666666666666666666666666666666") and JfSame(sp.value.series[0].officialRating, "TV-14") and sp.value.series[0].genres.count() = 1 and JfSame(sp.value.series[0].studios[0], "Net") and sp.value.totalCount = 2)
    check("a series rating of a space is kept as it is", JfSame(sp.value.series[1].officialRating, " ") and len(sp.value.series[1].officialRating) = 1)
    check("a series' name is kept as `name`, and a series with none has invalid", JfSame(sp.value.series[0].name, "SECRETNAME") and sp.value.series[1].name = invalid)
    leftOut("a series with a bad id is left out", JfParseSeriesPage(pageOf("{`Id`:`x`}", "1", "0"), 0, 200), "series")
    nt = JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`Name`:5}", "1", "0"), 0, 200)
    check("a series with a name that is not text has no name (as an item does): the page still reads", nt.ok and nt.value.series[0].name = invalid)
    nm = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Name`:5}", "1", "0"), LIB(), 0, 200)
    check("an item with a name that is not text has no name, and the page still reads", nm.ok and nm.value.items[0].name = invalid)
    leftOut("a series with genres that are not a list is left out", JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`Genres`:5}", "1", "0"), 0, 200), "series")
    fails("a series page over its limit", JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`},{`Id`:`" + UCase(LIB()) + "`}", "2", "0"), 0, 1), "NotJellyfin")
    one = resp("{`Id`:`" + UCase(LIB()) + "`,`Type`:`Series`,`Name`:`n`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`,`OfficialRating`:`TV-MA`,`Genres`:[`A`]}")
    s1 = JfParseSeries(one, LIB())
    check("canary: no series page or series by id keeps Overview, Path, SortName or OriginalTitle", instr(1, FormatJson(sp.value), "CANARYTEXT") = 0 and instr(1, FormatJson(s1.value), "CANARYTEXT") = 0)
    check("a series by id", s1.ok and JfSame(s1.value.id, LIB()) and JfSame(s1.value.officialRating, "TV-MA"))
    ' ProviderIds (kid-hold-7, ADR-0029): only imdb, tmdb and tvdb are read, by name, and an id is kept only if it is usable; anything else is dropped.
    pid = JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`ProviderIds`:{`Imdb`:`tt0101178`,`Tmdb`:`504`,`Tvdb`:`76088`,`Zap2It`:`CANARYID`}}", "1", "0"), 0, 200)
    check("the engine provider ids of a series, as flat pairs", pid.ok and FormatJson(pid.value.series[0].providerIds) = "[" + Chr(34) + "imdb" + Chr(34) + "," + Chr(34) + "tt0101178" + Chr(34) + "," + Chr(34) + "tmdb" + Chr(34) + "," + Chr(34) + "504" + Chr(34) + "," + Chr(34) + "tvdb" + Chr(34) + "," + Chr(34) + "76088" + Chr(34) + "]")
    check("canary: another provider's id is not kept", pid.ok and instr(1, FormatJson(pid.value), "CANARYID") = 0)
    pidOne = JfParseSeries(resp("{`Id`:`" + LIB() + "`,`Type`:`Series`,`ProviderIds`:{`TVDB`:`76088`}}"), LIB())
    check("a series by id keeps them too, whatever the server's case", pidOne.ok and pidOne.value.providerIds.count() = 2 and JfSame(pidOne.value.providerIds[0], "tvdb") and JfSame(pidOne.value.providerIds[1], "76088"))
    for each odd in ["`ProviderIds`:5", "`ProviderIds`:null", "`ProviderIds`:[]", "`ProviderIds`:`tvdb`", "`Other`:1"]
        oddPage = JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`," + odd + "}", "1", "0"), 0, 200)
        check("an odd ProviderIds (" + odd + ") gives no ids and does not fail the page", oddPage.ok and oddPage.value.series[0].providerIds.count() = 0)
    end for
    for each bad in ["`a b`", "`a;b`", "`a=b`", "``", "5", "null", "`caf" + Chr(233) + "`", "`" + String(65, "a") + "`"]
        badPage = JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`ProviderIds`:{`Tvdb`:" + bad + ",`Tmdb`:`504`}}", "1", "0"), 0, 200)
        check("an unusable id (" + bad + ") is dropped and the rest is kept", badPage.ok and badPage.value.series[0].providerIds.count() = 2 and JfSame(badPage.value.series[0].providerIds[0], "tmdb"))
    end for
    ' The case-safe reading, which no interpreter's associative-array folding can decide: the pure function takes the pairs the object's keys() and values gave.
    mixed = JfProviderIdsOfEntries(["Imdb", "tt1", "TMDB", "5", "tvdb", "7"])
    check("mixed-case keys are read as the engine keys, lower-cased, in the engine's order", FormatJson(mixed) = FormatJson(["imdb", "tt1", "tmdb", "5", "tvdb", "7"]))
    check("the key's case does not matter", FormatJson(JfProviderIdsOfEntries(["TVDB", "9"])) = FormatJson(["tvdb", "9"]) and FormatJson(JfProviderIdsOfEntries(["tVdB", "9"])) = FormatJson(["tvdb", "9"]))
    check("when keys differ only in case, the one that sorts first by code point is read", FormatJson(JfProviderIdsOfEntries(["Tvdb", "1", "TVDB", "2"])) = FormatJson(["tvdb", "2"]) and FormatJson(JfProviderIdsOfEntries(["TVDB", "2", "Tvdb", "1"])) = FormatJson(["tvdb", "2"]))
    check("an unusable id is skipped and the next spelling is read", FormatJson(JfProviderIdsOfEntries(["TVDB", "a b", "Tvdb", "1"])) = FormatJson(["tvdb", "1"]))
    check("another provider, a non-text key and a key that only looks like one give nothing", JfProviderIdsOfEntries(["zap2it", "x", 5, "y", "tvdb ", "1", " tvdb", "2", "tvd", "3", "tvdbx", "4"]).count() = 0)
    check("an ASCII-only fold: a Kelvin sign is not a k", JfProviderIdsOfEntries(["tvdb", "1", Chr(8490) + "ey", "2"]).count() = 2)
    check("a trailing key with no id is ignored", FormatJson(JfProviderIdsOfEntries(["tvdb", "1", "imdb"])) = FormatJson(["tvdb", "1"]))
    check("a key of another length is skipped before it is lower-cased", JfProviderIdsOfEntries([String(100000, "x"), "1", "tvdb", "2"]).count() = 2 and JfProviderIdsOfEntries(["tvdbs", "1", "tvd", "2", "", "3"]).count() = 0)
    check("no entries, no ids", JfProviderIdsOfEntries([]).count() = 0)
    check("the lower-casing is ASCII only", JfSame(JfLowerAscii("TvDb" + Chr(201)), "tvdb" + Chr(201)))
    check("a 64 character id is kept", JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`ProviderIds`:{`Tvdb`:`" + String(64, "a") + "`}}", "1", "0"), 0, 200).value.series[0].providerIds.count() = 2)
    check("a 404 is no such series", JfParseSeries({ status: 404, headers: {}, body: "" }, LIB()).ok and type(JfParseSeries({ status: 404, headers: {}, body: "" }, LIB()).value) = "Invalid")
    check("another type is no such series", type(JfParseSeries(resp("{`Id`:`" + LIB() + "`,`Type`:`Movie`}"), LIB()).value) = "Invalid" and JfParseSeries(resp("{`Id`:`" + LIB() + "`,`Type`:`Movie`}"), LIB()).ok)
    check("no type is no such series", type(JfParseSeries(resp("{`Id`:`" + LIB() + "`}"), LIB()).value) = "Invalid")
    fails("an answer about another series", JfParseSeries(resp("{`Id`:`11111111111111111111111111111111`,`Type`:`Series`}"), LIB()), "NotJellyfin")
    fails("a series by id with a type that is not text", JfParseSeries(resp("{`Id`:`" + LIB() + "`,`Type`:5}"), LIB()), "NotJellyfin")
    fails("a series by id that is not JSON", JfParseSeries(resp("TOKENSHAPED"), LIB()), "NotJellyfin")
    fails("a series by id with a 500", JfParseSeries({ status: 500, headers: {}, body: "" }, LIB()), "ServerError")
    fails("a series by id with a 401", JfParseSeries({ status: 401, headers: {}, body: "" }, LIB()), "SessionExpired")
    fails("a series by id asked with a bad id", JfParseSeries(one, "x"), "Unknown")

    ' ---- ID-only pages ----
    ip = JfParseIdsPage(pageOf("{`Id`:`88888888-8888-8888-8888-888888888888`,`Name`:`CANARYTEXT`},{`Id`:`" + LIB() + "`}", "2", "0"), 0, 100)
    check("an ids page keeps the canonical ids and nothing else", ip.ok and ip.value.totalCount = 2 and ip.value.ids.count() = 2 and JfSame(ip.value.ids[0], "88888888888888888888888888888888") and instr(1, FormatJson(ip.value), "CANARYTEXT") = 0)
    fails("an ids page with a bad id fails whole", JfParseIdsPage(pageOf("{`Id`:`" + LIB() + "`},{`Id`:`x`}", "2", "0"), 0, 100), "NotJellyfin")
    fails("an ids page with an entry that is not an object", JfParseIdsPage(pageOf("5", "1", "0"), 0, 100), "NotJellyfin")

    ' ---- Collections ----
    cp = JfParseCollectionsPage(pageOf("{`Id`:`88888888-8888-8888-8888-888888888888`,`Name`:`Box`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`},{`Id`:`99999999999999999999999999999999`},{`Id`:`" + LIB() + "`,`Name`:null}", "3", "0"), 0, 100)
    check("a collections page", cp.ok and cp.value.collections.count() = 3 and JfSame(cp.value.collections[0].id, "88888888888888888888888888888888") and JfSame(cp.value.collections[0].name, "Box"))
    check("canary: no collection keeps Overview, Path, SortName or OriginalTitle", instr(1, FormatJson(cp.value), "CANARYTEXT") = 0)
    check("a collection with no name has none", cp.value.collections[1].name = invalid and cp.value.collections[2].name = invalid)
    fails("a collection with a bad id", JfParseCollectionsPage(pageOf("{`Id`:`x`}", "1", "0"), 0, 100), "NotJellyfin")
    fails("a collection with a name that is not text", JfParseCollectionsPage(pageOf("{`Id`:`" + LIB() + "`,`Name`:5}", "1", "0"), 0, 100), "NotJellyfin")
    check("a collections page ignores every other field", JfParseCollectionsPage(pageOf("{`Id`:`" + LIB() + "`,`Genres`:5,`Studios`:{}}", "1", "0"), 0, 100).ok)
    mp = JfParseCollectionMembersPage(pageOf("{`Id`:`" + LIB() + "`,`Overview`:`CANARYTEXT`,`Path`:`/CANARYTEXT/x.mkv`,`SortName`:`CANARYTEXT`,`OriginalTitle`:`CANARYTEXT`,`Type`:`Movie`},{`Id`:`11111111111111111111111111111111`,`Type`:`Episode`},{`Id`:`22222222222222222222222222222222`,`Type`:`Series`},{`Id`:`33333333333333333333333333333333`,`Type`:`Season`},{`Id`:`44444444444444444444444444444444`,`Type`:`BoxSet`},{`Id`:`55555555555555555555555555555555`,`Type`:`Photo`},{`Id`:`66666666666666666666666666666666`}", "7", "0"), 0, 100)
    check("members by kind", mp.ok and mp.value.members.count() = 7 and mp.value.members[0].kind = "movie" and mp.value.members[1].kind = "episode" and mp.value.members[2].kind = "series" and mp.value.members[3].kind = "season" and mp.value.members[4].kind = "collection" and mp.value.members[5].kind = "other" and mp.value.members[6].kind = "other")
    check("canary: no collection member keeps Overview, Path, SortName or OriginalTitle", instr(1, FormatJson(mp.value), "CANARYTEXT") = 0)
    fails("a member with a bad id", JfParseCollectionMembersPage(pageOf("{`Id`:`x`,`Type`:`Movie`}", "1", "0"), 0, 100), "NotJellyfin")
    fails("a member with a type that is not text", JfParseCollectionMembersPage(pageOf("{`Id`:`" + LIB() + "`,`Type`:5}", "1", "0"), 0, 100), "NotJellyfin")
    coll = JfCollectionFromMembers(cp.value.collections[0], mp.value.members)
    check("a collection is made of its members by kind", coll.movies.count() = 1 and coll.episodes.count() = 1 and coll.series.count() = 1 and coll.seasons.count() = 1 and JfSame(coll.movies[0], LIB()) and JfSame(coll.name, "Box") and JfSame(coll.id, "88888888888888888888888888888888"))
    check("a nested collection and another kind are not listed", coll.movies.count() + coll.episodes.count() + coll.series.count() + coll.seasons.count() = 4)

    ' ---- Playback info ----
    pi = "{`MediaSources`:[{`Id`:`src1`,`Name`:`SECRETNAME v1`,`Container`:`MKV`,`RunTimeTicks`:36000000000,`SupportsDirectPlay`:true,`SupportsDirectStream`:true,`SupportsTranscoding`:true,`Bitrate`:8000000,`DefaultAudioStreamIndex`:1,`DefaultSubtitleStreamIndex`:-1,`Path`:`/data/PATHLEAK.mkv`,`TranscodingUrl`:`/videos/x?api_key=TOKENSHAPED`,`TranscodeReasons`:`VideoCodecNotSupported, AudioCodecNotSupported,,`,`MediaStreams`:["
    pi = pi + "{`Index`:0,`Type`:`Video`,`Codec`:`H264`,`Profile`:`High`,`Level`:41,`BitDepth`:8,`Width`:1920,`Height`:1080},{`Index`:1,`Type`:`Audio`,`Codec`:`ac3`,`Channels`:6,`Language`:`eng`,`IsDefault`:true},{`Index`:2,`Type`:`Subtitle`,`Codec`:`subrip`,`DeliveryMethod`:`External`,`IsExternal`:true},{`Index`:3,`Type`:`Subtitle`,`Codec`:`PGSSUB`,`DeliveryMethod`:`Encode`},{`Index`:4,`Type`:`Data`},{`Type`:`Audio`,`Codec`:`aac`},{`Index`:6,`Type`:`Audio`,`Codec`:`aac`,`Channels`:2},{`Index`:7,`Type`:`Subtitle`,`Codec`:`srt`,`DeliveryMethod`:`Embed`,`IsForced`:true}]}],`PlaySessionId`:`play_1-a`}"
    r = JfParsePlaybackInfo(resp(pi))
    check("a playback info answer", r.ok and r.value.sources.count() = 1 and JfSame(r.value.playSessionId, "play_1-a") and r.value.errorCode = invalid)
    s = r.value.sources[0]
    check("a source", JfSame(s.id, "src1") and JfSame(s.container, "mkv") and s.runtimeMs = 3600000# and s.supportsDirectPlay and s.supportsDirectStream and s.supportsTranscoding and s.bitrate = 8000000)
    check("the default tracks", s.defaultAudioIndex = 1 and s.defaultSubtitleIndex = -1)
    check("transcode reasons from a comma-separated text", s.transcodeReasons.count() = 2 and JfSame(s.transcodeReasons[0], "VideoCodecNotSupported") and JfSame(s.transcodeReasons[1], "AudioCodecNotSupported"))
    check("a path and a URL are never read", instr(1, FormatJson(r.value), "PATHLEAK") = 0 and instr(1, FormatJson(r.value), "TOKENSHAPED") = 0 and instr(1, FormatJson(r.value), "api_key") = 0)
    st = s.streams
    check("tracks: video, audio and subtitles only, tracks with no index dropped", st.count() = 6)
    check("a video track", st[0].kind = "VIDEO" and st[0].index = 0 and JfSame(st[0].codec, "h264") and JfSame(st[0].profile, "high") and st[0].level = 41 and st[0].bitDepth = 8 and st[0].width = 1920 and st[0].height = 1080 and st[0].position = 0 and st[0].delivery = invalid)
    check("an audio track", st[1].kind = "AUDIO" and JfSame(st[1].codec, "ac3") and st[1].channels = 6 and JfSame(st[1].language, "eng") and st[1].isDefault and st[1].position = 0 and st[1].profile = invalid)
    check("an external subtitle has no position in the file", st[2].kind = "SUBTITLE" and st[2].delivery = "SEPARATE" and st[2].isExternal and st[2].position = invalid)
    check("a picture subtitle is burned in, and is the first embedded subtitle", st[3].delivery = "BURNED_IN" and JfSame(st[3].codec, "pgssub") and st[3].position = 0)
    check("a track with no index still holds its place in the count", st[4].index = 6 and st[4].position = 2)
    check("a forced embedded subtitle", st[5].delivery = "IN_STREAM" and st[5].isForced and st[5].position = 1)
    check("a data track is dropped", st.count() = 6)
    ' Title, DisplayTitle and IsHearingImpaired are read leniently (the captions flags match words in them): a wrong type or an overlong title is no title, never a failed parse.
    tj = "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Index`:1,`Type`:`Subtitle`,`Codec`:`srt`,`Title`:`English SDH`,`DisplayTitle`:`English - Commentary`,`IsHearingImpaired`:true},{`Index`:2,`Type`:`Subtitle`,`Codec`:`srt`,`Title`:5,`DisplayTitle`:null,`IsHearingImpaired`:`yes`},{`Index`:3,`Type`:`Subtitle`,`Codec`:`srt`,`Title`:`" + string(257, "a") + "`},{`Index`:4,`Type`:`Video`,`Codec`:`h264`,`Title`:`Not kept`,`IsHearingImpaired`:true},{`Index`:6,`Type`:`Audio`,`Codec`:`ac3`,`Title`:`Audio titles wait for the audio slice`,`IsHearingImpaired`:true},{`Index`:5,`Type`:`Subtitle`,`Codec`:`srt`,`Title`:`" + string(256, "b") + "`}]}]}"
    tr = JfParsePlaybackInfo(resp(tj))
    check("odd titles do not fail the answer", tr.ok and tr.value.sources[0].streams.count() = 6)
    ts = tr.value.sources[0].streams
    check("a title and a display title are kept for a subtitle track, with the server's hearing-impaired flag", JfSame(ts[0].title, "English SDH") and JfSame(ts[0].displayTitle, "English - Commentary") and ts[0].isHearingImpaired)
    check("a title that is not text, a null display title and a hearing-impaired that is not a boolean are no facts", ts[1].title = invalid and ts[1].displayTitle = invalid and not ts[1].isHearingImpaired)
    check("a title of 257 characters is no title and one of 256 is kept", ts[2].title = invalid and len(ts[5].title) = 256)
    check("a video track keeps no title and no hearing-impaired flag", ts[3].title = invalid and ts[3].displayTitle = invalid and not ts[3].isHearingImpaired)
    check("an audio track keeps none yet either (the audio slice reads them)", ts[4].title = invalid and not ts[4].isHearingImpaired)
    check("no sources is allowed", JfParsePlaybackInfo(resp("{`MediaSources`:[],`PlaySessionId`:`p`}")).value.sources.count() = 0 and JfParsePlaybackInfo(resp("{}")).value.sources.count() = 0)
    check("a blank play session is none", type(JfParsePlaybackInfo(resp("{`PlaySessionId`:`   `}")).value.playSessionId) = "Invalid" and type(JfParsePlaybackInfo(resp("{`PlaySessionId`:``}")).value.playSessionId) = "Invalid" and type(JfParsePlaybackInfo(resp("{`PlaySessionId`:null}")).value.playSessionId) = "Invalid")
    fails("a play session with a character an id may not hold", JfParsePlaybackInfo(resp("{`PlaySessionId`:`a/b`}")), "NotJellyfin")
    fails("a play session that is not text", JfParsePlaybackInfo(resp("{`PlaySessionId`:5}")), "NotJellyfin")
    fails("an answer with an error code is a server error", JfParsePlaybackInfo(resp("{`ErrorCode`:`NoCompatibleStream`,`MediaSources`:[]}")), "ServerError")
    fails("an error code is checked before a bad source id (the Kotlin order)", JfParsePlaybackInfo(resp("{`ErrorCode`:`X`,`MediaSources`:[{`Id`:`a/b`}]}")), "ServerError")
    fails("an error code is checked before a bad play session id", JfParsePlaybackInfo(resp("{`ErrorCode`:`X`,`PlaySessionId`:`a/b`,`MediaSources`:[]}")), "ServerError")
    fails("a bad source id with no error code is still NotJellyfin", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`a/b`}]}")), "NotJellyfin")
    fails("an error code that is not text", JfParsePlaybackInfo(resp("{`ErrorCode`:5}")), "NotJellyfin")
    bad = [
        "{`MediaSources`:5}", "{`MediaSources`:[5]}", "{`MediaSources`:[{}]}", "{`MediaSources`:[{`Id`:5}]}", "{`MediaSources`:[{`Id`:``}]}", "{`MediaSources`:[{`Id`:`..`}]}", "{`MediaSources`:[{`Id`:`a b`}]}",
        "{`MediaSources`:[{`Id`:`s`,`Name`:5}]}", "{`MediaSources`:[{`Id`:`s`,`Container`:[]}]}", "{`MediaSources`:[{`Id`:`s`,`RunTimeTicks`:`5`}]}", "{`MediaSources`:[{`Id`:`s`,`SupportsDirectPlay`:null}]}",
        "{`MediaSources`:[{`Id`:`s`,`SupportsDirectStream`:`true`}]}", "{`MediaSources`:[{`Id`:`s`,`SupportsTranscoding`:1}]}", "{`MediaSources`:[{`Id`:`s`,`Bitrate`:`1`}]}", "{`MediaSources`:[{`Id`:`s`,`Bitrate`:1.5}]}",
        "{`MediaSources`:[{`Id`:`s`,`DefaultAudioStreamIndex`:`1`}]}", "{`MediaSources`:[{`Id`:`s`,`DefaultSubtitleStreamIndex`:99999999999}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:{}}]}",
        "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[5]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:5}]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:null}]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`Index`:`1`}]}]}",
        "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Data`,`Codec`:5}]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`IsDefault`:null}]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`IsForced`:`no`}]}]}",
        "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`Channels`:2.5}]}]}", "{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`DeliveryMethod`:5}]}]}"
    ]
    for each b in bad
        fails("a hostile playback answer fails: " + left(b, 60), JfParsePlaybackInfo(resp(b)), "NotJellyfin")
    end for
    lenient = JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Video`,`Index`:0,`Level`:`41`,`BitDepth`:8.5,`Profile`:`High`}]}]}"))
    check("a level or a bit depth that is not a whole number is no fact, not a failure", lenient.ok and lenient.value.sources[0].streams[0].level = invalid and lenient.value.sources[0].streams[0].bitDepth = invalid)
    check("a bitrate past 32 bits is clamped", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`Bitrate`:99999999999}]}")).value.sources[0].bitrate = 2147483647)
    check("a negative bitrate is zero", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`Bitrate`:-5}]}")).value.sources[0].bitrate = 0)
    check("transcode reasons from a list", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`TranscodeReasons`:[`A`,5,`B`,null]}]}")).value.sources[0].transcodeReasons.count() = 2)
    check("transcode reasons of another shape are none", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`TranscodeReasons`:5}]}")).value.sources[0].transcodeReasons.count() = 0)
    check("a codec name over 64 characters is no codec", type(JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[{`Type`:`Audio`,`Index`:0,`Codec`:`" + String(65, "c") + "`}]}]}")).value.sources[0].streams[0].codec) = "Invalid")
    many = []
    for i = 1 to 33
        many.push("{`Id`:`s" + stri(i) + "`}")
    end for
    fails("more than 32 sources", JfParsePlaybackInfo(resp("{`MediaSources`:[" + many.join(",") + "]}")), "NotJellyfin")
    tracks = []
    for i = 0 to 256
        tracks.push("{`Type`:`Audio`,`Index`:" + stri(i) + "}")
    end for
    fails("more than 256 tracks", JfParsePlaybackInfo(resp("{`MediaSources`:[{`Id`:`s`,`MediaStreams`:[" + tracks.join(",") + "]}]}")), "NotJellyfin")
    fails("playback info with a 401", JfParsePlaybackInfo({ status: 401, headers: {}, body: "" }), "SessionExpired")
    fails("playback info with a 500", JfParsePlaybackInfo({ status: 500, headers: {}, body: "" }), "ServerError")
    fails("playback info over the cap", JfParsePlaybackInfo({ status: 200, headers: {}, body: "", tooLarge: true }), "ServerError")

    ' From the parsed answer to the URLs, end to end.
    address = JfServerAddress("https", "media.example.com", 443, "", false).value
    u = JfHlsUrl(address, LIB(), r.value.playSessionId, s, invalid, invalid, JfDeviceCapabilities(), false)
    check("the HLS URL from a parsed answer names the source's default audio track", u.ok and instr(1, u.value, "MediaSourceId=src1") > 0 and instr(1, u.value, "AudioStreamIndex=1") > 0 and instr(1, u.value, "PlaySessionId=play_1-a") > 0)
    check("that URL holds nothing from the server's own", instr(1, u.value, "PATHLEAK") = 0 and instr(1, u.value, "TOKENSHAPED") = 0 and instr(1, u.value, "api_key") = 0)
    sub1 = JfSubtitleUrl(address, LIB(), s.id, st[2])
    check("the subtitle URL from a parsed answer is a WebVTT URL", sub1.ok and JfSame(sub1.value, "https://media.example.com/Videos/" + LIB() + "/src1/Subtitles/2/0/Stream.vtt"))
    check("an embedded text subtitle has no separate URL", type(JfSubtitleUrl(address, LIB(), s.id, st[5]).value) = "Invalid")
    check("a burned-in picture subtitle has no separate URL", type(JfSubtitleUrl(address, LIB(), s.id, st[3]).value) = "Invalid")

    ' ---- Bounds on genres, tags and rating (security review) ----
    manyNames = []
    for i = 1 to 70
        manyNames.push("`g" + stri(i).trim() + "`")
    end for
    gp = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Genres`:[" + manyNames.join(",") + "],`Tags`:[" + manyNames.join(",") + "]}", "1", "0"), LIB(), 0, 200)
    check("at most 64 genres and tags are kept, the first ones", gp.ok and gp.value.items[0].genres.count() = 64 and gp.value.items[0].tags.count() = 64 and JfSame(gp.value.items[0].genres[0], "g1") and JfSame(gp.value.items[0].genres[63], "g64"))
    gp = JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`Genres`:[`" + String(257, "s") + "`,`" + String(256, "t") + "`,`ok`],`Tags`:[`" + String(257, "s") + "`]}", "1", "0"), LIB(), 0, 200)
    check("a genre over 256 characters is dropped, one of 256 is kept", gp.ok and gp.value.items[0].genres.count() = 2 and gp.value.items[0].tags.count() = 0)
    gs = JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`Genres`:[" + manyNames.join(",") + "],`Tags`:[`" + String(257, "s") + "`,`k`]}", "1", "0"), 0, 200)
    check("a series is bounded the same way", gs.ok and gs.value.series[0].genres.count() = 64 and gs.value.series[0].tags.count() = 1)
    check("a rating of 64 characters is kept", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`OfficialRating`:`" + String(64, "r") + "`}", "1", "0"), LIB(), 0, 200).ok)
    leftOut("an item with a rating over 64 characters is left out", JfParseItemsPage(pageOf("{`Id`:`" + LIB() + "`,`OfficialRating`:`" + String(65, "r") + "`}", "1", "0"), LIB(), 0, 200), "items")
    leftOut("a series with a rating over 64 characters is left out", JfParseSeriesPage(pageOf("{`Id`:`" + LIB() + "`,`OfficialRating`:`" + String(65, "r") + "`}", "1", "0"), 0, 200), "series")

    ' ---- A status that is not a number fails closed (security review) ----
    fails("a series answer with a text status", JfParseSeries({ status: "404", headers: {}, body: "{}" }, LIB()), "Unknown")
    fails("a series answer with no status", JfParseSeries({ headers: {}, body: "{}" }, LIB()), "Unknown")

    ' ---- item details for the info panel (ServerText.kt: markup, entities, controls, caps)
    did = "0123456789abcdef0123456789abcdef"
    full = JfParseItemDetails(resp("{`Id`:`" + did + "`,`Overview`:`A <b>bold</b> start.<br/>Second &amp; last &#33;`,`ProductionYear`:1999,`Genres`:[`Drama`,`Sci-Fi`],`RunTimeTicks`:54000000000}"), did)
    check("details: a full answer", full.ok and full.value.overview = "A bold start." + Chr(10) + "Second & last !" and full.value.year = 1999 and full.value.genres.count() = 2 and full.value.genres[1] = "Sci-Fi" and full.value.runtimeMinutes = 90)
    bare = JfParseItemDetails(resp("{`Id`:`" + did + "`}"), did)
    facts = JfParseItemDetails(resp("{`Id`:`" + did + "`,`CriticRating`:84.6,`CommunityRating`:11,`MediaStreams`:[{`Type`:`Video`,`Width`:1920,`Height`:800},{`Type`:`Audio`,`Channels`:2},{`Type`:`Audio`,`Channels`:6,`IsDefault`:true},7,{`Type`:`Subtitle`}]}"), did).value
    check("details: the picture's size, the default sound, captions and the scores in range", facts.videoWidth = 1920 and facts.videoHeight = 800 and facts.audioChannels = 6 and facts.hasSubtitles and facts.criticRating = 85 and facts.communityRating = invalid)
    check("details: a bare answer has nothing, and is still ok", bare.ok and bare.value.overview = invalid and bare.value.year = invalid and bare.value.genres.count() = 0 and bare.value.runtimeMinutes = invalid)
    owned = JfParseItemDetails(resp("{`Id`:`" + did + "`,`ImageTags`:{`Logo`:`ab12`},`ParentLogoItemId`:`ffffffffffffffffffffffffffffffff`,`ParentLogoImageTag`:`cd34`}"), did).value.logo
    parents = JfParseItemDetails(resp("{`Id`:`" + did + "`,`ParentLogoItemId`:`ffffffffffffffffffffffffffffffff`,`ParentLogoImageTag`:`cd34`}"), did).value.logo
    check("details: the item's own logo wins over its parent's", owned.owner = did and owned.tag = "ab12" and parents.owner = "ffffffffffffffffffffffffffffffff" and parents.tag = "cd34")
    check("details: a tag that could change the address is no logo", JfParseItemDetails(resp("{`Id`:`" + did + "`,`ImageTags`:{`Logo`:`a&api_key=1`}}"), did).value.logo = invalid)
    fails("details: another item's answer", JfParseItemDetails(resp("{`Id`:`ffffffffffffffffffffffffffffffff`,`Overview`:`x`}"), did), "NotJellyfin")
    fails("details: no id in the answer", JfParseItemDetails(resp("{`Overview`:`x`}"), did), "NotJellyfin")
    fails("details: an id that is not text", JfParseItemDetails(resp("{`Id`:5}"), did), "NotJellyfin")
    fails("details: a body that is not an object", JfParseItemDetails(resp("[1]"), did), "NotJellyfin")
    fails("details: a 404 is not found", JfParseItemDetails({ status: 404, headers: {}, body: "" }, did), "NotFound")
    fails("details: a 401 is an expired session", JfParseItemDetails({ status: 401, headers: {}, body: "" }, did), "SessionExpired")
    fails("details: a bad asked id", JfParseItemDetails(resp("{`Id`:`" + did + "`}"), "../x"), "Unknown")
    odd = JfParseItemDetails(resp("{`Id`:`" + did + "`,`Overview`:5,`ProductionYear`:`x`,`Genres`:`Drama`,`RunTimeTicks`:`x`}"), did)
    check("details: an odd field drops only itself", odd.ok and odd.value.overview = invalid and odd.value.year = invalid and odd.value.genres.count() = 0 and odd.value.runtimeMinutes = invalid)
    check("details: the year is a whole year (0, 10000 and a fraction are not)", JfParseItemDetails(resp("{`Id`:`" + did + "`,`ProductionYear`:0}"), did).value.year = invalid and JfParseItemDetails(resp("{`Id`:`" + did + "`,`ProductionYear`:10000}"), did).value.year = invalid and JfParseItemDetails(resp("{`Id`:`" + did + "`,`ProductionYear`:1999.5}"), did).value.year = invalid)
    check("details: the runtime is whole minutes, under a minute is none, 59 s is none", JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:600000000}"), did).value.runtimeMinutes = 1 and JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:590000000}"), did).value.runtimeMinutes = invalid and JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:-5}"), did).value.runtimeMinutes = invalid)

    ' the text rules
    check("text: line-break tags become new lines, other tags go", JfDetailsOverview("a<br>b<BR />c</p>d</div>e<li>f</li>g<span class=`x`>h</span>") = "a" + Chr(10) + "b" + Chr(10) + "c" + Chr(10) + "d" + Chr(10) + "e" + Chr(10) + "f" + Chr(10) + "gh")
    check("text: entities are decoded once, after the tags are gone (no smuggled tag, no double decode)", JfDetailsOverview("&lt;b&gt;x&lt;/b&gt;") = "<b>x</b>" and JfDetailsOverview("&amp;lt;") = "&lt;" and JfDetailsOverview("&#60;script&#62;") = "<script>")
    check("text: numeric and named entities, upper case names, an unknown one stays", JfDetailsOverview("&#x41;&#66;&AMP;&quot;&apos;&nbsp;|&nope;") = "AB&" + Chr(34) + "' |&nope;")
    check("text: a bad numeric entity (0, a surrogate, too big, astral) is nothing", JfDetailsOverview("a&#0;b&#55357;c&#1114112;d&#x10FFFF;e") = "abcde")
    check("text: a lone ampersand and a long non-entity stay", JfDetailsOverview("Tom & Jerry &long-entity-name; &") = "Tom & Jerry &long-entity-name; &")
    check("text: controls, bidi marks, a zero width space and the byte order mark go; ZWJ stays", JfDetailsOverview("a" + Chr(1) + Chr(127) + Chr(133) + Chr(8203) + Chr(8238) + Chr(8206) + Chr(65279) + "b" + Chr(8205) + "c") = "ab" + Chr(8205) + "c")
    check("text: a tab and a lone carriage return are a space, CRLF is one new line, the separators are new lines", JfDetailsOverview("a" + Chr(9) + "b" + Chr(13) + "c" + Chr(13) + Chr(10) + "d" + Chr(8232) + "e" + Chr(8233) + "f") = "a b c" + Chr(10) + "d" + Chr(10) + "e" + Chr(10) + "f")
    check("text: three or more new lines are two, the ends are trimmed", JfDetailsOverview("  " + Chr(10) + "a" + Chr(10) + Chr(10) + Chr(10) + Chr(10) + "b" + Chr(160) + Chr(10)) = "a" + Chr(10) + Chr(10) + "b")
    check("text: nothing readable left is no overview", JfDetailsOverview("") = invalid and JfDetailsOverview("<p></p>") = invalid and JfDetailsOverview(Chr(1) + Chr(8203)) = invalid and JfDetailsOverview(5) = invalid and JfDetailsOverview(invalid) = invalid)
    longText = String(2000, "x")
    check("text: the overview is capped at 1500 characters", Len(JfDetailsOverview(longText)) = 1500 and JfMaxOverviewChars() = 1500)
    check("text: the cap is not left on a trailing space", JfDetailsOverview(String(1499, "x") + "    y") = String(1499, "x"))
    check("text: a huge input is cut before any work (the first 8 x the cap)", Len(JfDetailsOverview(String(100000, "x"))) = 1500)
    check("text: a tag opened and never closed is kept as text up to its end", JfDetailsOverview("a <b b") = "a <b b")
    gen = JfDetailsGenres(["Drama", "<i>Sci</i>-Fi", "  ", Chr(1), 5, "Comedy" + Chr(10) + "Night", "A&amp;B", "Five", "Six", "Seven"])
    check("genres: cleaned, one line, blanks and non-text dropped, at most 5", gen.count() = 5 and gen[0] = "Drama" and gen[1] = "Sci-Fi" and gen[2] = "Comedy Night" and gen[3] = "A&B" and gen[4] = "Five")
    ' ---- hostile input (guardian round: an Id that is text but not an id must be NotJellyfin, never a crash)
    fails("details: an Id that is text but not an id", JfParseItemDetails(resp("{`Id`:`zzz`}"), did), "NotJellyfin")
    fails("details: an Id that is not an id (hyphens)", JfParseItemDetails(resp("{`Id`:`not-an-id`}"), did), "NotJellyfin")
    fails("details: an Id over 64 characters", JfParseItemDetails(resp("{`Id`:`" + String(70, "a") + "`}"), did), "NotJellyfin")
    fails("details: an empty Id", JfParseItemDetails(resp("{`Id`:``}"), did), "NotJellyfin")
    check("details: the same id in another spelling (dashes, capitals) is the item asked", JfParseItemDetails(resp("{`Id`:`01234567-89AB-CDEF-0123-456789ABCDEF`}"), did).ok)
    huge = JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:9223372036854775807}"), did)
    check("details: a tick count at the 64-bit limit is no runtime and no crash", huge.ok and huge.value.runtimeMinutes = invalid)
    check("details: a runtime over 100000 minutes is none, 100000 is kept", JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:60600000000000}"), did).value.runtimeMinutes = invalid and JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:60000000000000}"), did).value.runtimeMinutes = 100000)
    floatTicks = JfParseItemDetails(resp("{`Id`:`" + did + "`,`RunTimeTicks`:1.0e300}"), did)
    check("details: a float tick count past any runtime is none", floatTicks.ok and floatTicks.value.runtimeMinutes = invalid)
    blankGenres = []
    for i = 1 to 300
        blankGenres.push("  ")
    end for
    blankGenres.push("Late")
    check("genres: a fixed number of entries is looked at, so a flood of blanks hides a late genre", JfDetailsGenres(blankGenres).count() = 0)
    check("genres: blanks before the limit do not hide a genre", JfDetailsGenres(["", " ", "Drama"]).count() = 1)
    check("text: a flood of ampersands stays bounded and is text", Len(JfDetailsOverview(String(5000, "&"))) = 1500 and Left(JfDetailsOverview(String(5000, "&")), 3) = "&&&")
    check("text: a flood of entities is decoded within the cap", Len(JfDetailsOverview(String(3000, "&") + "&amp;&amp;")) <= 1500 and JfDetailsOverview("&amp;&amp;&amp;") = "&&&")
    check("text: nested tags: only the inner tag goes, the rest is literal text", JfDetailsOverview("<<b>script>") = "<script>" and JfDetailsOverview("a<<br>b") = "a<" + Chr(10) + "b")
    check("text: an unterminated tag at the end is literal text", JfDetailsOverview("hello <b") = "hello <b")
    check("text: NUL and a lone surrogate go", JfDetailsOverview("a" + Chr(0) + "b" + Chr(55357) + "c" + Chr(56832)) = "abc")
    check("text: a raw line break in a genre is a space, as a br is", JfDetailsGenres(["a" + Chr(10) + "b", "c" + Chr(13) + Chr(10) + "d"])[0] = "a b")
    check("text: the work is bounded before any step: the input is cut to 8 times the cap", Len(JfDetailsBound(String(100000, "x"), 1500)) = 12000 and Len(JfDetailsBound("abc", 1500)) = 3 and Len(JfDetailsBound(String(1000, "g"), 40)) = 320)
    check("text: a long run of spaces at the ends is trimmed (chunked)", JfDetailsOverview(String(5000, " ") + "a" + String(5000, " ")) = "a" and JfDetailsOverview(String(300, " ") + "a") = "a" and JfDetailsOverview("a" + String(300, Chr(10))) = "a")
    check("text: trimming keeps what is inside", JfDetailsOverview("  a  b  ") = "a  b")
    ' the decode is one pass: a long run of ampersands is as cheap as any text, and decodes the same
    amps = String(12000, "&")
    check("decode: a 12000 character run of ampersands decodes correctly (itself)", JfDetailsDecode(amps) = amps)
    check("decode: the last ampersand of a run starts a real entity", JfDetailsDecode(String(6000, "&") + "amp;") = String(6000, "&"))
    many = ""
    for i = 1 to 2000
        many = many + "&amp;"
    end for
    check("decode: two thousand entities decode to two thousand ampersands", JfDetailsDecode(many) = String(2000, "&"))
    check("decode: an overview of 12000 ampersands is cut to the cap and is text", Len(JfDetailsOverview(amps)) = 1500)
    check("decode: empty input, a leading, a trailing and a doubled ampersand (every empty piece kept)", JfDetailsDecode("") = "" and JfDetailsDecode("&amp;") = "&" and JfDetailsDecode("a&") = "a&" and JfDetailsDecode("&&amp;") = "&&" and JfDetailsDecode("&&&") = "&&&" and JfDetailsDecode("x&&y") = "x&&y")
    check("decode: an empty overview is no overview, not an error", JfDetailsOverview("") = invalid and JfParseItemDetails(resp("{`Id`:`" + did + "`,`Overview`:``}"), did).value.overview = invalid)
    check("decode: mixed text keeps its order and decodes once", JfDetailsDecode("a&lt;b&amp;lt;c&#65;&nope;d&") = "a<b&lt;cA&nope;d&" and JfDetailsDecode("&") = "&" and JfDetailsDecode("") = "" and JfDetailsDecode("&;&x;&amp") = "&;&x;&amp")
    check("text: the entity name search never leaves the next 10 characters", JfDetailsOverview("&" + String(5000, "x") + ";") = "&" + String(1499, "x"))

    check("genres: a genre is capped at 40 characters", Len(JfDetailsGenres([String(60, "g")])[0]) = 40 and JfMaxGenreChars() = 40 and JfMaxGenres() = 5)
    check("genres: br in a genre is a space", JfDetailsGenres(["a<br>b"])[0] = "a b")
    check("genres: not a list is none", JfDetailsGenres(invalid).count() = 0 and JfDetailsGenres("x").count() = 0)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
