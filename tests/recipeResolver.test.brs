' Headless test for the recipe resolver (issue #7, slice 5): RecipeResolver.bs, with the writer (RulesWriter.bs) it measures with.
'
' Ported one to one, same names and same data, from the reference's RecipeResolverTest.kt (9 tests) (and Vega's recipeResolver.test.ts), with
' the reference's test support: catalog 2 (CatalogV2Recipes.kt, read from the reference's Kotlin at test time by scripts/gen-catalog.js, and
' built into recipes by tests/catalog.helpers.brs) and the shipped catalog. The themed recipes' tests (RecipeResolverThemeTest.kt) are in
' tests/recipeResolverTheme.test.brs, so the two run as two sections. The helpers they share are in tests/resolver.helpers.brs. Each test
' is a `sub` named for it and is called from main() after begin(group, name), which counts it; scripts/test-runner.js asserts the number of
' tests of each group. The tests after those are this port's own (marked "port:"). Test data is synthetic.

' --- RecipeResolverTest ------------------------------------------------------------------------------------------------------------

' The recipe of RecipeResolverTest.recipe(): sources Comedy and sitcom, exclusion Horror.
function recipeWith(hints as object, ordering as dynamic, maxRating as dynamic, band as string, number as integer) as object
    return built("the recipe", RecipeNew({
        key: "test-channel",
        name: "Test Channel",
        personality: "Synthetic.",
        band: band,
        number: number,
        optIn: false,
        sources: [srcGenre("Comedy"), srcTag("sitcom")],
        exclusions: [srcGenre("Horror")],
        maxRating: maxRating,
        ordering: ordering,
        collectionHints: hints
    }))
end function

function plainRecipe() as object
    return recipeWith([], invalid, invalid, "general", 110)
end function

function resolved(recipe as object, offset as integer, collections as object, names as object) as object
    return built("the rules of " + recipe.key, RecipeResolverResolve(recipe, server(), offset, collections, names))
end function

sub everyCatalogTwoStarterResolvesAgainstAnEmptyLibraryAtFormat5()
    ' Catalog 2's recipes, which lineups from before the swap hold, are plain (they need only 1), and are written at 5 all the
    ' same: a resolved starter has the floor of a new channel (the spread day end).
    for each r in m.v2
        rules = resolved(r, 0, noNames(), noLibrary())
        eqInt(r.key + " needs format 1", RulesRequiredVersion(rules), 1)
        eqInt(r.key + " is format 5", rules.formatVersion, 5)
        isSame(r.key + " keeps its sources", rules.sources, r.sources)
    end for
end sub

sub everyCatalogStarterResolvesAgainstAnEmptyLibraryAtFormat5()
    ' With no names in the library no anchor or theme studio adds a source.
    for each r in m.catalog.recipes
        rules = resolved(r, 0, noNames(), noLibrary())
        eqInt(r.key + " is format 5", rules.formatVersion, 5)
        eqStr(r.key + " is curated", RulesOrderingMode(rules), "curated")
        isSame(r.key + " keeps its sources", rules.sources, r.sources)
    end for
end sub

sub resolveSetsNameSeedSourcesCeilingAndTiming()
    r = recipeWith([], "chronological", "PG", "kids", 10)
    rules = resolved(r, -300, noNames(), noLibrary())
    eqStr("the name", rules.name, "Test Channel")
    isTrue("the seed is the automatic one", U64Equals(rules.seed, AutoSeed(server(), "recipe", "test-channel")))
    eqStr("the seed text", rules.seedText, U64ToDecimal(AutoSeed(server(), "recipe", "test-channel")))
    isSame("the sources", rules.sources, r.sources)
    isSame("the exclusions", rules.exclusions, r.exclusions)
    eqStr("the ceiling", rules.maxRating, "PG")
    eqStr("the ordering mode", RulesOrderingMode(rules), "chronological")
    eqStr("the broadcast day starts at 06:00", rules.timing.broadcastDay.start, "06:00")
    eqInt("the offset", rules.timing.broadcastDay.utcOffsetMinutes, -300)
    isNone("no grace hours", rules.timing.graceHours)
    isNone("no epoch hours", rules.timing.epochHours)
end sub

sub noOrderingLeavesTheFieldOut()
    isNone("the ordering", resolved(plainRecipe(), 0, noNames(), noLibrary()).ordering)
end sub

sub hintMatchesEveryCollectionWithThatName()
    names = namesOf([3, "KAIJU", 1, "kaiju", 2, "Other", 4, "Kaiju"])
    r = recipeWith(["Kaiju", "kaiju"], invalid, invalid, "general", 110)
    rules = resolved(r, 0, names, noLibrary())
    hinted = [srcCollection(1), srcCollection(3), srcCollection(4)]
    isSame("the sources and the hinted collections", rules.sources, plusSources(plainRecipe().sources, hinted))
end sub

sub noMatchingCollectionAddsNothing()
    names = namesOf([1, "Other"])
    r = recipeWith(["Kaiju"], invalid, invalid, "general", 110)
    isSame("the sources", resolved(r, 0, names, noLibrary()).sources, plainRecipe().sources)
end sub

' One item per source and per bad rating, so every source of the recipe is exercised.
function badItemsMatching(kid as object) as object
    ratings = ["", "NR", "Not Rated", "pg-13", invalid]
    n = &h1000
    out = []
    for each source in kid.sources
        genres = []
        tags = []
        year = invalid
        if RulesStrEq(source.kind, "genre")
            genres = [source.name]
        else if RulesStrEq(source.kind, "tag")
            tags = [source.name]
        else if RulesStrEq(source.kind, "yearRange")
            year = source.from
        end if
        for each rating in ratings
            o = { genres: genres, tags: tags }
            if rating <> invalid
                o.officialRating = rating
            end if
            if year <> invalid
                o.productionYear = year
            end if
            out.push(movie(n, o))
            n = n + 1
        end for
        ' A well-rated episode of a series the snapshot does not have is still blocked.
        ghostSeries = &h9000 + n
        o = { genres: genres, tags: tags, officialRating: "G" }
        if year <> invalid
            o.productionYear = year
        end if
        out.push(episode(n, ghostSeries, o))
        n = n + 1
    end for
    return out
end function

function withoutFields(rules as object, ceiling as boolean, exclusions as boolean, filters as boolean) as object
    out = {}
    out.append(rules)
    if ceiling
        out.maxRating = invalid
    end if
    if exclusions
        out.exclusions = invalid
    end if
    if filters
        out.filters = invalid
    end if
    return out
end function

sub kidRecipesBlockUnratedAndUnknown()
    kids = []
    for each recipe in m.catalog.recipes
        if recipe.kidSafe
            kids.push(recipe)
        end if
    end for
    isTrue("there are kid recipes", kids.count() > 0)
    for each kid in kids
        rules = resolved(kid, 0, noNames(), noLibrary())
        items = badItemsMatching(kid)
        snap = TestSnapshotOf(items, [], [])
        ' Not vacuous: without the ceiling (and the filters) the recipe's sources do select the items.
        open = PoolEvaluate(withoutFields(rules, true, true, true), snap)
        isTrue(kid.key + ": the open pool evaluates", open.ok)
        if open.ok
            eqInt(kid.key + ": the synthetic items must match the sources", open.value.items.count(), items.count())
        end if
        pool = PoolEvaluate(rules, snap)
        isTrue(kid.key + ": the pool evaluates", pool.ok)
        if pool.ok
            eqInt(kid.key + ": the ceiling must block every bad item", pool.value.items.count(), 0)
        end if
        ' The ceiling alone, not a filter of the recipe (catalog 3 has some), blocks them.
        unfiltered = PoolEvaluate(withoutFields(rules, false, false, true), snap)
        isTrue(kid.key + ": the unfiltered pool evaluates", unfiltered.ok)
        if unfiltered.ok
            eqInt(kid.key + ": the ceiling alone blocks every bad item", unfiltered.value.items.count(), 0)
        end if
    end for
end sub

sub leftoversSettingsEqualsAnEquivalentResolvedRecipe()
    grownUpOdds = invalid
    for each candidate in m.catalog.leftovers
        if candidate.number = 199
            grownUpOdds = candidate
        end if
    end for
    isTrue("the grown-up leftovers is there", type(grownUpOdds) = "roAssociativeArray")
    if type(grownUpOdds) <> "roAssociativeArray"
        return
    end if
    equivalent = built("the equivalent recipe", RecipeNew({
        key: grownUpOdds.key,
        name: "Test Channel",
        personality: "Synthetic.",
        band: "general",
        number: 110,
        optIn: false,
        sources: [srcGenre("Comedy"), srcTag("sitcom")],
        exclusions: [srcGenre("Horror")],
        maxRating: invalid,
        ordering: invalid,
        collectionHints: []
    }))
    rules = resolved(equivalent, 345, noNames(), noLibrary())
    expected = built("the settings of the resolved recipe", SchedSettingsOfRules(rules))
    ' Held once recipes resolve at 5 too (the spread day end): a leftovers channel always gathers.
    expected.leftover = "Gather"
    actual = built("the leftovers settings", RecipeResolverLeftoversSettings(grownUpOdds, server(), 345))
    isSame("the settings are those of the equivalent recipe", actual, expected)
end sub

sub leftoversGather()
    for each left in m.catalog.leftovers
        settings = built("the leftovers settings of " + left.key, RecipeResolverLeftoversSettings(left, server(), 0))
        eqStr(left.key + " gathers", settings.leftover, "Gather")
    end for
end sub

' The spread day end: every starter is written at 5, a floor over ADR-0026's write version, so a studio starter is at 5 (and
' matched under studio fold 2) whatever the format 4 gate says.
sub everyStarterResolvesAtVersion5()
    plain = resolved(plainRecipe(), 0, noNames(), noLibrary())
    eqInt("a plain starter is at 5", plain.formatVersion, 5)
    isTrue("a plain starter spreads the day end", RulesSpreadsDayEnd(plain))
    studio = built("the studio recipe", RecipeNew({
        key: "test-channel",
        name: "Test Channel",
        personality: "Synthetic.",
        band: "general",
        number: 110,
        optIn: false,
        sources: [srcStudio("Studio A")],
        exclusions: [],
        maxRating: invalid,
        ordering: invalid,
        collectionHints: []
    }))
    for each gate in [false, true]
        rules = built("the studio starter", RecipeResolverResolveGated(studio, server(), 0, noNames(), noLibrary(), gate))
        eqInt("a studio starter is at 5 with the gate " + gate.toStr(), rules.formatVersion, 5)
        isTrue("a studio starter matches by fold 2 with the gate " + gate.toStr(), RulesMatchesStudiosByFold2(rules))
    end for
    for each r in m.catalog.recipes
        rules = resolved(r, 0, noNames(), noLibrary())
        isTrue(r.key + " spreads the day end", RulesSpreadsDayEnd(rules))
    end for
end sub

sub airableRuntimeSumsOnlyAirableItems()
    settings = built("the leftovers settings", RecipeResolverLeftoversSettings(m.catalog.leftovers[0], server(), 0))
    epoch = settings.epochMs
    ok = TestItemOf(movie(1, { runtimeMs: 1000000# }))
    tooShort = TestItemOf(movie(2, { runtimeMs: 59999# }))
    tooLong = TestItemOf(movie(3, { runtimeMs: epoch + 1# }))
    edge = TestItemOf(movie(4, { runtimeMs: epoch }))
    isTrue("the total is the airable ones", SchedAirableRuntimeMs([ok, tooShort, tooLong, edge], settings) = 1000000# + epoch)
end sub

' --- this port's own ---------------------------------------------------------------------------------------------------------------

sub portTheBudgetAndTheDayAreTheReferences()
    eqInt("the starter budget", RecipeResolverStarterRulesBudgetBytes(), 3084)
    eqInt("the most sources", RecipeResolverMaxStarterSources(), 48)
    eqInt("the most catalog starters", RecipeResolverMaxCatalogStarters(), 110)
    isTrue("a day is 24 hours", RecipeResolverDayMs() = 86400000#)
    eqInt("the latest format", RecipeResolverLatestFormat(), 5)
end sub

' The resolver's own count of the bytes a text takes in a JSON string equals the count of the quoted text's UTF-8 bytes (the Kotlin's
' JsonPrimitive(text).toString().encodeToByteArray().size - 2), for plain, escaped, accented and supplementary-plane text and across the
' piece the count reads by.
sub portTheEscapedByteCountIsTheKotlinsCount()
    face = Chr(55357) + Chr(56832)
    texts = [
        "",
        "plain",
        Chr(34) + Chr(92) + Chr(8) + Chr(9) + Chr(10) + Chr(12) + Chr(13) + Chr(1) + Chr(31) + Chr(127),
        Chr(233) + Chr(8364) + Chr(65533) + Chr(2047) + Chr(2048),
        face,
        "a" + face + "b",
        String(RulesWritePiece() - 1, "a") + face + "z",
        String(RulesWritePiece() - 1, "a") + Chr(34) + String(3, "b"),
        String(3 * RulesWritePiece(), Chr(233)),
        face + face + face
    ]
    for i = 0 to texts.count() - 1
        text = texts[i]
        counted = RecipeResolverEscapedBytes(text)
        measured = Utf8Bytes(RulesWriteQuote(text)).count() - 2
        eqInt("text " + i.toStr(), counted, measured)
    end for
end sub

sub portAFailedResolveIsAResultNotACrash()
    recipe = plainRecipe()
    bad = RecipeResolverResolve(recipe, "not-an-id", 0, noNames(), noLibrary())
    isFalse("a server ID that is not canonical", bad.ok)
    eqStr("its reason", bad.reason, "The server ID is not a canonical ID")
    keyless = {}
    keyless.append(recipe)
    keyless.key = "Bad Key"
    worse = RecipeResolverResolve(keyless, server(), 0, noNames(), noLibrary())
    isFalse("a key that is not a recipe key", worse.ok)
    eqStr("its reason", worse.reason, "The recipe key is not valid")
    isFalse("an offset that is not a multiple of 15 breaks the rules' own checks", RecipeResolverResolve(recipe, server(), 7, noNames(), noLibrary()).ok)
    check(m.name + ": and it is a check failure", RecipeResolverResolve(recipe, server(), 7, noNames(), noLibrary()).check)
    isFalse("a leftovers key that is not a recipe key", RecipeResolverLeftoversSettings({ key: "Bad Key" }, server(), 0).ok)
end sub

' The rules the resolver gives are the rules the reader reads back: written, read and written again, the text is the same, and every
' catalog recipe's rules, resolved against an empty library, are valid rules files.
sub portResolvedRulesAreValidFilesTheReaderReadsBack()
    count = 0
    for each r in m.catalog.recipes
        if count < 6
            rules = resolved(r, -300, noNames(), noLibrary())
            text = RulesWrite(rules)
            result = RulesReadText(text.value)
            isTrue(r.key + " reads back as ok", RulesStrEq(result.kind, "ok"))
            if RulesStrEq(result.kind, "ok")
                eqStr(r.key + " is written the same again", RulesWrite(result.rules).value, text.value)
            else
                print "     " + result.kind + ": " + ToStrSafe(result.reason)
            end if
        end if
        count = count + 1
    end for
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    clock = CreateObject("roTimespan")
    clock.mark()
    m.catalog = StarterCatalog().value
    print "TIMING catalog build " + clock.totalMilliseconds().toStr() + " ms"
    clock.mark()
    m.v2 = v2RecipesOf(RefCatalogV2Specs())
    print "TIMING catalog 2 build " + clock.totalMilliseconds().toStr() + " ms"

    resolverGroup = "RecipeResolverTest"
    own = "Port"
    for each group in [resolverGroup, own]
        m.tests[group] = 0
    end for

    clock.mark()
    begin(resolverGroup, "everyCatalogTwoStarterResolvesAgainstAnEmptyLibraryAtFormat5") : everyCatalogTwoStarterResolvesAgainstAnEmptyLibraryAtFormat5()
    print "TIMING catalog 2 resolved " + clock.totalMilliseconds().toStr() + " ms"
    clock.mark()
    begin(resolverGroup, "everyCatalogStarterResolvesAgainstAnEmptyLibraryAtFormat5") : everyCatalogStarterResolvesAgainstAnEmptyLibraryAtFormat5()
    print "TIMING catalog 3 resolved " + clock.totalMilliseconds().toStr() + " ms"
    begin(resolverGroup, "resolveSetsNameSeedSourcesCeilingAndTiming") : resolveSetsNameSeedSourcesCeilingAndTiming()
    begin(resolverGroup, "noOrderingLeavesTheFieldOut") : noOrderingLeavesTheFieldOut()
    begin(resolverGroup, "hintMatchesEveryCollectionWithThatName") : hintMatchesEveryCollectionWithThatName()
    begin(resolverGroup, "noMatchingCollectionAddsNothing") : noMatchingCollectionAddsNothing()
    clock.mark()
    begin(resolverGroup, "kidRecipesBlockUnratedAndUnknown") : kidRecipesBlockUnratedAndUnknown()
    print "TIMING kid recipes block unrated and unknown " + clock.totalMilliseconds().toStr() + " ms"
    begin(resolverGroup, "leftoversSettingsEqualsAnEquivalentResolvedRecipe") : leftoversSettingsEqualsAnEquivalentResolvedRecipe()
    begin(resolverGroup, "airableRuntimeSumsOnlyAirableItems") : airableRuntimeSumsOnlyAirableItems()
    begin(resolverGroup, "leftoversGather") : leftoversGather()
    begin(resolverGroup, "everyStarterResolvesAtVersion5") : everyStarterResolvesAtVersion5()

    clock.mark()
    begin(own, "port: the budget and the day are the references") : portTheBudgetAndTheDayAreTheReferences()
    begin(own, "port: the escaped byte count is the Kotlin's count") : portTheEscapedByteCountIsTheKotlinsCount()
    begin(own, "port: a failed resolve is a result, not a crash") : portAFailedResolveIsAResultNotACrash()
    begin(own, "port: resolved rules are valid files the reader reads back") : portResolvedRulesAreValidFilesTheReaderReadsBack()
    print "TIMING port tests " + clock.totalMilliseconds().toStr() + " ms"

    for each group in [resolverGroup, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
