' Headless tests of source/core/Curation.bs: the cases of CurationTest.kt, CurationAnchorShareTest.kt and LateOnTest.kt. Synthetic
' ids and names only. The reference's random worlds are replaced by ones from a small generator of this file.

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

function hourMs() as double
    return 3600000#
end function

' A library: raw items and series with increasing IDs, so canonical order is the order of creation.
function library() as object
    return { next: 1000, items: [], series: [], collections: [], byTitle: {} }
end function

function titleFields(options as object) as object
    out = { genres: [], tags: [], studios: [] }
    for each key in ["genres", "tags", "studios"]
        if options.doesExist(key)
            out[key] = options[key]
        end if
    end for
    if options.doesExist("rating")
        out.officialRating = options.rating
    end if
    return out
end function

function addShow(lib as object, episodes as integer, options as object) as string
    id = idOf(lib.next)
    lib.next = lib.next + 1
    series = titleFields(options)
    series.id = id
    lib.series.push(series)
    lib.byTitle[id] = []
    ms# = hourMs()
    if options.doesExist("ms")
        ms# = options.ms
    end if
    for i = 1 to episodes
        item = titleFields(options)
        item.id = idOf(lib.next)
        lib.next = lib.next + 1
        item.kind = "episode"
        item.seriesId = id
        item.libraryId = idOf(999)
        item.runtimeMs = ms#
        lib.items.push(item)
        lib.byTitle[id].push(item.id)
    end for
    return id
end function

function addFilm(lib as object, options as object) as string
    item = titleFields(options)
    item.id = idOf(lib.next)
    lib.next = lib.next + 1
    item.kind = "movie"
    item.libraryId = idOf(999)
    item.runtimeMs = 2# * hourMs()
    if options.doesExist("ms")
        item.runtimeMs = options.ms
    end if
    lib.items.push(item)
    lib.byTitle[item.id] = [item.id]
    return item.id
end function

function snapshotOf(lib as object) as object
    return TestSnapshotOf(lib.items, lib.series, lib.collections)
end function

' The item IDs of the titles, in the order given.
function itemsOf(lib as object, titles as object) as object
    out = []
    for each title in titles
        out.append(lib.byTitle[title])
    end for
    return out
end function

function src(kind as string, id as string) as object
    return { kind: kind, id: id }
end function

' A channel over the item IDs `ids`. Options: kid, anchors (rule sources), themeStudios, studioAnchors, format, animeOnly,
' guestOnly, niche, key.
function channel(snapshot as object, id as string, number as integer, genres as object, ids as object, options = {} as object) as object
    byId = {}
    for each entry in snapshot.items
        byId[entry.id] = entry
    end for
    pool = []
    for each itemId in ids
        pool.push(byId[itemId])
    end for
    theme = { anchors: [], themeStudios: [], format: invalid, animeOnly: false }
    for each name in ["format", "animeOnly", "keepOutTitles", "adultSignalOnGenreEntry", "themeStudios"]
        if options.doesExist(name)
            theme[name] = options[name]
        end if
    end for
    if options.doesExist("studioAnchors")
        for each matcher in options.studioAnchors
            theme.anchors.push({ kind: "studio", match: matcher })
        end for
    end if
    sources = []
    for each genre in genres
        sources.push({ kind: "genre", name: genre })
    end for
    recipe = { key: id, sources: sources, theme: theme, themeGenres: genres, themeTags: [], guestOnly: options.lookup("guestOnly") = true, qualifyingBar: "standard" }
    if options.lookup("niche") = true
        recipe.qualifyingBar = "niche"
    end if
    anchors = []
    if options.doesExist("anchors")
        anchors = options.anchors
    end if
    rules = []
    rules.append(sources)
    rules.append(anchors)
    settings = { runtimeFilter: invalid, minRuntimeMs: 60000#, epochMs: 86400000# }
    return { id: id, number: number, recipe: recipe, kid: options.lookup("kid") = true, sources: rules, settings: settings, pool: pool }
end function

function titlesIn(items as object) as object
    out = {}
    for each entry in items
        out[TitleIdOf(entry)] = true
    end for
    return out
end function

' Whether the titles of `items` are exactly `wanted`.
function sameTitles(items as object, wanted as object) as boolean
    have = titlesIn(items)
    if have.count() <> wanted.count()
        return false
    end if
    for each id in wanted
        if not have.doesExist(id)
            return false
        end if
    end for
    return true
end function

function has(items as object, title as string) as boolean
    return titlesIn(items).doesExist(title)
end function

sub homesTests()
    lib = library()
    s = addShow(lib, 4, { genres: ["Drama", "Mystery"] })
    snap = snapshotOf(lib)
    a = channel(snap, "ch-a", 100, ["Drama"], itemsOf(lib, [s]))
    b = channel(snap, "ch-b", 200, ["Drama", "Mystery"], itemsOf(lib, [s]))
    check("one home", CurationHomes(snap, [a, b]).homeOf[s] = "ch-b")
    pools = CurationCurate(snap, [a, b]).pools
    check("one home: the pool", sameTitles(pools["ch-b"].items, [s]) and pools["ch-b"].weights[s] = 2)
    check("one home: no guest on a channel with no homes", pools["ch-a"].items.count() = 0)

    a = channel(snap, "ch-a", 100, ["Comedy"], itemsOf(lib, [s]), { anchors: [src("series", s)] })
    b = channel(snap, "ch-b", 200, ["Drama", "Mystery"], itemsOf(lib, [s]))
    check("an anchor wins the home", CurationHomes(snap, [a, b]).homeOf[s] = "ch-a")
    check("an anchor weighs 3", CurationCurate(snap, [a, b]).pools["ch-a"].weights[s] = 3)

    lib = library()
    inBox = addFilm(lib, { genres: ["Drama"] })
    byItem = addFilm(lib, { genres: ["Drama"] })
    byStudio = addFilm(lib, { genres: ["Drama"], studios: ["Studio Q"] })
    boxId = idOf(1)
    lib.collections.push({ id: boxId, movies: [inBox], episodes: [], series: [], seasons: [] })
    snap = snapshotOf(lib)
    all = itemsOf(lib, [inBox, byItem, byStudio])
    a = channel(snap, "ch-a", 300, ["Comedy"], all, { anchors: [src("collection", boxId), src("item", byItem)], studioAnchors: [MatcherExact("Studio Q").value] })
    b = channel(snap, "ch-b", 200, ["Drama"], all)
    homes = CurationHomes(snap, [a, b])
    check("collection, item and studio anchors win", homes.homeOf[inBox] = "ch-a" and homes.homeOf[byItem] = "ch-a" and homes.homeOf[byStudio] = "ch-a")
    check("and count as anchors", homes.stats["ch-a"].anchors = 3)

    lib = library()
    f = addFilm(lib, { genres: ["Drama"], studios: ["Studio A"] })
    snap = snapshotOf(lib)
    a = channel(snap, "ch-a", 300, ["Comedy"], itemsOf(lib, [f]), { themeStudios: [MatcherContains("Studio A").value] })
    b = channel(snap, "ch-b", 200, ["Drama"], itemsOf(lib, [f]))
    check("a theme studio beats a genre", CurationHomes(snap, [a, b]).homeOf[f] = "ch-a")

    lib = library()
    f = addFilm(lib, { genres: ["Drama"] })
    s = addShow(lib, 2, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    both = itemsOf(lib, [f, s])
    films = channel(snap, "ch-f", 300, ["Drama"], both, { format: "films" })
    shows = channel(snap, "ch-s", 301, ["Drama"], both, { format: "shortSeries" })
    plain = channel(snap, "ch-p", 200, ["Drama"], both)
    homes = CurationHomes(snap, [films, shows, plain])
    check("a format promise breaks a tie", homes.homeOf[f] = "ch-f" and homes.homeOf[s] = "ch-s")

    lib = library()
    s = addShow(lib, 4, { genres: ["Drama"] })
    other = addFilm(lib, { genres: ["Comedy"] })
    snap = snapshotOf(lib)
    decade = channel(snap, "ch-d", 100, ["Drama"], itemsOf(lib, [s]), { anchors: [src("series", s)], guestOnly: true })
    b = channel(snap, "ch-b", 200, ["Comedy"], itemsOf(lib, [s]))
    check("a guest-only channel homes nothing when another fits", CurationHomes(snap, [decade, b]).homeOf[s] = "ch-b")
    decade = channel(snap, "ch-d", 100, ["Drama"], itemsOf(lib, [s]), { guestOnly: true })
    b = channel(snap, "ch-b", 200, ["Comedy"], itemsOf(lib, [other]))
    check("and homes when it is the only fit", CurationHomes(snap, [decade, b]).homeOf[s] = "ch-d")
    high = channel(snap, "ch-a", 300, ["Drama"], itemsOf(lib, [s]))
    low = channel(snap, "ch-z", 200, ["Drama"], itemsOf(lib, [s]))
    check("ties go to the lower number", CurationHomes(snap, [high, low]).homeOf[s] = "ch-z")
end sub

sub kidAndAnimeTests()
    lib = library()
    shows = []
    for i = 1 to 4
        shows.push(addShow(lib, 3, { genres: ["Kids"], rating: "TV-Y" }))
    end for
    snap = snapshotOf(lib)
    all = itemsOf(lib, shows)
    k1 = channel(snap, "kid-a", 10, ["Kids"], all, { kid: true })
    k2 = channel(snap, "kid-b", 20, ["Kids"], all, { kid: true })
    pools = CurationCurate(snap, [k1, k2]).pools
    check("kid channels share their pool", pools["kid-a"].items.count() = 12 and pools["kid-b"].items.count() = 12)
    homes = CurationHomes(snap, [k1, k2])
    stats = homes.stats["kid-b"]
    check("a kid channel counts the shared pool", stats.titles = 4 and stats.totalMs = 12# * hourMs() and stats.cappedMs = 12# * hourMs() and stats.anchors = 0 and stats.qualifies)
    allHomed = true
    for each s in shows
        allHomed = allHomed and homes.homeOf[s] = "kid-a" and pools["kid-b"].weights[s] = invalid
    end for
    check("and homes on the lower number", allHomed)

    lib = library()
    kidShow = addShow(lib, 1, { genres: ["Kids"], rating: "TV-Y" })
    control = addShow(lib, 1, { genres: ["Drama"] })
    kidHomes = []
    adultHomes = []
    for i = 1 to 3
        kidHomes.push(addShow(lib, 4, { genres: ["Kids"], rating: "TV-Y" }))
    end for
    for i = 1 to 3
        adultHomes.push(addShow(lib, 4, { genres: ["Drama"] }))
    end for
    snap = snapshotOf(lib)
    home = channel(snap, "ch-h", 100, ["Drama"], itemsOf(lib, [kidShow, control]), { anchors: [src("series", kidShow), src("series", control)] })
    mix = [kidShow]
    mix.append(kidHomes)
    kidMix = channel(snap, "ch-k", 200, ["Kids"], itemsOf(lib, mix))
    mix = [control]
    mix.append(adultHomes)
    adultMix = channel(snap, "ch-g", 201, ["Drama"], itemsOf(lib, mix))
    pools = CurationCurate(snap, [home, kidMix, adultMix]).pools
    check("a kid title never guests on a grown-up channel", not has(pools["ch-k"].items, kidShow))
    check("a grown-up title does", has(pools["ch-g"].items, control))
    kidChannel = channel(snap, "kid-a", 10, ["Kids"], itemsOf(lib, [kidShow]), { kid: true })
    pools = CurationCurate(snap, [kidChannel, kidMix]).pools
    check("homed on a kid channel, it guests nowhere", not has(pools["ch-k"].items, kidShow))

    lib = library()
    anime = addShow(lib, 3, { genres: ["Anime", "Drama"] })
    live = addShow(lib, 3, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    both = itemsOf(lib, [anime, live])
    grownUp = channel(snap, "ch-g", 200, ["Drama"], both)
    animeOnly = channel(snap, "ch-x", 300, ["Anime"], both, { animeOnly: true })
    homes = CurationHomes(snap, [grownUp, animeOnly])
    check("anime homes on the anime channel", homes.homeOf[anime] = "ch-x" and homes.homeOf[live] = "ch-g")
    pools = CurationCurate(snap, [grownUp, animeOnly]).pools
    check("anime and the rest keep apart", sameTitles(pools["ch-g"].items, [live]) and sameTitles(pools["ch-x"].items, [anime]))
    check("alone, the grown-up channel still drops anime", not CurationHomes(snap, [grownUp]).homeOf.doesExist(anime))
    kidChannel = channel(snap, "kid-a", 10, ["Drama"], itemsOf(lib, [anime]), { kid: true })
    check("anime stays on a kid channel", sameTitles(CurationCurate(snap, [kidChannel]).pools["kid-a"].items, [anime]))

    ' After Hours takes anything; a keep-out name leaves a title off the channel that names it.
    after = channel(snap, "after-hours", 504, ["Drama"], both)
    check("After Hours takes anime", sameTitles(CurationCurate(snap, [after]).pools["after-hours"].items, [anime, live]))
    lib = library()
    named = addFilm(lib, { genres: ["Drama"] })
    lib.items[0].name = "Kept Out"
    other = addFilm(lib, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    c = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, [named, other]), { keepOutTitles: [MatcherExact("Kept Out").value] })
    check("a keep-out title is off the channel", sameTitles(CurationCurate(snap, [c]).pools["ch-a"].items, [other]))

    ' The adult signal: a genre alone does not let a title in; a rating, a tag source or an anchor does.
    lib = library()
    mild = addFilm(lib, { genres: ["Drama"], rating: "PG" })
    rated = addFilm(lib, { genres: ["Drama"], rating: "R" })
    held = addFilm(lib, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    all = itemsOf(lib, [mild, rated, held])
    c = channel(snap, "ch-a", 200, ["Drama"], all, { adultSignalOnGenreEntry: true })
    check("an adult signal is asked for", sameTitles(CurationCurate(snap, [c]).pools["ch-a"].items, [rated]))
    c = channel(snap, "ch-a", 200, ["Drama"], all, { adultSignalOnGenreEntry: true, anchors: [src("item", held)] })
    check("and an anchor is one", sameTitles(CurationCurate(snap, [c]).pools["ch-a"].items, [rated, held]))

    lib = library()
    tagged = addFilm(lib, { genres: ["Drama"], tags: ["Noir"] })
    themed = addFilm(lib, { genres: ["Drama"], studios: ["Studio T"] })
    anchored = addFilm(lib, { genres: ["Drama"], studios: ["Studio N"] })
    plainFilm = addFilm(lib, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    all = itemsOf(lib, [tagged, themed, anchored, plainFilm])
    c = channel(snap, "ch-a", 200, ["Drama"], all, { adultSignalOnGenreEntry: true, themeStudios: [MatcherExact("Studio T").value], studioAnchors: [MatcherExact("Studio N").value] })
    c.recipe.sources.push({ kind: "tag", name: "noir" })
    check("a tag source, a theme studio and a studio anchor are adult signals", sameTitles(CurationCurate(snap, [c]).pools["ch-a"].items, [tagged, themed, anchored]))

    one = channel(snap, "ch-b", 201, ["Drama"], all)
    curated = CurationCurate(snap, [one])
    homes = CurationHomes(snap, [one])
    check("one run gives the pools and the homes", FormatJson(curated.homes.homeOf) = FormatJson(homes.homeOf) and curated.pools["ch-b"].items.count() = 4)
    check("candidates count the titles that fit", homes.candidates["ch-b"] = 4)
end sub

sub guestTests()
    lib = library()
    t = addShow(lib, 1, { genres: ["Drama"] })
    owns = []
    for i = 0 to 2
        owns.push(addShow(lib, 10, { genres: ["Drama"] }))
    end for
    snap = snapshotOf(lib)
    channels = [channel(snap, "ch-h", 100, ["Drama"], itemsOf(lib, [t]), { anchors: [src("series", t)] })]
    for i = 0 to 2
        channels.push(channel(snap, "ch-g" + StrI(i).trim(), 203 - i, ["Drama"], itemsOf(lib, [t, owns[i]])))
    end for
    pools = CurationCurate(snap, channels).pools
    check("at most two guest spots, the lower numbers", not has(pools["ch-g0"].items, t) and has(pools["ch-g1"].items, t) and has(pools["ch-g2"].items, t))
    check("a guest weighs 1", pools["ch-g2"].weights[t] = invalid)

    lib = library()
    t = addShow(lib, 1, { genres: ["Animation"], rating: "TV-MA" })
    liveOnly = addShow(lib, 10, { genres: ["Drama"] })
    live = addShow(lib, 3, { genres: ["Drama"] })
    toon = addShow(lib, 1, { genres: ["Animation"], rating: "TV-MA" })
    snap = snapshotOf(lib)
    home = channel(snap, "ch-h", 100, ["Drama"], itemsOf(lib, [t]), { anchors: [src("series", t)] })
    g1 = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, [t, liveOnly]))
    g2 = channel(snap, "ch-b", 201, ["Drama"], itemsOf(lib, [t, live, toon]))
    pools = CurationCurate(snap, [home, g1, g2]).pools
    check("a guest needs its tone in the mix", not has(pools["ch-a"].items, t) and has(pools["ch-b"].items, t))

    lib = library()
    own = addShow(lib, 7, { genres: ["Drama", "Mystery"] })
    strong1 = addShow(lib, 3, { genres: ["Drama", "Mystery"], ms: 1800000# })
    strong2 = addShow(lib, 3, { genres: ["Drama", "Mystery"], ms: 1800000# })
    weak = addShow(lib, 3, { genres: ["Drama"], ms: 1800000# })
    snap = snapshotOf(lib)
    channels = []
    i = 0
    for each s in [strong1, strong2, weak]
        channels.push(channel(snap, "ch-h" + StrI(i).trim(), 100 + i, ["Comedy"], itemsOf(lib, [s]), { anchors: [src("series", s)] }))
        i = i + 1
    end for
    channels.push(channel(snap, "ch-g", 200, ["Drama", "Mystery"], itemsOf(lib, [own, strong1, strong2, weak])))
    pool = CurationCurate(snap, channels).pools["ch-g"]
    check("guests stay under thirty percent, the weakest dropped", sameTitles(pool.items, [own, strong1, strong2]))
end sub

function statsFor(hours as object, options = {} as object) as object
    lib = library()
    titles = []
    for each h in hours
        titles.push(addShow(lib, h, { genres: ["Kids"], rating: "TV-Y" }))
    end for
    snap = snapshotOf(lib)
    id = "ch-a"
    number = 200
    if options.lookup("kid") = true
        id = "kid-a"
        number = 10
    end if
    c = channel(snap, id, number, ["Kids"], itemsOf(lib, titles), options)
    return CurationHomes(snap, [c]).stats[id]
end function

sub shareTests()
    check("the share cap is a quarter with an hour floor", CurationShareCapMs(0#) = hourMs() and CurationShareCapMs(14400000#) = hourMs() and CurationShareCapMs(100000000#) = 25000000#)

    lib = library()
    s1 = addShow(lib, 12, { genres: ["Drama"] })
    s2 = addShow(lib, 12, { genres: ["Drama"] })
    s3 = addShow(lib, 2, { genres: ["Drama"] })
    film = addFilm(lib, { genres: ["Drama"], ms: 10# * hourMs() })
    snap = snapshotOf(lib)
    c = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, [s1, s2, s3, film]))
    pool = CurationCurate(snap, [c]).pools["ch-a"]
    cap# = 9# * hourMs()
    check("every over-cap series keeps the cap, a film never", pool.keeps.count() = 2 and pool.keeps[s1] = cap# and pool.keeps[s2] = cap#)

    lib = library()
    big = addShow(lib, 12, { genres: ["Drama"] })
    titles = [big]
    for i = 1 to 5
        titles.push(addShow(lib, 2, { genres: ["Drama"] }))
    end for
    snap = snapshotOf(lib)
    c = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, titles))
    stats = CurationHomes(snap, [c]).stats["ch-a"]
    pool = CurationCurate(snap, [c]).pools["ch-a"]
    cap# = CurationShareCapMs(stats.totalMs)
    check("stats and keeps use one cap", stats.totalMs = 22# * hourMs() and pool.keeps[big] = cap# and stats.cappedMs = cap# + 10# * hourMs())

    lib = library()
    big = addShow(lib, 12, { genres: ["Drama"] })
    titles = [big]
    for i = 1 to 5
        titles.push(addShow(lib, 2, { genres: ["Drama"] }))
    end for
    guest = addShow(lib, 6, { genres: ["Drama"] })
    titles.push(guest)
    snap = snapshotOf(lib)
    away = channel(snap, "ch-e", 100, ["Comedy"], itemsOf(lib, [guest]), { anchors: [src("series", guest)] })
    c = channel(snap, "ch-c", 202, ["Drama"], itemsOf(lib, titles))
    pool = CurationCurate(snap, [away, c]).pools["ch-c"]
    check("keeps take the cap of every member", has(pool.items, guest) and pool.keeps[big] = CurationShareCapMs(28# * hourMs()))

    lib = library()
    short = addShow(lib, 3, { genres: ["Drama"], ms: 1800000# })
    tiny = addFilm(lib, { genres: ["Drama"], ms: 1800000# })
    snap = snapshotOf(lib)
    c = channel(snap, "ch-b", 201, ["Drama"], itemsOf(lib, [short, tiny]))
    check("the hour floor holds in keeps and stats", CurationCurate(snap, [c]).pools["ch-b"].keeps[short] = hourMs() and CurationHomes(snap, [c]).stats["ch-b"].cappedMs = 1.5# * hourMs())

    lib = library()
    s = addShow(lib, 3, { genres: ["Drama"] })
    tooShort = addFilm(lib, { genres: ["Drama"], ms: 30000# })
    tooLong = addFilm(lib, { genres: ["Drama"], ms: 25# * hourMs() })
    snap = snapshotOf(lib)
    c = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, [s, tooShort, tooLong]))
    pool = CurationCurate(snap, [c]).pools["ch-a"]
    check("what cannot air is not curated", sameTitles(pool.items, [s]) and pool.claimed.count() = 3)
    homes = CurationHomes(snap, [c])
    check("nor homed", not homes.homeOf.doesExist(tooShort) and not homes.homeOf.doesExist(tooLong) and homes.stats["ch-a"].titles = 1)

    lib = library()
    anchorShow = addShow(lib, 4, { genres: ["Drama"] })
    homeShow = addShow(lib, 4, { genres: ["Drama"] })
    guest = addShow(lib, 1, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    elsewhere = channel(snap, "ch-e", 100, ["Comedy"], itemsOf(lib, [guest]), { anchors: [src("series", guest)] })
    c = channel(snap, "ch-a", 200, ["Drama"], itemsOf(lib, [anchorShow, homeShow, guest]), { anchors: [src("series", anchorShow)] })
    pool = CurationCurate(snap, [elsewhere, c]).pools["ch-a"]
    check("weights are 3, 2 and 1", sameTitles(pool.items, [anchorShow, homeShow, guest]) and pool.weights[anchorShow] = 3 and pool.weights[homeShow] = 2 and pool.weights[guest] = invalid)

    check("twelve usable hours and six titles qualify", statsFor([2, 2, 2, 2, 2, 2]).qualifies)
    check("five titles do not", not statsFor([3, 3, 3, 3, 3]).qualifies)
    capped = statsFor([20, 1, 1, 1, 1, 1])
    check("the cap counts", capped.cappedMs = CurationShareCapMs(25# * hourMs()) + 5# * hourMs() and not capped.qualifies)
    check("a kid channel needs four titles", statsFor([3, 3, 3, 3], { kid: true }).qualifies and not statsFor([4, 4, 4], { kid: true }).qualifies)
    check("and twelve hours", not statsFor([2, 2, 2, 2], { kid: true }).qualifies)
    check("niche: four titles of two hours", statsFor([2, 2, 2, 2], { niche: true }).qualifies and statsFor([2, 2, 2, 2, 2, 2], { niche: true }).qualifies)
    check("niche: not three titles, not four hours", not statsFor([4, 4, 4], { niche: true }).qualifies and not statsFor([1, 1, 1, 1], { niche: true }).qualifies)
    check("niche: the cap counts", statsFor([2, 2, 2, 1], { niche: true }).qualifies and not statsFor([2, 2, 1, 1], { niche: true }).qualifies)
    check("the same shelf is not a standard channel", not statsFor([2, 2, 2, 2]).qualifies)
end sub

' #1153: one episode in a small collection must not make a channel the whole series' home.
sub anchorShareTests()
    for each count in [1, 2, 5]
        lib = library()
        series = addShow(lib, 20, { genres: ["Comedy"] })
        episodes = itemsOf(lib, [series])
        own = addFilm(lib, { genres: ["Romance"], ms: 6# * hourMs() })
        boxId = idOf(1)
        inBox = []
        for i = 0 to count - 1
            inBox.push(episodes[i])
        end for
        lib.collections.push({ id: boxId, movies: [], episodes: inBox, series: [], seasons: [] })
        snap = snapshotOf(lib)
        pool = []
        pool.append(inBox)
        pool.push(own)
        big = channel(snap, "ch-big", 102, ["Comedy"], episodes)
        small = channel(snap, "ch-small", 162, ["Romance"], pool, { anchors: [src("collection", boxId)] })
        homes = CurationHomes(snap, [small, big])
        at = " with " + StrI(count).trim() + " anchored episodes"
        if count < 5
            check("an anchor under a quarter is only a guest" + at, homes.homeOf[series] = "ch-big" and homes.homeOf[own] = "ch-small")
            pools = CurationCurate(snap, [small, big]).pools
            guests = 0
            for each entry in pools["ch-small"].items
                if entry.seriesId = series
                    guests = guests + 1
                end if
            end for
            check("and still airs there" + at, guests = count and pools["ch-big"].items.count() = 20)
        else
            check("an anchor with a quarter wins the home" + at, homes.homeOf[series] = "ch-small")
        end if
    end for

    lib = library()
    s = addShow(lib, 5, { genres: ["Comedy"] })
    eps = itemsOf(lib, [s])
    for i = 0 to 4
        lib.collections.push({ id: idOf(2 + i), movies: [], episodes: [eps[i]], series: [], seasons: [] })
    end for
    snap = snapshotOf(lib)
    channels = []
    for i = 0 to 4
        channels.push(channel(snap, "ch-" + StrI(i).trim(), 100 + i, ["Comedy"], [eps[i]], { anchors: [src("collection", idOf(2 + i))] }))
    end for
    check("with no channel able, the anchors still home", CurationHomes(snap, channels).homeOf[s] = "ch-0")
end sub

function addEpisode(lib as object, seriesId as string, options as object) as string
    item = titleFields(options)
    item.id = idOf(lib.next)
    lib.next = lib.next + 1
    item.kind = "episode"
    item.seriesId = seriesId
    item.libraryId = idOf(999)
    item.runtimeMs = hourMs()
    lib.items.push(item)
    lib.byTitle[seriesId].push(item.id)
    return item.id
end function

sub moreReferenceTests()
    lib = library()
    own = addShow(lib, 7, { genres: ["Drama"] })
    g1 = addShow(lib, 2, { genres: ["Drama"] })
    g2 = addShow(lib, 2, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    channels = [channel(snap, "ch-h0", 100, ["Comedy"], itemsOf(lib, [g1]), { anchors: [src("series", g1)] }), channel(snap, "ch-h1", 101, ["Comedy"], itemsOf(lib, [g2]), { anchors: [src("series", g2)] }), channel(snap, "ch-g", 200, ["Drama"], itemsOf(lib, [own, g1, g2]))]
    check("equal guests drop the later title first", sameTitles(CurationCurate(snap, channels).pools["ch-g"].items, [own, g1]))

    lib = library()
    shows = []
    for i = 1 to 6
        shows.push(addShow(lib, 2, { genres: ["Drama"] }))
    end for
    toon = addShow(lib, 1, { genres: ["Animation"], rating: "TV-MA" })
    everything = []
    everything.append(shows)
    everything.push(toon)
    snap = snapshotOf(lib)
    anchors = []
    for each s in everything
        anchors.push(src("series", s))
    end for
    home = channel(snap, "ch-h", 100, ["Comedy"], itemsOf(lib, everything), { anchors: anchors })
    decade = channel(snap, "ch-d", 300, ["Drama"], itemsOf(lib, everything), { guestOnly: true })
    pool = CurationCurate(snap, [home, decade]).pools["ch-d"]
    check("a decade channel airs guests past the cap", sameTitles(pool.items, shows) and pool.weights.count() = 0)
    home = channel(snap, "ch-h", 100, ["Comedy"], itemsOf(lib, shows), { anchors: anchors })
    decade = channel(snap, "ch-d", 300, ["Drama"], itemsOf(lib, shows), { guestOnly: true })
    stats = CurationHomes(snap, [home, decade]).stats["ch-d"]
    check("decade stats qualify from its candidates", stats.titles = 6 and stats.totalMs = 12# * hourMs() and stats.cappedMs = 12# * hourMs() and stats.anchors = 0 and stats.qualifies)

    lib = library()
    t = addShow(lib, 1, { genres: ["Drama", "Mystery"] })
    own0 = addShow(lib, 10, { genres: ["Drama"] })
    own1 = addShow(lib, 10, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    channels = [channel(snap, "ch-h", 100, ["Comedy"], itemsOf(lib, [t]), { anchors: [src("series", t)] }), channel(snap, "ch-e", 201, ["Drama", "Mystery"], itemsOf(lib, [t])), channel(snap, "ch-g0", 202, ["Drama"], itemsOf(lib, [t, own0])), channel(snap, "ch-g1", 203, ["Drama"], itemsOf(lib, [t, own1]))]
    pools = CurationCurate(snap, channels).pools
    check("a channel with no homes takes no guest spot", pools["ch-e"].items.count() = 0 and has(pools["ch-g0"].items, t) and has(pools["ch-g1"].items, t))

    lib = library()
    film = addFilm(lib, { genres: ["Drama"], ms: hourMs() })
    own = addShow(lib, 10, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    kid = channel(snap, "kid-a", 10, ["Kids"], itemsOf(lib, [film]), { kid: true, anchors: [src("item", film)] })
    grownUp = channel(snap, "ch-g", 200, ["Drama"], itemsOf(lib, [film, own]))
    check("a grown-up title homes on a kid channel", CurationHomes(snap, [kid, grownUp]).homeOf[film] = "kid-a")
    pool = CurationCurate(snap, [kid, grownUp]).pools["ch-g"]
    check("and still guests", has(pool.items, film) and pool.weights[film] = invalid)

    lib = library()
    s = addShow(lib, 0, {})
    animeEpisode = addEpisode(lib, s, { genres: ["Anime"] })
    dramaEpisode = addEpisode(lib, s, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    x = channel(snap, "ch-x", 300, ["Anime"], [animeEpisode], { animeOnly: true })
    y = channel(snap, "ch-y", 200, ["Drama"], [dramaEpisode])
    check("a format comes from the snapshot", CurationHomes(snap, [x, y]).homeOf[s] = "ch-x" and not CurationHomes(snap, [y]).homeOf.doesExist(s))
    check("whichever channels are curated", CurationCurate(snap, [y]).pools["ch-y"].items.count() = 0)

    lib = library()
    s = addShow(lib, 0, { genres: ["Animation"] })
    maEpisode = addEpisode(lib, s, { genres: ["Animation"], rating: "TV-MA" })
    pgEpisode = addEpisode(lib, s, { genres: ["Animation"], rating: "TV-PG" })
    live = addShow(lib, 3, { genres: ["Drama"] })
    toon = addShow(lib, 1, { genres: ["Animation"], rating: "TV-MA" })
    snap = snapshotOf(lib)
    home = channel(snap, "ch-a", 100, ["Comedy"], [pgEpisode], { anchors: [src("series", s)] })
    ids = [pgEpisode]
    ids.append(itemsOf(lib, [live, toon]))
    g = channel(snap, "ch-g", 200, ["Drama"], ids)
    x = channel(snap, "ch-x", 300, ["Comedy"], [maEpisode])
    check("a tone comes from the snapshot", has(CurationCurate(snap, [home, g, x]).pools["ch-g"].items, s) and has(CurationCurate(snap, [home, g]).pools["ch-g"].items, s))

    lib = library()
    anime = addShow(lib, 3, { genres: ["Anime", "Drama"] })
    live = addShow(lib, 3, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    homes = CurationHomes(snap, [channel(snap, "ch-g", 200, ["Drama"], itemsOf(lib, [live])), channel(snap, "ch-x", 300, ["Anime"], itemsOf(lib, [anime]), { animeOnly: true })])
    both = itemsOf(lib, [anime, live])
    out = CurationLateOn(snap, channel(snap, "ch-l", 201, ["Drama"], both), homes)
    check("late on: the anime rule holds for guests", sameTitles(out.items, [live]))
    out = CurationLateOn(snap, channel(snap, "ch-y", 301, ["Anime"], both, { animeOnly: true }), homes)
    check("late on: an anime guest weighs 1", sameTitles(out.items, [anime]) and out.weights[anime] = invalid)

    lib = library()
    shows = []
    for i = 1 to 3
        shows.push(addShow(lib, 2, { genres: ["Drama"] }))
    end for
    snap = snapshotOf(lib)
    homes = CurationHomes(snap, [channel(snap, "ch-a", 100, ["Drama"], itemsOf(lib, shows))])
    out = CurationLateOn(snap, channel(snap, "ch-l", 200, ["Drama"], itemsOf(lib, shows)), homes)
    check("late on: every title homed elsewhere is still aired", sameTitles(out.items, shows) and out.homed.count() = 0 and out.weights.count() = 0)
end sub

sub lateOnTests()
    lib = library()
    elsewhere = addShow(lib, 3, { genres: ["Drama"] })
    free = addShow(lib, 3, { genres: ["Western"] })
    snap = snapshotOf(lib)
    basis = channel(snap, "ch-a", 100, ["Drama"], itemsOf(lib, [elsewhere]))
    late = channel(snap, "ch-l", 200, ["Drama", "Western"], itemsOf(lib, [elsewhere, free]))
    out = CurationLateOn(snap, late, CurationHomes(snap, [basis]))
    check("late on: the whole pool in order", out.items.count() = 6 and out.items[0].id = late.pool[0].id and out.items[5].id = late.pool[5].id)
    check("late on: its own and its guests", out.homed.count() = 1 and out.homed.doesExist(free) and out.weights[free] = 2 and out.weights[elsewhere] = invalid)
    out = CurationLateOn(snap, late, invalid)
    check("late on with no basis", out.homed.count() = 2 and out.weights[free] = 2 and out.weights[elsewhere] = 2)

    lib = library()
    kidShow = addShow(lib, 2, { genres: ["Kids"], rating: "TV-Y" })
    adultShow = addShow(lib, 2, { genres: ["Drama"] })
    snap = snapshotOf(lib)
    kidBasis = channel(snap, "kid-a", 10, ["Kids"], itemsOf(lib, [kidShow]), { kid: true })
    adultBasis = channel(snap, "ch-a", 100, ["Drama"], itemsOf(lib, [adultShow]))
    homes = CurationHomes(snap, [kidBasis, adultBasis])
    both = itemsOf(lib, [kidShow, adultShow])
    out = CurationLateOn(snap, channel(snap, "ch-l", 200, ["Drama"], both), homes)
    check("late on: no kid title on a grown-up channel", sameTitles(out.items, [adultShow]) and out.homed.count() = 0)
    out = CurationLateOn(snap, channel(snap, "kid-l", 11, ["Kids"], both, { kid: true }), homes)
    check("late on: a kid channel airs its pool", sameTitles(out.items, [kidShow, adultShow]) and out.weights[kidShow] = invalid)

    lib = library()
    anime = addShow(lib, 3, { genres: ["Anime", "Drama"] })
    live = addShow(lib, 3, { genres: ["Drama"] })
    other = addShow(lib, 3, { genres: ["Comedy"] })
    snap = snapshotOf(lib)
    homes = CurationHomes(snap, [channel(snap, "ch-a", 100, ["Comedy"], itemsOf(lib, [other]))])
    both = itemsOf(lib, [anime, live])
    out = CurationLateOn(snap, channel(snap, "ch-l", 200, ["Drama"], both), homes)
    check("late on: a grown-up channel drops anime", sameTitles(out.items, [live]) and out.homed.count() = 1)
    out = CurationLateOn(snap, channel(snap, "ch-y", 301, ["Anime"], both, { animeOnly: true }), homes)
    check("late on: an anime-only channel keeps only anime", sameTitles(out.items, [anime]) and out.weights[anime] = 2)
end sub

' A small generator: the next number below `limit`.
function roll(state as object, limit as integer) as integer
    state.seed = (state.seed * 75 + 74) mod 65537
    return state.seed mod limit
end function

sub worldTests()
    genres = ["Drama", "Comedy", "Kids", "Anime"]
    for case = 1 to 20
        state = { seed: case * 911 }
        lib = library()
        titles = []
        for i = 1 to 12
            options = { genres: [genres[roll(state, 4)], genres[roll(state, 2)]] }
            if roll(state, 2) = 0
                titles.push(addShow(lib, 1 + roll(state, 6), options))
            else
                titles.push(addFilm(lib, options))
            end if
        end for
        snap = snapshotOf(lib)
        channels = []
        reversed = []
        for c = 0 to 3
            picked = []
            for each title in titles
                if roll(state, 2) = 0
                    picked.push(title)
                end if
            end for
            id = "ch-" + StrI(c).trim()
            ids = itemsOf(lib, picked)
            backwards = []
            for i = ids.count() - 1 to 0 step -1
                backwards.push(ids[i])
            end for
            ' One channel of each sort: plain, decade (guest-only), anime-only and kid, the first two with an anchor.
            options = { kid: c = 3, guestOnly: c = 1, animeOnly: c = 2 }
            if c < 2
                options.anchors = [src("series", titles[c]), src("item", titles[c + 2])]
            end if
            channels.push(channel(snap, id, 100 + c, [genres[c]], ids, options))
            reversed.unshift(channel(snap, id, 100 + c, [genres[c]], backwards, options))
        end for
        a = CurationCurate(snap, channels)
        b = CurationCurate(snap, reversed)
        sound = true
        same = true
        for each c in channels
            pool = a.pools[c.id]
            own = {}
            for each entry in c.pool
                own[entry.id] = true
            end for
            previous = ""
            for each entry in pool.items
                sound = sound and own.doesExist(entry.id) and entry.id > previous
                previous = entry.id
            end for
            members = titlesIn(pool.items)
            for each title in pool.keeps
                sound = sound and members.doesExist(title)
            end for
            for each title in pool.weights
                sound = sound and members.doesExist(title)
            end for
            twin = b.pools[c.id]
            same = same and FormatJson(titlesIn(twin.items)) = FormatJson(members) and twin.items.count() = pool.items.count()
            same = same and FormatJson(twin.keeps) = FormatJson(pool.keeps) and FormatJson(twin.weights) = FormatJson(pool.weights)
            same = same and a.homes.stats[c.id].cappedMs = b.homes.stats[c.id].cappedMs
        end for
        for each title in titles
            same = same and FormatJson(a.homes.homeOf[title]) = FormatJson(b.homes.homeOf[title])
        end for
        at = " in world " + StrI(case).trim()
        check("curation never adds an item" + at, sound)
        check("curation does not depend on input order" + at, same)
    end for
end sub

sub main()
    m.total = 0
    m.failed = 0
    homesTests()
    kidAndAnimeTests()
    guestTests()
    shareTests()
    anchorShareTests()
    lateOnTests()
    moreReferenceTests()
    worldTests()
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
