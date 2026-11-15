' Headless test for the recipe resolver's themed recipes (issue #7, slice 5): RecipeResolver.bs, LibraryNames.bs and the writer it measures with.
'
' Ported one to one, same names and same data, from the reference's RecipeResolverThemeTest.kt (15 tests) (and Vega's
' recipeResolverTheme.test.ts). The plain recipes' tests (RecipeResolverTest.kt) are in tests/recipeResolver.test.brs; the helpers the two
' share are in tests/resolver.helpers.brs. Each test is a `sub` named for it and is called from main() after begin(group, name), which counts
' it; scripts/test-runner.js asserts the number of tests of each group. The tests after those are this port's own (marked "port:"). The
' Kotlin tests measure the rules with `JsonPrimitive(RulesWriter.write(rules)).toString().encodeToByteArray().size`; fileBytes of the
' helpers quotes the text with RulesWriteQuote and counts its UTF-8 bytes (Utf8Bytes), which is not the code the resolver measures with
' (RecipeResolverEscapedBytes), so the two are checked against each other. Test data is synthetic.

' --- RecipeResolverThemeTest ---------------------------------------------------------------------------------------------------------

function collectionNames() as object
    return namesOf([5, "Box Set 1 Collection", 4, "Box Set 2", 6, "Unrelated"])
end function

function libraryRaw() as object
    film = movie(40, { studios: ["Studio B"], name: "Film 1" })
    other = movie(41, { studios: ["Studio A"] })
    return { items: [film, other], series: [seriesRaw(20, { name: "Show A" })] }
end function

function librarySnapshot() as object
    raw = libraryRaw()
    return TestSnapshotOf(raw.items, raw.series, [])
end function

' themed() of RecipeResolverThemeTest: a general-band curated recipe with a theme.
function themed(theme as object, sources as object, filters as dynamic) as object
    return built("the themed recipe", RecipeNew({
        key: "themed",
        name: "Themed",
        personality: "Synthetic.",
        band: "general",
        number: 120,
        optIn: false,
        sources: sources,
        exclusions: [],
        maxRating: invalid,
        ordering: "curated",
        collectionHints: [],
        filters: filters,
        theme: theme
    }))
end function

function comedy() as object
    return [srcGenre("Comedy")]
end function

' resolve() of the test: the rules of `recipe` against `names` and the library `snap`.
function resolveThemed(recipe as object, names as object, snap as object) as object
    return built("the rules of " + recipe.key, RecipeResolverResolve(recipe, server(), 0, names, LibraryNamesNew(snap, names)))
end function

function plainTheme() as object
    return themeFrom([], [], invalid)
end function

function boxSets() as object
    return anchorFrom("collection", matcherFrom(MatcherPrefix("box set")))
end function

function manyCollections() as object
    pairs = []
    for i = 1 to 300
        pairs.push(&h1000 + i)
        pairs.push("Box Set  Collection")
    end for
    return namesOf(pairs)
end function

sub anchorsAndThemeStudiosBecomeSources()
    theme = themeFrom([
        anchorFrom("collection", matcherFrom(MatcherPrefix("box set"))),
        anchorFrom("title", matcherFrom(MatcherExact("Show A"))),
        anchorFrom("studio", matcherFrom(MatcherExact("Studio A"))),
        anchorFrom("title", matcherFrom(MatcherExact("show a")))
    ], [matcherFrom(MatcherContains("studio b"))], invalid)
    rules = resolveThemed(themed(theme, comedy(), invalid), collectionNames(), librarySnapshot())
    eqList("the sources", keysOfSources(rules.sources), ["genre:Comedy", "collection:" + idOf(4), "collection:" + idOf(5), "series:" + idOf(20), "studio:studio a", "studio:studio b"])
end sub

sub householdCollectionsStayInTheRules()
    theme = themeFrom([anchorFrom("collection", matcherFrom(MatcherExact("box set 2")))], [], invalid)
    rules = resolveThemed(themed(theme, comedy(), invalid), collectionNames(), librarySnapshot())
    eqList("the sources", keysOfSources(rules.sources), ["genre:Comedy", "collection:" + idOf(4)])
end sub

sub aThemedRecipeNeedsFormatThreeIsWrittenAt5AndCurated()
    filters = filtersOf(["Comedy"], ["tag a"])
    rules = resolveThemed(themed(themeFrom([], [], "films"), comedy(), filters), collectionNames(), librarySnapshot())
    eqInt("the required version", RulesRequiredVersion(rules), 3)
    eqInt("the format version", rules.formatVersion, 5)
    eqStr("the ordering mode", RulesOrderingMode(rules), "curated")
    isSame("the filters", rules.filters, filters)
end sub

' ADR-0026 and the spread day end: a starter with a studio source would be written at 3 while the gate is off and at 4 once it has
' passed, and the floor of 5 is over both, so it is at 5 (studio fold 2) either way; so is one without a studio feature.
sub aStudioStarterIsWrittenAt5WhateverTheGate()
    recipe = themed(themeFrom([anchorFrom("studio", matcherFrom(MatcherExact("Studio A")))], [], invalid), comedy(), invalid)
    names = collectionNames()
    library = LibraryNamesNew(librarySnapshot(), names)
    before = built("before the gate", RecipeResolverResolveGated(recipe, server(), 0, names, library, false))
    after = built("after the gate", RecipeResolverResolveGated(recipe, server(), 0, names, library, true))
    hasStudio = false
    for each source in before.sources
        if RulesStrEq(source.kind, "studio")
            hasStudio = true
        end if
    end for
    isTrue("the starter has a studio source", hasStudio)
    eqInt("before the gate", before.formatVersion, 5)
    eqInt("ADR-0026's alone", RulesWriteVersion(before, invalid, false), 3)
    eqInt("after the gate", after.formatVersion, 5)
    isSame("the app's default", resolveThemed(recipe, names, librarySnapshot()), after)
    isSame("the gate changes nothing", after, before)
    plain = themed(themeFrom([], [], "films"), comedy(), invalid)
    plainAfter = built("a plain starter after the gate", RecipeResolverResolveGated(plain, server(), 0, names, library, true))
    eqInt("a starter without a studio feature", plainAfter.formatVersion, 5)
end sub

sub aRecipeThatResolvesToMoreSourcesThanTheBudgetKeepsTheFirstOnesThatFit()
    theme = themeFrom([boxSets()], [], invalid)
    rules = resolveThemed(themed(theme, comedy(), invalid), manyCollections(), librarySnapshot())
    kept = rules.sources.count()
    print "TIMING collection-ID sources that fit the budget: " + kept.toStr()
    isTrue("the byte budget binds before the count: " + kept.toStr(), kept >= 2 and kept < RecipeResolverMaxStarterSources())
    eqStr("the first is the genre", keyOfSource(rules.sources[0]), "genre:Comedy")
    eqStr("the second is the first collection", keyOfSource(rules.sources[1]), "collection:" + idOf(&h1000 + 1))
    eqStr("the last is the last that fits", keyOfSource(rules.sources[kept - 1]), "collection:" + idOf(&h1000 + kept - 1))
    isTrue("the rules fit the budget", fileBytes(rules) <= budget())
    ' One more would not fit: the stop is the budget's, not an early one.
    one = withSources(rules, plusSources(rules.sources, [srcCollection(&h1000 + kept)]))
    isTrue("one more does not fit", fileBytes(one) > budget())
end sub

' `rules` with `sources` (the copy(sources = ...) of the Kotlin tests).
function withSources(rules as object, sources as object) as object
    out = {}
    out.append(rules)
    out.sources = sources
    return out
end function

function dropFirst(list as object, count as integer) as object
    out = []
    for i = count to list.count() - 1
        out.push(list[i])
    end for
    return out
end function

function takeFirst(list as object, count as integer) as object
    out = []
    for i = 0 to count - 1
        out.push(list[i])
    end for
    return out
end function

function padded(text as string, size as integer, fill as string) as string
    return text + string(size - len(text), fill)
end function

function threeDigits(n as integer) as string
    text = n.toStr()
    return string(3 - len(text), "0") + text
end function

sub thirtyCharacterStudioNamesFitTheBudgetAndAreCutBeforeAnchors()
    studios = []
    for i = 1 to 100
        studios.push(srcStudio(padded("Studio " + threeDigits(i) + " ", 30, "x")))
    end for
    theme = themeFrom([boxSets()], [], invalid)
    rules = resolveThemed(themed(theme, plusSources(comedy(), studios), invalid), manyCollections(), librarySnapshot())
    count = 0
    for each source in rules.sources
        if RulesStrEq(source.kind, "studio")
            count = count + 1
        end if
    end for
    print "TIMING 30-character studio sources that fit: " + count.toStr()
    isTrue("the rules fit the budget", fileBytes(rules) <= budget())
    isTrue("at most 48 sources", rules.sources.count() <= RecipeResolverMaxStarterSources())
    eqStr("the first is the genre", keyOfSource(rules.sources[0]), "genre:Comedy")
    ' The recipe's own sources come first and use the budget; the collection anchors after them are cut.
    eqList("the studios are the recipe's own, in order", keysOfSources(dropFirst(rules.sources, 1)), keysOfSources(takeFirst(studios, rules.sources.count() - 1)))
    alone = resolveThemed(themed(plainTheme(), plusSources(comedy(), studios), invalid), collectionNames(), librarySnapshot())
    print "TIMING 30-character studio sources alone: " + (alone.sources.count() - 1).toStr()
    isSame("the same sources without the anchors", rules.sources, alone.sources)
end sub

sub longNonAsciiStudioNamesStillFitTheBudget()
    accent = Chr(233)
    longOnes = []
    for i = 1 to 40
        longOnes.push(srcStudio(string(200, accent) + i.toStr()))
    end for
    rules = resolveThemed(themed(plainTheme(), plusSources(comedy(), longOnes), invalid), collectionNames(), librarySnapshot())
    isTrue("at least one source", rules.sources.count() >= 1)
    bytes = fileBytes(rules)
    if bytes > budget()
        print "     " + bytes.toStr() + " bytes"
    end if
    isTrue("the rules fit the budget", bytes <= budget())
end sub

' Each source is measured on its own: names the file escapes (quotes, backslashes) and non-ASCII still add up to the exact size of the
' whole, so the cut is at the budget and not before it.
sub escapedNamesAreMeasuredSourceBySource()
    odd = []
    for i = 1 to 80
        odd.push(srcStudio(padded("Studio " + Chr(34) + i.toStr() + Chr(34) + " " + Chr(92) + " " + Chr(233), 40, "q")))
    end for
    rules = resolveThemed(themed(plainTheme(), plusSources(comedy(), odd), invalid), collectionNames(), librarySnapshot())
    kept = rules.sources.count()
    isTrue("kept " + kept.toStr() + " of 80", kept >= 2 and kept < odd.count())
    bytes = fileBytes(rules)
    isTrue("the rules fit the budget (" + bytes.toStr() + " bytes)", bytes <= budget())
    one = withSources(rules, plusSources(rules.sources, [odd[kept - 1]]))
    bytesOne = fileBytes(one)
    isTrue("one more does not fit (" + bytesOne.toStr() + " bytes)", bytesOne > budget())
end sub

sub theSourceCountStillBoundsTinySources()
    tiny = []
    for i = 1 to 100
        tiny.push(srcTag("t" + i.toStr()))
    end for
    rules = resolveThemed(themed(plainTheme(), tiny, invalid), collectionNames(), librarySnapshot())
    isTrue("at most 48 sources", rules.sources.count() <= RecipeResolverMaxStarterSources())
    isTrue("the rules fit the budget", fileBytes(rules) <= budget())
end sub

sub anUnthemedRecipeResolvesAsBefore()
    plain = built("the plain recipe", RecipeNew({
        key: "plain",
        name: "Channel plain",
        personality: "Synthetic.",
        band: "general",
        number: 110,
        optIn: false,
        sources: [srcGenre("plain")],
        exclusions: [],
        maxRating: invalid,
        ordering: invalid,
        collectionHints: ["box set 2"]
    }))
    rules = resolveThemed(plain, collectionNames(), librarySnapshot())
    eqInt("the required version", RulesRequiredVersion(rules), 1)
    eqInt("written at the floor", rules.formatVersion, 5)
    eqList("the sources", keysOfSources(rules.sources), keysOfSources(plusSources(plain.sources, [srcCollection(4)])))
    isNone("the ordering", rules.ordering)
    isNone("the filters", rules.filters)
end sub

sub rulesStayPinnedWhileNamesAreUnchanged()
    theme = themeFrom([
        anchorFrom("collection", matcherFrom(MatcherPrefix("box set"))),
        anchorFrom("title", matcherFrom(MatcherContains("a")))
    ], [matcherFrom(MatcherContains("studio"))], invalid)
    recipe = themed(theme, comedy(), invalid)
    flipped = namesOf([6, "Unrelated", 4, "Box Set 2", 5, "Box Set 1 Collection"])
    raw = libraryRaw()
    reversed = TestSnapshotOf([raw.items[1], raw.items[0]], raw.series, [])
    isSame("the same rules", resolveThemed(recipe, collectionNames(), librarySnapshot()), resolveThemed(recipe, flipped, reversed))
end sub

sub aThemedRecipeMustBeCuratedAndHaveNoHints()
    theme = plainTheme()
    base = {
        key: "themed",
        name: "Themed",
        personality: "Synthetic.",
        band: "general",
        number: 120,
        optIn: false,
        sources: comedy(),
        exclusions: [],
        maxRating: invalid,
        ordering: "curated",
        collectionHints: [],
        theme: theme
    }
    isTrue("the base builds", RecipeNew(base).ok)
    shuffled = {}
    shuffled.append(base)
    shuffled.ordering = "shuffle"
    isFalse("a shuffled themed recipe is refused", RecipeNew(shuffled).ok)
    hinted = {}
    hinted.append(base)
    hinted.collectionHints = ["x"]
    isFalse("a themed recipe with hints is refused", RecipeNew(hinted).ok)
end sub

sub themeGenresAndTagsComeFromSourcesThenFilters()
    filters = filtersOf(["Drama", "Comedy"], ["t2", "t1"])
    recipe = themed(plainTheme(), [srcGenre("Comedy"), srcTag("t1"), srcStudio("Studio A"), srcYears(1980, 1989)], filters)
    eqList("the theme genres", recipe.themeGenres, ["Comedy", "Drama"])
    eqList("the theme tags", recipe.themeTags, ["t1", "t2"])
    isTrue("guest only", recipe.guestOnly)
    isTrue("curated", recipe.curated)
end sub

sub anotherSpellingOfAStudioLeavesTheRulesEqual()
    theme = themeFrom([], [matcherFrom(MatcherContains("studio"))], invalid)
    recipe = themed(theme, comedy(), invalid)
    raw = libraryRaw()
    more = TestSnapshotOf(plusSources(raw.items, [movie(42, { studios: ["STUDIO a"] })]), raw.series, [])
    isSame("the same rules", resolveThemed(recipe, collectionNames(), librarySnapshot()), resolveThemed(recipe, collectionNames(), more))
end sub

sub studioSourcesAreUniqueByFoldedName()
    theme = themeFrom([anchorFrom("studio", matcherFrom(MatcherExact("studio a")))], [], invalid)
    rules = resolveThemed(themed(theme, [srcStudio("Studio A")], invalid), collectionNames(), librarySnapshot())
    eqList("the sources", keysOfSources(rules.sources), ["studio:Studio A"])
end sub

sub anchorsSurviveTheCapWhenThemeStudiosOverflowIt()
    items = []
    for i = 1 to 300
        items.push(movie(&h100 + i - 1, { studios: ["Studio " + threeDigits(i)] }))
    end for
    big = TestSnapshotOf(items, [], [])
    anchor = anchorFrom("collection", matcherFrom(MatcherExact("box set 2")))
    theme = themeFrom([anchor], [matcherFrom(MatcherPrefix("studio "))], invalid)
    rules = resolveThemed(themed(theme, comedy(), invalid), collectionNames(), big)
    isTrue("at most 48 sources", rules.sources.count() <= RecipeResolverMaxStarterSources())
    isTrue("the rules fit the budget", fileBytes(rules) <= budget())
    allStudios = true
    for i = 2 to rules.sources.count() - 1
        if not RulesStrEq(rules.sources[i].kind, "studio")
            allStudios = false
        end if
    end for
    isTrue("the anchor first, theme studios after", allStudios)
    eqStr("the anchor is the second source", keyOfSource(rules.sources[1]), "collection:" + idOf(4))
end sub

' --- this port's own ---------------------------------------------------------------------------------------------------------------

' A themed list stops at the 48th distinct source (the only ones that can be kept); a library of thousands of matches changes nothing.
sub portAThemedListStopsAtTheFortyEighthDistinctSource()
    items = []
    for i = 1 to 120
        items.push(movie(&h200 + i, { name: "Film " + threeDigits(i) }))
    end for
    snap = TestSnapshotOf(items, [], [])
    theme = themeFrom([anchorFrom("title", matcherFrom(MatcherPrefix("film")))], [], invalid)
    names = noNames()
    rules = resolveThemed(themed(theme, comedy(), invalid), names, snap)
    isTrue("at most 48 sources", rules.sources.count() <= RecipeResolverMaxStarterSources())
    eqStr("the first title in ID order", keyOfSource(rules.sources[1]), "item:" + idOf(&h201))
    ' The same two sources given twice are one: the second is dropped.
    twice = themed(plainTheme(), [srcTag("x"), srcTag("x"), srcTag("X")], invalid)
    eqList("an equal source is dropped and a source that differs in case is not", keysOfSources(resolveThemed(twice, names, snap).sources), ["tag:x", "tag:X"])
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    themeGroup = "RecipeResolverThemeTest"
    own = "Port"
    for each group in [themeGroup, own]
        m.tests[group] = 0
    end for

    clock = CreateObject("roTimespan")
    clock.mark()
    begin(themeGroup, "anchorsAndThemeStudiosBecomeSources") : anchorsAndThemeStudiosBecomeSources()
    begin(themeGroup, "householdCollectionsStayInTheRules") : householdCollectionsStayInTheRules()
    begin(themeGroup, "aThemedRecipeNeedsFormatThreeIsWrittenAt5AndCurated") : aThemedRecipeNeedsFormatThreeIsWrittenAt5AndCurated()
    begin(themeGroup, "aRecipeThatResolvesToMoreSourcesThanTheBudgetKeepsTheFirstOnesThatFit") : aRecipeThatResolvesToMoreSourcesThanTheBudgetKeepsTheFirstOnesThatFit()
    begin(themeGroup, "thirtyCharacterStudioNamesFitTheBudgetAndAreCutBeforeAnchors") : thirtyCharacterStudioNamesFitTheBudgetAndAreCutBeforeAnchors()
    begin(themeGroup, "longNonAsciiStudioNamesStillFitTheBudget") : longNonAsciiStudioNamesStillFitTheBudget()
    begin(themeGroup, "escapedNamesAreMeasuredSourceBySource") : escapedNamesAreMeasuredSourceBySource()
    begin(themeGroup, "theSourceCountStillBoundsTinySources") : theSourceCountStillBoundsTinySources()
    begin(themeGroup, "anUnthemedRecipeResolvesAsBefore") : anUnthemedRecipeResolvesAsBefore()
    begin(themeGroup, "rulesStayPinnedWhileNamesAreUnchanged") : rulesStayPinnedWhileNamesAreUnchanged()
    begin(themeGroup, "aThemedRecipeMustBeCuratedAndHaveNoHints") : aThemedRecipeMustBeCuratedAndHaveNoHints()
    begin(themeGroup, "themeGenresAndTagsComeFromSourcesThenFilters") : themeGenresAndTagsComeFromSourcesThenFilters()
    begin(themeGroup, "anotherSpellingOfAStudioLeavesTheRulesEqual") : anotherSpellingOfAStudioLeavesTheRulesEqual()
    begin(themeGroup, "studioSourcesAreUniqueByFoldedName") : studioSourcesAreUniqueByFoldedName()
    begin(themeGroup, "anchorsSurviveTheCapWhenThemeStudiosOverflowIt") : anchorsSurviveTheCapWhenThemeStudiosOverflowIt()
    begin(themeGroup, "aStudioStarterIsWrittenAt5WhateverTheGate") : aStudioStarterIsWrittenAt5WhateverTheGate()
    print "TIMING theme tests " + clock.totalMilliseconds().toStr() + " ms"

    begin(own, "port: a themed list stops at the 48th distinct source") : portAThemedListStopsAtTheFortyEighthDistinctSource()

    for each group in [themeGroup, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
