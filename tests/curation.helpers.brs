' Test-only builders of the curation tests: a small library and its channels.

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

