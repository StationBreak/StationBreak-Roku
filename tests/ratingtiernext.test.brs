' Headless tests of source/core/RatingTierNext.bs (engine catch-up, slice 2a). The rows are the reference's own: `tier`,
' `noMetadata` and `tierLimit` of its vector files kid-hold-6 to 15 at REFERENCE_COMMIT_NEXT (generated at test time by
' scripts/gen-ratings.js, never committed). Synthetic data only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function idOf(n as integer) as string
    return string(31, "0") + n.toStr()
end function

function itemOf(row as object) as object
    episode = not RulesStrEq(row.shape, "movie")
    seriesId = invalid
    if RulesStrEq(row.shape, "episode") or RulesStrEq(row.shape, "episodeSeriesUnknown")
        seriesId = idOf(9)
    end if
    kind = "movie"
    if episode
        kind = "episode"
    end if
    return TestItemOf({ id: idOf(1), kind: kind, libraryId: idOf(8), seriesId: seriesId, officialRating: row.rating, genres: row.genres, tags: row.tags, studios: row.studios })
end function

' The answer a LATER file gives for a row of an earlier one ("superseded rows" in the files' descriptions), or the row's own.
' kid-hold-8 adds the explicit tier over kid-hold-6's adult rows; kid-hold-10 makes a bare 6 level 2; kid-hold-13 maps UK
' `U` and `GB-U` and puts KR-19 and JP-20 back at level 6. Keyed by file and row name, so another row cannot hide in it.
function superseded() as object
    return {
        "6 G kids genre with an adult genre": "explicit",
        "6 PG-13 with a hentai tag": "explicit",
        "6 TV-X": "explicit",
        "6 XXX": "explicit",
        "6 bare 6 with a kids genre": "family",
        "6 U (UK) stays unknown until a licensed table lands": "family",
        "10 GB-U with a kids genre": "kids",
        "11 KR-19 movie is explicit": "adult",
        "11 JP-20 movie is explicit": "adult"
    }
end function

' A series' providerIds as the snapshot takes them: flat key and id pairs.
function idPairs(ids as dynamic) as object
    pairs = []
    if ids <> invalid
        for each key in ids
            pairs.push(key)
            pairs.push(ids[key])
        end for
    end if
    return pairs
end function

function seriesOf(row as object) as dynamic
    if not RulesStrEq(row.shape, "episode")
        return invalid
    end if
    result = PoolSeriesOf({ id: idOf(9), officialRating: row.series.rating, genres: row.series.genres, tags: row.series.tags, studios: row.series.studios, providerIds: idPairs(row.series.providerIds) })
    if not result.ok
        check("the test series builds", false)
        return invalid
    end if
    return result.value
end function

sub Main()
    m.total = 0
    m.failed = 0
    hold = RatingTierNextNew()

    newer = superseded()
    newer.setModeCaseSensitive()
    moved = 0
    for each row in RefTierRows()
        want = row.tier
        key = row.from + " " + row.name
        if newer.doesExist(key)
            want = newer[key]
            moved = moved + 1
        end if
        got = RatingTierNextOf(hold, itemOf(row), seriesOf(row))
        check("kid-hold-" + row.from + " tier " + row.name + ": got " + got + ", want " + want, RulesStrEq(got, want))
    end for
    check("every superseded row is still in the reference", moved = 9)
    for each row in RefNoMetadataRows()
        got = GrownUpNextHasNoMetadata(itemOf(row), seriesOf(row))
        check("kid-hold-" + row.from + " noMetadata " + row.name, got = row.dropped)
    end for
    for each row in RefTierLimitRows()
        check("kid-hold-" + row.from + " tierLimit", RulesStrEq(GrownUpNextTierLimit(row.ceiling), row.tier))
    end for

    check("the grown-up gate drops kids", GrownUpNextDrops("kids"))
    check("the grown-up gate drops explicit", GrownUpNextDrops("explicit"))
    check("the grown-up gate keeps adult", not GrownUpNextDrops("adult"))
    check("an unreadable item is adult", RulesStrEq(RatingTierNextOf(hold, {}, invalid), "adult"))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
