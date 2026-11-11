' Headless test for src/source/core/RulesFilters.bs. Values are made with the strict JSON reader; a backtick stands for
' a double quote. Messages are the TypeScript's (decode.ts and types.ts), compared case-exactly.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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

function same(a as string, b as string) as boolean
    return RulesStrEq(a, b)
end function

function newAcc() as object
    return { reason: invalid }
end function

function ReadFilters(text as string, version as integer, acc as object) as object
    r = StrictJsonParse(jq(text))
    check("the reader accepts " + Left(text, 40), r.ok)
    return RulesFiltersOf(r.value, version, acc)
end function

function F2(text as string, version as integer) as object
    return ReadFilters(text, version, newAcc())
end function

function ok3(text as string) as object
    return ReadFilters(text, 3, newAcc())
end function

function bad(text as string, version as integer, reason as string) as boolean
    r = ReadFilters(text, version, newAcc())
    return r.ok = false and same(r.reason, reason)
end function

function absent(x as dynamic) as boolean
    return type(x) = "Invalid"
end function

function names(count as integer) as string
    out = "["
    for i = 1 to count
        if i > 1
            out = out + ","
        end if
        out = out + "`n" + stri(i) + "`"
    end for
    return out + "]"
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- the empty filters object ----
    r = ReadFilters("{}", 2, newAcc())
    check("empty filters ok", r.ok)
    f = r.value
    check("everything is absent", absent(f.genres) and absent(f.yearFrom) and absent(f.yearTo) and absent(f.minRuntimeMinutes) and absent(f.maxRuntimeMinutes) and absent(f.kind) and absent(f.tags) and absent(f.studios) and absent(f.notGenres) and absent(f.episodeMinRuntimeMinutes) and absent(f.movieMaxRuntimeMinutes))
    check("empty filters is empty", RulesFilterIsEmpty(f) and not RulesFilterUsesVersion3(f) and not RulesFilterHasAnyRuntime(f) and not RulesFilterHasKindRuntime(f))
    check("filters not an object", bad("[]", 2, "filters must be an object") and bad("5", 3, "filters must be an object") and bad("null", 3, "filters must be an object"))

    ' ---- genres and the version 3 lists ----
    r = ReadFilters("{`genres`:[`Drama`,`Comedy`]}", 2, newAcc())
    check("genres ok", r.ok and r.value.genres.count() = 2 and same(r.value.genres[0], "Drama") and same(r.value.genres[1], "Comedy"))
    check("genres make the object non-empty", not RulesFilterIsEmpty(r.value))
    r = ok3("{`genres`:[`a`],`notGenres`:[`b`],`tags`:[`c`],`studios`:[`d`]}")
    check("v3 lists are read", r.ok and same(r.value.notGenres[0], "b") and same(r.value.tags[0], "c") and same(r.value.studios[0], "d") and RulesFilterUsesVersion3(r.value))
    r = ReadFilters("{`tags`:[`c`],`studios`:[`d`],`notGenres`:[`b`]}", 2, newAcc())
    check("in a v2 file the v3 lists are unknown fields (extras)", r.ok and absent(r.value.tags) and absent(r.value.studios) and absent(r.value.notGenres) and r.value.extras.count() = 3)
    check("v2 extras keep the file's order", same(r.value.extras[0].name, "tags") and same(r.value.extras[1].name, "studios") and same(r.value.extras[2].name, "notGenres"))
    check("a name list not a list", bad("{`genres`:`x`}", 2, "filters.genres must be a list") and bad("{`genres`:null}", 2, "filters.genres must be a list") and bad("{`tags`:{}}", 3, "filters.tags must be a list"))
    check("an empty name list", bad("{`genres`:[]}", 2, "filters.genres must have at least 1 entry") and bad("{`studios`:[]}", 3, "filters.studios must have at least 1 entry"))
    check("a name entry not a string", bad("{`genres`:[1]}", 2, "filters.genres[0] must be a string") and bad("{`genres`:[`a`,null]}", 2, "filters.genres[1] must be a string"))
    check("a name entry empty", bad("{`genres`:[``]}", 2, "filters.genres[0] must be 1 to 256 characters"))
    check("a name entry at the limit", ReadFilters("{`genres`:[`" + String(256, "x") + "`]}", 2, newAcc()).ok)
    check("a name entry over the limit", bad("{`genres`:[`a`,`" + String(257, "x") + "`]}", 2, "filters.genres[1] must be 1 to 256 characters"))
    check("256 names are fine", ReadFilters("{`genres`:" + names(256) + "}", 2, newAcc()).ok)
    check("257 names are refused", bad("{`genres`:" + names(257) + "}", 2, "filters.genres has more than 256 entries"))
    check("the v3 lists' paths", bad("{`notGenres`:[5]}", 3, "filters.notGenres[0] must be a string") and bad("{`tags`:[5]}", 3, "filters.tags[0] must be a string") and bad("{`studios`:[5]}", 3, "filters.studios[0] must be a string"))
    check("order of v3 lists: notGenres, then tags, then studios", bad("{`studios`:5,`tags`:5,`notGenres`:5}", 3, "filters.notGenres must be a list") and bad("{`studios`:5,`tags`:5}", 3, "filters.tags must be a list"))
    check("genres are read before the v3 lists", bad("{`notGenres`:5,`genres`:5}", 3, "filters.genres must be a list"))

    ' ---- years ----
    r = ReadFilters("{`years`:{`from`:1990,`to`:1999}}", 2, newAcc())
    check("years ok", r.ok and r.value.yearFrom = 1990 and r.value.yearTo = 1999 and not RulesFilterIsEmpty(r.value))
    check("years equal ends", ReadFilters("{`years`:{`from`:2000,`to`:2000}}", 2, newAcc()).ok)
    check("years edges", ReadFilters("{`years`:{`from`:1,`to`:9999}}", 2, newAcc()).ok)
    check("years not an object", bad("{`years`:5}", 2, "filters.years must be an object") and bad("{`years`:null}", 2, "filters.years must be an object"))
    check("years missing from", bad("{`years`:{`to`:5}}", 2, "filters.years.from is missing"))
    check("years missing to", bad("{`years`:{`from`:5}}", 2, "filters.years.to is missing"))
    check("years from below", bad("{`years`:{`from`:0,`to`:5}}", 2, "filters.years.from must be from 1 to 9999"))
    check("years to above", bad("{`years`:{`from`:5,`to`:10000}}", 2, "filters.years.to must be from 1 to 9999"))
    check("years to below from", bad("{`years`:{`from`:2000,`to`:1999}}", 2, "filters.years.to must not be lower than filters.years.from"))
    check("years from not a number", bad("{`years`:{`from`:`x`,`to`:5}}", 2, "filters.years.from must be a whole number"))
    r = ReadFilters("{`years`:{`from`:1,`to`:2,`note`:`x`,`From`:3}}", 2, newAcc())
    check("years extras kept, case-exact", r.ok and r.value.yearsExtras.count() = 2 and same(r.value.yearsExtras[0].name, "note") and same(r.value.yearsExtras[1].name, "From"))

    ' ---- runtime windows ----
    r = ReadFilters("{`runtime`:{`minMinutes`:30,`maxMinutes`:90}}", 2, newAcc())
    check("runtime ok", r.ok and r.value.minRuntimeMinutes = 30 and r.value.maxRuntimeMinutes = 90 and RulesFilterHasAnyRuntime(r.value))
    check("runtime only min", ReadFilters("{`runtime`:{`minMinutes`:30}}", 2, newAcc()).ok)
    check("runtime only max", ReadFilters("{`runtime`:{`maxMinutes`:30}}", 2, newAcc()).ok)
    check("runtime equal ends", ReadFilters("{`runtime`:{`minMinutes`:30,`maxMinutes`:30}}", 2, newAcc()).ok)
    check("runtime edges", ReadFilters("{`runtime`:{`minMinutes`:1,`maxMinutes`:1440}}", 2, newAcc()).ok)
    check("runtime not an object", bad("{`runtime`:5}", 2, "filters.runtime must be an object") and bad("{`runtime`:null}", 3, "filters.runtime must be an object"))
    check("runtime empty", bad("{`runtime`:{}}", 2, "filters.runtime needs minMinutes or maxMinutes") and bad("{`runtime`:{}}", 3, "filters.runtime needs minMinutes or maxMinutes"))
    check("runtime min below", bad("{`runtime`:{`minMinutes`:0}}", 2, "filters.runtime.minMinutes must be from 1 to 1440"))
    check("runtime max above", bad("{`runtime`:{`maxMinutes`:1441}}", 2, "filters.runtime.maxMinutes must be from 1 to 1440"))
    check("runtime max below min", bad("{`runtime`:{`minMinutes`:90,`maxMinutes`:30}}", 2, "filters.runtime.maxMinutes must not be below minMinutes"))
    check("runtime min not a number", bad("{`runtime`:{`minMinutes`:`x`}}", 2, "filters.runtime.minMinutes must be a whole number"))
    check("runtime min is read before max", bad("{`runtime`:{`minMinutes`:0,`maxMinutes`:0}}", 2, "filters.runtime.minMinutes must be from 1 to 1440"))

    ' ---- version 3 runtime windows per kind ----
    r = ok3("{`runtime`:{`episode`:{`minMinutes`:20,`maxMinutes`:50},`movie`:{`maxMinutes`:200}}}")
    check("kind windows alone are a runtime in v3", r.ok and absent(r.value.minRuntimeMinutes) and r.value.episodeMinRuntimeMinutes = 20 and r.value.episodeMaxRuntimeMinutes = 50 and absent(r.value.movieMinRuntimeMinutes) and r.value.movieMaxRuntimeMinutes = 200)
    check("kind windows count as a runtime and as v3", RulesFilterHasAnyRuntime(r.value) and RulesFilterHasKindRuntime(r.value) and RulesFilterUsesVersion3(r.value) and not RulesFilterIsEmpty(r.value))
    r = ok3("{`runtime`:{`minMinutes`:10,`episode`:{`minMinutes`:20}}}")
    check("general and kind windows together", r.ok and r.value.minRuntimeMinutes = 10 and r.value.episodeMinRuntimeMinutes = 20)
    r = ReadFilters("{`runtime`:{`minMinutes`:10,`episode`:{`minMinutes`:20}}}", 2, newAcc())
    check("in v2 episode is an unknown field", r.ok and absent(r.value.episodeMinRuntimeMinutes) and r.value.runtimeExtras.count() = 1 and same(r.value.runtimeExtras[0].name, "episode"))
    check("in v2 a kind-only runtime has no general window", bad("{`runtime`:{`episode`:{`minMinutes`:20}}}", 2, "filters.runtime needs minMinutes or maxMinutes"))
    check("a kind window not an object", bad("{`runtime`:{`episode`:5}}", 3, "filters.runtime.episode must be an object") and bad("{`runtime`:{`movie`:null}}", 3, "filters.runtime.movie must be an object"))
    check("a kind window empty", bad("{`runtime`:{`episode`:{}}}", 3, "filters.runtime.episode needs minMinutes or maxMinutes") and bad("{`runtime`:{`minMinutes`:5,`movie`:{}}}", 3, "filters.runtime.movie needs minMinutes or maxMinutes"))
    check("a kind window's bounds", bad("{`runtime`:{`episode`:{`minMinutes`:0}}}", 3, "filters.runtime.episode.minMinutes must be from 1 to 1440") and bad("{`runtime`:{`movie`:{`maxMinutes`:1441}}}", 3, "filters.runtime.movie.maxMinutes must be from 1 to 1440"))
    check("a kind window's order", bad("{`runtime`:{`episode`:{`minMinutes`:9,`maxMinutes`:3}}}", 3, "filters.runtime.episode.maxMinutes must not be below minMinutes"))
    check("the episode window is read before the movie window", bad("{`runtime`:{`movie`:{`minMinutes`:0},`episode`:{`minMinutes`:0}}}", 3, "filters.runtime.episode.minMinutes must be from 1 to 1440"))
    check("the general window is read before the kind windows", bad("{`runtime`:{`episode`:{`minMinutes`:0},`minMinutes`:0}}", 3, "filters.runtime.minMinutes must be from 1 to 1440"))
    r = ok3("{`runtime`:{`episode`:{`minMinutes`:5,`note`:`x`},`movie`:{`minMinutes`:5,`Note`:1}}}")
    check("kind window extras are kept apart", r.ok and r.value.episodeRuntimeExtras.count() = 1 and same(r.value.episodeRuntimeExtras[0].name, "note") and r.value.movieRuntimeExtras.count() = 1 and r.value.runtimeExtras.count() = 0)

    r = F2("{`runtime`:{`minMinutes`:10,`movie`:{`minMinutes`:20}}}", 2)
    check("in v2 movie is an unknown field too", r.ok and absent(r.value.movieMinRuntimeMinutes) and r.value.runtimeExtras.count() = 1 and same(r.value.runtimeExtras[0].name, "movie"))
    r = ok3("{`runtime`:{`movie`:{`minMinutes`:20}}}")
    check("a movie window alone is a runtime", r.ok and r.value.movieMinRuntimeMinutes = 20 and absent(r.value.episodeMinRuntimeMinutes) and RulesFilterHasKindRuntime(r.value) and RulesFilterUsesVersion3(r.value))
    r = ok3("{`runtime`:{`episode`:{`maxMinutes`:20}}}")
    check("an episode window alone is a runtime", r.ok and r.value.episodeMaxRuntimeMinutes = 20 and absent(r.value.movieMinRuntimeMinutes) and RulesFilterHasKindRuntime(r.value))
    r = ok3("{`runtime`:{`episode`:{`minMinutes`:5,`episode`:1,`movie`:2}}}")
    check("inside a kind window episode and movie are plain unknown fields", r.ok and r.value.episodeRuntimeExtras.count() = 2 and same(r.value.episodeRuntimeExtras[0].name, "episode") and same(r.value.episodeRuntimeExtras[1].name, "movie"))
    r = ok3("{`tags`:[`t`]}")
    check("only a v3 list is not empty", r.ok and not RulesFilterIsEmpty(r.value) and RulesFilterUsesVersion3(r.value))
    r = ok3("{`studios`:[`t`]}")
    check("only studios is not empty", not RulesFilterIsEmpty(r.value))
    r = ok3("{`notGenres`:[`t`]}")
    check("only notGenres is not empty", not RulesFilterIsEmpty(r.value))

    ' ---- kind ----
    r = ok3("{`kind`:`movie`}")
    check("kind movie", r.ok and same(r.value.kind, "movie") and not RulesFilterIsEmpty(r.value))
    r = ok3("{`kind`:`episode`}")
    check("kind episode", r.ok and same(r.value.kind, "episode"))
    check("kind not a string", bad("{`kind`:5}", 3, "filters.kind must be a string") and bad("{`kind`:null}", 3, "filters.kind must be a string"))
    acc = newAcc()
    r = ReadFilters("{`kind`:`series`}", 3, acc)
    check("an unknown kind is unsupported, not a failure", r.ok and absent(r.value) and same(acc.reason, "filter kind 'series' is not known to this version"))
    acc = newAcc()
    r = ReadFilters("{`kind`:`Movie`}", 3, acc)
    check("kind names are case-exact", r.ok and absent(r.value) and not absent(acc.reason))
    acc = newAcc()
    r = ReadFilters("{`kind`:`" + Chr(1044) + "`}", 3, acc)
    check("an odd kind name is not echoed", same(acc.reason, "filter kind '(odd name)' is not known to this version"))
    acc = newAcc()
    r = ReadFilters("{`genres`:5,`kind`:`series`}", 3, acc)
    check("another bad part is reported before an unknown kind", r.ok = false and same(r.reason, "filters.genres must be a list"))
    acc = newAcc()
    r = ReadFilters("{`kind`:`series`,`years`:{`from`:0,`to`:1}}", 3, acc)
    check("an unknown kind does not hide a later bad part", r.ok = false and same(r.reason, "filters.years.from must be from 1 to 9999"))

    ' ---- extras of the object ----
    r = ok3("{`genres`:[`a`],`note`:`x`,`Genres`:1}")
    check("object extras kept in order, case-exact", r.ok and r.value.extras.count() = 2 and same(r.value.extras[0].name, "note") and same(r.value.extras[1].name, "Genres"))

    ' ---- check functions directly (messages a parsed file cannot reach) ----
    base = { genres: invalid, yearFrom: invalid, yearTo: invalid, minRuntimeMinutes: invalid, maxRuntimeMinutes: invalid, kind: invalid, extras: [], yearsExtras: [], runtimeExtras: [], tags: invalid, studios: invalid, notGenres: invalid, episodeMinRuntimeMinutes: invalid, episodeMaxRuntimeMinutes: invalid, movieMinRuntimeMinutes: invalid, movieMaxRuntimeMinutes: invalid, episodeRuntimeExtras: [], movieRuntimeExtras: [] }
    check("check ok", same(RulesCheckFilters(base), ""))
    base.genres = []
    check("check empty list", same(RulesCheckFilters(base), "There are 1 to 256 names in a filter list"))
    base.genres = ["a"]
    base.tags = [""]
    check("check name text with its label", same(RulesCheckFilters(base), "A tag must be 1 to 256 characters"))
    base.tags = invalid
    base.notGenres = [""]
    check("check notGenres label is genre", same(RulesCheckFilters(base), "A genre must be 1 to 256 characters"))
    base.notGenres = invalid
    base.studios = [""]
    check("check studio label", same(RulesCheckFilters(base), "A studio must be 1 to 256 characters"))
    base.studios = invalid
    base.yearFrom = 5
    check("check years need both", same(RulesCheckFilters(base), "The years need both a first and a last"))
    base.yearFrom = invalid
    base.yearTo = 5
    check("check years need both (other way)", same(RulesCheckFilters(base), "The years need both a first and a last"))
    base.yearFrom = 0
    check("check year low", same(RulesCheckFilters(base), "A year is from 1 to 9999"))
    base.yearFrom = 10000
    base.yearTo = 10000
    check("check year high", same(RulesCheckFilters(base), "A year is from 1 to 9999"))
    base.yearFrom = 5
    base.yearTo = 4
    check("check year order", same(RulesCheckFilters(base), "The last year is from the first year to 9999"))
    base.yearTo = 10000
    check("check year last", same(RulesCheckFilters(base), "The last year is from the first year to 9999"))
    base.yearFrom = invalid
    base.yearTo = invalid
    base.minRuntimeMinutes = 0
    check("check runtime low", same(RulesCheckFilters(base), "A runtime bound is 1 to 1440 minutes"))
    base.minRuntimeMinutes = invalid
    base.maxRuntimeMinutes = 1441
    check("check runtime high", same(RulesCheckFilters(base), "A runtime bound is 1 to 1440 minutes"))
    base.minRuntimeMinutes = 9
    base.maxRuntimeMinutes = 3
    check("check runtime order", same(RulesCheckFilters(base), "The longest runtime is not below the shortest"))
    base.minRuntimeMinutes = invalid
    base.maxRuntimeMinutes = invalid
    base.episodeMinRuntimeMinutes = 0
    check("check episode window", same(RulesCheckFilters(base), "A runtime bound is 1 to 1440 minutes"))
    base.episodeMinRuntimeMinutes = invalid
    base.movieMaxRuntimeMinutes = 0
    check("check movie window", same(RulesCheckFilters(base), "A runtime bound is 1 to 1440 minutes"))
    base.movieMaxRuntimeMinutes = invalid
    base.yearsExtras = [{ name: "x", value: 1 }]
    check("check year extras need years", same(RulesCheckFilters(base), "Unknown year fields need years"))
    base.yearsExtras = []
    base.runtimeExtras = [{ name: "x", value: 1 }]
    check("check runtime extras need a runtime", same(RulesCheckFilters(base), "Unknown runtime fields need a runtime"))
    base.runtimeExtras = []
    base.episodeRuntimeExtras = [{ name: "x", value: 1 }]
    check("check episode extras need a window", same(RulesCheckFilters(base), "Unknown episode runtime fields need a window"))
    base.episodeRuntimeExtras = []
    base.movieRuntimeExtras = [{ name: "x", value: 1 }]
    check("check movie extras need a window", same(RulesCheckFilters(base), "Unknown movie runtime fields need a window"))
    base.movieRuntimeExtras = []
    base.extras = [{ name: "genres", value: 1 }]
    check("check object extras reuse", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'genres'"))
    base.extras = [{ name: "tags", value: 1 }]
    check("check an unused v3 name is a fine extra", same(RulesCheckFilters(base), ""))
    base.tags = ["a"]
    check("check a used v3 name may not be an extra", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'tags'"))
    base.tags = invalid
    base.extras = []
    base.yearFrom = 1
    base.yearTo = 2
    base.yearsExtras = [{ name: "from", value: 1 }]
    check("check years extras reuse", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'from'"))
    base.yearFrom = invalid
    base.yearTo = invalid
    base.yearsExtras = []
    base.minRuntimeMinutes = 5
    base.runtimeExtras = [{ name: "minMinutes", value: 1 }]
    check("check runtime extras reuse", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'minMinutes'"))
    base.runtimeExtras = [{ name: "episode", value: 1 }]
    check("check an unused episode name is a fine runtime extra", same(RulesCheckFilters(base), ""))
    base.episodeMinRuntimeMinutes = 5
    check("check a used episode name may not be a runtime extra", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'episode'"))
    base.runtimeExtras = []
    base.episodeRuntimeExtras = [{ name: "minMinutes", value: 1 }]
    check("check episode extras reuse", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'minMinutes'"))
    base.episodeRuntimeExtras = []
    base.movieMinRuntimeMinutes = 5
    base.movieRuntimeExtras = [{ name: "maxMinutes", value: 1 }]
    check("check movie extras reuse", same(RulesCheckFilters(base), "An unknown field cannot reuse the known field name 'maxMinutes'"))
    check("with more drops repeats", RulesFilterWithMore(["a", "b"], ["b", "c"]).count() = 3)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
