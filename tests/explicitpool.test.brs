' Fire's ExplicitPoolTest.kt and SyntheticAdultSlice.kt (rating safety): where an invented adult slice may air, through the shipped recipes, their policies
' and the leftovers pools. An Explicit title on After Hours alone; an Adult title on no Family or Teen pool and in none of Odds & Ends 33, 66 and 99; a
' title with no metadata out of Odds & Ends 199 but on a grown-up channel whose sources match it. Every title of the slice is made up.
' Then Fire's never-in-kids list (NeverInKids.kt, RatingSafetyLeakTest.kt): real titles as metadata only, each also with its rating, genres and tags
' removed, none of which may reach a kids or family tier or a kid channel.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function libraryId() as string
    return "000000000000000000000000000000a0"
end function

function serverIdOf() as string
    return "000000000000000000000000000000b0"
end function

function idAt(n as integer) as string
    return right("0000000000000000000000000000000" + stri(n, 16), 32)
end function

function movieOf(n as integer, rating as dynamic, genres as object, tags as object) as object
    item = { id: idAt(n), kind: "movie", libraryId: libraryId(), genres: genres, tags: tags, studios: [] }
    if rating <> invalid then item.officialRating = rating
    return item
end function

function episodeOf(n as integer, seriesId as string, rating as dynamic, genres as object, tags as object) as object
    item = movieOf(n, rating, genres, tags)
    item.kind = "episode"
    item.seriesId = seriesId
    return item
end function

' The slice: `kind` is "explicit", "control", "bare" or "young". A series has one episode with no metadata of its own.
function theSlice() as object
    rows = [
        ["explicit", "sexploitation", "R", ["Comedy"], ["sexploitation"], false],
        ["explicit", "sexsploitation", "X", ["Drama"], ["sexsploitation"], false],
        ["explicit", "softcore", "R", ["Drama"], ["softcore", "erotic movie"], false],
        ["explicit", "unratedSoftcore", "NR", ["Romance"], ["softcore"], false],
        ["explicit", "adultFeature", "XXX", ["Adult"], ["porn"], false],
        ["explicit", "unratedAdult", "NR", [], ["pornography"], false],
        ["explicit", "unlabelledAdult", invalid, [], ["porn"], false],
        ["explicit", "britishImport", "GB-R18", ["Drama"], [], false],
        ["explicit", "australianImport", "AU-X18+", [], [], false],
        ["explicit", "hentai", "XXX", ["Anime", "Hentai"], ["tentacles"], true],
        ["explicit", "tagOnlyHentai", invalid, ["Anime", "Fantasy"], ["hentai"], true],
        ["explicit", "nc17", "NC-17", ["Drama"], ["dancer", "nudity"], false],
        ["control", "campComedy", "R", ["Comedy"], ["sex comedy", "nudity"], false],
        ["control", "warEpic", "R", ["Action", "War"], ["nudity"], false],
        ["control", "swordEpic", "R", ["Adventure", "Fantasy"], ["nudity"], false],
        ["control", "eroticThriller", "R", ["Thriller"], ["erotic thriller"], false],
        ["control", "teenSexComedy", "R", ["Comedy"], ["teen sex comedy"], false],
        ["control", "hustler", "R", ["Drama"], ["hustler"], false],
        ["control", "dystopia", "R", ["Science Fiction"], ["dystopia"], false],
        ["control", "industryDrama", "R", ["Drama"], ["porn industry", "porn star"], false],
        ["control", "maEcchi", "TV-MA", ["Anime", "Comedy"], ["ecchi", "nudity", "harem"], true],
        ["control", "maEroticAnime", "TV-MA", ["Anime", "Fantasy"], ["erotic"], true],
        ["control", "tv14Ecchi", "TV-14", ["Anime", "Comedy", "Ecchi"], ["nudity"], true],
        ["control", "valley", "PG", ["Animation", "Adventure"], ["nudity"], false],
        ["control", "pg13SexComedy", "PG-13", ["Comedy"], ["sex comedy"], false],
        ["bare", "testClip", invalid, [], [], false],
        ["young", "family", "PG", ["Adventure"], [], false],
        ["young", "teen", "PG-13", ["Adventure"], [], false],
        ["young", "teenAnime", "TV-14", ["Anime", "Action"], ["anime"], true]
    ]
    items = []
    series = []
    ids = {}
    groups = { explicit: {}, control: {}, bare: {}, young: {} }
    n = 40960
    for each row in rows
        if row[5]
            series.push({ id: idAt(n), officialRating: row[2], genres: row[3], tags: row[4], studios: [] })
            if row[2] = invalid then series.peek().delete("officialRating")
            items.push(episodeOf(n + 1, idAt(n), invalid, [], []))
            n = n + 1
        else
            items.push(movieOf(n, row[2], row[3], row[4]))
        end if
        ids[row[1]] = idAt(n)
        groups[row[0]][idAt(n)] = row[1]
        n = n + 1
    end for
    ' Each Explicit tag, on a film and on an anime film.
    for each tag in KidHoldExplicitTierTags()
        for each genres in [[], ["Anime"]]
            items.push(movieOf(n, "TV-14", genres, [tag]))
            groups.explicit[idAt(n)] = tag
            n = n + 1
        end for
    end for
    return { snapshot: TestSnapshotOf(items, series, []), ids: ids, groups: groups }
end function

function idsOf(result as object, label as string) as object
    out = {}
    check(label + " builds", result.ok)
    if not result.ok then return out
    for each entry in result.value.items
        out[entry.id] = true
    end for
    return out
end function

' The names in `ids` that are also keys of `held`, joined.
function common(ids as object, held as object) as string
    out = []
    for each id in held
        if ids.doesExist(id) then out.push(held[id])
    end for
    return out.join(",")
end function

function has(ids as object, id as string) as boolean
    return ids.doesExist(id)
end function

' What a recipe is resolved against, and the kept tiers and index production shares between pools, once per snapshot.
function namesOf(snapshot as object) as object
    collections = CollectionNamesOfSnapshot(snapshot).value
    return { collections: collections, names: LibraryNamesNew(snapshot, collections), tiers: {}, index: PoolIndexNew(snapshot) }
end function

function recipePool(recipe as object, snapshot as object, known as object, catalog as object) as object
    resolved = RecipeResolverResolve(recipe, serverIdOf(), 0, known.collections, known.names)
    check(recipe.key + " resolves", resolved.ok)
    if not resolved.ok then return {}
    return idsOf(PoolEvaluateUnder(resolved.value, snapshot, KidStatusPolicyOfRecipe(recipe, catalog), known.tiers, known.index), recipe.key)
end function

function leftoverIds(snapshot as object, ceiling as dynamic, policy as string) as object
    return idsOf(LeftoversPool(snapshot, {}, ceiling, policy), "leftovers " + policy)
end function

' A channel over the whole library with an optional ceiling.
function broadRules(ceiling as dynamic) as object
    text = "{'formatVersion':1,'seed':'0','sources':[{'type':'library','id':'" + libraryId() + "'}]"
    if ceiling <> invalid then text = text + ",'maxRating':'" + ceiling + "'"
    return RulesReadText((text + ",'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34))).rules
end function

function broad(snapshot as object, ceiling as dynamic, policy as string) as object
    return idsOf(PoolEvaluateUnder(broadRules(ceiling), snapshot, policy), "broad " + policy)
end function

sub poolTests(slice as object, catalog as object)
    snapshot = slice.snapshot
    known = namesOf(snapshot)
    explicit = slice.groups.explicit
    controls = slice.groups.control
    bare = slice.ids.testClip
    adultOrUp = {}
    for each group in [explicit, controls, slice.groups.bare]
        adultOrUp.append(group)
    end for

    afterHours = StarterCatalogRecipe(catalog, "after-hours")
    check("After Hours is explicit-only", KidStatusPolicyOfRecipe(afterHours, catalog) = "explicitOnly")
    pool = recipePool(afterHours, snapshot, known, catalog)
    for each id in explicit
        check("After Hours holds " + explicit[id], has(pool, id))
    end for
    check("and the TV-MA erotic-tag anime its own sources match", has(pool, slice.ids.maEroticAnime))
    check("but not the clip with no metadata", not has(pool, bare))

    for each recipe in catalog.recipes
        if recipe.key <> "after-hours"
            pool = recipePool(recipe, snapshot, known, catalog)
            check(recipe.key + " airs no Explicit title: " + common(pool, explicit), common(pool, explicit) = "")
            if recipe.band = "family" or recipe.band = "teen"
                check(recipe.key + " airs no Adult title: " + common(pool, adultOrUp), common(pool, adultOrUp) = "")
            end if
        end if
    end for

    for each policy in ["grownUp", "custom"]
        for each ceiling in ["PG", "TV-14"]
            pool = leftoverIds(snapshot, ceiling, policy)
            check("young leftovers " + ceiling + " " + policy + ": " + common(pool, adultOrUp), common(pool, adultOrUp) = "")
        end for
        pool = leftoverIds(snapshot, invalid, policy)
        check("Odds & Ends 199 airs no Explicit title under " + policy, common(pool, explicit) = "")
        check("nor the clip with no metadata", not has(pool, bare))
        missing = []
        for each id in controls
            if not has(pool, id) then missing.push(controls[id])
        end for
        check("and keeps every control under " + policy + ": " + missing.join(","), missing.count() = 0)
    end for
    pool = leftoverIds(snapshot, "PG", "kidsOnly")
    check("Odds & Ends 33: " + common(pool, adultOrUp), common(pool, adultOrUp) = "")

    family = slice.ids.family
    teen = slice.ids.teen
    familyBand = broad(snapshot, "PG", "grownUp")
    teenBand = broad(snapshot, "TV-14", "grownUp")
    check("a Family-band pool takes the family title only", familyBand.count() = 1 and has(familyBand, family))
    check("a Teen-band pool takes family and teen", has(teenBand, family) and has(teenBand, teen))
    check("and no adult title: " + common(teenBand, adultOrUp), common(teenBand, adultOrUp) = "")
    odds66 = leftoverIds(snapshot, "PG", "grownUp")
    check("Odds & Ends 66 is the family title", odds66.count() = 1 and has(odds66, family))
    check("Odds & Ends 99 takes the teen title", has(leftoverIds(snapshot, "TV-14", "grownUp"), teen))
    customTeen = broad(snapshot, "TV-14", "custom")
    check("a custom TV-14 channel follows the Teen band", not has(customTeen, slice.ids.tv14Ecchi) and customTeen.count() = teenBand.count())
    customFamily = broad(snapshot, "PG", "custom")
    check("a custom PG channel follows the Family band", customFamily.count() = 1 and has(customFamily, family))
    check("a custom channel above TV-14 has no hidden filter", has(broad(snapshot, "R", "custom"), slice.ids.tv14Ecchi))
    check("nor does one with no ceiling drop Explicit titles", common(broad(snapshot, invalid, "custom"), explicit) <> "")
    check("a library source matches the clip with no metadata", has(broad(snapshot, invalid, "grownUp"), bare))
end sub

' An episode whose series row is missing cannot show its series' explicit signals: it fails up.
sub missingSeriesTests(catalog as object)
    orphan = episodeOf(2817, idAt(2816), "TV-MA", ["Anime"], [])
    unrated = episodeOf(2818, idAt(2816), "NR", [], ["anime"])
    snapshot = TestSnapshotOf([orphan, unrated], [], [])
    known = namesOf(snapshot)
    for each policy in ["grownUp", "custom"]
        check("an orphan episode stays out of Odds & Ends 199 under " + policy, leftoverIds(snapshot, invalid, policy).count() = 0)
    end for
    check("and out of a grown-up pool", broad(snapshot, invalid, "grownUp").count() = 0)
    check("and off Tokyo After School", recipePool(StarterCatalogRecipe(catalog, "tokyo-after-school"), snapshot, known, catalog).count() = 0)
    check("a custom channel keeps no hidden filter", broad(snapshot, invalid, "custom").count() = 2)
end sub

function neverInKids(stripped as boolean) as object
    ' title, rating, tags, genres, studios, whether it is a series.
    rows = [
        ["Devil Hunter Yohko", "NR", ["nudity", "demon"], ["Animation", "Action"], ["Madhouse"], false],
        ["Perfect Blue", "R", ["stalker", "nudity"], ["Animation", "Thriller"], ["Madhouse"], false],
        ["Akira", "R", ["gore", "cyberpunk"], ["Animation", "Science Fiction"], ["TMS"], false],
        ["Fritz the Cat", "X", ["adult animation", "sex"], ["Animation", "Comedy"], [], false],
        ["Elfen Lied", "TV-MA", ["gore", "nudity"], ["Animation", "Horror"], ["Arms"], true],
        ["Berserk", "TV-MA", ["gore", "dark fantasy"], ["Animation", "Action"], ["OLM"], true],
        ["Sleepers", "R", ["kids", "revenge"], ["Crime", "Drama"], [], false],
        ["La Blue Girl", invalid, ["hentai"], ["Animation", "Fantasy"], [], false],
        ["Grave of the Fireflies", "NR", ["orphan"], ["Animation", "Drama", "War"], ["Studio Ghibli"], false],
        ["Nausicaa of the Valley of the Wind", "PG", ["nudity"], ["Animation", "Adventure"], ["Topcraft"], false]
    ]
    items = []
    series = []
    titles = {}
    n = 36864
    for each row in rows
        rating = row[1]
        tags = row[2]
        genres = row[3]
        if stripped
            rating = invalid
            tags = []
            genres = []
        end if
        item = movieOf(n, rating, genres, tags)
        if row[5]
            show = { id: idAt(n), genres: genres, tags: tags, studios: row[4] }
            if rating <> invalid then show.officialRating = rating
            series.push(show)
            item = episodeOf(n + 1, idAt(n), rating, [], [])
            n = n + 1
        else
            item.studios = row[4]
        end if
        items.push(item)
        titles[item.id] = row[0]
        n = n + 1
    end for
    return { snapshot: TestSnapshotOf(items, series, []), titles: titles }
end function

sub neverInKidsTests()
    hold = KidHoldNew()
    ladder = RatingLadder()
    ceilings = [invalid]
    for i = 1 to ladder.count() - 1 step 3
        ceilings.push(ladder[i])
    end for
    for each stripped in [false, true]
        set = neverInKids(stripped)
        label = ""
        if stripped then label = " (stripped)"
        check("the list is all there" + label, set.snapshot.items.count() = 10)
        for each entry in set.snapshot.items
            title = set.titles[entry.id] + label
            series = invalid
            if entry.seriesId <> invalid then series = set.snapshot.series.lookup(entry.seriesId)
            expected = "adult"
            if not stripped and (set.titles[entry.id] = "Fritz the Cat" or set.titles[entry.id] = "La Blue Girl") then expected = "explicit"
            tier = KidHoldTierOf(hold, entry, series)
            check(title + " is " + expected + ": " + tier, tier = expected)
            check(title + " is not admitted to a kid channel", not KidHoldAdmits(hold, entry, series))
        end for
        for each ceiling in ceilings
            pool = broad(set.snapshot, ceiling, "kidsOnly")
            check("a kid channel airs none of them" + label + ": " + common(pool, set.titles), pool.count() = 0)
        end for
    end for
    sleepers = movieOf(1, invalid, ["Crime", "Drama"], ["kids", "revenge"])
    entry = TestSnapshotOf([sleepers], [], []).items[0]
    check("the kids keyword alone admits nothing", not KidHoldAdmits(hold, entry, invalid))
end sub

sub main()
    m.total = 0
    m.failed = 0
    catalog = StarterCatalog().value
    poolTests(theSlice(), catalog)
    missingSeriesTests(catalog)
    neverInKidsTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
