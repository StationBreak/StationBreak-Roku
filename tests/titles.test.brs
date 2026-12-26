' Headless tests of source/core/Titles.bs: the cases of TitlesTest.kt and the rating cases of AdultSignalTest.kt. Synthetic ids
' and names only; studio names come from the tables.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function idOf(n as integer) as string
    text = StrI(n).trim()
    return String(32 - len(text), "0") + text
end function

function raw(n as integer, fields as object) as object
    out = { id: idOf(n), kind: "movie", libraryId: idOf(999), genres: [], tags: [], studios: [] }
    out.append(fields)
    return out
end function

function ep(n as integer, seriesNumber as integer, fields as object) as object
    out = raw(n, fields)
    out.kind = "episode"
    out.seriesId = idOf(seriesNumber)
    return out
end function

function show(n as integer, fields as object) as object
    out = { id: idOf(n), genres: [], tags: [], studios: [] }
    out.append(fields)
    return out
end function

' The titles of every item of the snapshot, keyed by title ID.
function titlesById(items as object, allSeries as object) as object
    snapshot = TestSnapshotOf(items, allSeries, [])
    wanted = {}
    for each entry in snapshot.items
        wanted[TitleIdOf(entry)] = true
    end for
    out = {}
    for each title in TitlesOf(KidHoldNew(), snapshot, wanted)
        out[title.id] = title
    end for
    return out
end function

function same(a as object, b as object) as boolean
    return FormatJson(a) = FormatJson(b)
end function

sub main()
    m.total = 0
    m.failed = 0
    animeStudio = CurationAnimeStudios()[0].folded
    adultNetwork = CurationAdultAnimationNetworks()[0].folded
    s = idOf(1)

    one = titlesById([ep(10, 1, { genres: ["Mystery", "Drama"], studios: ["Studio B"] }), ep(11, 1, { genres: ["Mystery"], tags: ["t2"] })], [show(1, { officialRating: "TV-14", genres: ["Drama"], tags: ["t1"], studios: ["Studio A"] })])
    title = one[s]
    check("a series is one title", one.count() = 1 and title.isSeries)
    check("series fields first, then the episodes', distinct", same(title.genres, ["Drama", "Mystery"]) and same(title.tags, ["t1", "t2"]) and same(title.studios, ["Studio A", "Studio B"]))
    check("the series rating", title.rating = "TV-14")

    all = titlesById([raw(1, { genres: ["Anime"] }), raw(2, { tags: ["Anime"] }), raw(3, { genres: ["Animation"], studios: [animeStudio] }), raw(4, { genres: ["Animation"] }), raw(5, { genres: ["Drama"], studios: [animeStudio] })], [])
    check("anime by genre", all[idOf(1)].format = "anime")
    check("anime by tag", all[idOf(2)].format = "anime")
    check("anime by an animated title's studio", all[idOf(3)].format = "anime")
    check("plain animation", all[idOf(4)].format = "animation")
    check("live action from an anime studio is live", all[idOf(5)].format = "live")

    adult = titlesById([raw(1, { genres: ["Animation"], officialRating: "TV-MA" }), raw(2, { genres: ["Animation"], studios: [adultNetwork] }), raw(3, { genres: ["Animation"], officialRating: "TV-PG" }), raw(4, { genres: ["Animation"] }), raw(5, { genres: ["Drama"], officialRating: "TV-MA" }), raw(6, { genres: ["Anime"], officialRating: "TV-MA" })], [])
    check("adult animation by rating", adult[idOf(1)].adultAnimation)
    check("adult animation by network", adult[idOf(2)].adultAnimation)
    for each n in [3, 4, 5, 6]
        check("not adult animation " + StrI(n).trim(), not adult[idOf(n)].adultAnimation)
    end for

    kids = titlesById([ep(10, 1, {}), raw(2, { officialRating: "TV-Y", genres: ["Kids"] }), raw(3, { officialRating: "R", genres: ["Drama"] }), ep(11, 4, {}), raw(5, { officialRating: "G", genres: ["Family", "Drama"] })], [show(1, { genres: ["Kids"] }), show(4, { officialRating: "G", genres: ["Animation", "Family"] })])
    check("made for kids: a kids series", kids[s].madeForKids)
    check("made for kids: a kids film", kids[idOf(2)].madeForKids)
    check("made for kids: an R drama is not", not kids[idOf(3)].madeForKids)
    check("made for kids: an animated family series", kids[idOf(4)].madeForKids)
    check("made for kids: a G family drama is not", not kids[idOf(5)].madeForKids)

    orphan = titlesById([ep(10, 1, { genres: ["Kids"] }), ep(11, 1, {})], [])
    check("an episode without its series is grouped by it", orphan.count() = 1 and orphan[s].madeForKids)
    check("and is not for kids when no episode passes", not titlesById([ep(10, 1, { genres: ["Drama"] }), ep(11, 1, {})], [])[s].madeForKids)

    snapshot = TestSnapshotOf([ep(10, 1, { genres: ["Anime"] }), ep(11, 1, { genres: ["Drama"] })], [show(1, {})], [])
    wanted = {}
    wanted[s] = true
    whole = TitlesOf(KidHoldNew(), snapshot, wanted)
    check("facts come from the whole snapshot", whole.count() = 1 and whole[0].format = "anime" and same(whole[0].genres, ["Anime", "Drama"]))
    check("a title not wanted is not built", TitlesOf(KidHoldNew(), snapshot, {}).count() = 0)

    episodes = [ep(10, 1, { officialRating: "TV-PG" }), ep(11, 1, { officialRating: "TV-MA" }), ep(12, 1, { officialRating: "TV-Y" }), ep(13, 1, {})]
    reversed = [episodes[3], episodes[2], episodes[1], episodes[0]]
    for each order in [episodes, reversed]
        check("an unrated series takes the highest episode rating", titlesById(order, [show(1, {})])[s].rating = "TV-MA")
    end for
    check("a rated series keeps its own", titlesById(episodes, [show(1, { officialRating: "TV-14" })])[s].rating = "TV-14")

    for each order in [["XX-1", "XX-2"], ["XX-2", "XX-1"]]
        tie = titlesById([ep(10, 1, { officialRating: order[0] }), ep(11, 1, { officialRating: order[1] })], [show(1, {})])
        check("ratings off the ladder tie on the smaller text", tie[s].rating = "XX-1")
    end for
    for each order in [["TV-PG", "PG"], ["PG", "TV-PG"]]
        tie = titlesById([ep(10, 1, { officialRating: order[0] }), ep(11, 1, { officialRating: order[1] })], [show(1, {})])
        check("equal ranks tie on the smaller text", tie[s].rating = "PG")
    end for
    check("a blank episode rating leans on the series", titlesById([ep(10, 1, { officialRating: "  " })], [show(1, { officialRating: "TV-MA" })])[s].adultRated)
    check("a blank series rating is no rating", not titlesById([ep(10, 1, {})], [show(1, { officialRating: " " })])[s].adultRated)
    check("an over-long rating is no signal", not TitleIsAdultRating("DE-" + String(200, "1")))

    for each order in [["xx-a", "XX-a"], ["XX-a", "xx-a"]]
        tie = titlesById([ep(10, 1, { officialRating: order[0] }), ep(11, 1, { officialRating: order[1] })], [show(1, {})])
        check("ratings differing in case tie by code", Asc(Left(tie[s].rating, 1)) = 88)
    end for
    edge = titlesById([raw(1, { genres: ["Animation"], officialRating: "TV-14" }), raw(2, { genres: ["Animation"], officialRating: "PG-13" })], [])
    check("TV-14 animation is adult, PG-13 is not", edge[idOf(1)].adultAnimation and not edge[idOf(2)].adultAnimation)
    check("a TV-PG series over adult episodes: no signal", not titlesById([ep(10, 1, { officialRating: "TV-MA" })], [show(1, { officialRating: "TV-PG" })])[s].adultRated)

    named = titlesById([ep(10, 1, { name: "Episode Name" }), raw(2, { name: "A Film" })], [show(1, { name: "A Show" })])
    check("a series is named by its own name, a film by its", same(TitleNames(named[s]), ["a show"]) and same(TitleNames(named[idOf(2)]), ["a film"]))

    ' AdultSignalTest.kt: the rating is read at its youngest plausible age.
    for each rating in ["C", "A", "11", "SE-11", "DK-11", "PG12", "JP-PG12", "AU-PG", "PG-13/11", "NR", "G", "TV-Y7", "PG", "Approved", ""]
        check("no adult signal: " + rating, not TitleIsAdultRating(rating))
    end for
    for each rating in ["PG-13", "PG13", "TV-14", "TV-14-V", "R", "TV-MA", "NC-17", "DE-16", "DE-18"]
        check("adult signal: " + rating, TitleIsAdultRating(rating))
    end for
    check("no rating is no signal", not TitleIsAdultRating(invalid))

    mixed = titlesById([ep(10, 1, { officialRating: "TV-Y" }), ep(11, 1, { officialRating: "TV-14" })], [show(1, { officialRating: "TV-14" })])
    check("a kids' episode under a TV-14 series: no signal", not mixed[s].adultRated)
    check("unrated series, one adult episode: no signal", not titlesById([ep(10, 1, { officialRating: "TV-Y" }), ep(11, 1, { officialRating: "TV-14" })], [show(1, {})])[s].adultRated)
    check("unrated series, all adult episodes: a signal", titlesById([ep(10, 1, { officialRating: "TV-14" }), ep(11, 1, { officialRating: "TV-MA" })], [show(1, {})])[s].adultRated)
    check("an unrated episode leans on an adult series", titlesById([ep(10, 1, {})], [show(1, { officialRating: "TV-MA" })])[s].adultRated)
    check("an unrated film has no signal", not titlesById([raw(2, {})], [])[idOf(2)].adultRated)
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
