' Headless tests of source/core/PlannerSelection.bs and LineupPlanner.bs (engine catch-up 5b, 5c): the reference's first-choice
' cases (LineupPlannerTest.kt and LineupPlannerSeasonTest.kt, the `plan(null, ...)` ones) over its fixtures, then the port's own.
' The reference's other cases refresh a stored lineup, which comes with #259; its leftovers channels do not air on Roku.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function rulesOf(genre as string, maxRating = "" as string) as object
    ceiling = ""
    if len(maxRating) > 0
        ceiling = "'maxRating':'" + maxRating + "',"
    end if
    text = "{'formatVersion':1,'seed':'0','sources':[{'type':'genre','name':'" + genre + "'}]," + ceiling + "'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}"
    return RulesReadText(text.replace("'", Chr(34))).rules
end function

function recipeOf(key as string, band as string, number as integer, genre as string, options = {} as object) as object
    input = { key: key, name: "N", personality: "P", band: band, number: number, optIn: false, sources: [{ kind: "genre", name: genre }], exclusions: [], maxRating: invalid, ordering: invalid, collectionHints: [] }
    input.append(options)
    made = RecipeNew(input)
    if not made.ok
        check("recipe " + key + ": " + made.reason, false)
    end if
    return made.value
end function

function starterOf(recipe as object, genre as string, options = {} as object) as object
    ceiling = ""
    if recipe.maxRating <> invalid
        ceiling = recipe.maxRating
    end if
    starter = { recipe: recipe, number: recipe.number, state: invalid, consent: false, rules: rulesOf(genre, ceiling) }
    starter.append(options)
    return starter
end function

' 6 shows of 3 one-hour episodes a genre: enough to qualify (12 hours, 6 titles).
sub fill(lib as object, genre as string, count = 6 as integer, rating = "TV-14" as string)
    for i = 1 to count
        addShow(lib, 3, { genres: [genre], rating: rating })
    end for
end sub

function planOf(lib as object, starters as object, options = {} as object) as object
    recipes = []
    for each starter in starters
        recipes.push(starter.recipe)
    end for
    plan = { snapshot: snapshotOf(lib), boundaryMs: 0#, utcOffsetMinutes: 0, household: true, catalog: { recipes: recipes, leftovers: [], everKidSafeKeys: [], kidsKeysNowFamily: [] } }
    plan.append(options)
    return plan
end function

function isOn(picked as object, key as string) as boolean
    return RulesNameIn("starter:" + key, picked.on)
end function

function reason(picked as object, key as string) as string
    text = picked.shelf["starter:" + key]
    if text = invalid
        return ""
    end if
    return text
end function

sub choiceTests()
    lib = library()
    fill(lib, "western")
    fill(lib, "horror")
    fill(lib, "comedy", 1)
    west = recipeOf("west", "genre", 310, "western")
    scary = recipeOf("scary", "genre", 320, "horror")
    thin = recipeOf("thin", "genre", 330, "comedy")
    none = recipeOf("none", "genre", 350, "musical")
    late = recipeOf("late", "premium", 504, "horror", { optIn: true })
    starters = [starterOf(west, "western"), starterOf(scary, "horror"), starterOf(thin, "comedy"), starterOf(none, "musical"), starterOf(late, "horror")]
    plan = planOf(lib, starters)
    picked = PlannerFirstChoice(plan, starters)
    check("a filled recipe is on", isOn(picked, "west") and isOn(picked, "scary"))
    check("a thin one is not", not isOn(picked, "thin"))
    check("and says so", reason(picked, "thin") = "tooThin")
    check("an empty one", reason(picked, "none") = "empty")
    check("an opt-in one is never picked", reason(picked, "late") = "optIn")

    starters[2].state = "on"
    starters[0].state = "userHidden"
    starters[4].state = "on"
    picked = PlannerFirstChoice(plan, starters)
    check("one the viewer switched on is on, thin or not", isOn(picked, "thin"))
    check("a hidden one is in neither list", not isOn(picked, "west") and reason(picked, "west") = "")
    check("an opt-in one without consent stays off", not isOn(picked, "late") and reason(picked, "late") = "optIn")
    starters[4].consent = true
    check("with consent it is on", isOn(PlannerFirstChoice(plan, starters), "late"))

    starters[1].number = invalid
    check("no number, no air", reason(PlannerFirstChoice(plan, starters), "scary") = "noNumber")
    starters[1].number = 320
    starters[1].state = "shelf"
    picked = PlannerFirstChoice(plan, starters)
    check("one renumbered while off stays off", not isOn(picked, "scary") and reason(picked, "scary") = "belowCap")
    starters[2].state = "shelf"
    check("a thin one says so", reason(PlannerFirstChoice(plan, starters), "thin") = "tooThin")
end sub

sub seasonAndCeilingTests()
    lib = library()
    fill(lib, "horror")
    snow = recipeOf("snow", "seasonal", 900, "horror", { season: "christmas" })
    starters = [starterOf(snow, "horror")]
    ' 25 December 2026 and 1 June 2026, UTC.
    check("in season", isOn(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1798156800000# }), starters), "snow"))
    check("out of season", reason(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1780272000000# }), starters), "snow") = "empty")

    lib = library()
    fill(lib, "adventure", 6, "R")
    moved = recipeOf("moved", "genre", 310, "adventure")
    starters = [starterOf(moved, "adventure")]
    check("an R show on a grown-up number", isOn(PlannerFirstChoice(planOf(lib, starters), starters), "moved"))
    starters[0].number = 40
    check("none in the family band", reason(PlannerFirstChoice(planOf(lib, starters), starters), "moved") = "empty")

    lib = library()
    fill(lib, "cartoon", 6, "TV-MA")
    tots = recipeOf("tots", "kids", 10, "cartoon", { maxRating: "PG" })
    starters = [starterOf(tots, "cartoon")]
    check("a kid channel takes no adult show", reason(PlannerFirstChoice(planOf(lib, starters), starters), "tots") = "empty")
end sub

' The whole first choice: numbers, order and the empty library.
sub lineupTests()
    lib = library()
    fill(lib, "western")
    fill(lib, "horror")
    west = recipeOf("west", "genre", 310, "western")
    scary = recipeOf("scary", "genre", 320, "horror")
    tots = recipeOf("tots", "kids", 10, "western", { maxRating: "PG" })
    catalog = { recipes: [scary, west, tots], leftovers: [], retiredNumbers: [], everKidSafeKeys: ["tots"], kidsKeysNowFamily: [] }
    input = { snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: 0, boundaryMs: 0#, household: true, catalog: catalog, choices: [] }
    built = PlannerFirstLineup(input)
    check("on, in number order", onText(built) = "starter:west@310,starter:scary@320")
    check("a PG channel takes no TV-14 show", built.shelf["starter:tots"] = "empty")

    input.choices = [{ id: "starter:scary", state: "on", numberOverride: 110, optInConfirmed: false }]
    check("the viewer's number holds", onText(PlannerFirstLineup(input)) = "starter:scary@110,starter:west@310")
    input.choices = [{ id: "starter:scary", state: "on", numberOverride: 310, optInConfirmed: false }]
    built = PlannerFirstLineup(input)
    check("a taken default is not shared", onText(built) = "starter:scary@310" and built.shelf["starter:west"] = "noNumber")
    input.choices = [{ id: "starter:scary", state: "on", numberOverride: 20, optInConfirmed: false }]
    check("a grown-up channel never takes a Kids number", onText(PlannerFirstLineup(input)) = "starter:west@310,starter:scary@320")
    check("a kid channel may move anywhere", ChannelOverrideFits(tots, 150, catalog))
    check("and within 1 to 33", ChannelOverrideFits(tots, 33, catalog))
    check("nothing grown-up below 100", not ChannelOverrideFits(west, 99, catalog))

    input.snapshot = snapshotOf(library())
    built = PlannerFirstLineup(input)
    check("an empty library chooses nothing", built.on.count() = 0 and built.shelf.count() = 0)
end sub

function onText(built as object) as string
    out = []
    for each channel in built.on
        out.push(channel.id + "@" + channel.number.toStr())
    end for
    return out.join(",")
end function

' TestCatalog.kt's recipeOf: one genre named by the key, the band its number is in, a young one rated G.
function refRecipe(key as string, number as integer, options = {} as object) as object
    band = RecipeBandOf(number)
    ceiling = invalid
    if RecipeBandCeilingLimit(band) <> invalid
        ceiling = "G"
    end if
    input = { maxRating: ceiling }
    input.append(options)
    return recipeOf(key, band, number, key, input)
end function

' TestCatalog.kt's libraryOf: for each genre that many 30-minute G movies, "tots" ones also of the Kids genre.
function refLibrary(fills as object, alsoKids = true as boolean) as object
    lib = library()
    keys = fills.keys()
    keys.sort()
    for each key in keys
        genres = [key]
        if alsoKids and key = "tots"
            genres = [key, "Kids"]
        end if
        for i = 1 to fills[key]
            addFilm(lib, { genres: genres, rating: "G", ms: 1800000# })
        end for
    end for
    return lib
end function

function refBuild(lib as object, recipes as object, boundaryMs = 0# as double, offset = 0 as integer) as object
    keys = []
    for each recipe in recipes
        if recipe.band = "kids"
            keys.push(recipe.key)
        end if
    end for
    catalog = { recipes: recipes, leftovers: [], retiredNumbers: [], everKidSafeKeys: keys, kidsKeysNowFamily: [] }
    return PlannerFirstLineup({ snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: offset, boundaryMs: boundaryMs, household: true, catalog: catalog, choices: [] })
end function

function onKeys(built as object) as string
    out = []
    for each channel in built.on
        out.push(channel.recipe.key)
    end for
    out.sort()
    return out.join(",")
end function

' aKidsRecipeThatFillsOnlyWithGrownUpItemsIsNotSwitchedOn, noQualifierStillFinalisesWithTheLeftoversOn and
' optInNeverTurnsOnByItself. firstSetupTurnsOnBestFillingUnderCap (60 channels over about 3,000 titles) takes over half an hour
' under brs; its cap and tie order are held by tests/selection.test.brs.
sub referenceTests()
    four = [refRecipe("alpha", 110), refRecipe("bravo", 120), refRecipe("charlie", 210), refRecipe("delta", 310), refRecipe("tots", 10)]
    fills = { alpha: 24, bravo: 24, charlie: 24, delta: 24, tots: 24 }
    built = refBuild(refLibrary(fills, false), four)
    check("tots is not filled with grown-up items", built.shelf["starter:tots"] <> invalid)
    check("with kids' items it fills", RulesNameIn("tots", onKeys(refBuild(refLibrary(fills), four)).split(",")))

    built = refBuild(refLibrary({ zulu: 3 }), four)
    check("no qualifier: nothing is on", built.on.count() = 0 and built.shelf.count() = 5)

    late = refRecipe("late", 510, { optIn: true })
    built = refBuild(refLibrary({ alpha: 24, late: 500 }), [four[0], late])
    check("a full opt-in recipe stays off", onKeys(built) = "alpha" and built.shelf["starter:late"] = "optIn")
end sub

' outOfSeasonTheSeasonalChannelsAreOnTheShelfEmptyAndInSeasonTheyAreOn and theViewersCalendarDecidesTheDayAtTheLineupsOffset.
sub referenceSeasonTests()
    recipes = [refRecipe("alpha", 110), refRecipe("tinsel", 900, { season: "christmas" }), refRecipe("cobweb", 910, { season: "halloween" })]
    lib = refLibrary({ alpha: 24, tinsel: 24, cobweb: 24 })
    ' The 06:00 boundaries of 2027-07-15, 2027-12-10 and 2027-10-10, UTC.
    july = refBuild(lib, recipes, 1815631200000#)
    check("July: both seasonal ones are empty", onKeys(july) = "alpha" and july.shelf["starter:tinsel"] = "empty" and july.shelf["starter:cobweb"] = "empty")
    check("December: Christmas, not Halloween", onKeys(refBuild(lib, recipes, 1828418400000#)) = "alpha,tinsel")
    check("October: Halloween", onKeys(refBuild(lib, recipes, 1823148000000#)) = "alpha,cobweb")
    ' At -300 the boundary of November 22 is 11:00 UTC.
    check("in on November 22 locally", onKeys(refBuild(lib, recipes, 1826881200000#, -300)) = "alpha,tinsel")
    check("not on the 21st", onKeys(refBuild(lib, recipes, 1826794800000#, -300)) = "alpha")
end sub

' The viewer's choices through the whole first choice, and "Use my collections" off.
sub choiceMappingTests()
    lib = refLibrary({ alpha: 24, bravo: 24 })
    recipes = [refRecipe("alpha", 110), refRecipe("bravo", 120, { optIn: true })]
    catalog = { recipes: recipes, leftovers: [], retiredNumbers: [], everKidSafeKeys: [], kidsKeysNowFamily: [] }
    input = { snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: 0, boundaryMs: 0#, household: true, catalog: catalog, choices: [] }
    input.choices = [{ id: "starter:alpha", state: "userHidden", numberOverride: invalid, optInConfirmed: false }, { id: "starter:bravo", state: "on", numberOverride: invalid, optInConfirmed: false }]
    built = PlannerFirstLineup(input)
    check("hidden is out, unconfirmed opt-in off", built.on.count() = 0 and built.shelf["starter:alpha"] = invalid and built.shelf["starter:bravo"] = "optIn")
    input.choices[1].optInConfirmed = true
    check("confirmed, it is on", onKeys(PlannerFirstLineup(input)) = "bravo")
    ' Another channel holds 120: the one they switched on still airs, on the first free number of its band.
    input.choices = [{ id: "starter:alpha", state: "on", numberOverride: 120, optInConfirmed: false }, { id: "starter:bravo", state: "on", numberOverride: invalid, optInConfirmed: true }]
    check("a switched-on channel takes a free number", onText(PlannerFirstLineup(input)) = "starter:bravo@100,starter:alpha@120")

    lib = refLibrary({ alpha: 24 })
    collection = "00000000000000000000000000000aaa"
    ids = []
    for each item in lib.items
        ids.push(item.id)
    end for
    lib.collections = [{ id: collection, name: "Home picks", movies: ids }]
    rules = RulesReadText(("{'formatVersion':1,'seed':'0','sources':[{'type':'collection','id':'" + collection + "'}],'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}").replace("'", Chr(34))).rules
    plan = { snapshot: snapshotOf(lib), boundaryMs: 0#, utcOffsetMinutes: 0, household: true, catalog: catalog }
    check("with the collections on, its pool fills", PlannerCurationChannel(plan, "starter:alpha", 110, recipes[0], "grownUp", rules).pool.count() = 24)
    plan.household = false
    check("off, the household's collection is out", PlannerCurationChannel(plan, "starter:alpha", 110, recipes[0], "grownUp", rules).pool.count() = 0)
end sub

' firstChoiceWaitsForTheCollectionPass, theFirstChoiceCanBeToldNotToWaitForTheCollectionPass and, small (the reference's is at the
' cap of 60), aRecipeThatFillsOnlyThroughItsCollectionIsOnAtFirstChoice.
sub collectionPassTests()
    lib = refLibrary({ alpha: 24, monsters: 24 })
    catalog = { recipes: [refRecipe("alpha", 110), refRecipe("kaiju", 320, { collectionHints: ["Kaiju"] })], leftovers: [], retiredNumbers: [], everKidSafeKeys: [], kidsKeysNowFamily: [] }
    input = { snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: 0, boundaryMs: 0#, household: true, catalog: catalog, choices: [] }
    check("shelved without its collection", onKeys(PlannerFirstLineup(input)) = "alpha")
    members = []
    for each item in lib.items
        if item.genres[0] = "monsters"
            members.push(item.id)
        end if
    end for
    lib.collections = [{ id: "00000000000000000000000000000aaa", name: "Kaiju", movies: members }]
    input.snapshot = snapshotOf(lib)
    check("on through its collection", onKeys(PlannerFirstLineup(input)) = "alpha,kaiju")
    input.snapshot.collectionsSynced = false
    built = PlannerFirstLineup(input)
    check("no first choice before the collection pass", built.on.count() = 0 and built.shelf.count() = 0)
    input.withoutCollections = true
    check("told not to wait, it chooses", onKeys(PlannerFirstLineup(input)) = "alpha,kaiju")
end sub

' A channel the viewer switched on takes none of the planner's places, and is not gated by its season.
sub seatTests()
    lib = library()
    for each genre in ["western", "horror", "comedy"]
        fill(lib, genre)
    end for
    starters = [starterOf(recipeOf("west", "genre", 310, "western"), "western"), starterOf(recipeOf("scary", "genre", 320, "horror"), "horror"), starterOf(recipeOf("fun", "genre", 330, "comedy"), "comedy", { state: "on" })]
    plan = planOf(lib, starters, { room: 1 })
    picked = PlannerFirstChoice(plan, starters)
    check("the switched-on one sits on top of the room", picked.on.count() = 2 and isOn(picked, "fun"))
    starters[2].state = invalid
    check("without it the room holds", PlannerFirstChoice(plan, starters).on.count() = 1)

    lib = library()
    fill(lib, "horror")
    starters = [starterOf(recipeOf("snow", "seasonal", 900, "horror", { season: "christmas" }), "horror", { state: "on" })]
    check("switched on, it is on in June", isOn(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1780272000000# }), starters), "snow"))
end sub

' A renumbered seasonal channel is kept off out of season and free again in it; retired and leftovers numbers are never handed out.
sub seasonShelfAndTakenNumberTests()
    lib = library()
    fill(lib, "horror")
    starters = [starterOf(recipeOf("snow", "seasonal", 900, "horror", { season: "christmas" }), "horror", { state: "shelf" })]
    check("renumbered, it comes back in December", isOn(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1798156800000# }), starters), "snow"))
    check("and is off in June", not isOn(PlannerFirstChoice(planOf(lib, starters, { boundaryMs: 1780272000000# }), starters), "snow"))

    lib = refLibrary({ alpha: 24, bravo: 24 })
    catalog = { recipes: [refRecipe("alpha", 110), refRecipe("bravo", 120)], leftovers: [{ key: "o", number: 101, maxRating: invalid }], retiredNumbers: [100], everKidSafeKeys: [], kidsKeysNowFamily: [] }
    input = { snapshot: snapshotOf(lib), serverId: "000000000000000000000000000000f1", utcOffsetMinutes: 0, boundaryMs: 0#, household: true, catalog: catalog }
    input.choices = [{ id: "starter:alpha", state: "on", numberOverride: 120, optInConfirmed: false }, { id: "starter:bravo", state: "on", numberOverride: invalid, optInConfirmed: false }]
    check("past the retired and leftovers numbers", onText(PlannerFirstLineup(input)) = "starter:bravo@102,starter:alpha@120")
end sub

sub freeNumberTests()
    fam = recipeOf("fam", "family", 40, "drama", { maxRating: "PG" })
    tots = recipeOf("tots", "kids", 10, "drama", { maxRating: "PG" })
    catalog = { everKidSafeKeys: ["tots"], kidsKeysNowFamily: [] }
    used = {}
    used["34"] = true
    check("the lowest free of the band", PlannerFreeNumber(fam, catalog, used) = 35)
    for n = 34 to 66
        used[n.toStr()] = true
    end for
    used["100"] = true
    check("a full band overflows from 100", PlannerFreeNumber(fam, catalog, used) = 101)
    for n = 1 to 33
        used[n.toStr()] = true
    end for
    check("a kid channel never leaves its band", PlannerFreeNumber(tots, catalog, used) = invalid)
end sub

' The pool index only narrows which entries are read: every source kind gives the same pool with it as without.
sub poolIndexTests()
    hex = function(kind as string, n as integer) as string
        return kind + Right(String(31, "0") + n.toStr(), 31)
    end function
    items = []
    series = []
    for n = 1 to 40
        series.push({ id: hex("2", n), name: "S" + n.toStr(), genres: [["Western", "Quiet"][n mod 2]], tags: ["t" + (n mod 7).toStr()], studios: ["Studio " + (n mod 9).toStr()], officialRating: "TV-PG" })
        for e = 1 to 3
            sid = hex("2", n)
            ' One series in ten is missing from the snapshot.
            if n mod 10 = 0 then sid = hex("2", 900 + n)
            items.push(TestWithDefaults({ id: hex("3", n * 10 + e), kind: "episode", libraryId: hex("5", 1 + (n mod 3)), seriesId: sid, seasonId: hex("4", n), genres: [], tags: [], studios: [], productionYear: 1960 + n }))
        end for
    end for
    for n = 1 to 200
        items.push(TestWithDefaults({ id: hex("1", n), kind: "movie", libraryId: hex("5", 1 + (n mod 3)), genres: [["Drama", "drama", "War", "Kids"][n mod 4], "g" + (n mod 11).toStr()], tags: ["t" + (n mod 13).toStr()], studios: ["Studio " + (n mod 9).toStr()], productionYear: 1900 + (n mod 120), officialRating: "PG" }))
    end for
    boxSet = { id: hex("6", 1), movies: [hex("1", 3), hex("1", 4)], episodes: [hex("3", 11)], series: [hex("2", 5)], seasons: [hex("4", 6)] }
    snapshot = TestSnapshotOf(items, series, [boxSet])
    index = PoolIndexNew(snapshot)
    sources = [
        "{'type':'genre','name':'war'}", "{'type':'genre','name':'Western'}", "{'type':'tag','name':'T3'}", "{'type':'studio','name':'studio 4'}",
        "{'type':'yearRange','from':1970,'to':1974}", "{'type':'collection','id':'" + hex("6", 1) + "'}", "{'type':'series','id':'" + hex("2", 7) + "'}",
        "{'type':'item','id':'" + hex("1", 9) + "'}", "{'type':'library','id':'" + hex("5", 2) + "'}", "{'type':'genre','name':'nothing'}",
        "{'type':'genre','name':'g3'},{'type':'studio','name':'Studio 2'},{'type':'yearRange','from':2001,'to':2002}"
    ]
    tried = 0
    narrowed = 0
    same = true
    for each version in ["3", "5"]
        for each source in sources
            text = "{'formatVersion':" + version + ",'seed':'0','sources':[" + source + "],'timing':{'broadcastDay':{'utcOffsetMinutes':0}}}"
            read = RulesReadText(text.replace("'", Chr(34)))
            check("the rules read: " + version + source, read.rules <> invalid)
            rules = read.rules
            matcher = PoolSourceMatcherFolded(rules.sources, snapshot, false, RulesMatchesStudiosByFold2(rules), false)
            if PoolIndexPositions(index, matcher) <> invalid then narrowed = narrowed + 1
            for each policy in ["open", "custom", "kidsOnly", "grownUp"]
                whole = PoolEvaluateUnder(rules, snapshot, policy).value
                quick = PoolEvaluateUnder(rules, snapshot, policy, invalid, index).value
                same = same and FormatJson(idsOf(whole.items)) = FormatJson(idsOf(quick.items)) and FormatJson(whole.counts) = FormatJson(quick.counts)
                tried = tried + whole.items.count()
            end for
        end for
    end for
    check("the pool index gives the same pool and counts", same and tried > 100)
    ' The library source covers a third; only an answer of half or more falls back to reading everything.
    check("the pool index is used for every narrow source", narrowed = 22)
    twice = { items: [snapshot.items[0], snapshot.items[0]], series: snapshot.series }
    byName = PoolSourceMatcherFolded([{ kind: "genre", name: "war" }], snapshot, false, false, false)
    check("an index over a snapshot that repeats an ID bounds nothing", PoolIndexPositions(PoolIndexNew(twice), byName) = invalid)
end sub

function idsOf(items as object) as object
    out = []
    for each entry in items
        out.push(entry.id)
    end for
    return out
end function

sub main()
    m.total = 0
    m.failed = 0
    choiceTests()
    seasonAndCeilingTests()
    referenceTests()
    referenceSeasonTests()
    choiceMappingTests()
    collectionPassTests()
    seatTests()
    seasonShelfAndTakenNumberTests()
    freeNumberTests()
    lineupTests()
    poolIndexTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
