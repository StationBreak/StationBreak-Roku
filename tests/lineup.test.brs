' Headless test for the lineup model, the library names, the kid status and the leftovers pool (issue #7, slice 5): Lineup.bs,
' LineupDay.bs, CollectionNames.bs, LibraryNames.bs, KidStatus.bs and Leftovers.bs.
'
' Ported one to one, same names and same data, from the reference's LineupTest.kt (3 tests), LineupDayTest.kt (5), LibraryNamesTest.kt
' (3), KidStatusTest.kt (9) and LeftoversTest.kt (11), with the reference's test support (Snapshots.kt: idOf, movie, episode, series,
' snapshot; TestCatalog.kt: SERVER, USER, NO_NAMES, NO_LIBRARY, recipeOf, nextDayStart, DAY_MS). Each test is a `sub` named for it and is
' called from main() after begin(group, name), which counts it; scripts/test-runner.js asserts the number of tests of each group. The
' tests after those are this port's own (marked "port:"): the shape and fail-closed behaviour BrightScript needs where Kotlin's types
' decide. NameMatcherTest.aNullNameMatchesNoTitleAnchor, which waited on LibraryNames, is in tests/lineupleaves.test.brs with its group.
'
' The Kotlin tests compare data classes with `assertEquals`; here `sameValue` compares two values deeply (text by code point). A Kotlin
' `assertFailsWith<IllegalArgumentException>` is a constructor that does not return ok. Test data is synthetic.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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
    if not ok
        print "     got: " + ToStrSafe(actual) + " expected: " + expected
    end if
    check(m.name + ": " + label, ok)
end sub

function ToStrSafe(value as dynamic) as string
    if (type(value) = "String" or type(value) = "roString") or (type(value) = "String" or type(value) = "roString")
        return value
    end if
    return "<" + type(value) + ">"
end function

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
    if not ok
        print "     list differs: " + JoinText(actual) + " | expected " + JoinText(expected)
    end if
    check(m.name + ": " + label, ok)
end sub

function JoinText(list as dynamic) as string
    if type(list) <> "roArray"
        return "<" + type(list) + ">"
    end if
    out = ""
    for each item in list
        out = out + ToStrSafe(item) + ","
    end for
    return out
end function

' The same members, whatever the order (a Kotlin Set).
sub eqSet(label as string, actual as dynamic, expected as object)
    ok = false
    if type(actual) = "roArray"
        ok = actual.count() = expected.count()
        for each item in actual
            if not RulesNameIn(item, expected)
                ok = false
            end if
        end for
        for each item in expected
            if not RulesNameIn(item, actual)
                ok = false
            end if
        end for
    end if
    if not ok
        print "     set differs: " + JoinText(actual) + " | expected " + JoinText(expected)
    end if
    check(m.name + ": " + label, ok)
end sub

' Two values equal all the way down: text by code point, lists in order, objects by key (a Kotlin data class's `equals`).
function sameValue(a as dynamic, b as dynamic) as boolean
    ta = type(a)
    tb = type(b)
    if ta = "Invalid" or tb = "Invalid"
        return ta = tb
    end if
    if ta = "String" or ta = "roString"
        if tb <> "String" and tb <> "roString"
            return false
        end if
        return RulesStrEq(a, b)
    end if
    if ta = "roArray"
        if tb <> "roArray"
            return false
        end if
        if a.count() <> b.count()
            return false
        end if
        for i = 0 to a.count() - 1
            if not sameValue(a[i], b[i])
                return false
            end if
        end for
        return true
    end if
    if ta = "roAssociativeArray"
        if tb <> "roAssociativeArray"
            return false
        end if
        if a.count() <> b.count()
            return false
        end if
        for each key in a
            if not b.doesExist(key)
                return false
            end if
            if not sameValue(a[key], b[key])
                return false
            end if
        end for
        return true
    end if
    if ta = "Boolean" or ta = "roBoolean"
        if tb <> "Boolean" and tb <> "roBoolean"
            return false
        end if
        return a = b
    end if
    if tb = "roArray" or tb = "roAssociativeArray" or tb = "String" or tb = "roString" or tb = "Boolean" or tb = "roBoolean"
        return false
    end if
    return a = b
end function

sub isSame(label as string, actual as dynamic, expected as dynamic)
    check(m.name + ": " + label, sameValue(actual, expected))
end sub

' A failed constructor with exactly `message` (word for word).
sub isBad(label as string, result as object, message as string)
    ok = false
    if not result.ok
        ok = RulesStrEq(result.reason, message)
        if not ok
            print "     reason: " + result.reason
        end if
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

' --- the reference's test support -------------------------------------------------------------------------------------------------

' A canonical ID made of n in hex, zero padded (idOf of Snapshots.kt).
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

function serverId() as string
    return idOf(&h5E)
end function

function userId() as string
    return idOf(&h5F)
end function

function dayMs() as double
    return 86400000#
end function

' The first broadcast-day start (06:00 at offset 0) after t (nextDayStart of TestCatalog.kt).
function nextDayStart(t as double) as double
    startMs = 21600000#
    return (Int((t - startMs) / dayMs()) + 1) * dayMs() + startMs
end function

function noNames() as object
    return built("no collection names", CollectionNamesNew([]))
end function

' A library that holds no names: what a recipe without a theme resolves against.
function noLibrary() as object
    return LibraryNamesNew(snapshotOf([], [], []), noNames())
end function

' The snapshot of raw items, series and collections (movie(), episode() and series() build the raw ones).
function snapshotOf(items as object, seriesList as object, collections as object) as object
    return TestSnapshotOf(items, seriesList, collections)
end function

' A raw movie of the reference's movie(): the library 0xA0, no rating and no lists unless given in `o`. A key of `o` that is not set
' is left out.
function movie(n as integer, o as object) as object
    item = { id: idOf(n), kind: "movie", libraryId: idOf(&hA0), genres: [], tags: [], studios: [] }
    item.append(o)
    return item
end function

function episode(n as integer, seriesN as integer, o as object) as object
    item = { id: idOf(n), kind: "episode", libraryId: idOf(&hA0), seriesId: idOf(seriesN), genres: [], tags: [], studios: [] }
    item.append(o)
    return item
end function

function seriesOf(n as integer, o as object) as object
    entry = { id: idOf(n), genres: [], tags: [], studios: [] }
    entry.append(o)
    return entry
end function

function idsOf(items as object) as object
    out = []
    for each entry in items
        out.push(entry.id)
    end for
    return out
end function

function idList(numbers as object) as object
    out = []
    for each n in numbers
        out.push(idOf(n))
    end for
    return out
end function

function claimedOf(numbers as object) as object
    out = {}
    for each n in numbers
        out[idOf(n)] = true
    end for
    return out
end function

' The recipe of recipeOf() of TestCatalog.kt: a recipe whose one source is the genre named key, in the band its number is in. Kids
' recipes get a G ceiling.
function recipeOf(key as string, number as integer, hints as object) as object
    band = RecipeBandOf(number)
    maxRating = invalid
    if RulesStrEq(band, "kids")
        maxRating = "G"
    end if
    return built("recipe " + key, RecipeNew({
        key: key,
        name: "Channel " + key,
        personality: "Synthetic.",
        band: band,
        number: number,
        optIn: false,
        sources: [{ kind: "genre", name: key, extras: [] }],
        exclusions: [],
        maxRating: maxRating,
        ordering: invalid,
        collectionHints: hints
    }))
end function

' Rules of the reference's rules() builder: version 1, no name, seed 0, the given sources, a timing of defaults.
function rulesOf(sources as object) as object
    return {
        formatVersion: 1,
        name: invalid,
        seed: ParseSeed("0"),
        seedText: "0",
        sources: sources,
        exclusions: invalid,
        maxRating: invalid,
        ordering: invalid,
        timing: {
            blockLength: invalid,
            alignToGrid: invalid,
            epochHours: invalid,
            graceHours: invalid,
            gridMinutes: invalid,
            minRuntimeSeconds: invalid,
            broadcastDay: { utcOffsetMinutes: 0, start: invalid, extras: [] },
            extras: []
        },
        filler: invalid,
        filters: invalid,
        extras: []
    }
end function

function genreSource(name as string) as object
    return { kind: "genre", name: name, extras: [] }
end function

' `rules` with the format version and ordering mode given, the copy(...) of the reference's tests.
function programmedRules(sources as object) as object
    rules = rulesOf(sources)
    rules.formatVersion = 3
    rules.ordering = { mode: "curated", caps: invalid, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [] }
    return rules
end function

function builtMatcher(label as string, result as object) as object
    return built(label, result)
end function

' --- channels ----------------------------------------------------------------------------------------------------------------------

function leftoversSource(key as string, maxRating as dynamic) as object
    return built("leftovers " + key, LineupLeftoversNew(key, maxRating))
end function

function starterSourceOf(key as string, edited as boolean, rules as object) as object
    return built("starter " + key, LineupStarterNew({ recipeKey: key, edited: edited, rules: rules }))
end function

function customSourceOf(rules as object) as object
    return built("custom source", LineupCustomNew(rules))
end function

' The channel of LineupTest.channel(): the leftovers source "odds", on since 0, in the state given.
function plainChannel(id as string, number as dynamic, state as string, byUser as dynamic) as object
    return built("channel " + id, LineupChannelNew({
        id: id,
        defaultNumber: number,
        numberOverride: byUser,
        nameOverride: invalid,
        state: state,
        source: leftoversSource("odds", invalid),
        onSinceMs: 0#
    }))
end function

function channelOf(id as string, number as dynamic, source as object, onSince as double) as object
    return built("channel " + id, LineupChannelNew({
        id: id,
        defaultNumber: number,
        numberOverride: invalid,
        nameOverride: invalid,
        state: "on",
        source: source,
        onSinceMs: onSince
    }))
end function

function lineupInput(channels as object) as object
    return { serverId: serverId(), userId: userId(), catalogVersion: 1, utcOffsetMinutes: -300, finalised: true, channels: channels }
end function

' --- LineupTest --------------------------------------------------------------------------------------------------------------------

sub ofOrNullGivesTheLineupWhenItHoldsTogether()
    channels = [
        plainChannel("a", 1, "on", invalid),
        plainChannel("b", 2, "on", 7),
        plainChannel("c", invalid, "shelf", invalid),
        plainChannel("d", invalid, "userHidden", invalid)
    ]
    isSame("built equals checked", built("the lineup", LineupNew(lineupInput(channels))), LineupOfOrNull(lineupInput(channels)))
    isSame("built equals checked (empty)", built("the empty lineup", LineupNew(lineupInput([]))), LineupOfOrNull(lineupInput([])))
    isTrue("the lineup is there", type(LineupOfOrNull(lineupInput(channels))) = "roAssociativeArray")
end sub

sub ofOrNullGivesNullWhereTheConstructorThrows()
    broken = [
        { what: "duplicate IDs", channels: [plainChannel("a", 1, "on", invalid), plainChannel("a", 2, "on", invalid)] },
        { what: "duplicate default numbers", channels: [plainChannel("a", 1, "on", invalid), plainChannel("b", 1, "shelf", invalid)] },
        { what: "an override on another number", channels: [plainChannel("a", 1, "on", invalid), plainChannel("b", 2, "on", 1)] },
        { what: "a switched-on channel without a number", channels: [plainChannel("a", invalid, "on", invalid)] }
    ]
    for each entry in broken
        isNone(entry.what + ": ofOrNull", LineupOfOrNull(lineupInput(entry.channels)))
        isFalse(entry.what + ": the constructor fails", LineupNew(lineupInput(entry.channels)).ok)
    end for
end sub

sub aLeftoversCeilingIsOnTheLadder()
    isNone("no ceiling", leftoversSource("odds", invalid).maxRating)
    eqStr("PG", leftoversSource("kids-odds", "PG").maxRating, "PG")
    isFalse("PG-14 is not on the ladder", LineupLeftoversNew("kids-odds", "PG-14").ok)
    isFalse("pg is not on the ladder", LineupLeftoversNew("kids-odds", "pg").ok)
end sub

' --- LineupDayTest -----------------------------------------------------------------------------------------------------------------

function noon() as double
    return 12# * 3600000#
end function

function boundary() as double
    return nextDayStart(noon())
end function

function today() as object
    return built("today", LineupDayEndingAt(boundary()))
end function

function tomorrow() as object
    return built("tomorrow", LineupDayStartingAt(boundary()))
end function

function dayKeys() as object
    return ["alpha", "bravo"]
end function

' starter() of LineupDayTest: the channel of recipe `key`, at number 110, on, with `source` (programmed rules unless given).
function dayStarter(key as string, onSince as double, leavesAt as dynamic, source as object) as object
    return built("channel " + key, LineupChannelNew({
        id: LineupStarterId(key),
        defaultNumber: 110,
        numberOverride: invalid,
        nameOverride: invalid,
        state: "on",
        source: source,
        onSinceMs: onSince,
        chosenByViewer: false,
        leavesAtMs: leavesAt
    }))
end function

function programmedStarter(key as string, edited as boolean) as object
    return starterSourceOf(key, edited, programmedRules([genreSource("alpha")]))
end function

sub theLineupsDaysMeetAtTheBoundary()
    isTrue("today ends at the boundary", today().endMs = boundary())
    isTrue("tomorrow starts at the boundary", tomorrow().startMs = boundary())
    isTrue("a day is DAY_MS long", today().endMs - today().startMs = dayMs())
    isTrue("today starts a day before", boundary() - dayMs() = today().startMs)
end sub

sub aSwitchOnForTheBoundaryStartsAfterTodayAndNotAfterTomorrow()
    planned = dayStarter("alpha", boundary(), invalid, programmedStarter("alpha", false))
    isTrue("planned starts after today", LineupStartsAfter(planned, today()))
    isFalse("planned does not start after tomorrow", LineupStartsAfter(planned, tomorrow()))
    isFalse("planned is not on the air today", LineupIsOnAirOn(planned, today()))
    isTrue("planned is on the air tomorrow", LineupIsOnAirOn(planned, tomorrow()))
    ' A viewer's switch-on in the middle of today is on the air today, whatever moment of today is asked about.
    viewers = dayStarter("alpha", noon() + 60000#, invalid, programmedStarter("alpha", false))
    isFalse("the viewer's switch-on does not start after today", LineupStartsAfter(viewers, today()))
    isTrue("the viewer's switch-on is on the air today", LineupIsOnAirOn(viewers, today()))
end sub

sub aChannelLeavingAtTheBoundaryIsOnTheAirTodayAndNotTomorrow()
    leaving = dayStarter("alpha", 0#, boundary(), programmedStarter("alpha", false))
    isFalse("it has not left by today", LineupLeavesBy(leaving, today()))
    isTrue("it has left by tomorrow", LineupLeavesBy(leaving, tomorrow()))
    isTrue("it is on the air today", LineupIsOnAirOn(leaving, today()))
    isFalse("it is not on the air tomorrow", LineupIsOnAirOn(leaving, tomorrow()))
    isFalse("one that does not leave", LineupLeavesBy(dayStarter("alpha", 0#, invalid, programmedStarter("alpha", false)), tomorrow()))
end sub

sub curatedOnADayFollowsTheRulesForThatDayAndTheCatalog()
    isTrue("alpha is curated", LineupIsCuratedOn(dayStarter("alpha", 0#, invalid, programmedStarter("alpha", false)), today().startMs, dayKeys()))
    isFalse("an edited starter", LineupIsCuratedOn(dayStarter("alpha", 0#, invalid, programmedStarter("alpha", true)), today().startMs, dayKeys()))
    isFalse("a recipe no longer in the catalog", LineupIsCuratedOn(dayStarter("gone", 0#, invalid, programmedStarter("gone", false)), today().startMs, dayKeys()))
    plainStarter = dayStarter("alpha", 0#, invalid, starterSourceOf("alpha", false, rulesOf([genreSource("alpha")])))
    isFalse("rules not in the curated order", LineupIsCuratedOn(plainStarter, today().startMs, dayKeys()))
    ' Programmed rules waiting for the boundary: curated from tomorrow only.
    swapping = built("the swapping starter", LineupStarterWithPrevious(programmedStarter("alpha", false), rulesOf([genreSource("alpha")]), boundary()))
    waiting = dayStarter("alpha", 0#, invalid, swapping)
    isFalse("waiting is not curated today", LineupIsCuratedOn(waiting, today().startMs, dayKeys()))
    isTrue("waiting is curated tomorrow", LineupIsCuratedOn(waiting, tomorrow().startMs, dayKeys()))
end sub

sub theCuratedOnSetOfADay()
    custom = built("the custom channel", LineupChannelNew({
        id: "custom:1",
        defaultNumber: invalid,
        numberOverride: 610,
        nameOverride: invalid,
        state: "on",
        source: customSourceOf(programmedRules([genreSource("alpha")])),
        onSinceMs: 0#
    }))
    bravo = built("bravo", LineupChannelWith(dayStarter("bravo", boundary(), invalid, programmedStarter("bravo", false)), { defaultNumber: 120 }))
    input = lineupInput([dayStarter("alpha", 0#, boundary(), programmedStarter("alpha", false)), bravo, custom])
    input.serverId = serverId()
    input.catalogVersion = 3
    input.utcOffsetMinutes = 0
    lineup = built("the lineup", LineupNew(input))
    eqSet("today", LineupCuratedOn(lineup, today(), dayKeys()), [LineupStarterId("alpha")])
    eqSet("tomorrow", LineupCuratedOn(lineup, tomorrow(), dayKeys()), [LineupStarterId("bravo")])
end sub

' --- LibraryNamesTest ------------------------------------------------------------------------------------------------------------------

function namedRaw(item as object, name as string) as object
    out = {}
    out.append(item)
    out.name = name
    return out
end function

function collectionNamesOf(pairs as object) as object
    entries = []
    for i = 0 to pairs.count() - 1 step 2
        entries.push({ id: idOf(pairs[i]), name: pairs[i + 1] })
    end for
    return built("the collection names", CollectionNamesNew(entries))
end function

' The sources as "kind:id" text, to compare lists of them.
function sourceKeys(sources as object) as object
    out = []
    for each source in sources
        out.push(source.kind + ":" + source.id)
    end for
    return out
end function

sub studiosAreDistinctAndSorted()
    items = [
        movie(1, { studios: ["Studio B", "studio a"] }),
        movie(2, { studios: ["STUDIO B", "Other"] }),
        movie(3, { studios: [" Studio A "] })
    ]
    withSeries = snapshotOf(items, [seriesOf(9, { studios: ["Studio C"] })], [])
    names = LibraryNamesNew(withSeries, noNames())
    contains = builtMatcher("contains studio", MatcherContains("studio"))
    eqList("studios that contain studio", LibraryNamesStudios(names, contains), ["studio a", "studio b", "studio c"])
    eqList("the word studio b", LibraryNamesStudios(names, builtMatcher("word studio b", MatcherWord("studio b"))), ["studio b"])
    flipped = snapshotOf([items[2], items[1], items[0]], [seriesOf(9, { studios: ["Studio C"] })], [])
    reversed = LibraryNamesNew(flipped, noNames())
    isSame("the same in any order", LibraryNamesStudios(names, contains), LibraryNamesStudios(reversed, contains))
end sub

sub titlesGiveSeriesAndItemSources()
    show = seriesOf(20, { name: "Show A" })
    items = [
        namedRaw(movie(31, {}), "Film 1"),
        namedRaw(movie(30, {}), "Show A: The Film"),
        namedRaw(episode(32, 20, {}), "Show A")
    ]
    names = LibraryNamesNew(snapshotOf(items, [show], []), noNames())
    eqList("the prefix show a", sourceKeys(LibraryNamesTitles(names, builtMatcher("prefix show a", MatcherPrefix("show a")))), ["series:" + idOf(20), "item:" + idOf(30)])
    eqList("the exact film 1", sourceKeys(LibraryNamesTitles(names, builtMatcher("exact film 1", MatcherExact("film 1")))), ["item:" + idOf(31)])
end sub

sub collectionsAreAscending()
    named = collectionNamesOf([7, "Box Set 1 Collection", 3, "box set 2", 5, "Other Collection"])
    names = LibraryNamesNew(snapshotOf([], [], []), named)
    eqList("the prefix Box Set", LibraryNamesCollections(names, builtMatcher("prefix Box Set", MatcherPrefix("Box Set"))), [idOf(3), idOf(7)])
end sub

' --- KidStatusTest ------------------------------------------------------------------------------------------------------------------

function kidKey() as string
    return StarterCatalog().value.everKidSafeKeys[0]
end function

' channel() of KidStatusTest: id "c-<number>", on since 0.
function kidChannel(number as dynamic, source as object) as object
    id = "c-null"
    if (type(number) = "Integer" or type(number) = "roInt" or type(number) = "roInteger")
        id = "c-" + number.toStr()
    end if
    return built("channel " + id, LineupChannelNew({
        id: id,
        defaultNumber: number,
        numberOverride: invalid,
        nameOverride: invalid,
        state: "on",
        source: source,
        onSinceMs: 0#
    }))
end function

function kidRulesOf(key as string) as object
    return built("the rules of " + key, RecipeResolverResolve(recipeOf(key, 110, []), serverId(), 0, noNames(), noLibrary()))
end function

function kidStarter(key as string, number as integer, edited as boolean) as object
    return kidChannel(number, starterSourceOf(key, edited, kidRulesOf(key)))
end function

function lineupOf(channels as object) as object
    input = lineupInput(channels)
    input.utcOffsetMinutes = 0
    return built("the lineup", LineupNew(input))
end function

sub aKidRecipeIsKidsOnlyAndAnyOtherRecipeIsGrownUp()
    eqStr("tots", KidStatusPolicyOfRecipe(recipeOf("tots", 10, [])), PoolPolicyKidsOnly())
    eqStr("alpha", KidStatusPolicyOfRecipe(recipeOf("alpha", 110, [])), PoolPolicyGrownUp())
end sub

sub aKidStarterIsKidsOnly()
    eqStr("tots", KidStatusBasePolicyOf(kidStarter("tots", 10, false)), PoolPolicyKidsOnly())
    eqStr("an ever kid-safe key in the general band", KidStatusBasePolicyOf(kidStarter(kidKey(), 150, false)), PoolPolicyKidsOnly())
end sub

sub aGrownUpStarterIsGrownUpEditedOrNot()
    eqStr("alpha", KidStatusBasePolicyOf(kidStarter("alpha", 110, false)), PoolPolicyGrownUp())
    eqStr("alpha, edited", KidStatusBasePolicyOf(kidStarter("alpha", 110, true)), PoolPolicyGrownUp())
end sub

sub aCustomChannelIsCustomOutsideTheKidsBandAndKidsOnlyInsideIt()
    rules = kidRulesOf("alpha")
    eqStr("outside the kids band", KidStatusBasePolicyOf(kidChannel(150, customSourceOf(rules))), PoolPolicyCustom())
    eqStr("inside the kids band", KidStatusBasePolicyOf(kidChannel(20, customSourceOf(rules))), PoolPolicyKidsOnly())
end sub

sub theKidsLeftoversIsKidsOnlyAndTheGrownUpLeftoversIsGrownUp()
    kids = kidChannel(99, leftoversSource("kids-odds-and-ends", "PG"))
    odds = kidChannel(199, leftoversSource("odds-and-ends", invalid))
    eqStr("the kids leftovers", KidStatusBasePolicyOf(kids), PoolPolicyKidsOnly())
    eqStr("the grown-up leftovers", KidStatusBasePolicyOf(odds), PoolPolicyGrownUp())
end sub

sub theGrownUpLeftoversIsCustomUnlessAKidLeftoversIsOnInTheLineup()
    kids = kidChannel(99, leftoversSource("kids-odds-and-ends", "PG"))
    odds = kidChannel(199, leftoversSource("odds-and-ends", invalid))
    alpha = kidStarter("alpha", 110, false)
    eqStr("with the kids leftovers on", KidStatusPolicyOfChannel(odds, lineupOf([kids, odds])), PoolPolicyGrownUp())
    eqStr("without it", KidStatusPolicyOfChannel(odds, lineupOf([odds])), PoolPolicyCustom())
    for each state in ["shelf", "userHidden"]
        off = built("kids " + state, LineupChannelWith(kids, { state: state }))
        eqStr("the kids leftovers " + state, KidStatusPolicyOfChannel(odds, lineupOf([off, odds])), PoolPolicyCustom())
    end for
    ' Everything else is as without a lineup.
    eqStr("a grown-up starter", KidStatusPolicyOfChannel(alpha, lineupOf([alpha, odds])), PoolPolicyGrownUp())
    eqStr("the kids leftovers itself", KidStatusPolicyOfChannel(kids, lineupOf([kids, odds])), PoolPolicyKidsOnly())
end sub

sub aKidLeftoversThatStartsAfterTheDayIsOffForThatDaysPolicy()
    day = built("the day", LineupDayNew(0#, 1000#))
    kids = kidChannel(99, leftoversSource("kids-odds-and-ends", "PG"))
    odds = kidChannel(199, leftoversSource("odds-and-ends", invalid))
    starting = built("the starting kids", LineupChannelWith(kids, { onSinceMs: day.endMs }))
    ' Starting later: off today (open), on from its boundary; started: on.
    eqStr("starting later is off today", KidStatusPolicyOfChannelOn(odds, lineupOf([starting, odds]), day), PoolPolicyCustom())
    following = built("the next day", LineupDayStartingAt(day.endMs))
    eqStr("on from its boundary", KidStatusPolicyOfChannelOn(odds, lineupOf([starting, odds]), following), PoolPolicyGrownUp())
    eqStr("started is on", KidStatusPolicyOfChannelOn(odds, lineupOf([kids, odds]), day), PoolPolicyGrownUp())
    ' The channel's own and a starter's policy do not depend on the day; the day-less one still counts it as on.
    eqStr("its own policy", KidStatusPolicyOfChannelOn(starting, lineupOf([starting, odds]), day), PoolPolicyKidsOnly())
    eqStr("the day-less one counts it as on", KidStatusPolicyOfChannel(odds, lineupOf([starting, odds])), PoolPolicyGrownUp())
end sub

sub aLeftoversChannelCannotLeaveSoOnlyStartingTakesAKidLeftoversOffADay()
    ' KidStatusHasKidLeftoversOnAir reads LineupIsOnAirOn (started and not left), but the lineup's invariant keeps `leavesAtMs` to
    ' starters: a kid leftovers channel cannot have left, so there is no left case to hold.
    kids = kidChannel(99, leftoversSource("kids-odds-and-ends", "PG"))
    isFalse("a leftovers channel cannot leave", LineupChannelWith(kids, { leavesAtMs: 1000# }).ok)
end sub

sub aCustomChannelStaysCustom()
    eqStr("a custom channel", KidStatusBasePolicyOf(kidChannel(150, customSourceOf(kidRulesOf("alpha")))), PoolPolicyCustom())
end sub

' --- LeftoversTest ------------------------------------------------------------------------------------------------------------------

function pool(snapshot as object, claimed as object, maxRating as dynamic, policy as string) as object
    return built("the leftovers pool", LeftoversPool(snapshot, claimed, maxRating, policy))
end function

sub loneSeriesAirsOnLeftovers()
    show = 16
    snap = snapshotOf([episode(1, show, {}), episode(2, show, {})], [seriesOf(show, {})], [])
    result = pool(snap, {}, invalid, PoolPolicyOpen())
    eqList("the items", idsOf(result.items), idList([1, 2]))
    eqInt("matched by source", result.counts.matchedBySource.count(), 0)
end sub

sub claimedItemsAreLeftOut()
    snap = snapshotOf([movie(1, {}), movie(2, {}), movie(3, {})], [], [])
    result = pool(snap, claimedOf([2]), invalid, PoolPolicyOpen())
    eqList("the items", idsOf(result.items), idList([1, 3]))
end sub

sub nothingLeftGivesEmptyPool()
    snap = snapshotOf([movie(1, {}), movie(2, {})], [], [])
    snap.collectionsSynced = false
    result = pool(snap, claimedOf([1, 2]), "PG", PoolPolicyOpen())
    eqInt("no items", result.items.count(), 0)
    eqInt("blocked by the ceiling", result.counts.blockedByCeiling, 0)
    isFalse("collections synced", result.counts.collectionsSynced)
end sub

sub kidsLeftoversAppliesCeiling()
    snap = snapshotOf([movie(1, {}), movie(2, { officialRating: "R" }), movie(3, { officialRating: "G" })], [], [])
    result = pool(snap, {}, "PG", PoolPolicyOpen())
    eqList("the items", idsOf(result.items), idList([3]))
    eqInt("blocked by the ceiling", result.counts.blockedByCeiling, 2)
end sub

sub episodeOfUnknownSeriesBlockedUnderCeiling()
    snap = snapshotOf([episode(1, 16, { officialRating: "G" })], [], [])
    under = pool(snap, {}, "PG", PoolPolicyOpen())
    eqInt("no items under the ceiling", under.items.count(), 0)
    eqInt("blocked by the ceiling", under.counts.blockedByCeiling, 1)
    eqInt("episodes with an unknown series", under.counts.episodesWithUnknownSeries, 1)
    eqInt("one item without the ceiling", pool(snap, {}, invalid, PoolPolicyOpen()).items.count(), 1)
end sub

sub aCeilingOffTheLadderIsRefusedLikeThePoolEvaluator()
    isBad("XX is refused", LeftoversPool(snapshotOf([], [], []), {}, "XX", PoolPolicyOpen()), "The rating ceiling is not on the ladder")
end sub

sub aHeldLeftoversChannelDropsGrownUpItemsAndKeepsKidsItemsUnderTheCeiling()
    snap = snapshotOf([
        movie(1, { officialRating: "G", genres: ["Kids"] }),
        movie(2, { officialRating: "G", genres: ["Drama"] }),
        movie(3, { officialRating: "TV-PG", genres: ["Kids"] }),
        movie(4, { officialRating: "G", genres: ["Kids"] })
    ], [], [])
    result = pool(snap, claimedOf([4]), "PG", PoolPolicyKidsOnly())
    eqList("the items", idsOf(result.items), idList([1]))
    ' kid-hold-6: a TV-PG kids film is family, not kids, so it is held out, not blocked.
    eqInt("held out", result.counts.heldOut, 2)
    eqInt("blocked by the ceiling", result.counts.blockedByCeiling, 0)
    unheld = pool(snap, claimedOf([4]), "PG", PoolPolicyOpen())
    eqInt("held out when open", unheld.counts.heldOut, 0)
    eqList("the items when open", idsOf(unheld.items), idList([1, 2, 3]))
end sub

' Fix round 2 (ADR-0028): with Kids' Odds & Ends off, the grown-up Odds & Ends lifts the grown-up hold only. Under its ceiling an unclaimed
' Approved movie is still unrated and does not air.
sub theGrownUpLeftoversFallbackStillReadsApprovedAsUnratedUnderACeiling()
    odds = kidChannel(199, leftoversSource("odds-and-ends", "G"))
    policy = KidStatusPolicyOfChannel(odds, lineupOf([odds]))
    eqStr("the fallback policy", policy, PoolPolicyCustom())
    snap = snapshotOf([movie(1, { officialRating: "Approved" }), movie(2, { officialRating: "G" })], [], [])
    for each ceiling in ["G", "PG"]
        result = pool(snap, {}, ceiling, policy)
        eqList("the items under " + ceiling, idsOf(result.items), idList([2]))
    end for
end sub

' A leftovers pool reads Approved as unrated under a ceiling on every policy but the rules-format reference (kid-hold-6, ADR-0028).
sub aLeftoversPoolReadsApprovedTheSameWay()
    snap = snapshotOf([movie(1, { officialRating: "Approved" }), movie(2, { officialRating: "Passed" }), movie(3, { officialRating: "G" }), movie(4, { officialRating: "PG-13" })], [], [])
    eqList("custom PG-13", idsOf(pool(snap, {}, "PG-13", PoolPolicyCustom()).items), idList([3, 4]))
    eqList("grown-up PG-13", idsOf(pool(snap, {}, "PG-13", PoolPolicyGrownUp()).items), idList([3, 4]))
    eqList("open G keeps Approved at rank 0", idsOf(pool(snap, {}, "G", PoolPolicyOpen()).items), idList([1, 3]))
    eqList("custom, no ceiling", idsOf(pool(snap, {}, invalid, PoolPolicyCustom()).items), idList([1, 2, 3, 4]))
end sub

sub aHeldLeftoversEpisodeOfAnUnknownSeriesIsHeldOutAndNotCountedUnknown()
    snap = snapshotOf([episode(1, 16, { officialRating: "G" })], [], [])
    result = pool(snap, {}, "PG", PoolPolicyKidsOnly())
    eqInt("held out", result.counts.heldOut, 1)
    eqInt("episodes with an unknown series", result.counts.episodesWithUnknownSeries, 0)
    eqInt("blocked by the ceiling", result.counts.blockedByCeiling, 0)
end sub

' kid-hold-8: no leftovers pool under an app policy takes an explicit title, a title with no metadata or an episode whose series is missing.
sub theLeftoversHoldExplicitBareAndSeriesLessTitles()
    snap = snapshotOf([movie(1, { officialRating: "XXX" }), movie(2, {}), episode(3, 16, { officialRating: "PG" }), movie(4, { officialRating: "R", tags: ["x-rated"] }), movie(5, { officialRating: "PG" })], [], [])
    for each policy in [PoolPolicyCustom(), PoolPolicyGrownUp()]
        result = pool(snap, {}, invalid, policy)
        eqList("the items under " + policy, idsOf(result.items), idList([5]))
        eqInt("blocked under " + policy, result.counts.blockedByCeiling, 4)
    end for
    eqList("open takes them all", idsOf(pool(snap, {}, invalid, PoolPolicyOpen()).items), idList([1, 2, 3, 4, 5]))
end sub

' grown-up-hold-9: under a young ceiling only that band's tiers, so PG horror (teen) stays out of a PG channel.
sub theLeftoversFollowTheTierLimitOfAYoungCeiling()
    snap = snapshotOf([movie(1, { officialRating: "PG", genres: ["Horror"] }), movie(2, { officialRating: "PG", genres: ["Drama"] })], [], [])
    for each policy in [PoolPolicyCustom(), PoolPolicyGrownUp()]
        eqList("PG under " + policy, idsOf(pool(snap, {}, "PG", policy).items), idList([2]))
        eqList("TV-14 under " + policy, idsOf(pool(snap, {}, "TV-14", policy).items), idList([1, 2]))
    end for
end sub

sub aGrownUpLeftoversPolicyDropsChildrensRatedItemsAndCountsThemApart()
    snap = snapshotOf([movie(1, { officialRating: "TV-Y", genres: ["Kids"] }), movie(2, { officialRating: "PG" }), movie(3, { genres: ["Drama"] })], [], [])
    result = pool(snap, {}, invalid, PoolPolicyGrownUp())
    eqList("the items", idsOf(result.items), idList([2, 3]))
    eqInt("made for kids out", result.counts.madeForKidsOut, 1)
    eqInt("held out", result.counts.heldOut, 0)
end sub

sub theGrownUpLeftoversDropsOnlyWhatAKidChannelCouldTake()
    snap = snapshotOf([
        movie(1, { officialRating: "G", studios: ["Pixar"] }),
        movie(2, { officialRating: "PG-13", genres: ["Kids"] }),
        movie(3, { officialRating: "G", genres: ["Animation", "Family"] }),
        movie(4, { officialRating: "PG", genres: ["Family", "Comedy"] }),
        movie(5, { officialRating: "R" })
    ], [], [])
    result = pool(snap, {}, invalid, PoolPolicyGrownUp())
    eqList("the items", idsOf(result.items), idList([2, 4, 5]))
    eqInt("made for kids out", result.counts.madeForKidsOut, 2)
end sub

sub theGrownUpLeftoversKeepsUnratedAnimatedFamilyAndKidStudioTitlesNoKidChannelCanTake()
    animated = ["Animation", "Family"]
    snap = snapshotOf([
        movie(1, { genres: animated }),
        movie(2, { officialRating: "NR", genres: animated }),
        movie(3, { officialRating: "Not Rated", genres: animated }),
        movie(4, { officialRating: "TV-PG", studios: ["Pixar"] }),
        episode(6, 16, { officialRating: "TV-14" }),
        movie(5, { officialRating: "G", genres: animated })
    ], [seriesOf(16, { officialRating: "TV-14", studios: ["Pixar"] })], [])
    grownUp = pool(snap, {}, invalid, PoolPolicyGrownUp())
    eqList("the grown-up items", idsOf(grownUp.items), idList([1, 2, 3, 4, 6]))
    eqInt("made for kids out", grownUp.counts.madeForKidsOut, 1)
    kids = pool(snap, {}, "PG", PoolPolicyKidsOnly())
    eqList("the kids items", idsOf(kids.items), idList([5]))
end sub

' --- this port's own ---------------------------------------------------------------------------------------------------------------

sub portALineupInputOfTheWrongShapeIsRefusedBeforeAnyKotlinCheck()
    base = lineupInput([plainChannel("a", 1, "on", invalid)])
    isTrue("the base builds", LineupNew(base).ok)
    for each field in ["serverId", "userId", "catalogVersion", "utcOffsetMinutes", "finalised", "channels"]
        broken = {}
        broken.append(base)
        broken[field] = 7.5
        isBad(field + " of the wrong type", LineupNew(broken), "A lineup field is missing or of the wrong type: " + field)
        gone = {}
        gone.append(base)
        gone.delete(field)
        isBad(field + " missing", LineupNew(gone), "A lineup field is missing or of the wrong type: " + field)
    end for
    broken = {}
    broken.append(base)
    broken.useMyCollections = "yes"
    isBad("useMyCollections", LineupNew(broken), "A lineup field is missing or of the wrong type: useMyCollections")
    isBad("a channel that is not one", LineupNew(lineupInput([7])), "A lineup field is missing or of the wrong type: channels")
end sub

sub portTheDefaultsOfALineupAreTrueNothingAndTrue()
    lineup = built("the lineup", LineupNew(lineupInput([])))
    isTrue("use my collections", lineup.useMyCollections)
    isNone("curation basis", lineup.curationBasis)
    isTrue("viewer choices known", lineup.viewerChoicesKnown)
    input = lineupInput([])
    input.useMyCollections = false
    input.viewerChoicesKnown = false
    input.curationBasis = built("the basis", LineupBasisNew(5, ["a"], true))
    other = built("the other lineup", LineupNew(input))
    isFalse("use my collections off", other.useMyCollections)
    isFalse("viewer choices unknown", other.viewerChoicesKnown)
    isTrue("the basis is kept", other.curationBasis.household and other.curationBasis.fromMs = 5#)
    isFalse("a basis needs a list of IDs", LineupBasisNew(5, "a", true).ok)
    isFalse("a basis needs a flag", LineupBasisNew(5, [], 1).ok)
end sub

sub portTheInvariantsAreCheckedInTheKotlinOrder()
    a1 = plainChannel("a", 1, "on", invalid)
    ' Duplicate IDs and duplicate numbers at once: the IDs are reported first.
    isBad("IDs before numbers", LineupNew(lineupInput([a1, plainChannel("a", 1, "on", invalid)])), "Channel IDs are unique")
    ' Duplicate numbers and an unnumbered switched-on channel at once: the numbers are reported first.
    isBad("numbers before the unnumbered", LineupNew(lineupInput([a1, plainChannel("b", 1, "shelf", invalid), plainChannel("c", invalid, "on", invalid)])), "Channel numbers are unique")
    isBad("an unnumbered switched-on channel", LineupNew(lineupInput([plainChannel("c", invalid, "on", invalid)])), "A switched-on channel has a number")
    ' An ID is text: "a" and "A" are two channels, though an associative array would fold them.
    isTrue("a and A are two", LineupNew(lineupInput([a1, plainChannel("A", 2, "on", invalid)])).ok)
end sub

sub portAChannelOfTheWrongShapeOrWithAMeaninglessNameIsRefused()
    base = { id: "a", defaultNumber: 1, numberOverride: invalid, nameOverride: invalid, state: "on", source: leftoversSource("odds", invalid), onSinceMs: 0# }
    isTrue("the base builds", LineupChannelNew(base).ok)
    for each pair in [["id", 3], ["defaultNumber", "1"], ["numberOverride", 2.5], ["nameOverride", 4], ["state", "ON"], ["state", "gone"], ["source", {}], ["source", { kind: "playlist" }], ["onSinceMs", "0"], ["chosenByViewer", 1], ["leavesAtMs", "x"], ["shelfReason", "belowcap"]]
        broken = {}
        broken.append(base)
        broken[pair[0]] = pair[1]
        isBad(pair[0] + " is refused", LineupChannelNew(broken), "A lineup field is missing or of the wrong type: " + pair[0])
    end for
    isFalse("a leftovers channel takes no shelf reason", LineupChannelWith(LineupChannelNew(base).value, { shelfReason: "empty" }).ok)
    isBad("a leftovers channel takes no leaving time", LineupChannelWith(LineupChannelNew(base).value, { leavesAtMs: 5 }), "Only a starter leaves the lineup or sits on the shelf for a reason")
    starter = starterSourceOf("alpha", false, rulesOf([genreSource("alpha")]))
    leaving = built("a leaving starter", LineupChannelNew({ id: "s", defaultNumber: 1, numberOverride: invalid, nameOverride: invalid, state: "shelf", source: starter, onSinceMs: 0, leavesAtMs: 5, shelfReason: "tooThin" }))
    isTrue("a starter may leave and sit on the shelf", leaving.leavesAtMs = 5# and RulesStrEq(leaving.shelfReason, "tooThin"))
    isFalse("chosenByViewer is false by default", leaving.chosenByViewer)
    isTrue("an Integer time is kept as a Double", (type(leaving.onSinceMs) = "Double" or type(leaving.onSinceMs) = "roDouble" or type(leaving.onSinceMs) = "Float" or type(leaving.onSinceMs) = "roFloat") or (type(leaving.onSinceMs) = "Double" or type(leaving.onSinceMs) = "roDouble" or type(leaving.onSinceMs) = "Float" or type(leaving.onSinceMs) = "roFloat"))
    eqInt("the number is the default", LineupChannelNumber(leaving), 1)
    eqInt("an override wins", LineupChannelNumber(built("overridden", LineupChannelWith(leaving, { numberOverride: 9 }))), 9)
    isNone("no number", LineupChannelNumber(built("unnumbered", LineupChannelWith(leaving, { defaultNumber: invalid }))))
end sub

function doubleRules(rules as object) as object
    out = {}
    out.append(rules)
    out.name = "mapped"
    return out
end function

sub portAStarterKeepsItsPreviousRulesAndItsBoundaryTogether()
    rules = rulesOf([genreSource("alpha")])
    old = rulesOf([genreSource("beta")])
    isBad("previous rules without a boundary", LineupStarterNew({ recipeKey: "alpha", edited: false, rules: rules, previousRules: old }), "Previous rules go with their boundary")
    isBad("a boundary without previous rules", LineupStarterNew({ recipeKey: "alpha", edited: false, rules: rules, rulesFromMs: 5 }), "Previous rules go with their boundary")
    starter = starterSourceOf("alpha", false, rules)
    isNone("no previous rules", starter.previousRules)
    swapping = built("withPrevious", LineupStarterWithPrevious(starter, old, 7#))
    isSame("the previous rules", swapping.previousRules, old)
    isTrue("the boundary", swapping.rulesFromMs = 7#)
    isSame("the rules are kept", swapping.rules, rules)
    isNone("withoutPrevious clears the rules", built("withoutPrevious", LineupStarterWithoutPrevious(swapping)).previousRules)
    isNone("withoutPrevious clears the boundary", built("withoutPrevious", LineupStarterWithoutPrevious(swapping)).rulesFromMs)
    now = built("withRulesNow", LineupStarterWithRulesNow(swapping, old))
    isSame("the rules are the new ones", now.rules, old)
    isNone("and nothing is kept", now.previousRules)
    mapped = built("mapRules", LineupStarterMapRules(swapping, doubleRules))
    eqStr("the rules are mapped", mapped.rules.name, "mapped")
    eqStr("and so are the previous rules", mapped.previousRules.name, "mapped")
    isTrue("the boundary stays", mapped.rulesFromMs = 7#)
    plainMapped = built("mapRules without previous", LineupStarterMapRules(starter, doubleRules))
    isNone("no previous rules are made up", plainMapped.previousRules)
    isFalse("a starter needs text for its key", LineupStarterNew({ recipeKey: 7, edited: false, rules: rules }).ok)
    isFalse("a starter needs a flag", LineupStarterNew({ recipeKey: "alpha", edited: "no", rules: rules }).ok)
    isFalse("a custom channel needs rules", LineupCustomNew("rules").ok)
    isFalse("an unusable channel needs text", LineupUnusableNew(5).ok)
    eqStr("an unusable channel keeps what was stored", built("unusable", LineupUnusableNew("{}")).rawJson, "{}")
end sub

sub portTheIdsOfCatalogChannelsAreTheKotlinsAndAnOffDayIsRefused()
    eqStr("a starter", LineupStarterId("alpha"), "starter:alpha")
    eqStr("a leftovers channel", LineupLeftoversId("odds"), "leftovers:odds")
    isBad("a day ends after it starts", LineupDayNew(5#, 5#), "A day ends after it starts")
    isTrue("a day of 1 ms", LineupDayNew(5#, 6#).ok)
    day = built("today", LineupDayEndingAt(2.0 * dayMs()))
    isTrue("the day before the boundary", day.startMs = dayMs() and day.endMs = 2.0 * dayMs())
end sub

' KidStatus is a parental control: whatever it cannot read is a kid one, and an unknown policy is never looser than the kid one.
sub portKidStatusFailsClosedOnWhatItCannotRead()
    kids = PoolPolicyKidsOnly()
    eqStr("an invalid channel", KidStatusBasePolicyOf(invalid), kids)
    eqStr("a channel with no source", KidStatusBasePolicyOf({ id: "x", state: "on" }), kids)
    eqStr("a channel with a source of no known kind", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: 150, source: { kind: "playlist" } }), kids)
    eqStr("a channel with no state", KidStatusBasePolicyOf({ id: "x", defaultNumber: 150, source: { kind: "custom", rules: {} } }), kids)
    eqStr("a number that is not whole cannot be placed outside the kids band", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: "150", source: { kind: "custom", rules: {} } }), kids)
    eqStr("an unusable channel is custom", KidStatusBasePolicyOf(kidChannel(150, built("unusable", LineupUnusableNew("{}")))), PoolPolicyCustom())
    eqStr("a recipe that is not one", KidStatusPolicyOfRecipe(invalid), kids)
    eqStr("a recipe with no band", KidStatusPolicyOfRecipe({ key: "alpha" }), kids)
    isTrue("a channel that is not one is a kid channel", KidStatusIsKidChannel(7))
    isTrue("and counts as a kid leftovers channel on (the stricter policy)", KidStatusIsKidLeftoversOn(7))
    eqStr("a starter with no recipe key", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: 150, source: { kind: "starter", edited: false, rules: {} } }), kids)
    eqStr("a leftovers source with no recipe key", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: 150, source: { kind: "leftovers", maxRating: invalid } }), kids)
    eqStr("a recipe key that is not text, no crash", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: 150, source: { kind: "leftovers", recipeKey: 7, maxRating: invalid } }), kids)
    eqStr("a starter whose recipe key is not text", KidStatusBasePolicyOf({ id: "x", state: "on", defaultNumber: 150, source: { kind: "starter", recipeKey: 7 } }), kids)
    isBad("a lineup refuses a channel that fails the channel checks", LineupNew(lineupInput([{ id: "x", state: "on", defaultNumber: 150, source: { kind: "starter" } }])), "A lineup field is missing or of the wrong type: channels")
    odds2 = kidChannel(199, leftoversSource("odds-and-ends", invalid))
    eqStr("an unreadable channel keeps the grown-up leftovers grown-up", KidStatusPolicyGivenKidLeftovers(odds2, KidStatusIsKidLeftoversOn({ id: "x" })), PoolPolicyGrownUp())
    ' The grown-up leftovers' policy is open only when it can tell that no kid leftovers is on.
    odds = kidChannel(199, leftoversSource("odds-and-ends", invalid))
    eqStr("a lineup with no kid leftovers", KidStatusPolicyOfChannel(odds, lineupOf([odds])), PoolPolicyCustom())
    eqStr("the kid band is exactly 1 to 99", KidStatusBasePolicyOf(kidChannel(100, customSourceOf(kidRulesOf("alpha")))), PoolPolicyCustom())
    eqStr("number 99", KidStatusBasePolicyOf(kidChannel(99, customSourceOf(kidRulesOf("alpha")))), kids)
    eqStr("number 1", KidStatusBasePolicyOf(kidChannel(1, customSourceOf(kidRulesOf("alpha")))), kids)
    eqStr("an override into the kid band", KidStatusBasePolicyOf(built("moved", LineupChannelWith(kidChannel(150, customSourceOf(kidRulesOf("alpha"))), { numberOverride: 30 }))), kids)
    eqStr("an override out of the kid band", KidStatusBasePolicyOf(built("moved out", LineupChannelWith(kidChannel(30, customSourceOf(kidRulesOf("alpha"))), { numberOverride: 300 }))), PoolPolicyCustom())
    ' A catalog that cannot be built has no ever-kid-safe list: every key counts as on it.
    saved = m.starterCatalogBuilt
    m.starterCatalogBuilt = { ok: false, reason: "down" }
    isTrue("no catalog: a key counts as ever kid-safe", KidStatusKeyWasEverKidSafe("alpha"))
    eqStr("no catalog: a starter is kids-only", KidStatusBasePolicyOf(kidChannel(150, starterSourceOf("alpha", false, rulesOf([genreSource("alpha")])))), kids)
    m.starterCatalogBuilt = saved
    isFalse("the catalog is back", KidStatusKeyWasEverKidSafe("alpha"))
end sub

' The order the Kotlin checks in: a channel in the Kids band or with an ever-kid-safe key is a kid one whatever its source.
sub portAKidChannelIsKidsOnlyWhateverItsSource()
    rules = kidRulesOf("alpha")
    eqStr("a starter in the kids band", KidStatusBasePolicyOf(kidChannel(5, starterSourceOf("alpha", true, rules))), PoolPolicyKidsOnly())
    eqStr("a leftovers channel in the kids band with no ceiling", KidStatusBasePolicyOf(kidChannel(5, leftoversSource("odds-and-ends", invalid))), PoolPolicyKidsOnly())
    eqStr("an ever kid-safe leftovers key outside the band", KidStatusBasePolicyOf(kidChannel(199, leftoversSource(kidKey(), "PG"))), PoolPolicyKidsOnly())
    isTrue("a kid recipe by key", KidStatusIsKidRecipe(recipeOf(kidKey(), 110, [])))
    isTrue("a kid recipe by band", KidStatusIsKidRecipe(recipeOf("tots", 10, [])))
    isFalse("a grown-up recipe", KidStatusIsKidRecipe(recipeOf("alpha", 110, [])))
end sub

' The leftovers pool never lets an unreadable policy become a looser one, and checks the ceiling first (the pool evaluator's order).
sub portLeftoversFailsClosedOnWhatItCannotRead()
    snap = snapshotOf([movie(1, { officialRating: "R" })], [], [])
    isBad("an unknown policy", LeftoversPool(snap, {}, invalid, "kids"), "The pool policy is not one of open, custom, kidsOnly and grownUp")
    isBad("a policy in the wrong case", LeftoversPool(snap, {}, invalid, "KidsOnly"), "The pool policy is not one of open, custom, kidsOnly and grownUp")
    isBad("no policy", LeftoversPool(snap, {}, invalid, invalid), "The pool policy is not one of open, custom, kidsOnly and grownUp")
    isBad("the ceiling is read first", LeftoversPool(snap, {}, "XX", "kids"), "The rating ceiling is not on the ladder")
    isBad("a ceiling that is not text", LeftoversPool(snap, {}, 5, PoolPolicyOpen()), "The rating ceiling is not on the ladder")
    isBad("a ceiling in the wrong case", LeftoversPool(snap, {}, "pg", PoolPolicyOpen()), "The rating ceiling is not on the ladder")
    ' R is above every ceiling of a kid channel: it is held out, never aired.
    held = pool(snap, {}, "PG", PoolPolicyKidsOnly())
    eqInt("nothing airs on a kid pool", held.items.count(), 0)
    eqInt("it is held out", held.counts.heldOut, 1)
end sub

sub portTheSnapshotsOwnFlagIsCopiedAndNamesAreKept()
    snap = snapshotOf([namedRaw(movie(1, {}), "Film 1"), movie(2, { name: 5 })], [seriesOf(20, { name: "Show A" })], [])
    isTrue("collections are synced by default", snap.collectionsSynced)
    isNone("a title over the cap is no name", TestSnapshotOf([namedRaw(movie(3, {}), string(PoolMaxNameChars() + 1, "a"))], [], []).items[0].name)
    eqInt("a title at the cap is kept", len(TestSnapshotOf([namedRaw(movie(3, {}), string(PoolMaxNameChars(), "a"))], [], []).items[0].name), PoolMaxNameChars())
    kept = built("a seed", RecipeResolverSeedOf(serverId(), "alpha")).seed
    kept[0] = kept[0] + 1
    isTrue("the kept seed is not changed by a caller", RecipeResolverSeedOf(serverId(), "alpha").value.seed[0] <> kept[0])
    eqStr("an item's name", snap.items[0].name, "Film 1")
    isNone("a name that is not text is no name", snap.items[1].name)
    eqStr("a series' name", snap.series[idOf(20)].name, "Show A")
    isTrue("the pool counts say so", pool(snap, {}, invalid, PoolPolicyOpen()).counts.collectionsSynced)
end sub

sub portCollectionNamesAreCanonicalAndOrderedAndUniqueAndNeverFoldCase()
    named = collectionNamesOf([7, "Box Set 1 Collection", 3, "box set 2"])
    eqList("the IDs are ascending", named.ids, [idOf(3), idOf(7)])
    eqStr("a name", CollectionNamesGet(named, idOf(3)), "box set 2")
    isNone("an unknown ID", CollectionNamesGet(named, idOf(4)))
    isNone("a capital ID names no collection", CollectionNamesGet(named, "000000000000000000000000000000" + "0A"))
    upper = collectionNamesOf([10, "Ten"])
    isNone("an upper-case spelling of a lower-case ID", CollectionNamesGet(upper, "0000000000000000000000000000000A"))
    eqStr("the lower-case one", CollectionNamesGet(upper, idOf(10)), "Ten")
    isBad("an ID that is not canonical", CollectionNamesNew([{ id: "x", name: "n" }]), "A collection has no canonical ID")
    isBad("a name that is not text", CollectionNamesNew([{ id: idOf(1), name: 5 }]), "A collection name is not text")
    isBad("an ID twice", CollectionNamesNew([{ id: idOf(1), name: "a" }, { id: idOf(1), name: "b" }]), "Two collections share an ID")
    isBad("an entry that is not one", CollectionNamesNew([5]), "A collection name entry is not an entry")
    snap = snapshotOf([], [], [{ id: idOf(5), name: "Five", movies: [], episodes: [], series: [], seasons: [] }, { id: idOf(6), movies: [], episodes: [], series: [], seasons: [] }])
    fromSnapshot = built("the names of a snapshot", CollectionNamesOfSnapshot(snap))
    eqList("a collection with no name is not held", fromSnapshot.ids, [idOf(5)])
end sub

sub portLibraryNamesAreFoldedOnceAndEveryAnswerIsOrdered()
    items = [
        namedRaw(movie(3, { studios: ["Studio A"] }), "Zeta Film"),
        namedRaw(movie(1, {}), "Alpha Film"),
        movie(2, {}),
        namedRaw(episode(4, 20, {}), "Alpha Film")
    ]
    names = LibraryNamesNew(snapshotOf(items, [seriesOf(20, { name: "Alpha Show" }), seriesOf(19, { name: "Zeta Show" })], []), noNames())
    isNone("nothing is folded before it is asked for", names.filmNames)
    contains = builtMatcher("contains a", MatcherContains("a"))
    titles = LibraryNamesTitles(names, contains)
    eqList("series, then films, each in ID order; an unnamed item and an episode are not held", sourceKeys(titles), ["series:" + idOf(19), "series:" + idOf(20), "item:" + idOf(1), "item:" + idOf(3)])
    isTrue("the folded films are kept", type(names.filmNames) = "roArray")
    ' A marker put in the kept list is found by the next call, so the list is the one that was kept and is not worked out again.
    names.filmNames.push({ id: "marker", folded: "a" })
    eqList("and reused", sourceKeys(LibraryNamesTitles(names, contains)), ["series:" + idOf(19), "series:" + idOf(20), "item:" + idOf(1), "item:" + idOf(3), "item:marker"])
    eqList("no studio of this name", LibraryNamesStudios(names, builtMatcher("exact b", MatcherExact("studio b"))), [])
    eqList("a studio holds its folded name", LibraryNamesStudios(names, builtMatcher("exact a", MatcherExact("STUDIO A"))), ["studio a"])
    eqList("no collection", LibraryNamesCollections(names, contains), [])
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    lineupGroup = "LineupTest"
    dayGroup = "LineupDayTest"
    namesGroup = "LibraryNamesTest"
    kidGroup = "KidStatusTest"
    leftoversGroup = "LeftoversTest"
    own = "Port"
    for each group in [lineupGroup, dayGroup, namesGroup, kidGroup, leftoversGroup, own]
        m.tests[group] = 0
    end for

    clock = CreateObject("roTimespan")
    clock.mark()
    begin(lineupGroup, "ofOrNullGivesTheLineupWhenItHoldsTogether") : ofOrNullGivesTheLineupWhenItHoldsTogether()
    begin(lineupGroup, "ofOrNullGivesNullWhereTheConstructorThrows") : ofOrNullGivesNullWhereTheConstructorThrows()
    begin(lineupGroup, "aLeftoversCeilingIsOnTheLadder") : aLeftoversCeilingIsOnTheLadder()

    begin(dayGroup, "theLineupsDaysMeetAtTheBoundary") : theLineupsDaysMeetAtTheBoundary()
    begin(dayGroup, "aSwitchOnForTheBoundaryStartsAfterTodayAndNotAfterTomorrow") : aSwitchOnForTheBoundaryStartsAfterTodayAndNotAfterTomorrow()
    begin(dayGroup, "aChannelLeavingAtTheBoundaryIsOnTheAirTodayAndNotTomorrow") : aChannelLeavingAtTheBoundaryIsOnTheAirTodayAndNotTomorrow()
    begin(dayGroup, "curatedOnADayFollowsTheRulesForThatDayAndTheCatalog") : curatedOnADayFollowsTheRulesForThatDayAndTheCatalog()
    begin(dayGroup, "theCuratedOnSetOfADay") : theCuratedOnSetOfADay()

    begin(namesGroup, "studiosAreDistinctAndSorted") : studiosAreDistinctAndSorted()
    begin(namesGroup, "titlesGiveSeriesAndItemSources") : titlesGiveSeriesAndItemSources()
    begin(namesGroup, "collectionsAreAscending") : collectionsAreAscending()
    print "TIMING lineup, day and names tests " + clock.totalMilliseconds().toStr() + " ms"

    clock.mark()
    begin(kidGroup, "aKidRecipeIsKidsOnlyAndAnyOtherRecipeIsGrownUp") : aKidRecipeIsKidsOnlyAndAnyOtherRecipeIsGrownUp()
    begin(kidGroup, "aKidStarterIsKidsOnly") : aKidStarterIsKidsOnly()
    begin(kidGroup, "aGrownUpStarterIsGrownUpEditedOrNot") : aGrownUpStarterIsGrownUpEditedOrNot()
    begin(kidGroup, "aCustomChannelIsCustomOutsideTheKidsBandAndKidsOnlyInsideIt") : aCustomChannelIsCustomOutsideTheKidsBandAndKidsOnlyInsideIt()
    begin(kidGroup, "theKidsLeftoversIsKidsOnlyAndTheGrownUpLeftoversIsGrownUp") : theKidsLeftoversIsKidsOnlyAndTheGrownUpLeftoversIsGrownUp()
    begin(kidGroup, "theGrownUpLeftoversIsCustomUnlessAKidLeftoversIsOnInTheLineup") : theGrownUpLeftoversIsCustomUnlessAKidLeftoversIsOnInTheLineup()
    begin(kidGroup, "aKidLeftoversThatStartsAfterTheDayIsOffForThatDaysPolicy") : aKidLeftoversThatStartsAfterTheDayIsOffForThatDaysPolicy()
    begin(kidGroup, "aLeftoversChannelCannotLeaveSoOnlyStartingTakesAKidLeftoversOffADay") : aLeftoversChannelCannotLeaveSoOnlyStartingTakesAKidLeftoversOffADay()
    begin(kidGroup, "aCustomChannelStaysCustom") : aCustomChannelStaysCustom()
    print "TIMING kid status tests " + clock.totalMilliseconds().toStr() + " ms"

    clock.mark()
    begin(leftoversGroup, "loneSeriesAirsOnLeftovers") : loneSeriesAirsOnLeftovers()
    begin(leftoversGroup, "claimedItemsAreLeftOut") : claimedItemsAreLeftOut()
    begin(leftoversGroup, "theGrownUpLeftoversFallbackStillReadsApprovedAsUnratedUnderACeiling") : theGrownUpLeftoversFallbackStillReadsApprovedAsUnratedUnderACeiling()
    begin(leftoversGroup, "aLeftoversPoolReadsApprovedTheSameWay") : aLeftoversPoolReadsApprovedTheSameWay()
    begin(leftoversGroup, "nothingLeftGivesEmptyPool") : nothingLeftGivesEmptyPool()
    begin(leftoversGroup, "kidsLeftoversAppliesCeiling") : kidsLeftoversAppliesCeiling()
    begin(leftoversGroup, "episodeOfUnknownSeriesBlockedUnderCeiling") : episodeOfUnknownSeriesBlockedUnderCeiling()
    begin(leftoversGroup, "aCeilingOffTheLadderIsRefusedLikeThePoolEvaluator") : aCeilingOffTheLadderIsRefusedLikeThePoolEvaluator()
    begin(leftoversGroup, "aHeldLeftoversChannelDropsGrownUpItemsAndKeepsKidsItemsUnderTheCeiling") : aHeldLeftoversChannelDropsGrownUpItemsAndKeepsKidsItemsUnderTheCeiling()
    begin(leftoversGroup, "aHeldLeftoversEpisodeOfAnUnknownSeriesIsHeldOutAndNotCountedUnknown") : aHeldLeftoversEpisodeOfAnUnknownSeriesIsHeldOutAndNotCountedUnknown()
    begin(leftoversGroup, "theLeftoversHoldExplicitBareAndSeriesLessTitles") : theLeftoversHoldExplicitBareAndSeriesLessTitles()
    begin(leftoversGroup, "theLeftoversFollowTheTierLimitOfAYoungCeiling") : theLeftoversFollowTheTierLimitOfAYoungCeiling()
    begin(leftoversGroup, "aGrownUpLeftoversPolicyDropsChildrensRatedItemsAndCountsThemApart") : aGrownUpLeftoversPolicyDropsChildrensRatedItemsAndCountsThemApart()
    begin(leftoversGroup, "theGrownUpLeftoversDropsOnlyWhatAKidChannelCouldTake") : theGrownUpLeftoversDropsOnlyWhatAKidChannelCouldTake()
    begin(leftoversGroup, "theGrownUpLeftoversKeepsUnratedAnimatedFamilyAndKidStudioTitlesNoKidChannelCanTake") : theGrownUpLeftoversKeepsUnratedAnimatedFamilyAndKidStudioTitlesNoKidChannelCanTake()
    print "TIMING leftovers tests " + clock.totalMilliseconds().toStr() + " ms"

    begin(own, "port: a lineup input of the wrong shape is refused before any Kotlin check") : portALineupInputOfTheWrongShapeIsRefusedBeforeAnyKotlinCheck()
    begin(own, "port: the defaults of a lineup are true, nothing and true") : portTheDefaultsOfALineupAreTrueNothingAndTrue()
    begin(own, "port: the invariants are checked in the Kotlin order") : portTheInvariantsAreCheckedInTheKotlinOrder()
    begin(own, "port: a channel of the wrong shape or with a meaningless name is refused") : portAChannelOfTheWrongShapeOrWithAMeaninglessNameIsRefused()
    begin(own, "port: a starter keeps its previous rules and its boundary together") : portAStarterKeepsItsPreviousRulesAndItsBoundaryTogether()
    begin(own, "port: the IDs of catalog channels and an off day") : portTheIdsOfCatalogChannelsAreTheKotlinsAndAnOffDayIsRefused()
    begin(own, "port: kid status fails closed on what it cannot read") : portKidStatusFailsClosedOnWhatItCannotRead()
    begin(own, "port: a kid channel is kids-only whatever its source") : portAKidChannelIsKidsOnlyWhateverItsSource()
    begin(own, "port: leftovers fails closed on what it cannot read") : portLeftoversFailsClosedOnWhatItCannotRead()
    begin(own, "port: the snapshot's own flag is copied and names are kept") : portTheSnapshotsOwnFlagIsCopiedAndNamesAreKept()
    begin(own, "port: collection names are canonical, ordered and unique") : portCollectionNamesAreCanonicalAndOrderedAndUniqueAndNeverFoldCase()
    begin(own, "port: library names are folded once and every answer is ordered") : portLibraryNamesAreFoldedOnceAndEveryAnswerIsOrdered()

    for each group in [lineupGroup, dayGroup, namesGroup, kidGroup, leftoversGroup, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
