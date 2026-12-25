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
        { id: SyntheticId(1, 1), kind: "movie", libraryId: SyntheticId(5, 1), name: "Bad" + Chr(10) + "Title" + Chr(7), productionYear: 2002, runtimeMs: 6000000#, createdAtMs: 0# },
        { id: SyntheticId(1, 2), kind: "movie", libraryId: SyntheticId(5, 1), runtimeMs: 6000000#, createdAtMs: 0# },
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
    late = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { timer: expiredTimer(), budgetMs: 1 })
    check("a spent time budget before the lineup is chosen is a refusal, not an empty lineup", not late.ok)
end sub

' "Use my collections" (#263): the `household` option, default on; off drops a starter's household-only collection sources, and a starter with none left airs nothing.
sub testHousehold()
    check("household: on by default", LineupFromSnapshotOptions(invalid).household = true)
    check("household: the option can switch it off", LineupFromSnapshotOptions({ household: false }).household = false)
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    collections = CollectionNamesOfSnapshot(snapshot).value
    names = LibraryNamesNew(snapshot, collections)
    base = StarterCatalogRecipe(catalog, "saturday-morning")
    ' A copy: the catalog may hand out the same recipe to every test, and this one changes its sources.
    recipe = {}
    recipe.append(base)
    mine = String(32, "a")
    served = String(32, "b")
    snapshot.collections[mine] = { id: mine, name: "Family Movie Night", movies: [], episodes: [], series: [], seasons: [] }
    snapshot.collections[served] = { id: served, name: "Box Set Collection", movies: [], episodes: [], series: [], seasons: [] }
    recipe.sources = [{ kind: "collection", id: mine, extras: [] }]
    kept = LineupFromSnapshotQualifyOr(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details, true, true)
    check("household on: a household collection source stays", type(kept) = "roAssociativeArray" and kept.rules.sources.count() = 1)
    gone = LineupFromSnapshotQualifyOr(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details, true, false)
    check("household off: a starter whose only source is a household collection airs nothing", gone = invalid)
    recipe.sources = [{ kind: "collection", id: served, extras: [] }]
    stays = LineupFromSnapshotQualifyOr(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details, true, false)
    check("household off: a server's own collection source stays", type(stays) = "roAssociativeArray" and stays.rules.sources.count() = 1)
end sub

sub testCandidateCap()
    snapshot = SyntheticSnapshotOf().value
    nowMs = 1762578000000# + 80220000#
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3 })
    check("three candidates: ok", made.ok)
    check("three were looked at", made.value.stats.considered = 3)
    check("fewer than the threshold qualify, so nothing is on", made.value.channels.count() = 0 and made.value.items.count() = 0)
    check("the candidate cap is the reason", hasReason(made.value.stats, "candidate cap"))
    check("the finalise threshold is the other", hasReason(made.value.stats, "fewer than the finalise threshold qualify"))
    check("an empty lineup with nothing switched off: too small", made.value.tooSmall = true)
    ' The kept thin starters (LineupKept.bs) are not worked out again and the answer is the same.
    known = {}
    for each number in made.value.stats.thinNumbers
        known[number.toStr()] = true
    end for
    again = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3, knownThin: known })
    check("known thin starters: same answer", again.ok and known.count() > 0 and FormatJson(again.value.stats) = FormatJson(made.value.stats) and FormatJson(again.value.thin) = FormatJson(made.value.thin))
    ' Skipping is by the list, not by looking: a number on it is left out though it would qualify.
    pools = {}
    keptPools = {}
    all = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { pools: pools, keep: keptPools }).value
    skip = {}
    skip[all.channels[0].number.toStr()] = true
    less = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { knownThin: skip }).value
    check("a known thin number is not worked out", less.channels[0].number <> all.channels[0].number)
    ' Kept pools (LineupKept.bs): the same lineup without evaluating them again. FormatJson answers "" for a value it cannot write, so each text is checked to be there.
    keptAgain = {}
    second = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { knownPools: ParseJson(FormatJson(pools)), keep: keptAgain }).value
    check("kept pools: one per qualifying starter", pools.count() = all.stats.qualifying and all.stats.qualifying > 0)
    for each part in ["channels", "items", "stats"]
        check("kept pools: same " + part, FormatJson(all[part]) <> "" and FormatJson(second[part]) = FormatJson(all[part]))
    end for
    check("kept pools: the stand-in's pools are the same", keptIds(keptPools) <> "" and keptIds(keptAgain) = keptIds(keptPools))
    for each bad in [[-1], [snapshot.items.count()], ["0"], [1.5], "0", invalid]
        check("kept pools: a list that does not fit is worked out again " + FormatJson(bad), LineupFromSnapshotKeptPool(snapshot.items, bad) = invalid)
    end for
    check("kept pools: a list that fits names the items", LineupFromSnapshotKeptPool(snapshot.items, [1, 0])[0].id = snapshot.items[1].id)
    hidden = [{ id: "starter:saturday-morning", state: "userHidden", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3, choices: hidden })
    check("an empty lineup with a channel switched off: not said to be too small", made.ok and made.value.tooSmall = false)
    hidden = [{ id: "starter:after-hours", state: "userHidden", numberOverride: invalid }]
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3, choices: hidden })
    check("an opt-in channel switched off changes nothing", made.ok and made.value.tooSmall = true)
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3, household: false })
    check("an empty lineup with the household's collections off: not said to be too small", made.ok and made.value.tooSmall = false)
end sub

' One starter on its own: the days of the guide window across two broadcast days, and determinism.
sub testOneStarter()
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    collections = CollectionNamesOfSnapshot(snapshot).value
    names = LibraryNamesNew(snapshot, collections)
    recipe = StarterCatalogRecipe(catalog, "saturday-morning")
    found = LineupFromSnapshotQualify(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details)
    check("a kid starter qualifies over the synthetic library", type(found) = "roAssociativeArray")
    again = LineupFromSnapshotQualify(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details)
    check("determinism: the same starter, the same day items", FormatJson(found.dayItems) = FormatJson(again.dayItems))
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

' Catalog 5's qualifying bar: Couch Talk is the catalog's single lane for the Talk genre (a niche recipe), and the synthetic library gives its pool
' a little under 12 airable hours, more than the niche bar's 6. It qualifies; the same recipe with the standard bar does not.
sub testQualifyingBar()
    snapshot = SyntheticSnapshotOf().value
    catalog = StarterCatalog().value
    collections = CollectionNamesOfSnapshot(snapshot).value
    names = LibraryNamesNew(snapshot, collections)
    niche = StarterCatalogRecipe(catalog, "couch-talk")
    check("Couch Talk carries the niche bar", niche.qualifyingBar = "niche")
    check("a niche recipe qualifies on 6 airable hours", type(LineupFromSnapshotQualify(niche, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details)) = "roAssociativeArray")
    standard = {}
    for each key in niche
        standard[key] = niche[key]
    end for
    standard.qualifyingBar = "standard"
    check("the same recipe with the standard bar does not", type(LineupFromSnapshotQualify(standard, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details)) <> "roAssociativeArray")
    unknown = {}
    for each key in niche
        unknown[key] = niche[key]
    end for
    unknown.qualifyingBar = "Niche"

    check("an unknown bar is never a lower one", type(LineupFromSnapshotQualify(unknown, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details)) <> "roAssociativeArray")
    ' Defence in depth: a kid recipe is held to the standard bar even if a hand-built recipe says niche.
    kid = StarterCatalogRecipe(catalog, "saturday-morning")
    handBuilt = {}
    for each key in kid
        handBuilt[key] = kid[key]
    end for
    handBuilt.qualifyingBar = "niche"
    check("a kid recipe that says niche is held to the standard bar", LineupFromSnapshotBarOf(handBuilt) = "standard")
    check("a recipe with no kidSafe answer is held to the standard bar", LineupFromSnapshotBarOf({ qualifyingBar: "niche" }) = "standard")
    check("a grown-up niche recipe keeps its bar", LineupFromSnapshotBarOf(niche) = "niche")
    check("a grown-up standard recipe keeps its bar", LineupFromSnapshotBarOf(standard) = "standard")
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
    check("Backyard Fort is too thin to be a channel here", LineupFromSnapshotQualify(fort, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details) = invalid)
    for each key in ["robot-factory", "giggle-garage"]
        recipe = StarterCatalogRecipe(catalog, key)
        check(key + " does not qualify here: its titles lack kid evidence", LineupFromSnapshotQualify(recipe, SyntheticServerId(), -300, collections, names, snapshot, snapshot.details) = invalid)
    end for
end sub

' The shared run: 5 channels.
sub testLineup()
    snapshot = SyntheticSnapshotOf().value
    ' 2025-11-08 22:17 at UTC-5: local midnight is 1762578000000, and now is 22 h 17 min after it. The guide window is 22:00 to 05:00.
    midnight = 1762578000000#
    nowMs = midnight + 80220000#
    clock = CreateObject("roTimespan")
    kept = {}
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxChannels: 5, timer: clock, budgetMs: 600000, keep: kept })
    print "     engine run: " + clock.totalMilliseconds().toStr() + " ms"
    check("the lineup builds", made.ok)
    if not made.ok
        print "     " + made.reason
        return
    end if
    lineup = made.value
    check("the lineup carries nowMs", lineup.nowMs = nowMs)
    testStandInKept(snapshot, kept, lineup)
    check("five channels (the channel cap)", lineup.channels.count() = 5)
    check("the channel cap is the reason", hasReason(lineup.stats, "channel cap"))
    ' The numbers below are what the engine gives over this library, pinned as a regression guard; the properties that explain them are asserted on their own
    ' (testNarrowedKidsRecipes: why 20, 28 and 60 are absent; the loop further down: a kids-band channel airs only the kids tier). Which five come first
    ' follows the catalog and the holds: a kids channel airs only kid-rated titles with made-for-kids evidence (kid-hold-6), and since catalog 6 (#591) the
    ' kids recipes stop copying Saturday Morning, so over the synthetic library Saturday Morning (16) and one more kids channel (36) fill; three General
    ' channels follow. Backyard Fort (20), Robot Factory (28) and Giggle Garage (60) are absent because their titles here lack kid evidence or are too few.
    check("numbered as the catalog numbers them, ascending", FormatJson(numbersOf(lineup)) = "[16,36,110,118,122]")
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
        if channel.number <= 99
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
    check("stats count what was looked at", lineup.stats.qualifying = 5 and lineup.stats.channels = 5 and lineup.stats.considered <= LineupFromSnapshotMaxCandidates() and not lineup.stats.truncated)
    check("the defaults hold more than the finalise threshold", LineupFromSnapshotMaxChannels() >= LineupFinaliseThreshold() and LineupFromSnapshotMaxBlocksPerDay() > 28 and LineupTitleMaxChars() = 80)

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
    check("numbers are unique", uniqueNumbers.count() = 5)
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
    check("the guide has a row per channel, in number order", model.rows.count() = 5 and model.rows[0].number = 16 and model.rows[4].number = 122)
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
    check("the flipping order is every channel, by number", GuideFlipOrder(lineup).count() = 5)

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
    made = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxChannels: 5, choices: choices })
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
    check("choices: five channels", lineup.channels.count() = 5)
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
    check("choices: the planner's misses are listed as thin", type(lineup.thin) = "roArray")
    bad = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 3, choices: [{ id: "Bad Id", state: "on", numberOverride: invalid }] })
    check("choices: a list that fails its checks counts as none", bad.ok and bad.value.stats.considered = 3)
    plain = LineupFromSnapshot(snapshot, SyntheticServerId(), nowMs, -300, { maxCandidates: 0, choices: [{ id: "starter:after-hours", state: "on", numberOverride: invalid }] })
    check("choices: a plain on is no consent for an opt-in channel", plain.ok and plain.value.stats.considered = 0)
    catalog = StarterCatalog().value
    grownUp = StarterCatalogRecipe(catalog, "after-hours")
    kid = StarterCatalogRecipe(catalog, "saturday-morning")
    check("choices: a grown-up channel's override in the Kids band is dropped", not LineupFromSnapshotOverrideFits(grownUp, 5) and LineupFromSnapshotNumberOf([{ id: "starter:after-hours", state: "on", numberOverride: 5, optInConfirmed: true }], grownUp) = 504)
    check("choices: a grown-up channel's override outside the band holds", LineupFromSnapshotOverrideFits(grownUp, 650))
    check("choices: a kid channel's override inside the band holds", LineupFromSnapshotOverrideFits(kid, 30))
end sub

sub main()
    m.total = 0
    m.failed = 0
    testSnapshot()
    testTitles()
    testItemInfo()
    testRefusals()
    testOneStarter()
    testQualifyingBar()
    testNarrowedKidsRecipes()
    testCandidateCap()
    testHousehold()
    testKidHoldMemo()
    testLineup()
    testChoices()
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
                if channel.number <= 99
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
