' Headless test for the lineup leaves, Recipe and Theme (issue #7, slice 2): LineupDefaults.bs, TmdbGenres.bs, HouseholdSources.bs,
' Recipe.bs, Theme.bs (NameMatcher, anchors, themes) and CurationTables.bs.
'
' Ported one to one, same names and same data, from Vega's lineupLeaves.test.ts (10 tests: the reference has no Kotlin test of
' LineupDefaults, TmdbGenres or HouseholdSources, and Vega wrote these), recipe.test.ts (9: the Recipe-only tests of the
' reference's StarterCatalogTest.kt and RecipeResolverThemeTest.kt, plus Vega's band cases) and, from the reference's
' NameMatcherTest.kt, all 7 tests (aNullNameMatchesNoTitleAnchor waited on LibraryNames, which slice 5 ported). Each test is a `sub` named for it and is called from main() after begin(group, name), which counts it; scripts/test-runner.js
' asserts the number of tests of each group. The tests after those are this port's own (marked "port:").
'
' The reference's constants, lists, bands, `require` messages and curation tables are read from its Kotlin at test time
' (scripts/gen-vectors.js, generateLineupLeaves: Ref...) and compared with the port's, so a change to the reference shows here.
' Every Kotlin `require` message must also have been seen as a reason in some test (m.seen).
' Test data is synthetic. A reference to the Kotlin text uses the reference's own names (Show A, Box Set 1 Collection).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' One test begins: the group's count goes up and the checks that follow are labelled with its name.
sub begin(group as string, name as string)
    m.name = name
    m.tests[group] = m.tests[group] + 1
end sub

sub isTrue(label as string, value as boolean)
    check(m.name + ": " + label, value)
end sub

sub isFalse(label as string, value as boolean)
    check(m.name + ": " + label, not value)
end sub

sub eqInt(label as string, actual as dynamic, expected as integer)
    ok = false
    if (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger") or (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger")
        ok = actual = expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqStr(label as string, actual as dynamic, expected as string)
    ok = false
    if (type(actual) = "String" or type(actual) = "roString") or (type(actual) = "String" or type(actual) = "roString")
        ok = RulesStrEq(actual, expected)
    end if
    check(m.name + ": " + label, ok)
end sub

sub isNone(label as string, actual as dynamic)
    check(m.name + ": " + label, actual = invalid)
end sub

sub eqList(label as string, actual as dynamic, expected as object)
    ok = false
    if type(actual) = "roArray"
        if actual.count() = expected.count()
            ok = true
            for i = 0 to expected.count() - 1
                if not RulesStrEq(actual[i], expected[i])
                    ok = false
                end if
            end for
        end if
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqRange(label as string, actual as dynamic, first as integer, last as integer)
    ok = false
    if type(actual) = "roAssociativeArray"
        ok = actual.first = first and actual.last = last
    end if
    check(m.name + ": " + label, ok)
end sub

' The text of the code points `codes`, so no source line holds an invisible character.
function chars(codes as object) as string
    text = ""
    for each code in codes
        text = text + chr(code)
    end for
    return text
end function

' A canonical ID made of n in hex, zero padded.
function idOf(n as integer) as string
    digits = "0123456789abcdef"
    text = ""
    rest = n
    while rest > 0
        text = mid(digits, (rest mod 16) + 1, 1) + text
        rest = rest \ 16
    end while
    return string(32 - len(text), "0") + text
end function

' --- result helpers --------------------------------------------------------------------------------------------------------

' A failed constructor with exactly `message` (word for word); the message is remembered as seen.
sub isBad(label as string, result as object, message as string)
    ok = false
    if not result.ok
        ok = RulesStrEq(result.reason, message)
        m.seen.push(result.reason)
    end if
    check(m.name + ": " + label, ok)
end sub

' The value of a constructor that must have worked, or an empty object (the check fails).
function built(label as string, result as object) as object
    check(m.name + ": " + label + " builds", result.ok)
    if not result.ok
        print "     reason: " + result.reason
        return {}
    end if
    return result.value
end function

' --- builders (the sources of RulesSources.bs, the recipes of the tests) -----------------------------------------------------

function srcGenre(name as string) as object
    return { kind: "genre", name: name, extras: [] }
end function

function srcTag(name as string) as object
    return { kind: "tag", name: name, extras: [] }
end function

function srcStudio(name as string) as object
    return { kind: "studio", name: name, extras: [] }
end function

function srcYears(first as integer, last as integer) as object
    return { kind: "yearRange", from: first, to: last, extras: [] }
end function

function srcLibrary() as object
    return { kind: "library", id: string(32, "0"), extras: [] }
end function

function srcCollection(n as integer) as object
    return { kind: "collection", id: idOf(n), extras: [] }
end function

' "kind:text" of each source, for comparing two lists with eqList.
function sourceKeys(sources as object) as object
    out = []
    for each source in sources
        if RulesStrEq(source.kind, "collection")
            out.push("collection:" + source.id)
        else
            out.push(source.kind + ":" + source.name)
        end if
    end for
    return out
end function

function rulesOf(sources as object) as object
    return {
        formatVersion: 3,
        name: invalid,
        seedText: "1",
        sources: sources,
        exclusions: invalid,
        maxRating: invalid,
        ordering: invalid,
        timing: { blockLength: invalid, alignToGrid: invalid, epochHours: invalid, graceHours: invalid, extras: [] },
        filler: invalid,
        filters: invalid,
        extras: []
    }
end function

' The recipe input of `sample()` (recipe.test.ts): general band, number 150, one Comedy genre source; `o` overrides fields.
function sampleInput(o as object) as object
    input = {
        key: "sample",
        name: "Sample",
        personality: "A sample.",
        band: "general",
        number: 150,
        optIn: false,
        sources: [srcGenre("Comedy")],
        exclusions: [],
        maxRating: invalid,
        ordering: invalid,
        collectionHints: []
    }
    for each field in o.keys()
        input[field] = o[field]
    end for
    return input
end function

function sample(o as object) as object
    return RecipeNew(sampleInput(o))
end function

' The themed recipe of `themed()` (recipe.test.ts).
function themed(sources as object, filters as dynamic, ordering as dynamic, hints as object) as object
    studios = built("the theme's studio matcher", MatcherContains("studio"))
    theme = built("the theme", ThemeNew([], [studios], invalid, false))
    return RecipeNew({
        key: "themed",
        name: "Themed",
        personality: "Synthetic.",
        band: "general",
        number: 120,
        optIn: false,
        sources: sources,
        exclusions: [],
        maxRating: invalid,
        ordering: ordering,
        collectionHints: hints,
        filters: filters,
        theme: theme
    })
end function

function filtersOf(genres as dynamic, tags as dynamic) as object
    return { genres: genres, yearFrom: invalid, yearTo: invalid, kind: invalid, tags: tags, studios: invalid, notGenres: invalid, extras: [] }
end function

' =====================================================================================================================
' lineupLeaves.test.ts (10)
' =====================================================================================================================

sub theTunablesAreTheReferences()
    isTrue("MIN_AIRABLE_RUNTIME_MS", LineupMinAirableRuntimeMs() = 43200000#)
    eqInt("CAP", LineupCap(), 52)
    eqStr("DAY_START", LineupDayStart(), "06:00")
    eqRange("CUSTOM_NUMBERS", LineupCustomNumbers(), 600, 899)
end sub

sub aRangeIsInclusiveAtBothEnds()
    custom = LineupCustomNumbers()
    expected = [false, true, true, false]
    probes = [599, 600, 899, 900]
    for i = 0 to 3
        check(m.name + ": custom " + str(probes[i]), LineupInRange(custom, probes[i]) = expected[i])
    end for
end sub

sub holdsThe27NamesInTheReferencesOrderExactlySpelled()
    eqList("the names", TmdbGenres(), [
        "Action", "Adventure", "Animation", "Comedy", "Crime", "Documentary", "Drama", "Family", "Fantasy", "History", "Horror",
        "Music", "Mystery", "Romance", "Science Fiction", "TV Movie", "Thriller", "War", "Western", "Action & Adventure", "Kids",
        "News", "Reality", "Sci-Fi & Fantasy", "Soap", "Talk", "War & Politics"
    ])
    eqInt("27", TmdbGenres().count(), 27)
end sub

sub isMatchedExactlyCaseAndSpellingMatter()
    isTrue("Drama", TmdbIsGenre("Drama"))
    isFalse("drama", TmdbIsGenre("drama"))
    isFalse("Sci-Fi", TmdbIsGenre("Sci-Fi"))
end sub

sub aServersCollectionNameEndsInCollectionOnceFoldedAnyOtherIsHouseholdOnly()
    isTrue("Box Set 2", HouseholdIsOnly("Box Set 2"))
    isFalse("Box Set 1 collection", HouseholdIsOnly("Box Set 1 collection"))
    isFalse("Box Set 1 COLLECTION", HouseholdIsOnly("Box Set 1 COLLECTION"))
    isTrue("Collection", HouseholdIsOnly("Collection"))
    isTrue("MyCollection", HouseholdIsOnly("MyCollection"))
    isTrue("empty", HouseholdIsOnly(""))
end sub

sub withUseMyCollectionsOffHouseholdOnlyCollectionSourcesAreDropped()
    everything = rulesOf([srcGenre("A"), srcCollection(1), srcCollection(2)])
    kept = HouseholdWithout(everything, m.library)
    isTrue("something is kept", type(kept) = "roAssociativeArray")
    if type(kept) = "roAssociativeArray"
        eqList("the sources", sourceKeys(kept.sources), ["genre:A", "collection:" + idOf(1)])
    end if
end sub

sub aCollectionWithNoNameOrOneTheSnapshotLacksIsHousehold()
    isTrue("none", HouseholdIsOnly(invalid))
    unnamed = rulesOf([srcGenre("A"), srcCollection(3), srcCollection(99)])
    kept = HouseholdWithout(unnamed, m.library)
    isTrue("something is kept", type(kept) = "roAssociativeArray")
    if type(kept) = "roAssociativeArray"
        eqList("the sources", sourceKeys(kept.sources), ["genre:A"])
    end if
end sub

sub nothingLeftGivesNullAndNothingDroppedGivesTheSameRules()
    isNone("nothing left", HouseholdWithout(rulesOf([srcCollection(2)]), m.library))
    plain = rulesOf([srcGenre("A")])
    same = HouseholdWithout(plain, m.library)
    plain.probe = 7
    isTrue("the same rules (plain)", type(same) = "roAssociativeArray" and same.lookup("probe") = 7)
    server = rulesOf([srcCollection(1)])
    same = HouseholdWithout(server, m.library)
    server.probe = 7
    isTrue("the same rules (server)", type(same) = "roAssociativeArray" and same.lookup("probe") = 7)
end sub

sub aSourceIdThatIsNotACanonicalIdNamesNoCollectionHousehold()
    odd = rulesOf([{ kind: "collection", id: "not-an-id", extras: [] }])
    isNone("dropped", HouseholdWithout(odd, m.library))
end sub

sub otherFieldsOfTheRulesAreKept()
    everything = rulesOf([srcGenre("A"), srcCollection(2)])
    kept = HouseholdWithout(everything, m.library)
    isTrue("something is kept", type(kept) = "roAssociativeArray")
    if type(kept) = "roAssociativeArray"
        eqInt("formatVersion", kept.formatVersion, 3)
        eqStr("seed", kept.seedText, "1")
        everything.timing.probe = 9
        isTrue("timing is the same object", kept.timing.lookup("probe") = 9)
        isTrue("a copy, not the rules", kept.sources.count() = 1 and everything.sources.count() = 2)
    end if
end sub

' =====================================================================================================================
' recipe.test.ts (9)
' =====================================================================================================================

sub aRecipeNeedsAValidKeyANumberInItsBandAndAPortableSource()
    isBad("Bad Key", sample({ key: "Bad Key" }), "The recipe key is not valid")
    isBad("empty key", sample({ key: "" }), "The recipe key is not valid")
    isBad("number 99", sample({ number: 99 }), "The number is outside the band")
    isBad("no source", sample({ sources: [] }), "A recipe needs a source")
    isBad("a library", sample({ sources: [srcLibrary()] }), "A recipe uses genre, tag, studio, year range")
end sub

sub aRecipeIsKidSafeExactlyWhenItHasACeiling()
    message = "A young-band recipe has a rating ceiling, any other has none"
    isBad("kids, no ceiling", sample({ band: "kids", number: 5, maxRating: invalid }), message)
    isBad("general, PG", sample({ band: "general", number: 150, maxRating: "PG" }), message)
    kid = built("a kid recipe", sample({ band: "kids", number: 5, maxRating: "G" }))
    isTrue("kidSafe", kid.kidSafe)
end sub

sub aKidRecipeCeilingIsOnTheLadderAndNoHigherThanPg()
    for each rating in ["TV-Y", "G", "TV-Y7-FV", "TV-PG", "PG"]
        kid = built(rating, sample({ band: "kids", number: 5, maxRating: rating }))
        eqStr(rating, kid.maxRating, rating)
    end for
    for each rating in ["PG-13", "TV-14", "R", "TV-MA"]
        isBad(rating, sample({ band: "kids", number: 5, maxRating: rating }), "The ceiling is above the band's limit")
    end for
    for each rating in ["pg", "PG-14", ""]
        isBad("[" + rating + "]", sample({ band: "kids", number: 5, maxRating: rating }), "The rating ceiling is not on the ladder")
    end for
end sub

' Catalog 5 (#786): the lower qualifying bar is for grown-up recipes; a kid recipe always has the standard one. The check comes after the
' portable-source one, as in the Kotlin `init` block.
sub aKidRecipeHasTheStandardQualifyingBar()
    isBad("a kid recipe with the niche bar", sample({ band: "kids", number: 5, maxRating: "G", qualifyingBar: "niche" }), "A kid recipe has the standard qualifying bar")
    kid = built("a kid recipe with the standard bar", sample({ band: "kids", number: 5, maxRating: "G", qualifyingBar: "standard" }))
    eqStr("the standard bar", kid.qualifyingBar, "standard")
    eqStr("no bar is the standard one", built("a kid recipe", sample({ band: "kids", number: 5, maxRating: "G" })).qualifyingBar, "standard")
    grownUp = built("a grown-up recipe with the niche bar", sample({ qualifyingBar: "niche" }))
    eqStr("the niche bar", grownUp.qualifyingBar, "niche")
    isBad("an unknown bar", sample({ qualifyingBar: "Niche" }), "A recipe field is missing or of the wrong type: qualifyingBar")
    isBad("a bar that is not text", sample({ qualifyingBar: 6 }), "A recipe field is missing or of the wrong type: qualifyingBar")
    isBad("the portable-source check comes first", sample({ band: "kids", number: 5, maxRating: "G", qualifyingBar: "niche", sources: [{ kind: "collection", id: idOf(1), extras: [] }] }), "A recipe uses genre, tag, studio, year range")
end sub

sub aNonPortableExclusionIsRejected()
    result = RecipeNew(sampleInput({ key: "x", name: "X", personality: "x", exclusions: [srcLibrary()] }))
    isBad("an excluded library", result, "A recipe uses genre, tag, studio, year range")
end sub

sub aThemedRecipeMustBeCuratedAndHaveNoHints()
    isBad("shuffle", themed([srcGenre("Comedy")], invalid, "shuffle", []), "A themed recipe is programmed (curated)")
    isBad("hints", themed([srcGenre("Comedy")], invalid, "curated", ["x"]), "A themed recipe has no collection hints")
end sub

sub themeGenresAndTagsComeFromSourcesThenFilters()
    sources = [srcGenre("Comedy"), srcTag("t1"), srcStudio("Studio A"), srcYears(1980, 1989)]
    recipe = built("the recipe", themed(sources, filtersOf(["Drama", "Comedy"], ["t2", "t1"]), "curated", []))
    eqList("themeGenres", recipe.themeGenres, ["Comedy", "Drama"])
    eqList("themeTags", recipe.themeTags, ["t1", "t2"])
    isTrue("guestOnly", recipe.guestOnly)
    isTrue("curated", recipe.curated)
end sub

sub aPlainRecipeHasNoThemeNoFiltersAndNoGuestOnlySource()
    recipe = built("the recipe", sample({}))
    isNone("theme", recipe.theme)
    isNone("filters", recipe.filters)
    isFalse("guestOnly", recipe.guestOnly)
    isFalse("curated", recipe.curated)
    isFalse("kidSafe", recipe.kidSafe)
    eqList("themeGenres", recipe.themeGenres, ["Comedy"])
    eqList("themeTags", recipe.themeTags, [])
end sub

sub theBandsHoldTheCableStyleNumberRangesAndBandOfFindsThem()
    eqRange("kids", RecipeBandNumbers("kids"), 1, 33)
    eqRange("family", RecipeBandNumbers("family"), 34, 66)
    eqRange("teen", RecipeBandNumbers("teen"), 67, 99)
    eqRange("general", RecipeBandNumbers("general"), 100, 199)
    eqRange("drama", RecipeBandNumbers("drama"), 200, 299)
    eqRange("genre", RecipeBandNumbers("genre"), 300, 399)
    eqRange("world", RecipeBandNumbers("world"), 400, 499)
    eqRange("premium", RecipeBandNumbers("premium"), 500, 599)
    eqRange("seasonal", RecipeBandNumbers("seasonal"), 900, 999)
    eqStr("1", RecipeBandOf(1), "kids")
    eqStr("33", RecipeBandOf(33), "kids")
    eqStr("34", RecipeBandOf(34), "family")
    eqStr("99", RecipeBandOf(99), "teen")
    eqStr("100", RecipeBandOf(100), "general")
    eqStr("599", RecipeBandOf(599), "premium")
    eqStr("900", RecipeBandOf(900), "seasonal")
    isNone("0", RecipeBandOf(0))
    isNone("600", RecipeBandOf(600))
end sub

sub leftoversAreStrictAboutNumberAndCeiling()
    young = "A young band's leftovers need a ceiling within the band's limit"
    ok1 = built("33, PG", LeftoversRecipeNew(leftInput(33, "PG")))
    ok2 = built("199, none", LeftoversRecipeNew(leftInput(199, invalid)))
    eqInt("the number", ok1.number, 33)
    isNone("no ceiling", ok2.maxRating)
    isBad("250", LeftoversRecipeNew(leftInput(250, invalid)), "The number is outside the Kids, Family, Teen and General bands")
    isBad("33, none", LeftoversRecipeNew(leftInput(33, invalid)), young)
    isBad("33, PG-13", LeftoversRecipeNew(leftInput(33, "PG-13")), young)
    isTrue("teen takes TV-14", LeftoversRecipeNew(leftInput(99, "TV-14")).ok)
    isBad("teen over its limit", LeftoversRecipeNew(leftInput(99, "R")), young)
    isBad("33, bogus", LeftoversRecipeNew(leftInput(33, "bogus")), "The rating ceiling is not on the ladder")
    isBad("199, PG", LeftoversRecipeNew(leftInput(199, "PG")), "Grown-up leftovers have no rating ceiling")
    isBad("Bad Key", LeftoversRecipeNew({ key: "Bad Key", name: "L", personality: "l", number: 33, maxRating: "PG" }), "The recipe key is not valid")
end sub

function leftInput(number as integer, rating as dynamic) as object
    return { key: "l", name: "L", personality: "l", number: number, maxRating: rating }
end function

' =====================================================================================================================
' NameMatcherTest.kt (7 of 7)
' =====================================================================================================================

function fold(name as string) as string
    return MatcherFold(name)
end function

function builtMatcher(label as string, result as object) as object
    return built(label, result)
end function

sub exactPrefixContainsAndWordOnFoldedNames()
    isTrue("exact", MatcherMatches(builtMatcher("Show A", MatcherExact("Show A")), fold("SHOW a")))
    isFalse("exact, longer", MatcherMatches(builtMatcher("Show A", MatcherExact("Show A")), fold("Show A 2")))
    isTrue("prefix", MatcherMatches(builtMatcher("Show", MatcherPrefix("Show")), fold("show a")))
    isFalse("prefix, inside", MatcherMatches(builtMatcher("Show", MatcherPrefix("Show")), fold("A show")))
    isTrue("contains", MatcherMatches(builtMatcher("how", MatcherContains("how")), fold("Show A")))
    isFalse("contains, absent", MatcherMatches(builtMatcher("zzz", MatcherContains("zzz")), fold("Show A")))
    padded = builtMatcher("padded", MatcherExact("  Show A" + chr(160)))
    eqStr("folded", padded.folded, "show a")
end sub

sub wordMatchesOnWordBoundariesOfTheFoldedName()
    word = builtMatcher("ABC", MatcherWord("ABC"))
    isTrue("abc", MatcherMatches(word, fold("abc")))
    isTrue("z abc", MatcherMatches(word, fold("z abc")))
    isTrue("the abc-channel", MatcherMatches(word, fold("the abc-channel")))
    isTrue("abcd ABC", MatcherMatches(word, fold("abcd ABC")))
    isFalse("abcd", MatcherMatches(word, fold("abcd")))
    isFalse("zabc", MatcherMatches(word, fold("zabc")))
    isFalse("abc_d", MatcherMatches(word, fold("abc_d")))
end sub

sub aMatcherNeedsAName()
    isBad("two spaces", MatcherContains("  "), "A matcher needs a name")
end sub

' An item with no name (the reference's movie() has none) matches no title anchor: LibraryNames holds no name for it.
sub aNullNameMatchesNoTitleAnchor()
    unnamed = TestItemOf({ id: idOf(1), kind: "movie", libraryId: idOf(160) })
    isNone("the item has no name", unnamed.name)
    names = LibraryNamesNew(TestSnapshotOf([{ id: idOf(1), kind: "movie", libraryId: idOf(160) }], [], []), built("no collection names", CollectionNamesNew([])))
    eqInt("no title matches", LibraryNamesTitles(names, builtMatcher("contains a", MatcherContains("a"))).count(), 0)
end sub

sub aWordMatcherStartsAndEndsWithALetterOrDigit()
    isTrue("ab-c", MatcherMatches(builtMatcher("ab-c", MatcherWord("ab-c")), fold("an ab-c show")))
    message = "A word starts and ends with a letter or digit"
    isBad("-ab", MatcherWord("-ab"), message)
    isBad("ab.", MatcherWord("ab."), message)
end sub

sub everyAnimeTableWordMatchesWholeWordsOnlyAndEveryContainsMatchesInside()
    table = CurationAnimeStudios()
    isTrue("the table builds", type(table) = "roArray")
    if type(table) <> "roArray"
        return
    end if
    sawWord = false
    sawContains = false
    for each matcher in table
        if RulesStrEq(matcher.kind, "word")
            sawWord = true
            isTrue(matcher.folded + " in a phrase", MatcherMatches(matcher, fold("studio " + matcher.folded + " inc")))
            isFalse(matcher.folded + " inside a word", MatcherMatches(matcher, fold("x" + matcher.folded + "y")))
        else if RulesStrEq(matcher.kind, "exact")
            isTrue(matcher.folded + " alone", MatcherMatches(matcher, matcher.folded))
        else if RulesStrEq(matcher.kind, "contains")
            sawContains = true
            isTrue(matcher.folded + " inside", MatcherMatches(matcher, fold("x " + matcher.folded + " y")))
        else
            isTrue("the table holds only Word, Exact and Contains", false)
        end if
    end for
    isTrue("a word matcher", sawWord)
    isTrue("a contains matcher", sawContains)
end sub

sub theCurationTablesVersionIsPinned()
    eqStr("version", CurationVersionName(), "curation-3")
end sub

' =====================================================================================================================
' This port's own tests
' =====================================================================================================================

sub portMatchersCompareByCodePointNeverByEquals()
    exact = builtMatcher("show", MatcherExact("show"))
    isFalse("an unfolded name does not match", MatcherMatches(exact, "SHOW"))
    isFalse("contains is case-sensitive", MatcherMatches(builtMatcher("abc", MatcherContains("abc")), "xABCx"))
    isFalse("prefix is case-sensitive", MatcherMatches(builtMatcher("abc", MatcherPrefix("abc")), "ABCD"))
    isFalse("word is case-sensitive", MatcherMatches(builtMatcher("abc", MatcherWord("abc")), "x ABC y"))
    isTrue("contains, a later candidate", MatcherMatches(builtMatcher("abc", MatcherContains("abc")), "xABCx abc"))
    isTrue("word, a later candidate", MatcherMatches(builtMatcher("abc", MatcherWord("abc")), "abcd xabc abc"))
end sub

sub portMatcherNamesGoThroughTheStudioClean()
    cleaned = builtMatcher("cleaned", MatcherExact(chars([8203, 32]) + "Show" + chr(9) + "A" + chars([160, 65279])))
    eqStr("zero-width and edge spaces go, a tab is a space", cleaned.folded, "show a")
    isBad("only format characters", MatcherExact(chars([8203, 65279, 173])), "A matcher needs a name")
    isBad("only spaces, tabs and no-break spaces", MatcherContains(chars([32, 160, 9, 12288])), "A matcher needs a name")
    isBad("a word of non-ASCII edges", MatcherWord(chars([233]) + "a"), "A word starts and ends with a letter or digit")
end sub

sub portAMatcherThatIsNotOneMatchesNothingAndAnUnknownKindIsRefused()
    isFalse("an empty folded name", MatcherMatches({ kind: "exact", folded: "" }, ""))
    isFalse("an unknown kind", MatcherMatches({ kind: "regex", folded: "a", name: "a" }, "a"))
    isFalse("a missing folded name", MatcherMatches({ kind: "exact" }, "a"))
    result = MatcherOf("Exact", "a")
    isBad("a capital kind", result, "A matcher is exact, prefix, contains or word")
    isTrue("the kinds", MatcherKinds().count() = 4)
end sub

sub portAnchorsAndThemesRefuseWhatKotlinsTypesRuleOut()
    anyOne = builtMatcher("a", MatcherExact("a"))
    isTrue("an anchor", AnchorNew("collection", anyOne).ok)
    isTrue("a title anchor", AnchorNew("title", anyOne).ok)
    isTrue("a studio anchor", AnchorNew("studio", anyOne).ok)
    isFalse("a capital kind", AnchorNew("Studio", anyOne).ok)
    isFalse("a missing matcher", AnchorNew("studio", invalid).ok)
    isFalse("an unbuilt matcher", AnchorNew("studio", { kind: "exact" }).ok)
    anchor = built("anchor", AnchorNew("title", anyOne))
    theme = built("theme", ThemeNew([anchor], [anyOne], "films", true))
    eqStr("format", theme.format, "films")
    isTrue("animeOnly", theme.animeOnly)
    isTrue("one anchor", theme.anchors.count() = 1)
    other = built("short series", ThemeNew([], [], "shortSeries", false))
    eqStr("format", other.format, "shortSeries")
    isNone("no format", built("no format", ThemeNew([], [], invalid, false)).format)
    isFalse("a capital format", ThemeNew([], [], "Films", false).ok)
    isFalse("a number format", ThemeNew([], [], 1, false).ok)
    isFalse("animeOnly text", ThemeNew([], [], invalid, "false").ok)
    isFalse("anchors not a list", ThemeNew(invalid, [], invalid, false).ok)
    isFalse("studios not a list", ThemeNew([], invalid, invalid, false).ok)
    isFalse("a studio that is not a matcher", ThemeNew([], [{ kind: "exact" }], invalid, false).ok)
    isFalse("an anchor that is not one", ThemeNew([{ kind: "title" }], [], invalid, false).ok)
    isFalse("an anchor of a capital kind", ThemeNew([{ kind: "Title", match: anyOne }], [], invalid, false).ok)
    keep = [anchor]
    copied = built("copy", ThemeNew(keep, [], invalid, false))
    keep.push(anchor)
    isTrue("the list is copied", copied.anchors.count() = 1)
end sub

sub portHouseholdNamesAreCleanedBeforeTheSuffixIsRead()
    isFalse("a zero-width space at the end", HouseholdIsOnly("Box Set 1 Collection" + chr(8203)))
    isFalse("a no-break space at the end", HouseholdIsOnly("Box Set 1 Collection" + chr(160)))
    isFalse("a tab for the space", HouseholdIsOnly("Box Set 1" + chr(9) + "Collection"))
    isFalse("a hidden character inside the word", HouseholdIsOnly("Box Set 1 Collec" + chr(8203) + "tion"))
    isTrue("not a collection name", HouseholdIsOnly(7))
    isTrue("shorter than the suffix", HouseholdIsOnly("ion"))
    isTrue("only the suffix without its space", HouseholdIsOnly("collection"))
    isTrue("the clean trims the edge space, so only the word is left", HouseholdIsOnly(" collection"))
    ' The documented limit: NameCleanStudio refuses a name over 1024 characters, so it cannot be a server's.
    isTrue("a name over 1024 characters is household-only", HouseholdIsOnly(string(1100, "x") + " Collection"))
end sub

sub portAnIdThatOnlyDiffersInCaseNamesNoCollection()
    ' idOf(10) is ...0a: its upper-case spelling is ...0A, which an associative array would find by folding case.
    folded = idOf(10)
    shout = left(folded, 31) + "A"
    isTrue("the snapshot holds the lower-case id", m.library.collections.doesExist(idOf(10)))
    isTrue("an associative array finds the capital spelling (the trap)", m.library.collections.doesExist(shout))
    rules = rulesOf([{ kind: "collection", id: shout, extras: [] }])
    isNone("a non-canonical id is household, so dropped", HouseholdWithout(rules, m.library))
    own = rulesOf([{ kind: "collection", id: idOf(10), extras: [] }])
    same = HouseholdWithout(own, m.library)
    isTrue("the canonical id finds the server collection", type(same) = "roAssociativeArray")
end sub

sub portARecipeWithTheWrongShapeIsRefusedBeforeAnyKotlinCheck()
    prefix = "A recipe field is missing or of the wrong type: "
    isBad("key a number", sample({ key: 5 }), prefix + "key")
    isBad("key missing", RecipeNew({ name: "N", personality: "p", band: "general", number: 150, optIn: false, sources: [srcGenre("A")], exclusions: [], maxRating: invalid, ordering: invalid, collectionHints: [] }), prefix + "key")
    isBad("name invalid", sample({ name: invalid }), prefix + "name")
    isBad("personality a list", sample({ personality: [] }), prefix + "personality")
    isBad("a capital band", sample({ band: "General" }), prefix + "band")
    isBad("a band that is not text", sample({ band: 1 }), prefix + "band")
    isBad("number text", sample({ number: "150" }), prefix + "number")
    isBad("number a float", sample({ number: 150.5 }), prefix + "number")
    isBad("optIn text", sample({ optIn: "false" }), prefix + "optIn")
    isBad("sources missing", sample({ sources: invalid }), prefix + "sources")
    isBad("exclusions text", sample({ exclusions: "none" }), prefix + "exclusions")
    isBad("maxRating a number", sample({ band: "kids", number: 5, maxRating: 7 }), prefix + "maxRating")
    isBad("a capital ordering", sample({ ordering: "Curated" }), prefix + "ordering")
    isBad("an unknown ordering", sample({ ordering: "bogus" }), prefix + "ordering")
    isBad("an ordering number", sample({ ordering: 1 }), prefix + "ordering")
    isBad("hints not a list", sample({ collectionHints: "x" }), prefix + "collectionHints")
    isBad("a hint that is not text", sample({ collectionHints: [1] }), prefix + "collectionHints")
    isBad("filters text", sample({ filters: "none" }), prefix + "filters")
    isBad("filters.genres not text", sample({ filters: { genres: [1] } }), prefix + "filters")
    isBad("filters.tags not a list", sample({ filters: { tags: "t" } }), prefix + "filters")
    isBad("theme text", sample({ theme: "none" }), prefix + "theme")
    notSource = "A recipe source is not a source"
    isBad("a source that is text", sample({ sources: ["genre"] }), notSource)
    isBad("a source with no kind", sample({ sources: [{ name: "A" }] }), notSource)
    isBad("a genre with no name", sample({ sources: [{ kind: "genre" }] }), notSource)
    isBad("a tag name that is a number", sample({ sources: [{ kind: "tag", name: 1 }] }), notSource)
    isBad("a year range with no years", sample({ sources: [{ kind: "yearRange", from: 1980 }] }), notSource)
    isBad("a bad exclusion", sample({ exclusions: [5] }), notSource)
    ' the shape comes first: a bad key AND a missing name reports the shape
    isBad("shape before key", sample({ key: "Bad Key", name: 7 }), prefix + "name")
    ' a source kind in another case is not portable (`=` would call it a genre)
    isBad("a capital kind is not portable", sample({ sources: [{ kind: "Genre", name: "A" }] }), "A recipe uses genre, tag, studio, year range")
end sub

sub portTheKotlinChecksRunInTheKotlinOrder()
    ' key before number
    isBad("key then number", sample({ key: "Bad Key", number: 99 }), "The recipe key is not valid")
    ' number before kid-safe
    isBad("number then kid-safe", sample({ band: "kids", number: 150, maxRating: invalid }), "The number is outside the band")
    ' kid-safe before the ladder
    isBad("kid-safe then ladder", sample({ band: "general", number: 150, maxRating: "bogus" }), "A young-band recipe has a rating ceiling, any other has none")
    ' ladder before PG
    isBad("ladder then PG", sample({ band: "kids", number: 5, maxRating: "pg" }), "The rating ceiling is not on the ladder")
    ' PG before sources
    isBad("PG then sources", sample({ band: "kids", number: 5, maxRating: "R", sources: [] }), "The ceiling is above the band's limit")
    isBad("a seasonal recipe with no season", sample({ band: "seasonal", number: 900 }), "A seasonal recipe has a season")
    ' sources before portability
    isBad("sources then portable", sample({ sources: [], exclusions: [srcLibrary()] }), "A recipe needs a source")
    ' portability before the theme
    isBad("portable then theme", themed([srcLibrary()], invalid, "shuffle", ["x"]), "A recipe uses genre, tag, studio, year range")
    ' curated before hints
    isBad("curated then hints", themed([srcGenre("A")], invalid, invalid, ["x"]), "A themed recipe is programmed (curated)")
    ' a library among the sources is refused even beside portable ones
    isBad("a library among genres", sample({ sources: [srcGenre("A"), srcLibrary()] }), "A recipe uses genre, tag, studio, year range")
end sub

sub portTheBuiltRecipeIsWhatWasGiven()
    sources = [srcGenre("Comedy"), srcStudio("Studio A")]
    hints = ["h"]
    recipe = built("recipe", sample({ sources: sources, collectionHints: hints, optIn: true, ordering: "rotation", name: "Alpha" }))
    eqStr("key", recipe.key, "sample")
    eqStr("name", recipe.name, "Alpha")
    eqStr("band", recipe.band, "general")
    eqInt("number", recipe.number, 150)
    isTrue("optIn", recipe.optIn)
    eqStr("ordering", recipe.ordering, "rotation")
    isFalse("not curated", recipe.curated)
    sources.push(srcTag("late"))
    hints.push("late")
    isTrue("the sources are copied", recipe.sources.count() = 2)
    isTrue("the hints are copied", recipe.collectionHints.count() = 1)
    eqList("themeTags", recipe.themeTags, [])
    ' a ceiling in a kids band, at its edges
    first = built("number 1", sample({ band: "kids", number: 1, maxRating: "TV-Y" }))
    last = built("number 33", sample({ band: "kids", number: 33, maxRating: "Approved" }))
    eqInt("first", first.number, 1)
    eqStr("Approved is a ladder name", last.maxRating, "Approved")
    isBad("99 in genre", sample({ band: "genre", number: 399 + 1 }), "The number is outside the band")
    isTrue("399 in genre", sample({ band: "genre", number: 399 }).ok)
    isBad("500 in world", sample({ band: "world", number: 500 }), "The number is outside the band")
    isTrue("every band's first and last number", bandEdgesAreAccepted())
end sub

function bandEdgesAreAccepted() as boolean
    for each name in RecipeBands()
        range = RecipeBandNumbers(name)
        for each number in [range.first, range.last]
            fields = { band: name, number: number }
            if RecipeBandCeilingLimit(name) <> invalid
                fields.maxRating = "G"
            end if
            if RulesStrEq(name, "seasonal")
                fields.season = "christmas"
            end if
            if not sample(fields).ok
                return false
            end if
        end for
    end for
    return true
end function

sub portAYearRangeAndAStudioAreSourcesAndTheDistinctListIsCaseSensitive()
    recipe = built("recipe", sample({ sources: [srcGenre("Comedy"), srcGenre("comedy"), srcGenre("Comedy"), srcYears(1990, 1999), srcStudio("S")], filters: filtersOf(["COMEDY", "comedy"], invalid) }))
    eqList("genres", recipe.themeGenres, ["Comedy", "comedy", "COMEDY"])
    isTrue("guestOnly", recipe.guestOnly)
    only = built("a year range alone", sample({ sources: [srcYears(1990, 1999)] }))
    eqList("no genres", only.themeGenres, [])
    isTrue("guestOnly again", only.guestOnly)
    isTrue("a studio is portable", sample({ sources: [srcStudio("S")], exclusions: [srcTag("t"), srcGenre("g"), srcStudio("s"), srcYears(1, 2)] }).ok)
    isBad("a collection is not", sample({ sources: [srcGenre("A")], exclusions: [srcCollection(1)] }), "A recipe uses genre, tag, studio, year range")
    isBad("a series is not", sample({ sources: [{ kind: "series", id: idOf(1), extras: [] }] }), "A recipe uses genre, tag, studio, year range")
end sub

sub portLeftoversRefuseTheWrongShape()
    prefix = "A recipe field is missing or of the wrong type: "
    isBad("key", LeftoversRecipeNew({ name: "L", personality: "l", number: 99, maxRating: "PG" }), prefix + "key")
    isBad("name", LeftoversRecipeNew({ key: "l", name: 1, personality: "l", number: 99, maxRating: "PG" }), prefix + "name")
    isBad("number", LeftoversRecipeNew({ key: "l", name: "L", personality: "l", number: "99", maxRating: "PG" }), prefix + "number")
    isBad("maxRating", LeftoversRecipeNew({ key: "l", name: "L", personality: "l", number: 99, maxRating: 5 }), prefix + "maxRating")
    isBad("a capital ceiling is not on the ladder", LeftoversRecipeNew(leftInput(150, "pg")), "The rating ceiling is not on the ladder")
    isBad("a ceiling check before the band split", LeftoversRecipeNew(leftInput(5, "tv-y")), "The rating ceiling is not on the ladder")
    left99 = built("number 33, TV-Y7", LeftoversRecipeNew(leftInput(33, "TV-Y7")))
    eqStr("a kids ceiling at PG", left99.maxRating, "TV-Y7")
    isTrue("1 is a kids number", LeftoversRecipeNew(leftInput(1, "G")).ok)
    isTrue("100 is a general number", LeftoversRecipeNew(leftInput(100, invalid)).ok)
    isBad("0", LeftoversRecipeNew(leftInput(0, "G")), "The number is outside the Kids, Family, Teen and General bands")
    isBad("200", LeftoversRecipeNew(leftInput(200, invalid)), "The number is outside the Kids, Family, Teen and General bands")
end sub

sub portTheCurationTablesHoldTheReferencesMatchers()
    anime = CurationAnimeStudios()
    adult = CurationAdultAnimationNetworks()
    isTrue("both build", type(anime) = "roArray" and type(adult) = "roArray")
    if type(anime) <> "roArray" or type(adult) <> "roArray"
        return
    end if
    eqInt("31 anime studios", anime.count(), 31)
    eqInt("6 adult networks", adult.count(), 6)
    sameMatchers("anime", anime, RefAnimeStudios())
    sameMatchers("adult", adult, RefAdultNetworks())
    isTrue("FX matches only as a word", MatcherMatches(adult[2], fold("fx")) and not MatcherMatches(adult[2], fold("fxx")))
    isTrue("FXX", MatcherMatches(adult[3], fold("the FXX channel")))
    isTrue("Netflix inside a name", MatcherMatches(adult[5], fold("Not Netflixed")))
end sub

' `matchers` has the kinds and names of `flat` (kind, name, kind, name...), in order.
sub sameMatchers(label as string, matchers as object, flat as object)
    ok = matchers.count() * 2 = flat.count()
    if ok
        for i = 0 to matchers.count() - 1
            if not RulesStrEq(matchers[i].kind, flat[i * 2]) or not RulesStrEq(matchers[i].name, flat[i * 2 + 1])
                ok = false
                print "     differs at " + flat[i * 2 + 1]
            end if
        end for
    end if
    check(m.name + ": the " + label + " matchers are the reference's", ok)
end sub

' =====================================================================================================================

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}
    m.seen = []

    ' The snapshot of Vega's `library`: three collections, one named "... Collection", one household, one with no name.
    snapshotResult = PoolSnapshotOf([], [], [{ id: idOf(1), name: "Box Set 1 Collection" }, { id: idOf(2), name: "Box Set 2" }, { id: idOf(3) }, { id: idOf(10), name: "Box Set 10 Collection" }])
    if not snapshotResult.ok
        print "FAIL the test snapshot does not build: " + snapshotResult.reason
        m.failed = m.failed + 1
        m.library = { collections: {} }
    else
        m.library = snapshotResult.value
    end if

    leaves = "LineupLeaves"
    recipes = "RecipeTest"
    matchers = "NameMatcherTest"
    own = "Port"
    for each group in [leaves, recipes, matchers, own]
        m.tests[group] = 0
    end for

    begin(leaves, "the tunables are the reference's") : theTunablesAreTheReferences()
    begin(leaves, "a range is inclusive at both ends") : aRangeIsInclusiveAtBothEnds()
    begin(leaves, "holds the 27 names in the reference's order, exactly spelled") : holdsThe27NamesInTheReferencesOrderExactlySpelled()
    begin(leaves, "is matched exactly: case and spelling matter") : isMatchedExactlyCaseAndSpellingMatter()
    begin(leaves, "a server's collection name ends in ' Collection' once folded; any other is household-only") : aServersCollectionNameEndsInCollectionOnceFoldedAnyOtherIsHouseholdOnly()
    begin(leaves, "with 'use my collections' off, household-only collection sources are dropped") : withUseMyCollectionsOffHouseholdOnlyCollectionSourcesAreDropped()
    begin(leaves, "a collection with no name, or one the snapshot lacks, is household") : aCollectionWithNoNameOrOneTheSnapshotLacksIsHousehold()
    begin(leaves, "nothing left gives null, and nothing dropped gives the same rules") : nothingLeftGivesNullAndNothingDroppedGivesTheSameRules()
    begin(leaves, "a source id that is not a canonical id names no collection (household)") : aSourceIdThatIsNotACanonicalIdNamesNoCollectionHousehold()
    begin(leaves, "other fields of the rules are kept") : otherFieldsOfTheRulesAreKept()

    begin(recipes, "aRecipeNeedsAValidKeyANumberInItsBandAndAPortableSource") : aRecipeNeedsAValidKeyANumberInItsBandAndAPortableSource()
    begin(recipes, "aRecipeIsKidSafeExactlyWhenItHasACeiling") : aRecipeIsKidSafeExactlyWhenItHasACeiling()
    begin(recipes, "aKidRecipeCeilingIsOnTheLadderAndNoHigherThanPg") : aKidRecipeCeilingIsOnTheLadderAndNoHigherThanPg()
    begin(recipes, "aKidRecipeHasTheStandardQualifyingBar") : aKidRecipeHasTheStandardQualifyingBar()
    begin(recipes, "aNonPortableExclusionIsRejected") : aNonPortableExclusionIsRejected()
    begin(recipes, "aThemedRecipeMustBeCuratedAndHaveNoHints") : aThemedRecipeMustBeCuratedAndHaveNoHints()
    begin(recipes, "themeGenresAndTagsComeFromSourcesThenFilters") : themeGenresAndTagsComeFromSourcesThenFilters()
    begin(recipes, "a plain recipe has no theme, no filters and no guest-only source") : aPlainRecipeHasNoThemeNoFiltersAndNoGuestOnlySource()
    begin(recipes, "the bands hold the cable-style number ranges and bandOf finds them") : theBandsHoldTheCableStyleNumberRangesAndBandOfFindsThem()
    begin(recipes, "leftoversAreStrictAboutNumberAndCeiling") : leftoversAreStrictAboutNumberAndCeiling()

    begin(matchers, "exactPrefixContainsAndWordOnFoldedNames") : exactPrefixContainsAndWordOnFoldedNames()
    begin(matchers, "wordMatchesOnWordBoundariesOfTheFoldedName") : wordMatchesOnWordBoundariesOfTheFoldedName()
    begin(matchers, "aMatcherNeedsAName") : aMatcherNeedsAName()
    begin(matchers, "aNullNameMatchesNoTitleAnchor") : aNullNameMatchesNoTitleAnchor()
    begin(matchers, "aWordMatcherStartsAndEndsWithALetterOrDigit") : aWordMatcherStartsAndEndsWithALetterOrDigit()
    begin(matchers, "everyAnimeTableWordMatchesWholeWordsOnlyAndEveryContainsMatchesInside") : everyAnimeTableWordMatchesWholeWordsOnlyAndEveryContainsMatchesInside()
    begin(matchers, "theCurationTablesVersionIsPinned") : theCurationTablesVersionIsPinned()

    begin(own, "port: matchers compare by code point, never by =") : portMatchersCompareByCodePointNeverByEquals()
    begin(own, "port: matcher names go through the studio clean") : portMatcherNamesGoThroughTheStudioClean()
    begin(own, "port: a matcher that is not one matches nothing; an unknown kind is refused") : portAMatcherThatIsNotOneMatchesNothingAndAnUnknownKindIsRefused()
    begin(own, "port: anchors and themes refuse what Kotlin's types rule out") : portAnchorsAndThemesRefuseWhatKotlinsTypesRuleOut()
    begin(own, "port: household names are cleaned before the suffix is read") : portHouseholdNamesAreCleanedBeforeTheSuffixIsRead()
    begin(own, "port: an id that only differs in case names no collection") : portAnIdThatOnlyDiffersInCaseNamesNoCollection()
    begin(own, "port: a recipe with the wrong shape is refused before any Kotlin check") : portARecipeWithTheWrongShapeIsRefusedBeforeAnyKotlinCheck()
    begin(own, "port: the Kotlin checks run in the Kotlin order") : portTheKotlinChecksRunInTheKotlinOrder()
    begin(own, "port: the built recipe is what was given") : portTheBuiltRecipeIsWhatWasGiven()
    begin(own, "port: year ranges, studios and the case-sensitive distinct list") : portAYearRangeAndAStudioAreSourcesAndTheDistinctListIsCaseSensitive()
    begin(own, "port: leftovers refuse the wrong shape") : portLeftoversRefuseTheWrongShape()
    begin(own, "port: the curation tables hold the reference's matchers") : portTheCurationTablesHoldTheReferencesMatchers()

    ' The reference's own values, read from its Kotlin at test time, against the port's.
    m.name = "the reference"
    isTrue("MIN_AIRABLE_RUNTIME_MS", RefMinAirableRuntimeMs() = LineupMinAirableRuntimeMs())
    eqInt("CAP", RefCap(), LineupCap())
    eqInt("PLANNER_PICKS", RefPlannerPicks(), LineupPlannerPicks())
    eqInt("KEEPER_COPIES", RefKeeperCopies(), LineupKeeperCopies())
    eqStr("DAY_START", LineupDayStart(), RefDayStart())
    eqRange("CUSTOM_NUMBERS", LineupCustomNumbers(), RefCustomNumbers().first, RefCustomNumbers().last)
    eqInt("27 genres were read", RefTmdbGenres().count(), 27)
    eqList("TMDB_GENRES", TmdbGenres(), RefTmdbGenres())
    eqStr("SERVER_SUFFIX", HouseholdServerSuffix(), RefServerSuffix())
    eqList("band names", RecipeBands(), RefBandNames())
    ranges = RefBandRanges()
    eqInt("9 bands were read", ranges.count(), 9)
    for i = 0 to ranges.count() - 1
        eqRange("band " + RefBandNames()[i], RecipeBandNumbers(RefBandNames()[i]), ranges[i].first, ranges[i].last)
    end for
    eqStr("curation version", CurationVersionName(), RefCurationVersion())
    eqInt("anime studios were read", RefAnimeStudios().count(), 62)
    eqInt("adult networks were read", RefAdultNetworks().count(), 12)
    ' Every message of the reference's `require`s is a reason the tests saw, and every reason seen is the reference's.
    messages = RefRequireMessages()
    eqInt("16 messages were read", messages.count(), 16)
    for each message in messages
        isTrue("the port gives: " + message, RulesNameIn(message, m.seen))
    end for
    ports = 0
    for each reason in m.seen
        if not RulesNameIn(reason, messages)
            ports = ports + 1
            isTrue("a port reason is the port's own: " + reason, left(reason, 9) = "A recipe " or left(reason, 9) = "A matcher")
        end if
    end for
    isTrue("the port's own reasons were seen", ports > 0)

    for each group in [leaves, recipes, matchers, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
