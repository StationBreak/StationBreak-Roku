' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test for the channel builder's lineup edits (issue #67): AddCustom, ReplaceCustom, Reseed and RemoveCustom in
' LineupEdits.bs. Ported from the reference's CustomEditsTest.kt and CustomTierEditsTest.kt, same names and data (the
' customLimit tests are not: Pro is post-v1, #36), with LineupEditsTest.kt's replaceCustomWithASwapMarksTheSwapHolder and
' this port's own consent gate test. Run with lineupedits.test.brs, whose main() calls CustomEditsMain and whose helpers it uses.

sub CustomEditsMain()
    group = "CustomEditsTest"
    m.tests[group] = 0
    begin(group, "addCustomMakesAnOnChannelAtTheNumber") : addCustomMakesAnOnChannelAtTheNumber()
    begin(group, "addCustomRefusesATakenIdAndANumberOrOutOfRange") : addCustomRefusesATakenIdAndANumberOrOutOfRange()
    begin(group, "addCustomAtAKidNumberIsAKidChannel") : addCustomAtAKidNumberIsAKidChannel()
    begin(group, "addCustomWithNoNumberTakesTheFirstFreeInside") : addCustomWithNoNumberTakesTheFirstFreeInside()
    begin(group, "aNewChannelWithNoNumberTakesTheFirstFreeNumberOfItsBand") : aNewChannelWithNoNumberTakesTheFirstFreeNumberOfItsBand()
    begin(group, "aNumberOutsideTheRequestedBandIsRefused") : aNumberOutsideTheRequestedBandIsRefused()
    begin(group, "aNumberInTheBandIsAddedAtItsCeilingFloor") : aNumberInTheBandIsAddedAtItsCeilingFloor()
    begin(group, "eachYoungBandRunsOutOnItsOwn") : eachYoungBandRunsOutOnItsOwn()
    begin(group, "replaceCustomKeepsStateAndOnSince") : replaceCustomKeepsStateAndOnSince()
    begin(group, "replaceCustomKeepsTheStoredSeedNotTheCallers") : replaceCustomKeepsTheStoredSeedNotTheCallers()
    begin(group, "replaceCustomRefusesATakenNumberWithoutASwap") : replaceCustomRefusesATakenNumberWithoutASwap()
    begin(group, "replaceCustomWithASwapMarksTheSwapHolder") : replaceCustomWithASwapMarksTheSwapHolder()
    begin(group, "replaceCustomRefusesASwapThatSendsAGrownUpHolderIntoTheKidsBand") : replaceCustomRefusesASwapThatSendsAGrownUpHolderIntoTheKidsBand()
    begin(group, "replaceCustomIntoAndOutOfTheKidsBand") : replaceCustomIntoAndOutOfTheKidsBand()
    begin(group, "aSwapNeverTakesAKidCustomHolderOutOfTheKidsBand") : aSwapNeverTakesAKidCustomHolderOutOfTheKidsBand()
    begin(group, "replaceCustomWithNoNumberKeepsANumberAlreadyInTheRequestedBand") : replaceCustomWithNoNumberKeepsANumberAlreadyInTheRequestedBand()
    begin(group, "replaceCustomWithNoNumberTakesTheFirstFreeInTheRightBand") : replaceCustomWithNoNumberTakesTheFirstFreeInTheRightBand()
    begin(group, "replaceToANumberOutsideTheTierIsRefused") : replaceToANumberOutsideTheTierIsRefused()
    begin(group, "setNumberKeepsAKidCustomChannelInTheKidsBand") : setNumberKeepsAKidCustomChannelInTheKidsBand()
    begin(group, "reseedChangesOnlyTheSeed") : reseedChangesOnlyTheSeed()
    begin(group, "reseedOfAChannelThatDoesNotShuffleIsRefused") : reseedOfAChannelThatDoesNotShuffleIsRefused()
    begin(group, "replaceAndReseedOfAStarterOrNoChannelAreRefused") : replaceAndReseedOfAStarterOrNoChannelAreRefused()
    begin(group, "removeCustomDropsTheChannel") : removeCustomDropsTheChannel()
    begin(group, "removeTheLastOnIsRefused") : removeTheLastOnIsRefused()
    begin(group, "removeOfAnUnreadableOrStarterChannelIsRefused") : removeOfAnUnreadableOrStarterChannelIsRefused()
    begin(group, "freeCustomNumbersListsEveryFreeNumberInOrder") : freeCustomNumbersListsEveryFreeNumberInOrder()
    begin(group, "anOptInStarterTurnedCustomKeepsItsConsentGate") : anOptInStarterTurnedCustomKeepsItsConsentGate()
    begin(group, "aMalformedCustomEditIsRefused") : aMalformedCustomEditIsRefused()
end sub

' --- support ------------------------------------------------------------------------------------------------------------------------

function customCatalog() as object
    return {
        recipes: [{ key: "western", number: 310, band: "genre", optIn: false }],
        retiredNumbers: [601],
        leftovers: [],
        everKidSafeKeys: ["saturday-morning"],
        kidsKeysNowFamily: []
    }
end function

function rulesWith(name as string, seed as string, maxRating as dynamic) as object
    return { formatVersion: 1, name: name, seed: U64FromDecimal(seed), seedText: seed, maxRating: maxRating, ordering: invalid, extras: [] }
end function

function plain(name as string) as object
    return rulesWith(name, "1", invalid)
end function

function own(name as string, number as dynamic, state as string, rules as object) as object
    source = built("the source of " + name, LineupCustomNew(rules))
    return built("the channel " + name, LineupChannelNew({ id: "custom:" + name, defaultNumber: invalid, numberOverride: number, state: state, source: source, onSinceMs: 5# }))
end function

function mine(number as integer) as object
    return own("mine", number, "on", plain("mine"))
end function

' A lineup of the western starter and `channels`.
function withWestern(channels as object) as object
    all = [onStarter("western", 310)]
    all.append(channels)
    return lineupOf(all)
end function

function filling(first as integer, last as integer) as object
    out = []
    for number = first to last
        out.push(own("c" + number.toStr(), number, "on", rulesWith("c", "1", "PG")))
    end for
    return out
end function

function addEdit(id as string, rules as object, number as dynamic, band as dynamic) as object
    return { kind: "addCustom", id: id, rules: rules, number: number, band: band }
end function

function replaceEdit(id as string, rules as object, number as dynamic, swapWith as dynamic, band as dynamic) as object
    return { kind: "replaceCustom", id: id, rules: rules, number: number, swapWith: swapWith, band: band }
end function

function reseedEdit(id as string, seed as string) as object
    return { kind: "reseed", id: id, seed: U64FromDecimal(seed) }
end function

function removeEdit(id as string) as object
    return { kind: "removeCustom", id: id }
end function

function runCustom(lineup as object, edit as object) as object
    return LineupEditsApply(lineup, edit, nowMs(), boundaryMs(), customCatalog())
end function

function done(lineup as object, edit as object) as object
    outcome = runCustom(lineup, edit)
    isTrue(edit.kind + " is applied", outcome.applied)
    if not outcome.applied
        print "     refused: " + outcome.refusal.kind
        return lineup
    end if
    return outcome.lineup
end function

sub refusedAs(lineup as object, edit as object, kind as string)
    outcome = runCustom(lineup, edit)
    isFalse(edit.kind + " is refused", outcome.applied)
    if not outcome.applied
        eqStr("refusal", outcome.refusal.kind, kind)
    end if
end sub

sub numberIs(label as string, lineup as object, id as string, number as integer)
    channel = byId(lineup, id)
    if channel = invalid
        isTrue(label + ": " + id + " is there", false)
        return
    end if
    eqInt(label, LineupChannelNumber(channel), number)
end sub

' --- adding -------------------------------------------------------------------------------------------------------------------------

sub addCustomMakesAnOnChannelAtTheNumber()
    added = byId(done(withWestern([]), addEdit("custom:new", plain("New"), 650, invalid)), "custom:new")
    eqStr("state", added.state, "on")
    eqInt("number", LineupChannelNumber(added), 650)
    isTrue("on since now", added.onSinceMs = 99#)
    isNone("no name override", added.nameOverride)
    isNone("no default number", added.defaultNumber)
    eqStr("source", added.source.kind, "custom")
    eqStr("rules", added.source.rules.name, "New")
end sub

sub addCustomRefusesATakenIdAndANumberOrOutOfRange()
    lineup = withWestern([mine(650)])
    refusedAs(lineup, addEdit("custom:mine", plain("x"), 700, invalid), "idTaken")
    eqStr("holder", runCustom(lineup, addEdit("custom:new", plain("x"), 650, invalid)).refusal.holder, "custom:mine")
    eqStr("holder", runCustom(lineup, addEdit("custom:new", plain("x"), 310, invalid)).refusal.holder, "starter:western")
    refusedAs(lineup, addEdit("custom:new", plain("x"), 0, invalid), "outOfRange")
    refusedAs(lineup, addEdit("custom:new", plain("x"), 1000, invalid), "outOfRange")
    refusedAs(lineup, addEdit("custom:new", plain("x"), 700, "kids"), "kidsBandOnly")
end sub

sub addCustomAtAKidNumberIsAKidChannel()
    added = byId(done(withWestern([]), addEdit("custom:new", plain("Kids"), 5, "kids")), "custom:new")
    isTrue("a kid channel", KidStatusIsKidChannel(added))
end sub

sub addCustomWithNoNumberTakesTheFirstFreeInside()
    first = done(withWestern([]), addEdit("custom:a", plain("a"), invalid, invalid))
    numberIs("first", first, "custom:a", 600)
    ' 601 is retired in this catalog.
    numberIs("second", done(first, addEdit("custom:b", plain("b"), invalid, invalid)), "custom:b", 602)
    numberIs("kids", done(withWestern([]), addEdit("custom:k", plain("k"), invalid, "kids")), "custom:k", 1)
    refusedAs(withWestern(filling(600, 899)), addEdit("custom:new", plain("x"), invalid, invalid), "noFreeNumber")
end sub

sub aNewChannelWithNoNumberTakesTheFirstFreeNumberOfItsBand()
    lineup = lineupOf([own("a", 34, "on", rulesWith("a", "1", "PG")), own("b", 67, "on", rulesWith("b", "1", "PG"))])
    numberIs("family", done(lineup, addEdit("custom:new", rulesWith("n", "1", "PG"), invalid, "family")), "custom:new", 35)
    numberIs("teen", done(lineup, addEdit("custom:new", rulesWith("n", "1", "TV-14"), invalid, "teen")), "custom:new", 68)
    numberIs("kids", done(lineup, addEdit("custom:new", rulesWith("n", "1", "PG"), invalid, "kids")), "custom:new", 1)
end sub

sub aNumberOutsideTheRequestedBandIsRefused()
    lineup = lineupOf([mine(650)])
    pg = rulesWith("n", "1", "PG")
    refusedAs(lineup, addEdit("custom:new", pg, 40, "kids"), "kidsBandOnly")
    refusedAs(lineup, addEdit("custom:new", pg, 700, "kids"), "kidsBandOnly")
    for each pair in [[5, "family"], [70, "family"], [40, "teen"], [700, "teen"]]
        outcome = runCustom(lineup, addEdit("custom:new", pg, pair[0], pair[1]))
        isFalse("outside " + pair[1], outcome.applied)
        if not outcome.applied
            eqStr("refusal", outcome.refusal.kind, "outsideBand")
            eqStr("band", outcome.refusal.band, pair[1])
        end if
    end for
end sub

sub aNumberInTheBandIsAddedAtItsCeilingFloor()
    lineup = lineupOf([mine(700)])
    numberIs("family PG", done(lineup, addEdit("custom:new", rulesWith("n", "1", "PG"), 40, "family")), "custom:new", 40)
    numberIs("teen TV-14", done(lineup, addEdit("custom:new", rulesWith("n", "1", "TV-14"), 80, "teen")), "custom:new", 80)
    numberIs("teen PG", done(lineup, addEdit("custom:new", rulesWith("n", "1", "PG"), 80, "teen")), "custom:new", 80)
    eqStr("needs", runCustom(lineup, addEdit("custom:new", rulesWith("n", "1", "PG-13"), 40, "family")).refusal.needs, "teen")
    eqStr("needs", runCustom(lineup, addEdit("custom:new", rulesWith("n", "1", "R"), 80, "teen")).refusal.needs, "general")
end sub

sub eachYoungBandRunsOutOnItsOwn()
    familyFull = lineupOf(filling(34, 66))
    teenFull = lineupOf(filling(67, 99))
    pg = rulesWith("n", "1", "PG")
    refusedAs(familyFull, addEdit("custom:new", pg, invalid, "family"), "noFreeNumber")
    refusedAs(teenFull, addEdit("custom:new", rulesWith("n", "1", "TV-14"), invalid, "teen"), "noFreeNumber")
    numberIs("kids", done(familyFull, addEdit("custom:new", pg, invalid, "kids")), "custom:new", 1)
    numberIs("teen", done(familyFull, addEdit("custom:new", rulesWith("n", "1", "TV-14"), invalid, "teen")), "custom:new", 67)
    isNone("no teen number", LineupEditsFirstFreeCustom(teenFull, "teen", customCatalog()))
    eqInt("family", LineupEditsFirstFreeCustom(teenFull, "family", customCatalog()), 34)
end sub

' --- replacing ----------------------------------------------------------------------------------------------------------------------

sub replaceCustomKeepsStateAndOnSince()
    lineup = withWestern([own("mine", 650, "userHidden", plain("mine"))])
    after = byId(done(lineup, replaceEdit("custom:mine", plain("Renamed"), 651, invalid, invalid)), "custom:mine")
    eqStr("state", after.state, "userHidden")
    isTrue("on since kept", after.onSinceMs = 5#)
    eqInt("number", LineupChannelNumber(after), 651)
    eqStr("name", after.source.rules.name, "Renamed")
end sub

sub replaceCustomKeepsTheStoredSeedNotTheCallers()
    lineup = withWestern([own("mine", 650, "on", rulesWith("mine", "7", invalid))])
    after = byId(done(lineup, replaceEdit("custom:mine", rulesWith("mine", "9", invalid), 650, invalid, invalid)), "custom:mine")
    eqStr("seed", U64ToDecimal(after.source.rules.seed), "7")
    eqStr("seed text", after.source.rules.seedText, "7")
end sub

sub replaceCustomRefusesATakenNumberWithoutASwap()
    refusedAs(withWestern([mine(650)]), replaceEdit("custom:mine", plain("mine"), 310, invalid, invalid), "numberTaken")
    numberIs("a free number", done(withWestern([mine(650)]), replaceEdit("custom:mine", plain("mine"), 700, invalid, invalid)), "custom:mine", 700)
end sub

sub replaceCustomWithASwapMarksTheSwapHolder()
    after = done(withWestern([mine(650)]), replaceEdit("custom:mine", plain("mine"), 310, "starter:western", invalid))
    numberIs("mine", after, "custom:mine", 310)
    numberIs("western", after, "starter:western", 650)
    isTrue("the holder is marked", byId(after, "starter:western").chosenByViewer = true)
    isFalse("the edited one is not", byId(after, "custom:mine").chosenByViewer = true)
end sub

sub replaceCustomRefusesASwapThatSendsAGrownUpHolderIntoTheKidsBand()
    lineup = withWestern([own("kid", 5, "on", plain("kid")), mine(650)])
    refusedAs(lineup, replaceEdit("custom:kid", plain("kid"), 650, "custom:mine", invalid), "kidsBandOnly")
end sub

sub replaceCustomIntoAndOutOfTheKidsBand()
    after = done(withWestern([mine(650)]), replaceEdit("custom:mine", plain("mine"), 7, invalid, "kids"))
    numberIs("into", after, "custom:mine", 7)
    isTrue("a kid channel", KidStatusIsKidChannel(byId(after, "custom:mine")))
    out = done(withWestern([own("kid", 5, "on", plain("kid"))]), replaceEdit("custom:kid", plain("kid"), 700, invalid, invalid))
    numberIs("out", out, "custom:kid", 700)
    isFalse("a grown-up channel", KidStatusIsKidChannel(byId(out, "custom:kid")))
end sub

sub aSwapNeverTakesAKidCustomHolderOutOfTheKidsBand()
    lineup = withWestern([own("kid", 5, "on", plain("kid")), mine(650)])
    refusedAs(lineup, replaceEdit("custom:mine", plain("mine"), 5, "custom:kid", "kids"), "kidsBandOnly")
end sub

sub replaceCustomWithNoNumberKeepsANumberAlreadyInTheRequestedBand()
    lineup = withWestern([mine(650), own("kid", 5, "on", plain("kid"))])
    numberIs("grown-up", done(lineup, replaceEdit("custom:mine", plain("mine"), invalid, invalid, invalid)), "custom:mine", 650)
    numberIs("kid", done(lineup, replaceEdit("custom:kid", plain("kid"), invalid, invalid, "kids")), "custom:kid", 5)
    teens = lineupOf([own("mine", 70, "on", rulesWith("mine", "1", "PG"))])
    numberIs("teen", done(teens, replaceEdit("custom:mine", rulesWith("mine", "1", "PG"), invalid, invalid, "teen")), "custom:mine", 70)
end sub

sub replaceCustomWithNoNumberTakesTheFirstFreeInTheRightBand()
    lineup = withWestern([mine(650), own("kid", 1, "on", plain("kid"))])
    numberIs("to kids", done(lineup, replaceEdit("custom:mine", plain("mine"), invalid, invalid, "kids")), "custom:mine", 2)
    numberIs("to grown-up", done(lineup, replaceEdit("custom:kid", plain("kid"), invalid, invalid, invalid)), "custom:kid", 600)
    family = lineupOf([own("mine", 40, "on", rulesWith("mine", "1", "PG")), own("other", 67, "on", rulesWith("other", "1", "PG"))])
    numberIs("to teens", done(family, replaceEdit("custom:mine", rulesWith("mine", "1", "TV-14"), invalid, invalid, "teen")), "custom:mine", 68)
    ' Off the family tiers: a grown-up number, never the young one it holds.
    numberIs("off the tiers", done(family, replaceEdit("custom:mine", rulesWith("mine", "1", "PG"), invalid, invalid, invalid)), "custom:mine", 600)
    full = filling(1, 33)
    full.push(mine(650))
    refusedAs(lineupOf(full), replaceEdit("custom:mine", plain("mine"), invalid, invalid, "kids"), "noFreeNumber")
end sub

sub replaceToANumberOutsideTheTierIsRefused()
    lineup = lineupOf([own("mine", 40, "on", rulesWith("mine", "1", "PG"))])
    refusedAs(lineup, replaceEdit("custom:mine", rulesWith("mine", "1", "TV-14"), 50, invalid, "teen"), "outsideBand")
    ' A ceiling past the band the number is in must move the channel up with it.
    refusedAs(lineup, replaceEdit("custom:mine", rulesWith("mine", "1", "TV-14"), 40, invalid, invalid), "belowBand")
end sub

sub setNumberKeepsAKidCustomChannelInTheKidsBand()
    lineup = withWestern([own("kid", 5, "on", plain("kid"))])
    refusedAs(lineup, { kind: "setNumber", id: "custom:kid", number: 700 }, "kidsBandOnly")
    numberIs("within the band", done(lineup, { kind: "setNumber", id: "custom:kid", number: 6 }), "custom:kid", 6)
end sub

' --- reshuffling and removing -------------------------------------------------------------------------------------------------------

sub reseedChangesOnlyTheSeed()
    lineup = withWestern([own("mine", 650, "on", rulesWith("mine", "7", invalid))])
    after = byId(done(lineup, reseedEdit("custom:mine", "11")), "custom:mine")
    eqStr("seed", U64ToDecimal(after.source.rules.seed), "11")
    eqStr("seed text", after.source.rules.seedText, "11")
    eqStr("name", after.source.rules.name, "mine")
    eqInt("number", LineupChannelNumber(after), 650)
    isFalse("no mark", after.chosenByViewer = true)
end sub

sub reseedOfAChannelThatDoesNotShuffleIsRefused()
    inOrder = plain("mine")
    inOrder.formatVersion = 2
    inOrder.ordering = { mode: "inOrder", extras: [] }
    refusedAs(withWestern([own("mine", 650, "on", inOrder)]), reseedEdit("custom:mine", "11"), "notShuffle")
end sub

sub replaceAndReseedOfAStarterOrNoChannelAreRefused()
    lineup = withWestern([mine(650)])
    refusedAs(lineup, reseedEdit("starter:western", "1"), "notCustom")
    refusedAs(lineup, reseedEdit("nope", "1"), "unknownChannel")
    refusedAs(lineup, replaceEdit("starter:western", plain("x"), 311, invalid, invalid), "notCustom")
    refusedAs(lineup, replaceEdit("nope", plain("x"), 311, invalid, invalid), "unknownChannel")
end sub

sub removeCustomDropsTheChannel()
    lineup = withWestern([mine(650), own("hidden", 651, "userHidden", plain("hidden"))])
    after = done(done(lineup, removeEdit("custom:mine")), removeEdit("custom:hidden"))
    eqInt("channels left", after.channels.count(), 1)
    eqStr("the starter", after.channels[0].id, "starter:western")
end sub

sub removeTheLastOnIsRefused()
    refusedAs(lineupOf([mine(650), own("hidden", 651, "userHidden", plain("hidden"))]), removeEdit("custom:mine"), "lastOn")
end sub

sub removeOfAnUnreadableOrStarterChannelIsRefused()
    source = built("the unreadable source", LineupUnusableNew("{}"))
    newer = built("the unreadable channel", LineupChannelNew({ id: "custom:newer", defaultNumber: invalid, numberOverride: 640, state: "on", source: source, onSinceMs: 5# }))
    lineup = withWestern([newer])
    refusedAs(lineup, removeEdit("custom:newer"), "notCustom")
    refusedAs(lineup, removeEdit("starter:western"), "notCustom")
end sub

sub freeCustomNumbersListsEveryFreeNumberInOrder()
    ' 600 and 603 are used, 601 is retired.
    lineup = withWestern([own("mine", 600, "on", plain("mine")), own("other", 603, "on", plain("other"))])
    free = LineupEditsFreeCustomNumbers(lineup, invalid, customCatalog())
    eqInt("first", free[0], 602)
    eqInt("second", free[1], 604)
    eqInt("third", free[2], 605)
    eqInt("count", free.count(), 297)
    eqInt("first free kids", LineupEditsFirstFreeCustom(lineupOf(filling(1, 2)), "kids", customCatalog()), 3)
    isNone("a full kids band", LineupEditsFirstFreeCustom(lineupOf(filling(1, 33)), "kids", customCatalog()))
end sub

' --- this port's own ----------------------------------------------------------------------------------------------------------------

sub anOptInStarterTurnedCustomKeepsItsConsentGate()
    source = built("the source", LineupCustomNew(plain("spicy")))
    turned = built("the channel", LineupChannelNew({ id: "starter:spicy", defaultNumber: 330, state: "userHidden", source: source, onSinceMs: 5# }))
    lineup = lineupOf([onStarter("western", 310), turned])
    ' The shared test catalog: spicy is its opt-in recipe.
    eqStr("refusal", refusal(lineup, { kind: "switchOn", id: "starter:spicy" }).kind, "optInNotConfirmed")
    after = applied(lineup, { kind: "switchOn", id: "starter:spicy", confirmedOptIn: true })
    eqStr("switched on once confirmed", byId(after, "starter:spicy").state, "on")
end sub

sub aMalformedCustomEditIsRefused()
    lineup = withWestern([mine(650)])
    refusedAs(lineup, addEdit("custom:new", invalid, 700, invalid), "unknownEdit")
    refusedAs(lineup, addEdit("custom:new", plain("x"), "700", invalid), "unknownEdit")
    refusedAs(lineup, addEdit("custom:new", plain("x"), 700, "adults"), "unknownEdit")
    refusedAs(lineup, { kind: "reseed", id: "custom:mine" }, "unknownEdit")
    for each seed in [[1, 2], [0, 0, 0, 0, 0, 0, 0, 256], [0, 0, 0, 0, 0, 0, 0, "1"]]
        refusedAs(lineup, { kind: "reseed", id: "custom:mine", seed: seed }, "unknownEdit")
    end for
end sub
