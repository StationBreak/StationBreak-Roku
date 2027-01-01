' Headless test for src/source/app/LineupFromSnapshot.bs (the lineup the engine works out from a snapshot) and SyntheticSnapshot.bs (the
' made-up library it runs on in tests and on the device demo). Real-sized timestamps (about 1.76e12 ms, past 32 bits) are used throughout.
' Prints one FAIL line per failed check and a DONE line. Test data is synthetic.
'
' The engine costs about 1.7 s a starter headless, so the tests run it as few times as they can: one run over 5 channels (the shared one,
' `lineup`), one with 3 candidates, and one starter on its own for the day arithmetic and determinism.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function hasControl(text as string) as boolean
    for index = 1 to len(text)
        code = Asc(Mid(text, index, 1))
        if code < 32 or (code >= 127 and code <= 159)
            return true
        end if
    end for
    return false
end function

function startsWith(text as string, prefix as string) as boolean
    return Left(text, len(prefix)) = prefix
end function

function countOf(snapshot as object, wantEpisodes as boolean) as integer
    total = 0
    for each entry in snapshot.items
        if entry.isEpisode = wantEpisodes
            total = total + 1
        end if
    end for
    return total
end function

function numbersOf(lineup as object) as object
    out = []
    for each channel in lineup.channels
        out.push(channel.number)
    end for
    return out
end function

function contiguousDay(day as object) as boolean
    cursor = day.startMs
    for each block in day.blocks
        if block.startMs <> cursor or block.endMs <= block.startMs
            return false
        end if
        cursor = block.endMs
    end for
    return cursor = day.endMs
end function

function hasReason(stats as object, reason as string) as boolean
    for each found in stats.reasons
        if found = reason
            return true
        end if
    end for
    return false
end function

function expiredTimer() as object
    return { totalMilliseconds: function() as integer
        return 999999
    end function }
end function

' The shipped catalog cut to the recipes of `keys`, and no Odds & Ends channel (testLeftovers): the planner resolves every recipe,
' which takes minutes headless.
function catalogOfKeys(keys as object) as object
    full = StarterCatalog().value
    out = {}
    out.append(full)
    out.recipes = []
    out.leftovers = []
    for each key in keys
        out.recipes.push(StarterCatalogRecipe(full, key))
    end for
    return out
end function

' The starter of `recipe` as the lineup builds it, or invalid.
function starterFor(snapshot as object, recipe as object, household as boolean, index = invalid as dynamic) as dynamic
    collections = CollectionNamesOfSnapshot(snapshot).value
    resolved = RecipeResolverResolve(recipe, SyntheticServerId(), -300, collections, LibraryNamesNew(snapshot, collections))
    if not resolved.ok
        check(recipe.key + " resolves: " + resolved.reason, false)
        return invalid
    end if
    chosen = { id: LineupStarterId(recipe.key), recipe: recipe, number: recipe.number, rules: resolved.value }
    return LineupFromSnapshotStarter(chosen, snapshot, snapshot.details, household, StarterCatalog().value, {}, invalid, index)
end function

sub testSnapshot()
    built = SyntheticSnapshotOf()
    check("the synthetic snapshot builds", built.ok)
    snapshot = built.value
    check("30 films", countOf(snapshot, false) = 30)
    check("96 episodes", countOf(snapshot, true) = 96)
    check("8 series", snapshot.series.count() = 8)
    check("nothing dropped", snapshot.droppedItems = 0 and snapshot.droppedSeries = 0)
    libraries = {}
    ids = {}
    names = true
    for each entry in snapshot.items
        libraries[entry.libraryId] = true
        ids[entry.id] = true
        if not (startsWith(entry.name, "Film ") or startsWith(entry.name, "Episode "))
            names = false
        end if
    end for
    check("three libraries", libraries.count() = 3)
    check("every ID is its own", ids.count() = 126)
    check("every item name says what it is (synthetic)", names)
    named = true
    for each id in snapshot.series
        if not startsWith(snapshot.series[id].name, "Show ")
            named = false
        end if
    end for
    check("every series name is synthetic", named)
    check("a detail for every episode", snapshot.details.count() = 96)
    check("details are season and episode", snapshot.details[SyntheticId(3, 101)].season = 1 and snapshot.details[SyntheticId(3, 109)].season = 3)
    check("the server ID is canonical", type(StrictId(SyntheticServerId())) <> "Invalid")
    again = SyntheticSnapshotOf()
    check("deterministic", FormatJson(again.value.items) = FormatJson(snapshot.items))
end sub

sub testTitles()
    check("plain text is kept", LineupTitleText("Film 1") = "Film 1")
    check("not text is empty", LineupTitleText(invalid) = "" and LineupTitleText(5) = "" and LineupTitleText({}) = "")
    check("controls are taken out", LineupTitleText("A" + Chr(7) + "B" + Chr(0) + "C" + Chr(127) + "D") = "ABCD")
    check("a line break is a space", LineupTitleText("A" + Chr(10) + "B" + Chr(13) + Chr(10) + "C" + Chr(9) + "D") = "A B C D")
    check("ends are trimmed, runs of spaces folded", LineupTitleText("  A    B  ") = "A B")
    check("only controls is empty", LineupTitleText(Chr(1) + Chr(2)) = "")
    check("bidi overrides and the byte order mark are taken out", LineupTitleText("A" + Chr(8238) + "B" + Chr(8294) + "C" + Chr(65279)) = "ABC")
    long = String(500, "x")
    check("capped at 80", len(LineupTitleText(long)) = 80)
    check("exactly 80 stays", len(LineupTitleText(String(80, "y"))) = 80 and len(LineupTitleText(String(79, "y"))) = 79)
    pair = String(79, "z") + Chr(55357) + Chr(56832)
    check("never ends on half a surrogate pair", len(LineupTitleText(pair)) = 79)
    check("a long run of controls in front does not eat the title", LineupTitleText(String(100, Chr(7)) + "Film") = "Film")
end sub

sub testItemInfo()
    ' Hostile names, through the snapshot builders: the guide's text is the capped, stripped one.
    hostile = "Show" + Chr(7) + String(300, "n")
    raw = [
        { id: SyntheticId(1, 1), kind: "movie", libraryId: SyntheticId(5, 1), name: "Bad" + Chr(10) + "Title" + Chr(7), productionYear: 2002, runtimeMs: 6000000#, createdAtMs: 0#, genres: ["Drama", "Crime"], officialRating: "PG" + Chr(7) + "-13" },
        { id: SyntheticId(1, 2), kind: "movie", libraryId: SyntheticId(5, 1), runtimeMs: 6000000#, createdAtMs: 0#, officialRating: "Thirteen chars" },
        { id: SyntheticId(1, 3), kind: "episode", libraryId: SyntheticId(5, 1), seriesId: SyntheticId(2, 1), name: String(200, "e"), productionYear: 1999, runtimeMs: 1800000#, createdAtMs: 0# }
    ]
    built = PoolSnapshotOf(raw, [{ id: SyntheticId(2, 1), name: hostile }], [])
    check("the hostile snapshot builds", built.ok)
    snapshot = built.value
    details = { }
    details[SyntheticId(1, 3)] = { season: 2, episode: 5 }
    one = LineupFromSnapshotItemInfo(snapshot.items[0], snapshot, details)
    check("a line break in a title is a space, controls are gone", one.title = "Bad Title" and one.kind = "movie")
    two = LineupFromSnapshotItemInfo(snapshot.items[1], snapshot, details)
    check("an item with no name is Untitled", two.title = "Untitled")
    check("an item carries its genres, or none", one.genres.count() = 2 and one.genres[0] = "Drama" and two.genres.count() = 0)
    check("an item carries its rating, or none; one over 12 characters is none", one.rating = "PG-13" and two.rating = invalid)
    check("a film carries its year, or none", one.year = 2002 and two.year = invalid)
    three = LineupFromSnapshotItemInfo(snapshot.items[2], snapshot, details)
    check("an episode: kind, season and episode", three.kind = "episode" and three.season = 2 and three.episode = 5)
    check("an episode's title is capped", len(three.title) = 80)
    check("an episode carries no year", three.year = invalid)
    check("its series name is capped and stripped", len(three.seriesName) = 80 and not hasControl(three.seriesName) and startsWith(three.seriesName, "Shown"))
    gone = LineupFromSnapshotItemInfo(invalid, snapshot, details)
    check("an item the snapshot lacks is Untitled, never a crash", gone.title = "Untitled")
end sub

sub testRefusals()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    check("no snapshot is refused", not LineupFromSnapshot(invalid, SyntheticServerId(), nowMs, -300, invalid).ok)
    check("a snapshot of the wrong shape is refused", not LineupFromSnapshot({ items: 1 }, SyntheticServerId(), nowMs, -300, invalid).ok)
    check("a server ID that is not an ID is refused", not LineupFromSnapshot(snapshot, "not-an-id", nowMs, -300, invalid).ok)
    check("a server ID that is not text is refused", not LineupFromSnapshot(snapshot, 5, nowMs, -300, invalid).ok)
    check("an offset out of range is refused", not LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, 2000, invalid).ok)
end sub

' "Use my collections" (#263): the `household` option, default on; off drops a starter's household-only collection sources, and a starter with none left airs nothing.
sub testHousehold()
    check("household: on by default", LineupFromSnapshotOptions(invalid).household = true)
    check("household: the option can switch it off", LineupFromSnapshotOptions({ household: false }).household = false)
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    base = StarterCatalogRecipe(catalog, "saturday-morning")
    ' A copy: the catalog may hand out the same recipe to every test, and this one changes its sources.
    recipe = {}
    recipe.append(base)
    mine = String(32, "a")
    served = String(32, "b")
    snapshot.collections[mine] = { id: mine, name: "Family Movie Night", movies: [], episodes: [], series: [], seasons: [] }
    snapshot.collections[served] = { id: served, name: "Box Set Collection", movies: [], episodes: [], series: [], seasons: [] }
    recipe.sources = [{ kind: "collection", id: mine, extras: [] }]
    kept = starterFor(snapshot, recipe, true)
    check("household on: a starter with a household collection source is built", type(kept) = "roAssociativeArray")
    check("household off: a starter whose only source is a household collection airs nothing", starterFor(snapshot, recipe, false) = invalid)
    recipe.sources = [{ kind: "collection", id: served, extras: [] }]
    check("household off: a server's own collection source stays", type(starterFor(snapshot, recipe, false)) = "roAssociativeArray")
end sub

' A kept choice and kept pools (LineupKept.bs) give the same lineup without the planner or the pool walk.
sub testKept(snapshot as object, nowMs as double)
    catalog = catalogOfKeys(["saturday-morning", "rabbit-ears", "backyard-fort"])
    pools = {}
    keptPools = {}
    first = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, pools: pools, keep: keptPools }).value
    ' Each starter's pool, and their curated cut beside them.
    check("kept: there are channels to compare", first.channels.count() > 0 and pools.count() = first.channels.count() + 1 and pools.curated.count() = first.channels.count())
    keptAgain = {}
    second = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, knownPlan: first.plan, knownPools: ParseJson(FormatJson(pools)), keep: keptAgain }).value
    ' FormatJson answers "" for a value it cannot write, so each text is checked to be there.
    for each part in ["channels", "items", "stats", "plan"]
        check("kept: same " + part, FormatJson(first[part]) <> "" and FormatJson(second[part]) = FormatJson(first[part]))
    end for
    check("kept: same shelf", second.shelf.count() = first.shelf.count() and second.shelf["starter:backyard-fort"] = first.shelf["starter:backyard-fort"])
    check("kept: the stand-in's pools are the same", keptIds(keptPools) <> "" and keptIds(keptAgain) = keptIds(keptPools))
    ' A choice that does not fit is not used: an unknown recipe, and a grown-up channel kept in the Tots band.
    for each bad in [{ on: [[9999, 9999]], shelf: {} }, { on: [[catalog.recipes[1].number, 5]], shelf: {} }, "plan"]
        check("kept: a choice that does not fit runs the planner", LineupFromSnapshotKeptPlan(bad, snapshot, SyntheticServerId(), -300, catalog) = invalid)
    end for
    for each bad in [[-1], [snapshot.items.count()], ["0"], [1.5], "0", invalid]
        check("kept pools: a list that does not fit is worked out again " + FormatJson(bad), LineupFromSnapshotKeptPool(snapshot.items, bad) = invalid)
    end for
end sub

' Between midnight and 06:00 it is still the day before's broadcast day, and the budget bounds only the days.
sub testDayAndBudget(snapshot as object, nowMs as double)
    midnight = 1762646400000#
    check("03:00 is the day before", LineupBroadcastDay(midnight + 3# * 3600000#, 0) = LineupBroadcastDay(midnight - 3600000#, 0))
    check("06:00 starts the day", LineupDayStartMs(midnight + 6# * 3600000#, 0) = midnight + 6# * 3600000#)
    check("the offset counts", LineupDayStartMs(midnight + 12# * 3600000#, -300) = midnight + 11# * 3600000#)
    late = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalogOfKeys(["saturday-morning"]), timer: expiredTimer(), budgetMs: 0 })
    check("a spent day budget keeps the choice and builds no day", late.ok and late.value.stats.truncated and late.value.channels.count() = 0 and late.value.plan.on.count() = 1)
    ' nowMs is in November: a Christmas channel the viewer switched on airs nothing.
    seasonal = catalogOfKeys(["saturday-morning"])
    recipe = {}
    recipe.append(seasonal.recipes[0])
    recipe.season = "christmas"
    seasonal.recipes = [recipe]
    switchedOn = [{ id: "starter:saturday-morning", state: "on", numberOverride: invalid }]
    off = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: seasonal, choices: switchedOn })
    check("out of season, a switched-on channel does not air", off.ok and off.value.channels.count() = 0 and off.value.plan.on.count() = 1)
end sub

sub testEmptyLineup()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    ' Backyard Fort is too thin over this library, so a catalog of it (and two channels to switch off) has nothing to air.
    catalog = catalogOfKeys(["backyard-fort", "saturday-morning", "after-hours"])
    none = [{ id: "starter:saturday-morning", state: "shelf", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: none })
    check("nothing qualifies: ok, no channel", made.ok and made.value.channels.count() = 0 and made.value.items.count() = 0)
    check("an empty lineup with nothing switched off: too small", made.value.tooSmall = true)
    check("the thin starter says why", made.value.shelf["starter:backyard-fort"] <> invalid)
    testKept(snapshot, nowMs)
    testDayAndBudget(snapshot, nowMs)
    hidden = [{ id: "starter:saturday-morning", state: "userHidden", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: hidden })
    check("an empty lineup with a channel switched off: not said to be too small", made.ok and made.value.tooSmall = false)
    hidden = [none[0], { id: "starter:after-hours", state: "userHidden", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: hidden })
    check("an opt-in channel switched off changes nothing", made.ok and made.value.tooSmall = true)
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: none, household: false })
    check("an empty lineup with the household's collections off: not said to be too small", made.ok and made.value.tooSmall = false)
end sub

' One starter on its own: the days of the guide window across two broadcast days, and determinism.
sub testOneStarter()
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    collections = CollectionNamesOfSnapshot(snapshot).value
    names = LibraryNamesNew(snapshot, collections)
    recipe = StarterCatalogRecipe(catalog, "saturday-morning")
    found = starterFor(snapshot, recipe, true)
    check("a kid starter is built over the synthetic library", type(found) = "roAssociativeArray")
    again = starterFor(snapshot, recipe, true)
    check("determinism: the same starter, the same day items", FormatJson(found.dayItems) = FormatJson(again.dayItems))
    index = PoolIndexNew(snapshot)
    indexed = starterFor(snapshot, recipe, true, index)
    check("the planner's pool index gives the same starter", index.maps.count() > 0 and FormatJson(indexed.dayItems) = FormatJson(found.dayItems))
    settings = found.settings
    ' 2025-11-09 03:10 local (UTC-5): the guide window (03:00 to 10:00) crosses the 06:00 broadcast-day start, so two days.
    midnight = 1762664400000#
    nowMs = midnight + 11400000#
    fromMs = nowMs - SchedFloorMod(nowMs, 1800000#)
    toMs = fromMs + 25200000#
    first = SchedFloorDiv(fromMs + settings.offsetMs - settings.startMs, settings.epochMs)
    last = SchedFloorDiv(toMs - 1# + settings.offsetMs - settings.startMs, settings.epochMs)
    check("two epochs", last = first + 1#)
    stats = { truncated: false }
    built = LineupFromSnapshotDays(settings, found.dayItems, first, last, fromMs, toMs, 64, stats)
    check("the days build", built.ok)
    days = built.value
    check("two days", days.count() = 2)
    check("the days are consecutive, 24 hours each", days[0].endMs = days[1].startMs and days[0].endMs - days[0].startMs = 86400000# and days[1].endMs - days[1].startMs = 86400000#)
    check("the first day starts at 06:00 local", days[0].startMs = midnight - 86400000# + 21600000#)
    check("every day is a contiguous cover", contiguousDay(days[0]) and contiguousDay(days[1]))
    check("a programme airs in the window", LineupFromSnapshotHasProgramme(days))
    again = LineupFromSnapshotDays(settings, again.dayItems, first, last, fromMs, toMs, 64, { truncated: false })
    check("determinism: the same days", FormatJson(again.value) = FormatJson(days))
    ' Only a handful of blocks: the cut is a slate, and says so.
    cutStats = { truncated: false }
    cut = LineupFromSnapshotDays(settings, found.dayItems, first, last, fromMs, toMs, 3, cutStats)
    check("a block cap cuts the day", cutStats.truncated)
    covered = true
    programmes = 0
    for each day in cut.value
        if not contiguousDay(day)
            covered = false
        end if
        for each block in day.blocks
            if block.itemId <> invalid
                programmes = programmes + 1
            end if
        end for
    end for
    check("a cut day is still a contiguous cover", covered)
    check("at most 3 programmes a day are kept", programmes <= 6)
end sub

' The narrowed kids recipes of catalog 6 over the synthetic library, on their own (the lineup test pins the numbers they explain). Backyard Fort (20) sources
' Adventure: the library's Adventure and Kids films at TV-Y7 reach it through the kid hold (a Kids genre is the made-for-kids evidence), and only those, but
' there are too few of them to fill a channel. Robot Factory (28) and Giggle Garage (60) source Science Fiction and Comedy, whose synthetic titles have no
' kid evidence (and are PG-13 or above), so nothing reaches them.
sub testNarrowedKidsRecipes()
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    collections = CollectionNamesOfSnapshot(snapshot).value
    names = LibraryNamesNew(snapshot, collections)
    fort = StarterCatalogRecipe(catalog, "backyard-fort")
    resolved = RecipeResolverResolve(fort, SyntheticServerId(), -300, collections, names)
    check("Backyard Fort resolves", resolved.ok)
    if resolved.ok
        pool = PoolEvaluateUnder(resolved.value, snapshot, KidStatusPolicyOfRecipe(fort))
        check("Backyard Fort's pool is built", pool.ok)
        if pool.ok
            check("the Adventure and Kids films reach it through the kid hold", pool.value.items.count() > 0)
            allFit = true
            for each entry in pool.value.items
                if not (RulesStrEq(entry.ratingFacts.name, "TV-Y7") and PoolNameSetHas(entry.foldedGenres, "adventure") and PoolNameSetHas(entry.foldedGenres, "kids"))
                    allFit = false
                end if
            end for
            check("and only TV-Y7 Adventure films with a Kids genre are in it", allFit)
        end if
    end if
    keys = ["backyard-fort", "robot-factory", "giggle-garage"]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), 1762578000000# + 80220000#, -300, { catalog: catalogOfKeys(keys) })
    check("none of them is a channel here: too thin, or nothing with kid evidence", made.ok and made.value.channels.count() = 0 and made.value.shelf.count() = 3)
end sub

' The shared run: 5 channels.
sub testLineup()
    snapshot = SyntheticSnapshotOf().value
    ' 2025-11-08 22:17 at UTC-5: local midnight is 1762578000000, and now is 22 h 17 min after it. The guide window is 22:00 to 05:00.
    midnight = 1762578000000#
    nowMs = midnight + 80220000#
    clock = CreateObject("roTimespan")
    kept = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { timer: clock, budgetMs: 600000, keep: kept })
    print "     engine run: " + clock.totalMilliseconds().toStr() + " ms"
    check("the lineup builds", made.ok)
    if not made.ok
        print "     " + made.reason
        return
    end if
    lineup = made.value
    check("the lineup carries nowMs", lineup.nowMs = nowMs)
    testStandInKept(snapshot, kept, lineup)
    ' What the engine gives over this library, pinned as a regression guard; the properties that explain it are asserted on their own.
    count = lineup.channels.count()
    print "     numbers: " + FormatJson(numbersOf(lineup))
    check("numbered as the catalog numbers them, ascending", FormatJson(numbersOf(lineup)) = "[6,66,99,110,199]")
    ' Property: every title a kids-band channel (1 to 99) airs is in the kids tier of the kid hold, whichever channels the engine chose.
    byId = {}
    for each entry in snapshot.items
        byId[entry.id] = entry
    end for
    hold = KidHoldNew()
    kidsChannels = 0
    kidsAired = 0
    onlyKids = true
    for each channel in lineup.channels
        if channel.number <= 33
            kidsChannels = kidsChannels + 1
            for each day in channel.days
                for each block in day.blocks
                    if block.itemId <> invalid
                        entry = byId[block.itemId]
                        ofSeries = invalid
                        if entry.seriesId <> invalid
                            ofSeries = snapshot.series[entry.seriesId]
                        end if
                        kidsAired = kidsAired + 1
                        if not KidHoldAdmits(hold, entry, ofSeries)
                            onlyKids = false
                        end if
                    end if
                end for
            end for
        end if
    end for
    check("the lineup has kids-band channels that air something", kidsChannels >= 1 and kidsAired > 0)
    check("every title a kids-band channel airs is in the kids tier", onlyKids)
    check("the first is the starter's permanent ID", lineup.channels[0].id = "starter:saturday-morning" and lineup.channels[0].name = "Saturday Morning")
    check("stats count the channels", lineup.stats.channels = count and not lineup.stats.truncated)
    check("the day keeps more than 28 blocks, titles 80 characters", LineupFromSnapshotMaxBlocksPerDay() > 28 and LineupTitleMaxChars() = 80)

    allProgrammes = true
    covered = true
    inItems = true
    titlesOk = true
    shapeOk = true
    blockCapOk = true
    uniqueNumbers = {}
    for each channel in lineup.channels
        uniqueNumbers[channel.number.toStr()] = true
        if channel.hidden <> invalid
            allProgrammes = false
        end if
        ' The window 22:00 to 05:00 is inside the broadcast day that starts at 06:00 local: one day.
        if channel.days.count() <> 1
            shapeOk = false
        else
            day = channel.days[0]
            if day.startMs <> midnight + 21600000# or day.endMs <> midnight + 21600000# + 86400000#
                shapeOk = false
            end if
        end if
        for each day in channel.days
            if not contiguousDay(day)
                covered = false
            end if
            if day.blocks.count() > LineupFromSnapshotMaxBlocksPerDay() + 2
                blockCapOk = false
            end if
            for each block in day.blocks
                if block.itemId <> invalid
                    if not lineup.items.doesExist(block.itemId)
                        inItems = false
                    end if
                end if
            end for
        end for
    end for
    check("numbers are unique", uniqueNumbers.count() = count)
    check("no channel is hidden: each airs something", allProgrammes)
    check("one broadcast day, 06:00 to 06:00", shapeOk)
    check("every day is a contiguous cover", covered)
    check("blocks per day are capped", blockCapOk)
    check("every block's item is in the lookup", inItems)
    check("the lookup holds only what airs", lineup.items.count() > 0 and lineup.items.count() <= 126)
    for each id in lineup.items
        info = lineup.items[id]
        if len(info.title) > 80 or len(info.title) = 0 or hasControl(info.title)
            titlesOk = false
        end if
        if not (startsWith(info.title, "Film ") or startsWith(info.title, "Episode "))
            titlesOk = false
        end if
        if info.kind = "episode"
            if (type(info.season) <> "Integer" and type(info.season) <> "roInt" and type(info.season) <> "roInteger") or (type(info.episode) <> "Integer" and type(info.episode) <> "roInt" and type(info.episode) <> "roInteger") or not startsWith(info.seriesName, "Show ")
                titlesOk = false
            end if
        else if info.kind <> "movie"
            titlesOk = false
        end if
    end for
    check("every title is a capped, stripped synthetic one", titlesOk)

    ' The guide model the UI builds from it.
    model = GuideBuildModel(lineup, nowMs, GuideWindowSpanMs())
    check("the guide has a row per channel, in number order", model.rows.count() = count and model.rows[0].number = lineup.channels[0].number and model.rows[count - 1].number = lineup.channels[count - 1].number)
    cells = true
    for each row in model.rows
        if row.cells.count() = 0
            cells = false
        end if
    end for
    check("every row has cells", cells)
    check("the window opens at 22:00 and spans 7 hours", model.originMs = midnight + 79200000# and model.endMs = model.originMs + 25200000#)
    first = model.rows[0].cells[0]
    check("the first cell is a programme that holds the half hour of now", first.kind = "program" and first.shownStartMs <= model.originMs and first.endMs > model.originMs)
    onAir = GuideWhatsOn(lineup.channels[0], nowMs)
    check("what's on at now is a programme", type(onAir) = "roAssociativeArray" and onAir.item <> invalid)
    check("the flipping order is every channel, by number", GuideFlipOrder(lineup).count() = count)

    ' The ids the lineup carries are the ones PlaybackContent plays (32 lower-case hex): every block's item, and what is on air now.
    playable = true
    for each channel in lineup.channels
        for each day in channel.days
            for each block in day.blocks
                if block.itemId <> invalid
                    made = PlaybackContent({ baseUrl: "http://192.168.1.10:8096", itemId: block.itemId, deviceId: "dev-1", token: "tok-1" }, 0#)
                    if not made.ok or StrictId(block.itemId) = invalid
                        playable = false
                    end if
                end if
            end for
        end for
    end for
    check("every item id in the lineup is one PlaybackContent accepts", playable)
    what = PlaybackWhatNow(lineup.channels[0], nowMs, invalid)
    check("what to play now on the first channel is an item PlaybackContent accepts", what.action = "play" and PlaybackContent({ baseUrl: "http://192.168.1.10:8096", itemId: what.itemId, deviceId: "dev-1", token: "tok-1" }, 0#).ok)
end sub

' The kid hold's folded lists are worked out once and kept: the same values as a fresh fold, and the same object every time.
sub testKidHoldMemo()
    fresh = { genres: NameFoldNames(KidHoldGenres()), studios: StudioKeys2(KidHoldStudios()), explicitTags: NameFoldNames(KidHoldExplicitTags()), adultGenres: NameFoldNames(KidHoldAdultGenres()), goreTags: NameFoldNames(KidHoldGoreTags()), familyVetoTags: NameFoldNames(KidHoldFamilyVetoTags()), familyVetoGenres: NameFoldNames(KidHoldFamilyVetoGenres()), explicitTierTags: NameFoldNames(KidHoldExplicitTierTags()), explicitTierGenres: NameFoldNames(KidHoldExplicitTierGenres()) }
    first = KidHoldNew()
    second = KidHoldNew()
    check("the kid hold equals a fresh fold", FormatJson(first) = FormatJson(fresh))
    check("a second call gives the same hold", FormatJson(second) = FormatJson(first))
end sub

' The viewer's choices (spec 21): a channel switched off is never chosen, one switched on is always there (an opt-in one too, even when
' nothing fits it), and a viewer's number holds and orders the channels.
sub testChoices()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    choices = [
        { id: "starter:saturday-morning", state: "userHidden", numberOverride: invalid },
        { id: "starter:backyard-fort", state: "on", numberOverride: 900 },
        { id: "starter:after-hours", state: "on", numberOverride: invalid, optInConfirmed: true },
    ]
    catalog = catalogOfKeys(["saturday-morning", "backyard-fort", "after-hours", "once-upon", "couch-talk", "snowglobe", "rainy-day-matinee"])
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: choices })
    check("choices: the lineup builds", made.ok)
    if not made.ok
        return
    end if
    lineup = made.value
    ids = []
    for each channel in lineup.channels
        ids.push(channel.id)
    end for
    joined = FormatJson(ids)
    check("choices: a lineup with channels has no tooSmall", lineup.lookup("tooSmall") = invalid)
    check("choices: a channel the viewer switched off is not there", Instr(1, joined, "saturday-morning") = 0)
    check("choices: the opt-in channel the viewer switched on is there", Instr(1, joined, "starter:after-hours") > 0)
    last = lineup.channels[lineup.channels.count() - 1]
    check("choices: the viewer's number holds and orders the lineup", last.id = "starter:backyard-fort" and last.number = 900)
    ascending = true
    for index = 1 to lineup.channels.count() - 1
        if lineup.channels[index - 1].number >= lineup.channels[index].number
            ascending = false
        end if
    end for
    check("choices: numbers ascend", ascending)
    check("choices: the planner's reasons come with the lineup", type(lineup.shelf) = "roAssociativeArray")
    bad = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalogOfKeys(["saturday-morning"]), choices: [{ id: "Bad Id", state: "on", numberOverride: invalid }] })
    check("choices: a list that fails its checks counts as none", bad.ok and bad.value.channels.count() = 1)
    plain = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalogOfKeys(["after-hours"]), choices: [{ id: "starter:after-hours", state: "on", numberOverride: invalid }] })
    check("choices: a plain on is no consent for an opt-in channel", plain.ok and plain.value.channels.count() = 0 and plain.value.shelf["starter:after-hours"] = "optIn")
    catalog = StarterCatalog().value
    grownUp = StarterCatalogRecipe(catalog, "after-hours")
    kid = StarterCatalogRecipe(catalog, "saturday-morning")
    check("choices: a grown-up channel's override in the Kids band is dropped", not ChannelOverrideFits(grownUp, 5, catalog))
    check("choices: a grown-up channel's override outside the band holds", ChannelOverrideFits(grownUp, 650, catalog))
    check("choices: a kid channel's override inside the band holds", ChannelOverrideFits(kid, 30, catalog))
end sub

' #67: the viewer's own channels air beside the starters.
sub testCustomChannels()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    catalog = catalogOfKeys(["saturday-morning"])
    text = "{'formatVersion':1,'name':'My drama','seed':'7','sources':[{'type':'genre','name':'Drama'}],'timing':{'broadcastDay':{'utcOffsetMinutes':-300,'start':'06:00'}}}"
    rules = RulesReadText(text.replace("'", Chr(34))).rules
    check("custom: the test rules read", rules <> invalid)
    if rules = invalid
        return
    end if
    source = LineupCustomNew(rules).value
    number = StarterCatalogRecipe(StarterCatalog().value, "saturday-morning").number
    ' It holds the starter's own number, so that starter has none.
    mine = LineupChannelNew({ id: "custom:1", numberOverride: number, state: "on", source: source, onSinceMs: 0# }).value
    off = LineupChannelNew({ id: "custom:2", numberOverride: 601, state: "userHidden", source: source, onSinceMs: 0# }).value
    keep = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine, off], keep: keep })
    check("custom: the lineup builds", made.ok)
    if not made.ok
        return
    end if
    channels = made.value.channels
    check("custom: only the switched-on one airs, and the starter has no number to air on", channels.count() = 1)
    if channels.count() <> 1
        return
    end if
    check("custom: its id, number and name", channels[0].id = "custom:1" and channels[0].number = number and channels[0].name = "My drama")
    check("custom: its identity", channels[0].identity.kind = "custom" and channels[0].identity.rules.sources.count() = 1)
    check("custom: in the Kids band it is a kid channel", channels[0].identity.kid = true and channels[0].identity.ceiling = "PG")
    check("custom: a stand-in can be picked for it", keep.doesExist("custom:1"))
    mine = LineupChannelNew({ id: "custom:1", numberOverride: 650, state: "on", source: source, onSinceMs: 0# }).value
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine] })
    check("custom: beside the starter", made.ok and made.value.channels.count() = 2)
    if made.ok and made.value.channels.count() = 2
        check("custom: a grown-up one has a programme", made.value.channels[1].id = "custom:1" and made.value.channels[1].hidden = invalid)
    end if
    ' A starter the viewer renumbered onto a number a custom channel holds keeps its own number; one switched on whose own
    ' number is held takes another.
    mine = LineupChannelNew({ id: "custom:1", numberOverride: 20, state: "on", source: source, onSinceMs: 0# }).value
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine], choices: [{ id: "starter:saturday-morning", state: "on", numberOverride: 20 }] })
    check("custom: a viewer's number onto it is not used", made.ok and made.value.channels.count() = 2 and made.value.channels[0].number <> made.value.channels[1].number)
    mine = LineupChannelNew({ id: "custom:1", numberOverride: number, state: "on", source: source, onSinceMs: 0# }).value
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine], choices: [{ id: "starter:saturday-morning", state: "on", numberOverride: invalid }] })
    check("custom: a starter switched on moves off the held number", made.ok and made.value.channels.count() = 2 and made.value.channels[0].number <> made.value.channels[1].number)
end sub

' What a channel holds, as Fire's tally: hours and titles by show or film, anchors first among its homes.
sub testHolds()
    snapshot = { series: { "s": { name: "A Show" } }, items: [{ id: "a", isEpisode: false, name: "Short" }, { id: "b", isEpisode: false, name: "Long" }, { id: "n", isEpisode: false, name: "" }] }
    pool = [{ id: "a", seriesId: invalid, runtimeMs: 10# }, { id: "b", seriesId: invalid, runtimeMs: 50# }, { id: "e1", seriesId: "s", runtimeMs: 20# }, { id: "e2", seriesId: "s", runtimeMs: 20# }, { id: "n", seriesId: invalid, runtimeMs: 99# }]
    holds = LineupFromSnapshotHolds(pool, { "a": 3, "s": 2 }, { "a": true, "s": true }, snapshot)
    check("holds: hours and titles, a show counted once", holds.ms = 199# and holds.titles = 4)
    check("holds: most hours first, a title with no name passed over", holds.top.count() = 3 and holds.top[0].name = "Long" and holds.top[1].name = "A Show" and holds.top[2].name = "Short")
    check("holds: homes are counted, anchors first", holds.homes.titles = 2 and holds.homes.top[0].name = "Short" and holds.homes.top[0].anchor = true and holds.homes.top[1].anchor = false)
    check("holds: with no homes there are none", LineupFromSnapshotHolds(pool, {}, invalid, snapshot).homes.titles = 0)
    check("holds: nothing to air holds nothing", LineupFromSnapshotHolds([], {}, invalid, snapshot) = invalid)
    many = []
    names = []
    for i = 1 to 8
        many.push({ id: "m" + i.toStr(), seriesId: invalid, runtimeMs: (0# + i) })
        names.push({ id: "m" + i.toStr(), isEpisode: false, name: "M" + i.toStr() })
    end for
    top = LineupFromSnapshotHolds(many, {}, invalid, { series: {}, items: names }).top
    check("holds: six are listed", top.count() = 6 and top[0].name = "M8" and top[5].name = "M3")
end sub

' The pool the planner evaluated for a chosen starter is the one the day build would work out, so it is not worked out again.
sub testPooled(snapshot as object, nowMs as double)
    catalog = StarterCatalog().value
    for each household in [true, false]
        pooled = CurationIdMap()
        plan = PlannerFirstLineup({ snapshot: snapshot, serverId: SyntheticId(9, 1), utcOffsetMinutes: -300, boundaryMs: LineupDayStartMs(nowMs, -300), household: household, catalog: catalog, choices: [], taken: [], tiers: {}, pooled: pooled })
        same = plan.on.count() > 0 and pooled.count() > 0
        for each chosen in plan.on
            if pooled.doesExist(chosen.id)
                own = LineupFromSnapshotStarter(chosen, snapshot, snapshot.details, household, catalog, {})
                reused = LineupFromSnapshotStarter(chosen, snapshot, snapshot.details, household, catalog, {}, invalid, invalid, pooled[chosen.id])
                if own = invalid or reused = invalid
                    same = false
                else if FormatJson(own.dayItems) = "" or FormatJson(own.dayItems) <> FormatJson(reused.dayItems)
                    same = false
                end if
            end if
        end for
        check("pooled: the planner's pool is the channel's, collections " + household.toStr(), same)
    end for
end sub

' A viewer's change to one channel leaves today's others on and brings no other in.
sub testHeldEdit(snapshot as object, nowMs as double)
    catalog = StarterCatalog().value
    one = catalog.recipes[0]
    two = catalog.recipes[1]
    three = catalog.recipes[2]
    ids = [LineupStarterId(one.key), LineupStarterId(two.key), LineupStarterId(three.key)]
    held = { on: [[one.number, one.number], [two.number, two.number]], shelf: {}, edited: true }
    off = { id: ids[0], state: "userHidden", numberOverride: invalid, optInConfirmed: false }
    pinned = LineupFromSnapshotHeldChoices(held, [off], catalog)
    check("held: today's channels are pinned, the switched-off one not", pinned.count() = 2 and ViewerChoicesFor(pinned, ids[1]).state = "on" and ViewerChoicesFor(pinned, ids[0]).state = "userHidden")
    plan = { on: [{ id: ids[1] }, { id: ids[2] }], shelf: CurationIdMap() }
    LineupFromSnapshotHold(plan, held, [off], catalog)
    check("held: a new pick waits for tomorrow", plan.on.count() = 1 and plan.on[0].id = ids[1] and plan.shelf[ids[2]] = "belowCap")
    plan = { on: [{ id: ids[2] }], shelf: CurationIdMap() }
    LineupFromSnapshotHold(plan, held, [{ id: ids[2], state: "on", numberOverride: invalid, optInConfirmed: false }], catalog)
    check("held: the viewer's switch-on comes on at once", plan.on.count() = 1)
    ' Through the lineup: what the planner would pick does not come on over a held choice without it.
    server = SyntheticId(9, 1)
    first = LineupFromSnapshot(snapshot, server, nowMs, -300, invalid).value
    check("held: the planner picks something afresh", first.plan.on.count() > 0)
    after = LineupFromSnapshot(snapshot, server, nowMs, -300, { knownPlan: { on: [], shelf: {}, edited: true } }).value
    check("held: nothing else comes on", after.plan.on.count() = 0)
end sub

' A channel switched off today keeps its titles' homes, and one switched on since airs only what is left (Fire's basis).
sub testBasis(snapshot as object, nowMs as double)
    catalog = StarterCatalog().value
    twin = {}
    twin.append(StarterCatalogRecipe(catalog, "saturday-morning"))
    twin.key = "saturday-morning-twin"
    twin.number = 7
    first = starterFor(snapshot, StarterCatalogRecipe(catalog, "saturday-morning"), true)
    two = {}
    two.append(catalog)
    two.recipes = [first.recipe, twin]
    server = SyntheticId(9, 1)
    ' The first homes every title; switched off, it still does, so the twin (not in the basis) airs only guests, unweighted.
    plan = { on: [{ id: LineupStarterId(twin.key), recipe: twin, number: 7 }], basis: [first.recipe.number] }
    qualified = [starterFor(snapshot, twin, true)]
    off = LineupFromSnapshotCurateOn(qualified, plan, snapshot, snapshot.details, invalid, { household: true, pools: invalid }, two, server, -300, nowMs, {}, PoolIndexNew(snapshot))
    check("basis: the switched-off channel still homes its titles", off.count() = 1 and off[0].homed.count() > 0)
    check("basis: the one switched on since takes none of them", qualified[0].homed.count() = 0)
    ' Through the lineup, from a kept choice: the basis reaches the curation, its pools are kept and it is kept again.
    pools = {}
    known = { on: [[twin.number, twin.number]], shelf: {}, basis: [first.recipe.number], held: true, edited: false }
    made = LineupFromSnapshot(snapshot, server, nowMs, -300, { catalog: two, knownPlan: known, pools: pools })
    check("basis: the lineup builds", made.ok)
    if not made.ok then return
    channel = channelOf(made.value, LineupStarterId(twin.key))
    check("basis: the channel switched on since homes nothing", channel <> invalid and channel.holds.homes.titles = 0)
    check("basis: the switched-off channel's pool is kept", pools.doesExist(first.recipe.number.toStr()) and pools.curated.doesExist(first.recipe.number.toStr()))
    check("basis: kept again with the choice", FormatJson(made.value.plan.basis) = FormatJson(known.basis))
end sub

' Today's programmes hold through a library change (KeptDays.bs): a gone title's slots ahead are filled, the rest airs as first built.
sub testKeptLineup()
    ' 22:17 local: the whole window is still ahead of most blocks.
    nowMs = 1762578000000# + 80220000#
    snapshot = SyntheticSnapshotOf().value
    catalog = catalogOfKeys(["saturday-morning"])
    server = SyntheticId(9, 1)
    kept = { rows: {}, items: {}, series: {}, stamp: "", changed: false }
    first = LineupFromSnapshot(snapshot, server, nowMs, -300, { catalog: catalog, keptDays: kept })
    check("kept lineup: the first build", first.ok)
    if not first.ok then return
    check("kept lineup: today's days are kept", kept.changed and kept.rows.count() > 0)
    gone = invalid
    for each day in first.value.channels[0].days
        for each block in day.blocks
            if gone = invalid and block.itemId <> invalid and block.startMs > nowMs then gone = block.itemId
        end for
    end for
    check("kept lineup: a programme is ahead", gone <> invalid)
    smaller = {}
    smaller.append(snapshot)
    smaller.items = []
    for each entry in snapshot.items
        if entry.id <> gone then smaller.items.push(entry)
    end for
    ' A relaunch: every day is kept, so none is laid out again, and what airs is the same.
    kept.changed = false
    relaunch = LineupFromSnapshot(snapshot, server, nowMs, -300, { catalog: catalog, keptDays: kept })
    check("kept lineup: a rebuild lays no day out", relaunch.ok and first.value.stats.laidOut > 0 and relaunch.value.stats.laidOut = 0)
    check("kept lineup: a rebuild airs the same days", relaunch.ok and not kept.changed and FormatJson(first.value.channels[0].days) <> "" and FormatJson(relaunch.value.channels[0].days) = FormatJson(first.value.channels[0].days))
    ' A kept day is not laid out: built again with no film groups or weights to lay one out with, it still airs.
    found = starterFor(snapshot, catalog.recipes[0], true)
    items = {}
    for each entry in snapshot.items
        items[entry.id] = entry
    end for
    n = first.value.channels[0].days[0].n
    fromMs = first.value.channels[0].days[0].startMs
    held = KeptDaysHold({ rows: {}, stamp: "" }, found, items, nowMs, nowMs + 86400000#)
    laid = LineupFromSnapshotDays(found.settings, found.dayItems, n, n, fromMs, nowMs + 3600000#, 200, { truncated: false }, {}, {}, {}, held, found.id)
    check("kept day: known once laid out", laid.ok and KeptDayHas(held, found.id, n, fromMs))
    relaid = LineupFromSnapshotDays(found.settings, found.dayItems, n, n, fromMs, nowMs + 3600000#, 200, { truncated: false }, invalid, {}, invalid, held, found.id)
    check("kept day: not laid out again", relaid.ok and FormatJson(laid.value) <> "" and FormatJson(relaid.value) = FormatJson(laid.value))
    check("kept day: none past the hold", not KeptDayHas(held, found.id, n, held.untilMs))
    check("kept day: none before it is built", not KeptDayHas(held, found.id, n + 100#, fromMs))
    kept.changed = false
    second = LineupFromSnapshot(smaller, server, nowMs, -300, { catalog: catalog, keptDays: kept })
    check("kept lineup: the second build", second.ok)
    if not second.ok then return
    same = true
    present = false
    before = first.value.channels[0].days[0].blocks
    after = second.value.channels[0].days[0].blocks
    for each block in after
        if block.itemId <> invalid and block.itemId = gone and block.startMs > nowMs then present = true
    end for
    for each old in before
        if old.itemId <> invalid and old.itemId <> gone
            found = false
            for each block in after
                if block.startMs = old.startMs and block.itemId <> invalid and block.itemId = old.itemId then found = true
            end for
            same = same and found
        end if
    end for
    check("kept lineup: the gone title is not ahead", not present)
    check("kept lineup: every other programme airs at its time", same and kept.changed)
    ' The same file comes back under a new ID (a rebuilt library): it takes its slot back.
    renamed = SyntheticId(7, 1)
    moved = {}
    moved.append(snapshot)
    moved.items = []
    for each entry in snapshot.items
        if entry.id = gone
            copy = {}
            copy.append(entry)
            copy.id = renamed
            moved.items.push(copy)
        else
            moved.items.push(entry)
        end if
    end for
    moved.details = {}
    moved.details.append(snapshot.details)
    if snapshot.details.doesExist(gone) then moved.details[renamed] = snapshot.details[gone]
    again = { rows: {}, items: {}, series: {}, stamp: "", changed: false }
    LineupFromSnapshot(snapshot, server, nowMs, -300, { catalog: catalog, keptDays: again })
    third = LineupFromSnapshot(moved, server, nowMs, -300, { catalog: catalog, keptDays: again })
    heir = false
    if third.ok
        for each old in before
            if old.itemId <> invalid and old.itemId = gone and old.startMs > nowMs
                for each block in third.value.channels[0].days[0].blocks
                    if block.startMs = old.startMs and block.itemId <> invalid and block.itemId = renamed then heir = true
                end for
            end if
        end for
    end if
    check("kept lineup: a re-imported title takes its slot back", heir)
end sub

' A box set's films are one group on the air, as Fire: the walk takes them in release order.
sub testFilmSeries()
    nowMs = 1762578000000# + 80220000#
    catalog = catalogOfKeys(["saturday-morning"])
    snapshot = SyntheticSnapshotOf().value
    apart = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog }).value
    members = []
    for each entry in starterFor(snapshot, catalog.recipes[0], true).entries
        if not entry.isEpisode then members.push(entry.id)
    end for
    id = String(32, "c")
    snapshot.collections[id] = { id: id, name: "Test Collection", movies: members, episodes: [], series: [], seasons: [] }
    found = starterFor(snapshot, catalog.recipes[0], true)
    check("film series: a box set's films are grouped", members.count() > 3 and found.films.count() = members.count() and found.films[members[0]] = id)
    together = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog }).value
    check("film series: the channel airs them as a series", FormatJson(apart.channels[0].days) <> "" and FormatJson(together.channels[0].days) <> FormatJson(apart.channels[0].days))

    ' Each time one of them airs, it is the one released after the last (and the first again after the newest).
    set = []
    for each item in found.dayItems
        if found.films.doesExist(item.id) then set.push(item)
    end for
    turnOf = {}
    ordered = SchedSort(set, SchedReleaseCompare)
    for i = 0 to ordered.count() - 1
        turnOf[ordered[i].id] = i
    end for
    check("film series: they air in release order", outOfTurn(found, turnOf, nowMs, found.films) = 0)
    check("film series: ungrouped, the same films do not", outOfTurn(found, turnOf, nowMs, {}) > 0)
end sub

' Over two days of `found` built with `films`, how many times a film of `turnOf` (its place in release order) follows another without
' being the next one released; -1 when the days do not build or no film follows another. Each day's seed starts the series somewhere
' new, so the order is read within a day.
function outOfTurn(found as object, turnOf as object, nowMs as double, films as object) as integer
    n = SchedFloorDiv(nowMs + found.settings.offsetMs - found.settings.startMs, found.settings.epochMs)
    built = LineupFromSnapshotDays(found.settings, found.dayItems, n, n + 1#, nowMs - 172800000#, nowMs + 172800000#, 200, { truncated: false }, {}, {}, films)
    if not built.ok then return -1
    followed = 0
    wrong = 0
    for each day in built.value
        last = invalid
        for each block in day.blocks
            if block.itemId <> invalid
                turn = turnOf.lookup(block.itemId)
                if turn <> invalid
                    if last <> invalid
                        followed = followed + 1
                        if turn <> (last + 1) mod turnOf.count() then wrong = wrong + 1
                    end if
                    last = turn
                end if
            end if
        end for
    end for
    if followed = 0 then return -1
    return wrong
end function

' The curation cuts the curated starters' pools together, and a relaunch reads the kept cut.
sub testCuration()
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    fresh = curationStarters(snapshot, catalog)
    check("curation: the starters are curated", fresh.count() = 2 and fresh[0].curation <> invalid and fresh[1].curation <> invalid)
    before = [idsOf(fresh[0].entries), idsOf(fresh[1].entries)]
    pools = {}
    LineupFromSnapshotCurate(fresh, snapshot, snapshot.details, invalid, pools)
    cutOnly = true
    total = 0
    weighed = 0
    for i = 0 to 1
        for each entry in fresh[i].entries
            if not before[i].doesExist(entry.id) then cutOnly = false
        end for
        total = total + fresh[i].entries.count()
        weighed = weighed + fresh[i].weights.count()
    end for
    print "     curation: "; before[0].count() + before[1].count(); " pool items, "; total; " after, "; weighed; " weighted titles"
    check("curation: it only takes titles out", cutOnly)
    ' Both want the same titles: the lower number homes every one, and the other airs them as guests, unweighted.
    check("curation: a title both channels want has one home", fresh[0].weights.count() > 0 and fresh[1].weights.count() = 0 and fresh[1].entries.count() > 0)
    check("curation: home titles are weighted", weighed > 0)
    check("curation: each channel still has its day items", fresh[0].dayItems.count() = fresh[0].entries.count() and fresh[1].dayItems.count() = fresh[1].entries.count())
    ' The channel that homes the titles counts them as its own; the guest channel has none.
    held = LineupFromSnapshotHolds(fresh[0].entries, fresh[0].weights, fresh[0].homed, snapshot)
    check("curation: a channel's homes are counted", held.homes.titles > 0 and fresh[1].homed.count() = 0)
    again = curationStarters(snapshot, catalog)
    known = ParseJson(FormatJson(pools.curated))
    LineupFromSnapshotCurate(again, snapshot, snapshot.details, known, invalid)
    same = true
    for i = 0 to 1
        for each part in ["dayItems", "weights", "keeps", "homed"]
            if FormatJson(again[i][part]) = "" or FormatJson(again[i][part]) <> FormatJson(fresh[i][part]) then same = false
        end for
    end for
    check("curation: the kept cut gives the same channels", same)
    ' The day is laid out with the cut's title weights and series caps: either one changes what it airs.
    settings = fresh[0].settings
    title = TitleIdOf(fresh[0].entries[0])
    heavy = {}
    heavy[title] = 3
    ' Caps trim series only, and this channel airs films, so the caps are tried over the library's episodes.
    episodes = []
    capped = {}
    for each entry in snapshot.items
        if entry.isEpisode
            episodes.push(entry)
            capped[TitleIdOf(entry)] = 1800000#
        end if
    end for
    shows = LineupFromSnapshotDayItems(episodes, snapshot.details)
    plain = dayText(settings, fresh[0].dayItems, {}, {})
    check("curation: the days are laid out with the weights", plain <> "" and dayText(settings, fresh[0].dayItems, heavy, {}) <> plain)
    whole = dayText(settings, shows, {}, {})
    check("curation: the days are laid out with the series caps", whole <> "" and dayText(settings, shows, {}, capped) <> whole)
    on = [fresh[0].curation, fresh[1].curation]
    older = ParseJson(FormatJson(pools.curated))
    older[on[0].number.toStr()].delete("homed")
    check("curation: a cut kept without homes is worked out again", LineupFromSnapshotKeptCurated(snapshot.items, on, older) = invalid)
    known.delete(on[0].number.toStr())
    check("curation: a kept cut of other channels is worked out again", LineupFromSnapshotKeptCurated(snapshot.items, on, known) = invalid)
end sub

' The blocks of the day around the test's now, as text; "" when it does not build.
function dayText(settings as object, dayItems as object, weights as object, keeps as object) as string
    nowMs = 1762578000000# + 80220000#
    n = SchedFloorDiv(nowMs + settings.offsetMs - settings.startMs, settings.epochMs)
    built = LineupFromSnapshotDays(settings, dayItems, n, n, nowMs, nowMs + 86400000#, 64, { truncated: false }, weights, keeps)
    if not built.ok then return ""
    return FormatJson(built.value)
end function

function curationStarters(snapshot as object, catalog as object) as object
    out = []
    ' A second channel of the same recipe under another key, so the two want the same titles.
    twin = {}
    twin.append(StarterCatalogRecipe(catalog, "saturday-morning"))
    twin.key = "saturday-morning-twin"
    twin.number = 7
    for each recipe in [StarterCatalogRecipe(catalog, "saturday-morning"), twin]
        out.push(starterFor(snapshot, recipe, true))
    end for
    return out
end function

function idsOf(entries as object) as object
    ids = {}
    for each entry in entries
        ids[entry.id] = true
    end for
    return ids
end function

' The Odds & Ends channels air what no other channel does, and never what an opt-in or a switched-off channel holds.
sub testLeftovers()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    catalog = catalogOfKeys(["saturday-morning", "after-hours"])
    catalog.leftovers = StarterCatalog().value.leftovers
    ids = ["leftovers:kids-odds-and-ends", "leftovers:family-odds-and-ends", "leftovers:teen-odds-and-ends", "leftovers:odds-and-ends"]

    keep = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, keep: keep })
    check("leftovers: the lineup builds", made.ok)
    if not made.ok
        return
    end if
    check("leftovers: Odds & Ends airs at 199", keep.doesExist(ids[3]) and channelOf(made.value, ids[3]).number = 199)
    holds = channelOf(made.value, ids[3]).holds
    check("leftovers: it says what it holds", holds <> invalid and holds.titles > 0 and holds.top.count() > 0 and holds.homes.titles = 0)
    check("leftovers: its identity", channelOf(made.value, ids[3]).identity.kind = "leftovers" and channelOf(made.value, ids[3]).identity.kid = false)
    seen = {}
    twice = 0
    for each channelId in keep
        for each entry in keep[channelId].entries
            if seen.doesExist(entry.id) then twice = twice + 1
            seen[entry.id] = true
        end for
    end for
    check("leftovers: nothing airs both there and on another channel", twice = 0)
    if keep.doesExist(ids[0])
        hold = KidHoldNew()
        refused = 0
        for each entry in keep[ids[0]].entries
            series = invalid
            if entry.seriesId <> invalid then series = snapshot.series.lookup(entry.seriesId)
            if not KidHoldAdmits(hold, entry, series) then refused = refused + 1
        end for
        check("leftovers: the Tots one airs only what the kid hold admits", refused = 0)
    end if

    ' A relaunch: the kept pools give the same channels without being worked out again.
    pools = {}
    first = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, pools: pools }).value
    keptAgain = {}
    second = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, knownPlan: first.plan, knownPools: ParseJson(FormatJson(pools)), keep: keptAgain }).value
    check("leftovers: each pool is kept", pools.doesExist(ids[0]) and pools.doesExist(ids[3]))
    check("leftovers: kept pools give the same channels", FormatJson(second.channels) <> "" and FormatJson(second.channels) = FormatJson(first.channels) and keptIds(keptAgain) = keptIds(keep))
    bad = ParseJson(FormatJson(pools))
    bad[ids[3]] = [-1]
    check("leftovers: a kept list that does not fit is worked out again", LineupFromSnapshotKeptLeftovers(snapshot.items, catalog, bad) = invalid)

    ' The starter switched off: its titles stay off every Odds & Ends channel, and they were all it took.
    starterPool = keep["starter:saturday-morning"].entries
    hidden = [{ id: "starter:saturday-morning", state: "userHidden", numberOverride: invalid }]
    keptOff = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: hidden, keep: keptOff })
    check("leftovers: the hidden starter does not air", made.ok and not keptOff.doesExist("starter:saturday-morning") and keptOff.count() > 0)
    check("leftovers: a switched-off channel's titles air on none", starterPool.count() > 0 and countShared(keptOff, starterPool) = 0)

    ' The viewer's own channel on 199 moves Odds & Ends; switched off, its titles air on none all the same.
    text = "{'formatVersion':1,'name':'My drama','seed':'7','sources':[{'type':'genre','name':'Drama'}],'timing':{'broadcastDay':{'utcOffsetMinutes':-300,'start':'06:00'}}}"
    source = LineupCustomNew(RulesReadText(text.replace("'", Chr(34))).rules).value
    mine = LineupChannelNew({ id: "custom:1", numberOverride: 199, state: "on", source: source, onSinceMs: 0# }).value
    moved = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine], keep: moved })
    check("leftovers: a held number moves it", made.ok and channelOf(made.value, ids[3]) <> invalid and channelOf(made.value, ids[3]).number <> 199)
    dramas = moved["custom:1"].entries
    mine = LineupChannelNew({ id: "custom:1", numberOverride: 199, state: "userHidden", source: source, onSinceMs: 0# }).value
    keptOff = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, custom: [mine], keep: keptOff })
    check("leftovers: a switched-off own channel's titles air on none", made.ok and dramas.count() > 0 and countShared(keptOff, dramas) = 0)

    ' Odds & Ends itself switched off is not aired.
    off = [{ id: ids[3], state: "userHidden", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { catalog: catalog, choices: off })
    check("leftovers: one switched off does not air", made.ok and channelOf(made.value, ids[3]) = invalid)
end sub

function channelOf(lineup as object, id as string) as dynamic
    for each channel in lineup.channels
        if channel.id = id then return channel
    end for
    return invalid
end function

' How many of `entries` the Odds & Ends channels of `keep` air.
function countShared(keep as object, entries as object) as integer
    wanted = {}
    for each entry in entries
        wanted[entry.id] = true
    end for
    shared = 0
    for each channelId in keep
        if Left(channelId, 10) = "leftovers:"
            for each entry in keep[channelId].entries
                if wanted.doesExist(entry.id) then shared = shared + 1
            end for
        end if
    end for
    return shared
end function

sub main()
    m.total = 0
    m.failed = 0
    testSnapshot()
    testTitles()
    testItemInfo()
    testRefusals()
    testOneStarter()
    testNarrowedKidsRecipes()
    testEmptyLineup()
    testHousehold()
    testKidHoldMemo()
    testLineup()
    testChoices()
    testCustomChannels()
    testLeftovers()
    testCuration()
    testFilmSeries()
    testKeptLineup()
    testHolds()
    testBasis(SyntheticSnapshotOf().value, 1762578000000# + 80220000#)
    testHeldEdit(SyntheticSnapshotOf().value, 1762578000000# + 80220000#)
    testPooled(SyntheticSnapshotOf().value, 1762578000000# + 80220000#)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' 6c-3: what the stand-in is picked from (StandInPool.bs), kept by the engine run through its `keep` option: one entry per channel of the lineup, the channel's
' settings and the entries of its pool BY REFERENCE (the snapshot's own objects, not copies), and never part of the lineup itself.
sub testStandInKept(snapshot as object, kept as object, lineup as object)
    byId = {}
    for each entry in snapshot.items
        byId[entry.id] = entry
    end for
    check("the lineup holds no pool of its own", lineup.channels[0].doesExist("entries") = false and lineup.channels[0].doesExist("pool") = false)
    check("one kept pool per channel of the lineup", kept.count() = lineup.channels.count())
    everyChannel = true
    airedInPool = true
    kidsOnly = true
    hold = KidHoldNew()
    for each channel in lineup.channels
        pool = kept[channel.id]
        if type(pool) <> "roAssociativeArray"
            everyChannel = false
        else
            ids = {}
            for each entry in pool.entries
                ids[entry.id] = true
                ' A kids-band channel's pool is the kids tier alone: the stand-in can never take a title the channel could not air.
                ' Kids' and Teens' Odds & Ends (66, 99) are family and teen channels, held as LeftoversPool holds them.
                if channel.number <= 99 and not (channel.identity.kind = "leftovers" and channel.number > 33)
                    ofSeries = invalid
                    if entry.seriesId <> invalid
                        ofSeries = snapshot.series[entry.seriesId]
                    end if
                    if not KidHoldAdmits(hold, entry, ofSeries)
                        kidsOnly = false
                    end if
                end if
            end for
            for each day in channel.days
                for each block in day.blocks
                    if block.itemId <> invalid and not ids.doesExist(block.itemId)
                        airedInPool = false
                    end if
                end for
            end for
        end if
    end for
    check("every channel of the lineup has its kept pool", everyChannel)
    check("everything a channel airs is in its kept pool", airedInPool)
    check("a kids-band channel's kept pool is the kids tier alone", kidsOnly)

    ' By reference: a change made to the snapshot's entry afterwards is seen through the pool (a copy would not see it).
    pool = kept[lineup.channels[0].id]
    first = pool.entries[0]
    byId[first.id].standInMark = 7
    check("a pool entry is the snapshot's own entry, not a copy", first.standInMark = 7)

    ' The answer over the real pool: the whole pool, never a title outside it, never an excluded one, the same twice, with the hashes reused the second time (the store is the one a lineup run holds).
    store = StandInPoolStoreNew()
    store.channels = kept
    channel = lineup.channels[0]
    blockStart = lineup.nowMs
    request = { requestId: 9, channelId: channel.id, blockStartHi: MsPartsOf(blockStart).hi, blockStartLo: MsPartsOf(blockStart).lo, lengthHi: 7, lengthLo: 200000, exclude: [] }
    answer = StandInPoolAnswer(store, request)
    check("the answer over the real pool is ok and fills the block", answer.ok and answer.requestId = 9 and answer.items.count() >= 1)
    coveredMs = 0#
    inPool = true
    ids = {}
    for each entry in pool.entries
        ids[entry.id] = true
    end for
    for each item in answer.items
        coveredMs = coveredMs + item.runtimeMs
        if not ids.doesExist(item.id)
            inPool = false
        end if
    end for
    check("every stand-in item is in the channel's pool and the block is covered", inPool and coveredMs >= 7200000#)
    hashed = store.hashes.count()
    check("the first pick hashed the airable pool", hashed >= answer.items.count())
    again = StandInPoolAnswer(store, request)
    check("the same request gives the same answer", FormatJson(again) = FormatJson(answer))
    check("the second pick hashed nothing new", store.hashes.count() = hashed)
    request.exclude = [answer.items[0].id]
    barred = StandInPoolAnswer(store, request)
    check("an excluded id is never a stand-in", barred.ok and barred.items.count() >= 1 and barred.items[0].id <> answer.items[0].id)
end sub

' The pools of a stand-in store as text: each channel and its entries' ids, in order (the entries themselves are shared between channels).
function keptIds(store as object) as string
    out = []
    for each id in store
        ids = [id]
        for each entry in store[id].entries
            ids.push(entry.id)
        end for
        out.push(ids.join(","))
    end for
    return out.join(";")
end function
