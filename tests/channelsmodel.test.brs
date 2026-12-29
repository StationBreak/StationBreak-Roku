' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless tests for the Channels screen's model (src/source/ui/ChannelsModel.bs), spec 21. They use the real StarterCatalog() and its
' real recipes, picked by band and flag rather than by name, so no test says anything about a particular channel. Test data is
' synthetic: the IDs below are made up.

sub main()
    m.total = 0
    m.failed = 0
    catalog = ChannelsTestCatalog()
    if catalog = invalid
        ChannelsCheck(false, "the starter catalog builds")
        print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
        return
    end if
    ChannelsTestManagedLineup(catalog)
    ChannelsTestRows(ChannelsTestStarterCatalog())
    ChannelsTestActions(catalog)
    ChannelsTestTexts()
    ChannelsTestProperties(catalog)
    ChannelsTestPicker()
    ChannelsTestLeftovers()
    ChannelsTestKeys(ChannelsTestStarterCatalog())
    ChannelsTestRowIndex(catalog)
    ChannelsTestOwn(catalog)
    ChannelsTestWindow()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub

' --- the checks ---------------------------------------------------------------------------------------------------------

sub ChannelsCheck(condition as dynamic, what as string)
    m.total = m.total + 1
    if type(condition) = "Boolean" or type(condition) = "roBoolean"
        if condition
            return
        end if
    end if
    m.failed = m.failed + 1
    print "FAIL " + what
end sub

sub ChannelsCheckText(actual as dynamic, expected as string, what as string)
    m.total = m.total + 1
    if LineupIsText(actual)
        if RulesStrEq(actual, expected)
            return
        end if
    end if
    m.failed = m.failed + 1
    print "FAIL " + what + " (wanted <" + expected + ">)"
end sub

sub ChannelsCheckWhole(actual as dynamic, expected as dynamic, what as string)
    m.total = m.total + 1
    matched = false
    if actual = invalid and expected = invalid
        matched = true
    else if actual <> invalid and expected <> invalid
        matched = actual = expected
    end if
    if matched
        return
    end if
    m.failed = m.failed + 1
    print "FAIL " + what
end sub

sub ChannelsCheckList(actual as dynamic, expected as object, what as string)
    m.total = m.total + 1
    matched = true
    if type(actual) <> "roArray"
        matched = false
    else if actual.count() <> expected.count()
        matched = false
    else
        for index = 0 to expected.count() - 1
            if not RulesStrEq(actual[index], expected[index])
                matched = false
            end if
        end for
    end if
    if matched
        return
    end if
    m.failed = m.failed + 1
    print "FAIL " + what
end sub

' --- the test data ------------------------------------------------------------------------------------------------------

function ChannelsTestCatalog() as dynamic
    built = StarterCatalog()
    if not built.ok
        return invalid
    end if
    return built.value
end function

' The catalog with no Odds & Ends channels, for the checks that are about the starters' order and counts alone.
function ChannelsTestStarterCatalog() as dynamic
    catalog = {}
    catalog.append(ChannelsTestCatalog())
    catalog.leftovers = []
    return catalog
end function

function ChannelsTestCtx(catalog as object, built as object) as object
    return {
        catalog: catalog,
        built: built,
        nowMs: 0#,
        boundaryMs: 86400000#,
        serverId: "aaaaaaaabbbbbbbbccccccccdddddddd",
        userId: "11111111222222223333333344444444"
    }
end function

function ChannelsTestShelf(id as string, reason as string) as object
    shelf = {}
    shelf[id] = reason
    return shelf
end function

function ChannelsTestKidRecipe(catalog as object, skip as object) as dynamic
    for each recipe in catalog.recipes
        if RulesStrEq(recipe.band, "kids")
            if not RulesNameIn(recipe.key, skip)
                return recipe
            end if
        end if
    end for
    return invalid
end function

' A recipe the kid hold does not call a kid one (its key was never kid-safe and its number is outside the kids band), so a number
' outside the kids band is the only one it may take.
function ChannelsTestGrownUpRecipe(catalog as object, skip as object) as dynamic
    for each recipe in catalog.recipes
        if not RulesStrEq(recipe.band, "kids")
            if not RulesNameIn(recipe.key, skip)
                if not RulesNameIn(recipe.key, catalog.everKidSafeKeys)
                    number = recipe.lookup("number")
                    if LineupIsWhole(number)
                        if not LineupInRange(RecipeBandNumbers("kids"), number)
                            return recipe
                        end if
                    end if
                end if
            end if
        end if
    end for
    return invalid
end function

function ChannelsTestOptInRecipe(catalog as object, skip as object) as dynamic
    for each recipe in catalog.recipes
        if ChannelsIsTrue(recipe.lookup("optIn"))
            if not RulesNameIn(recipe.key, skip)
                return recipe
            end if
        end if
    end for
    return invalid
end function

function ChannelsTestFirstRecipe(catalog as object, skip as object) as dynamic
    for each recipe in catalog.recipes
        if not RulesNameIn(recipe.key, skip)
            if not ChannelsIsTrue(recipe.lookup("optIn"))
                return recipe
            end if
        end if
    end for
    return invalid
end function

function ChannelsTestRecipes(catalog as object) as dynamic
    kid = ChannelsTestKidRecipe(catalog, [])
    skip = []
    if kid <> invalid
        skip.push(kid.key)
    end if
    optIn = ChannelsTestOptInRecipe(catalog, skip)
    if optIn <> invalid
        skip.push(optIn.key)
    end if
    grown = ChannelsTestGrownUpRecipe(catalog, skip)
    if grown <> invalid
        skip.push(grown.key)
    end if
    grown2 = ChannelsTestGrownUpRecipe(catalog, skip)
    if grown2 <> invalid
        skip.push(grown2.key)
    end if
    other = ChannelsTestFirstRecipe(catalog, skip)
    if kid = invalid or optIn = invalid or grown = invalid or grown2 = invalid or other = invalid
        ChannelsCheck(false, "the catalog has the recipes the tests need")
        return invalid
    end if
    return { kid: kid, grown: grown, grown2: grown2, optIn: optIn, other: other }
end function

function ChannelsTestBuiltChannel(id as string, hidden as dynamic) as object
    return { id: id, number: invalid, name: "", hidden: hidden }
end function

' The lineup's channel with `id`, or a stand-in that keeps the checks running (and fails).
function ChannelsTestChannel(lineup as object, id as string) as object
    channel = ChannelsLineupChannel(lineup, id)
    if channel <> invalid
        return channel
    end if
    ChannelsCheck(false, "the lineup holds " + id)
    return {
        id: id,
        defaultNumber: invalid,
        numberOverride: invalid,
        nameOverride: invalid,
        state: "",
        source: {},
        onSinceMs: 0#,
        chosenByViewer: false,
        leavesAtMs: invalid,
        shelfReason: invalid
    }
end function

function ChannelsTestRow(rows as object, id as string) as object
    row = ChannelsRowById(rows, id)
    if row <> invalid
        return row
    end if
    ChannelsCheck(false, "the rows hold " + id)
    return {
        id: id,
        number: invalid,
        name: "",
        group: "",
        kid: false,
        optIn: false,
        reason: invalid,
        shelfReason: invalid,
        hasOverride: false
    }
end function

function ChannelsTestEffectKinds(effects as object) as object
    kinds = []
    for each effect in effects
        kinds.push(effect.kind)
    end for
    return kinds
end function

function ChannelsTestPanelKind(screen as object) as string
    panel = screen.lookup("panel")
    if not LineupIsObject(panel)
        return ""
    end if
    kind = panel.lookup("kind")
    if not LineupIsText(kind)
        return ""
    end if
    return kind
end function

function ChannelsTestChoice(choices as object, id as string) as dynamic
    if type(choices) <> "roArray"
        return invalid
    end if
    for each choice in choices
        if RulesStrEq(choice.id, id)
            return choice
        end if
    end for
    return invalid
end function

function ChannelsTestFocusRow(screen as object, id as string, ctx as object) as object
    out = screen
    for hop = 0 to screen.rows.count()
        if RulesStrEq(out.focus, id)
            return out
        end if
        out = ChannelsKey(out, "down", ctx).screen
    end for
    ChannelsCheck(false, "the focus reaches " + id)
    return screen
end function

function ChannelsTestChoose(screen as object, name as string, ctx as object) as object
    out = ChannelsKey(screen, "OK", ctx).screen
    options = ChannelsPanelChoices(out)
    at = -1
    for index = 0 to options.count() - 1
        if RulesStrEq(options[index], name)
            at = index
        end if
    end for
    if at < 0
        ChannelsCheck(false, "the panel offers " + name)
        return ChannelsOutcome(out, [])
    end if
    for hop = 1 to at
        out = ChannelsKey(out, "down", ctx).screen
    end for
    return ChannelsKey(out, "OK", ctx)
end function

' A number in the grown-up range (100 to 999) that no channel of `lineup` is shown at.
function ChannelsTestFreeNumber(lineup as object) as integer
    for candidate = 100 to 999
        used = false
        for each channel in lineup.channels
            number = LineupChannelNumber(channel)
            if number <> invalid
                if number = candidate
                    used = true
                end if
            end if
        end for
        if not used
            return candidate
        end if
    end for
    return 500
end function

' The keys that take the picker from `start` to `target`, and the picker left behind.
function ChannelsTestNumberKeys(start as dynamic, target as integer) as object
    text = target.toStr()
    while len(text) < 3
        text = "0" + text
    end while
    ' `start` is a picker already open, or the number a new one starts on.
    picker = start
    if type(start) <> "roAssociativeArray"
        picker = ChannelsPickerOf(start)
    end if
    keys = []
    for index = 1 to 3
        want = Mid(text, index, 1).toInt()
        while picker.at < index - 1
            picker = ChannelsPickerKey(picker, "right")
            keys.push("right")
        end while
        while picker.at > index - 1
            picker = ChannelsPickerKey(picker, "left")
            keys.push("left")
        end while
        have = picker.digits[index - 1]
        steps = (want - have + 10) mod 10
        for hop = 1 to steps
            picker = ChannelsPickerKey(picker, "up")
            keys.push("up")
        end for
    end for
    return { keys: keys, picker: picker }
end function

function ChannelsTestPickerDigits(picker as object) as string
    out = ""
    for each digit in picker.digits
        out = out + digit.toStr()
    end for
    return out
end function

' --- the managed lineup -------------------------------------------------------------------------------------------------

sub ChannelsTestManagedLineup(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    kidId = LineupStarterId(recipes.kid.key)
    grownId = LineupStarterId(recipes.grown.key)
    optInId = LineupStarterId(recipes.optIn.key)
    otherId = LineupStarterId(recipes.other.key)

    built = { channels: [
        ChannelsTestBuiltChannel(kidId, invalid),
        ChannelsTestBuiltChannel(grownId, "NoMatches")
    ], shelf: ChannelsTestShelf(optInId, "tooThin") }
    ctx = ChannelsTestCtx(catalog, built)

    made = ChannelsManagedLineup(ctx, [])
    ChannelsCheck(made.ok, "the managed lineup builds")
    if not made.ok
        return
    end if
    lineup = made.value
    ChannelsCheckWhole(lineup.channels.count(), catalog.recipes.count() + catalog.leftovers.count(), "one channel per catalog recipe, then the Odds & Ends")
    ChannelsCheckText(lineup.serverId, "aaaaaaaabbbbbbbbccccccccdddddddd", "the server comes from the ctx")
    ChannelsCheckText(lineup.userId, "11111111222222223333333344444444", "the user comes from the ctx")
    ChannelsCheckWhole(lineup.catalogVersion, 1, "catalog version 1")
    ChannelsCheck(lineup.finalised, "the lineup is finalised")

    kid = ChannelsTestChannel(lineup, kidId)
    ChannelsCheckText(kid.state, "on", "a planned channel is on")
    ChannelsCheckWhole(kid.defaultNumber, recipes.kid.number, "its default number is the recipe's")
    ChannelsCheckWhole(LineupChannelNumber(kid), recipes.kid.number, "and it is shown at it")
    ChannelsCheck(kid.chosenByViewer = false, "nothing is the viewer's yet")
    ChannelsCheck(kid.shelfReason = invalid, "an on channel has no shelf reason")
    ChannelsCheckText(kid.source.kind, "starter", "its source is a starter")
    ChannelsCheckText(kid.source.recipeKey, recipes.kid.key, "with the recipe's key")
    ChannelsCheck(kid.source.edited = false, "not edited")

    grown = ChannelsTestChannel(lineup, grownId)
    ChannelsCheckText(grown.state, "on", "the second planned channel is on")

    optIn = ChannelsTestChannel(lineup, optInId)
    ChannelsCheckText(optIn.state, "shelf", "the opt-in channel is on the shelf")
    ChannelsCheckText(optIn.shelfReason, "optIn", "and says it is only on if switched on")

    other = ChannelsTestChannel(lineup, otherId)
    ChannelsCheckText(other.state, "shelf", "an unplanned channel is on the shelf")
    ChannelsCheckText(other.shelfReason, "belowCap", "and says the stronger channels filled the lineup")
    ChannelsCheck(other.chosenByViewer = false, "and is not the viewer's")

    ' Review fixes: an opt-in channel a stale built lineup lists is still on the shelf; a stored override in the Kids band for a grown-up
    ' channel (only a corrupt value) is dropped for the default.
    staleMade = ChannelsManagedLineup(ChannelsTestCtx(catalog, { channels: [ChannelsTestBuiltChannel(optInId, invalid)], shelf: {} }), [])
    ChannelsCheck(staleMade.ok, "the stale lineup builds")
    if staleMade.ok
        ChannelsCheckText(ChannelsTestChannel(staleMade.value, optInId).state, "shelf", "an opt-in channel is never on from the built lineup alone")
    end if
    corrupt = [{ id: grownId, state: "on", numberOverride: 5, optInConfirmed: false }]
    corruptMade = ChannelsManagedLineup(ctx, corrupt)
    ChannelsCheck(corruptMade.ok, "the lineup with a corrupt override builds")
    if corruptMade.ok
        ChannelsCheck(ChannelsTestChannel(corruptMade.value, grownId).numberOverride = invalid, "a grown-up override in the Kids band is dropped")
        ChannelsCheckWhole(LineupChannelNumber(ChannelsTestChannel(corruptMade.value, grownId)), recipes.grown.number, "for the default number")
    end if

    thinMade = ChannelsManagedLineup(ChannelsTestCtx(catalog, { channels: [], shelf: ChannelsTestShelf(otherId, "tooThin") }), [])
    ChannelsCheck(thinMade.ok, "the thin lineup builds")
    if thinMade.ok
        ChannelsCheckText(ChannelsTestChannel(thinMade.value, otherId).shelfReason, "tooThin", "a thin channel says too little fits")
    end if

    fullMade = ChannelsManagedLineup(ChannelsTestCtx(catalog, { channels: [], shelf: ChannelsTestShelf(otherId, "noNumber") }), [])
    ChannelsCheck(fullMade.ok, "a channel with no free number still lists")
    if fullMade.ok
        ChannelsCheckText(ChannelsTestChannel(fullMade.value, otherId).shelfReason, "noNumber", "and says why")
    end if
    ChannelsCheckText(ChannelsShelfText("noNumber"), "There is no free channel number for this channel", "the no number text")
    ChannelsCheckText(ChannelsBelowBandText("teen"), "Teens channels start at channel 67. Please use a channel in a higher tier.", "the teen floor text")
    ChannelsCheckText(ChannelsBelowBandText("general"), "Channels 1-99 are reserved for Family Mode stations. Please use a channel in a higher tier.", "the general floor text")

    ' Another channel holds the number of one that is switched on: the screen still opens and gives it a number.
    grown = []
    for each recipe in catalog.recipes
        if RulesStrEq(recipe.band, "genre") and not recipe.optIn then grown.push(recipe)
    end for
    wanted = grown[0].number
    first = LineupStarterId(grown[0].key)
    held = [{ id: first, state: "on", numberOverride: invalid, optInConfirmed: false }, { id: LineupStarterId(grown[1].key), state: "on", numberOverride: wanted, optInConfirmed: false }]
    heldMade = ChannelsManagedLineup(ctx, held)
    ChannelsCheck(heldMade.ok, "a switched-on channel whose number is held still lists")
    if heldMade.ok
        number = LineupChannelNumber(ChannelsTestChannel(heldMade.value, first))
        ChannelsCheck(number <> invalid and number <> wanted, "and has another number")
    end if

    offChoices = [{ id: kidId, state: "userHidden", numberOverride: invalid, optInConfirmed: false }]
    offMade = ChannelsManagedLineup(ctx, offChoices)
    ChannelsCheck(offMade.ok, "the lineup with a stored off builds")
    if offMade.ok
        off = ChannelsTestChannel(offMade.value, kidId)
        ChannelsCheckText(off.state, "userHidden", "the stored off is kept")
        ChannelsCheck(off.chosenByViewer = true, "a stored choice is the viewer's")
        ChannelsCheck(off.shelfReason = invalid, "a chosen channel has no shelf reason")
    end if

    emptyCtx = ChannelsTestCtx(catalog, { channels: [], shelf: {} })
    plainChoices = [{ id: optInId, state: "on", numberOverride: invalid, optInConfirmed: false }]
    plainMade = ChannelsManagedLineup(emptyCtx, plainChoices)
    ChannelsCheck(plainMade.ok, "the lineup with an unconfirmed switch on builds")
    if plainMade.ok
        plain = ChannelsTestChannel(plainMade.value, optInId)
        ChannelsCheckText(plain.state, "shelf", "a switch on without consent stays on the shelf")
        ChannelsCheck(plain.chosenByViewer = true, "but it is still the viewer's choice")
    end if

    consentChoices = [{ id: optInId, state: "on", numberOverride: invalid, optInConfirmed: true }]
    consentMade = ChannelsManagedLineup(emptyCtx, consentChoices)
    ChannelsCheck(consentMade.ok, "the lineup with a confirmed switch on builds")
    if consentMade.ok
        ChannelsCheckText(ChannelsTestChannel(consentMade.value, optInId).state, "on", "a confirmed switch on is on")
    end if

    ' A grown-up channel the viewer gave another grown-up channel's number: that one's default is dropped and it waits numberless.
    heldId = LineupStarterId(recipes.grown2.key)
    heldChoices = [{ id: grownId, state: "shelf", numberOverride: recipes.grown2.number, optInConfirmed: false }]
    heldMade = ChannelsManagedLineup(emptyCtx, heldChoices)
    ChannelsCheck(heldMade.ok, "the lineup with a held number builds")
    if heldMade.ok
        heldOther = ChannelsTestChannel(heldMade.value, heldId)
        ChannelsCheck(heldOther.defaultNumber = invalid, "a number another choice holds is dropped")
        ChannelsCheck(LineupChannelNumber(heldOther) = invalid, "the channel waits numberless")
        heldGrown = ChannelsTestChannel(heldMade.value, grownId)
        ChannelsCheckWhole(heldGrown.defaultNumber, recipes.grown.number, "the holder keeps its own default")
        ChannelsCheckWhole(LineupChannelNumber(heldGrown), recipes.grown2.number, "and is shown at the number the viewer gave it")
    end if
end sub

' --- the rows -----------------------------------------------------------------------------------------------------------

sub ChannelsTestRows(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    kidId = LineupStarterId(recipes.kid.key)
    grownId = LineupStarterId(recipes.grown.key)
    optInId = LineupStarterId(recipes.optIn.key)

    built = { channels: [
        ChannelsTestBuiltChannel(kidId, invalid),
        ChannelsTestBuiltChannel(grownId, "AllExcluded")
    ], shelf: {} }
    ctx = ChannelsTestCtx(catalog, built)
    made = ChannelsManagedLineup(ctx, [])
    if not made.ok
        ChannelsCheck(false, "the managed lineup builds for the rows")
        return
    end if
    rows = ChannelsRowsOf(made.value, ctx)
    ChannelsCheckWhole(rows.count(), catalog.recipes.count(), "a row per channel")
    ChannelsCheckText(rows[0].id, kidId, "the kids channel is first (its number is the lowest)")
    ChannelsCheckText(rows[1].id, grownId, "the other planned channel follows")
    ChannelsCheckText(rows[2].group, "shelf", "the shelf follows the On group")

    kid = ChannelsTestRow(rows, kidId)
    ChannelsCheckText(kid.group, "on", "a planned channel is in the On group")
    ChannelsCheckText(kid.name, recipes.kid.name, "the row is named by the recipe")
    ChannelsCheckWhole(kid.number, recipes.kid.number, "the row shows the number")
    ChannelsCheck(kid.kid, "the kids channel is a kids channel")
    ChannelsCheck(kid.optIn = false, "and not opt-in")
    ChannelsCheck(kid.reason = invalid, "and has nothing to say about what it airs")
    ChannelsCheckText(kid.markKey, recipes.kid.key, "a starter's row carries its recipe key as the mark key")
    ChannelsCheckText(ChannelsTestRow(rows, optInId).markKey, recipes.optIn.key, "so does a shelved starter's")
    leftoversRow = ChannelsRowOf({ id: "leftovers:odds-and-ends", state: "on", defaultNumber: invalid, numberOverride: invalid, source: { kind: "leftovers", recipeKey: "odds-and-ends", maxRating: invalid } }, ctx)
    ChannelsCheckText(leftoversRow.markKey, "odds-and-ends", "a leftovers row carries its recipe key as the mark key")
    customRow = ChannelsRowOf({ id: "custom-1", state: "on", defaultNumber: invalid, numberOverride: invalid, source: { kind: "custom", rules: {} }, holds: { titles: 7 } }, ctx)
    ChannelsCheckText(customRow.holds.titles.toStr(), "7", "a row keeps what its channel holds, for the About sheet")
    ChannelsCheck(customRow.markKey = invalid, "a custom row has no mark key (it shows initials)")
    ownCtx = {}
    ownCtx.append(ctx)
    ownCtx.sourceNames = { "library|l1": "Shelf" }
    ownRow = ChannelsRowOf({ id: "custom-2", state: "on", defaultNumber: invalid, numberOverride: invalid, source: { kind: "custom", rules: { sources: [{ kind: "library", id: "l1" }] } } }, ownCtx)
    ChannelsCheckText(ownRow.plays.join("|"), "Libraries: Shelf", "a custom row takes its rules and the source names to the About sheet")
    ChannelsCheck(kid.shelfReason = invalid, "an On row has no shelf reason")
    ChannelsCheck(kid.hasOverride = false, "and no number of the viewer's")
    ChannelsCheckText(ChannelsRowStatus(kid), "", "so its status line is blank")

    grown = ChannelsTestRow(rows, grownId)
    ChannelsCheckText(grown.reason, "AllExcluded", "the reason a planned channel has nothing to air")
    ChannelsCheckText(ChannelsRowStatus(grown), "Everything that fits is excluded", "is its status line")

    optIn = ChannelsTestRow(rows, optInId)
    ChannelsCheckText(optIn.group, "shelf", "the opt-in channel is on the shelf")
    ChannelsCheckText(optIn.shelfReason, "optIn", "with its shelf reason")
    ChannelsCheckText(ChannelsRowStatus(optIn), "Stays off until you switch it on", "which is its status line")

    offChoices = [{ id: kidId, state: "userHidden", numberOverride: invalid, optInConfirmed: false }]
    offMade = ChannelsManagedLineup(ctx, offChoices)
    if offMade.ok
        offRows = ChannelsRowsOf(offMade.value, ctx)
        last = offRows[offRows.count() - 1]
        ChannelsCheckText(last.id, kidId, "a channel the viewer switched off is listed last")
        ChannelsCheckText(last.group, "off", "in the Off group")
        ChannelsCheckText(ChannelsRowStatus(last), "", "with no status line")
    end if

    heldId = LineupStarterId(recipes.grown2.key)
    heldChoices = [{ id: grownId, state: "shelf", numberOverride: recipes.grown2.number, optInConfirmed: false }]
    heldCtx = ChannelsTestCtx(catalog, { channels: [], shelf: {} })
    heldMade = ChannelsManagedLineup(heldCtx, heldChoices)
    if heldMade.ok
        heldRows = ChannelsRowsOf(heldMade.value, heldCtx)
        ChannelsCheckText(heldRows[heldRows.count() - 1].id, heldId, "a numberless channel is listed last")
        ChannelsCheck(ChannelsTestRow(heldRows, heldId).number = invalid, "and shows no number")
        heldGrown = ChannelsTestRow(heldRows, grownId)
        ChannelsCheck(heldGrown.hasOverride, "the row the viewer gave a number says so")
        ChannelsCheckWhole(heldGrown.number, recipes.grown2.number, "and shows the number it was given")
        ChannelsCheck(heldGrown.reason = invalid, "a shelf row has no reason")
        ChannelsCheck(heldGrown.shelfReason = invalid, "and, being the viewer's, no shelf copy")
        ChannelsCheckText(ChannelsRowStatus(heldGrown), "", "so its status line is blank")
        ChannelsCheckList(ChannelsActionsOf(heldGrown), ["switchOn", "changeNumber", "defaultNumber"], "and offers the default number")
    end if
end sub

' --- the actions --------------------------------------------------------------------------------------------------------

sub ChannelsTestActions(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    kidId = LineupStarterId(recipes.kid.key)
    grownId = LineupStarterId(recipes.grown.key)
    optInId = LineupStarterId(recipes.optIn.key)
    otherId = LineupStarterId(recipes.other.key)

    built = { channels: [
        ChannelsTestBuiltChannel(kidId, invalid),
        ChannelsTestBuiltChannel(grownId, "EmptyToday")
    ], shelf: {} }
    ctx = ChannelsTestCtx(catalog, built)
    made = ChannelsManagedLineup(ctx, [])
    if not made.ok
        ChannelsCheck(false, "the managed lineup builds for the actions")
        return
    end if
    rows = ChannelsRowsOf(made.value, ctx)
    ChannelsCheckList(ChannelsActionsOf(ChannelsTestRow(rows, kidId)), ["watch", "switchOff", "changeNumber"], "an On row with something to air")
    ChannelsCheckList(ChannelsActionsOf(ChannelsTestRow(rows, grownId)), ["switchOff", "changeNumber"], "an On row with nothing to air")
    ChannelsCheckList(ChannelsActionsOf(ChannelsTestRow(rows, optInId)), ["switchOn", "changeNumber"], "a row on the shelf")
    ChannelsCheckList(ChannelsActionsOf(ChannelsTestRow(rows, otherId)), ["switchOn", "changeNumber"], "another row on the shelf")

    offChoices = [{ id: kidId, state: "userHidden", numberOverride: invalid, optInConfirmed: false }]
    offMade = ChannelsManagedLineup(ctx, offChoices)
    if offMade.ok
        offRows = ChannelsRowsOf(offMade.value, ctx)
        ChannelsCheckList(ChannelsActionsOf(ChannelsTestRow(offRows, kidId)), ["switchOn", "changeNumber"], "a row the viewer switched off")
    end if
end sub

' --- the viewer's own channels (#67) ------------------------------------------------------------------------------------

' A lineup channel the viewer made, at `number`.
function ChannelsTestOwnChannel(number as integer) as object
    rules = { formatVersion: 1, name: "Mine", seed: U64FromDecimal("1"), seedText: "1", maxRating: invalid, ordering: invalid, extras: [] }
    source = LineupCustomNew(rules).value
    return LineupChannelNew({ id: "custom:1", numberOverride: number, state: "on", source: source, onSinceMs: 0#, chosenByViewer: true }).value
end function

sub ChannelsTestOwn(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    grownId = LineupStarterId(recipes.grown.key)
    number = recipes.grown.number
    ctx = ChannelsTestCtx(catalog, { channels: [ChannelsTestBuiltChannel(grownId, invalid)], shelf: {} })
    ctx.custom = [ChannelsTestOwnChannel(number)]
    screen = ChannelsOpen(ctx, [{ id: grownId, state: "on", numberOverride: number, optInConfirmed: false }])
    mine = ChannelsTestRow(screen.rows, "custom:1")
    ChannelsCheckText(mine.name, "Mine", "own: a row under the name in its rules")
    ChannelsCheckWhole(mine.number, number, "own: it keeps its number")
    ChannelsCheck(ChannelsTestRow(screen.rows, grownId).number <> number, "own: no starter takes it, by default or by a stored number")
    ChannelsCheckList(ChannelsActionsOf(mine), ["watch", "switchOff", "changeNumber", "delete"], "own: it can be deleted")

    done = ChannelsApply(screen, { kind: "setNumber", id: "custom:1", number: 650, swapWith: invalid }, ctx, invalid, false)
    save = done.effects[0]
    ChannelsCheck(save.custom.count() = 1 and LineupChannelNumber(save.custom[0]) = 650, "own: a new number is saved with the channel")
    ChannelsCheck(save.customBefore.count() = 1 and LineupChannelNumber(save.customBefore[0]) = number, "own: and the old one kept to put back")
    ownChoices = 0
    for each choice in save.choices
        if ChannelsIsOwn(choice.id) then ownChoices = ownChoices + 1
    end for
    ChannelsCheck(ownChoices = 0, "own: never among the viewer's choices")

    screen = done.screen
    screen.focus = "custom:1"
    screen.panel = { kind: "about", id: "custom:1" }
    screen.fromGuide = true
    screen.choice = 0
    for each choice in ChannelsPanelChoices(screen)
        if choice = "delete" then exit for
        screen.choice = screen.choice + 1
    end for
    asked = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckText(asked.screen.panel.kind, "confirmDelete", "own: delete asks first")
    ChannelsCheckWhole(asked.screen.choice, 1, "own: with Cancel focused")
    up = ChannelsKey(asked.screen, "up", ctx)
    gone = ChannelsKey(up.screen, "OK", ctx)
    ChannelsCheck(ChannelsRowById(gone.screen.rows, "custom:1") = invalid and gone.effects[0].custom.count() = 0, "own: deleted and saved")
    ChannelsCheck(gone.effects.count() = 2 and gone.effects[1].kind = "close", "own: from the guide's sheet it goes back to the guide")

    newer = LineupChannelNew({ id: "custom:2", numberOverride: 651, state: "on", source: LineupUnusableNew("{}").value, onSinceMs: 0#, chosenByViewer: true }).value
    ctx.custom = [newer]
    row = ChannelsTestRow(ChannelsOpen(ctx, []).rows, "custom:2")
    ChannelsCheckList(ChannelsActionsOf(row), ["switchOff", "changeNumber"], "own: one a newer version made is not watched or deleted")
    ChannelsCheckText(row.name, "Channel 651", "own: and is named by its number")
end sub

' --- the copy -----------------------------------------------------------------------------------------------------------

' The properties sheet's identity and status lines (#270).
sub ChannelsTestProperties(catalog as object)
    dot = "  " + Chr(183) + "  "
    ChannelsCheckText(ChannelPropertiesNumberText({ number: 12 }), "CHANNEL 12", "a numbered channel's line")
    ChannelsCheckText(ChannelPropertiesNumberText({ number: invalid }), "NOT NUMBERED", "an unnumbered channel's line")
    ChannelsCheckText(ChannelPropertiesKindText({ kind: "starter" }), "Built-in", "a starter is Built-in")
    ChannelsCheckText(ChannelPropertiesKindText({ kind: "custom" }), "Custom", "a custom channel is Custom")
    ChannelsCheckText(ChannelPropertiesKindText({ kind: "leftovers" }), "Everything else", "the leftovers are Everything else")
    ChannelsCheckText(ChannelPropertiesKindText({ kind: "unusable" }), "Can't be read", "an unreadable channel says so")
    recipe = { personality: "Synthetic cartoons.", sources: [{ kind: "genre", name: "Animation" }, { kind: "tag", name: "cartoon" }, { kind: "yearRange", from: 1980, to: 1989 }], exclusions: [{ kind: "genre", name: "Anime" }], theme: { anchors: [{ kind: "collection", match: { name: "Synthetic Set" } }] } }
    ChannelsCheckText(ChannelPropertiesPlays(recipe, "starter", "PG").join("|"), "Genres: Animation|Tags: cartoon|Years: 1980 to 1989|Always: Synthetic Set|Never: Anime, Anything rated above PG", "what it plays lists the recipe by kind, in Fire's order")
    narrowed = ChannelPropertiesNarrowed({ kind: "episode", genres: ["Crime", "Drama"], notGenres: ["News"], maxRuntimeMinutes: 35 })
    ChannelsCheckText(narrowed.join(", "), "Shows only, In Crime, Drama, Not News, up to 35 min", "the filters say Fire's words in Fire's order")
    narrowed = ChannelPropertiesNarrowed({ tags: ["heist"], studios: ["Acme"], yearFrom: 1970, yearTo: 1979, minRuntimeMinutes: 20, maxRuntimeMinutes: 60, movieMinRuntimeMinutes: 80 })
    ChannelsCheckText(narrowed.join(", "), "Tagged heist, From Acme, From 1970 to 1979, 20 to 60 min, Films at least 80 min", "tags, studios, years and runtime windows too")
    own = { sources: [{ kind: "genre", name: "Western" }, { kind: "collection", id: "c1" }, { kind: "series", id: "s1" }, { kind: "series", id: "s2" }, { kind: "library", id: "l1" }, { kind: "library", id: "l2" }], exclusions: [{ kind: "item", id: "i1" }, { kind: "tag", name: "gore" }] }
    ownNames = { "collection|c1": "Synthetic Set", "library|l1": "Shelf" }
    ChannelsCheckText(ChannelPropertiesPlays(invalid, "custom", "PG", own, ownNames).join("|"), "Genres: Western|Collections: Synthetic Set|Shows: 2 chosen|Libraries: Shelf + 1 more|Never: gore, 1 more, Anything rated above PG", "the viewer's own channel says what its rules hold, and never an ID")
    ChannelsCheckText(ChannelPropertiesNarrowed({ kind: "movie", genres: invalid }).join(", "), "Films only", "an absent filter adds nothing")
    filtered = { sources: [], exclusions: [], filters: { kind: "movie" } }
    ChannelsCheckText(ChannelPropertiesPlays(filtered, "starter", invalid).join("|"), "Only includes: Films only", "What it plays ends with what narrows it")
    day = "  " + Chr(183) + "  New day at 06:00"
    ChannelsCheckText(ChannelPropertiesRuns({}), "Order: Shuffle" + day, "a recipe naming no order is shuffled")
    ChannelsCheckText(ChannelPropertiesRuns({ ordering: "randomInOrder" }), "Order: Shows in turn, in order" + day, "a named order says Fire's words")
    ChannelsCheckText(ChannelPropertiesRuns({ ordering: "rotation", theme: {} }), "Order: Programmed" + day, "a themed recipe is curated")
    ChannelsCheckText(ChannelPropertiesRuns(invalid), "", "no rules, no How it runs")

    ' "What it holds", as Fire words it: hours to the nearest, days from two, homes before the biggest titles.
    homes = { titles: 3, top: [{ name: "Alpha" }, { name: "Beta" }] }
    held = ChannelHoldingsText({ ms: 49.5# * 3600000#, titles: 9, homes: homes, top: [{ name: "Gamma" }] })
    ChannelsCheckText(held.hours, "50 hours of programmes (about 2 days)  " + Chr(183) + "  9 titles", "the hours round and give days")
    ChannelsCheckText(held.list, "Home to: Alpha, Beta + 1 more", "a channel with homes lists them")
    held = ChannelHoldingsText({ ms: 1000#, titles: 1, homes: { titles: 0, top: [] }, top: [{ name: "Gamma" }] })
    ChannelsCheckText(held.hours, "1 hour of programmes  " + Chr(183) + "  1 title", "never under an hour")
    ChannelsCheckText(held.list, "Mostly: Gamma", "no homes lists the biggest")
    held = ChannelHoldingsText({ ms: 3600000#, titles: 2, homes: { titles: 0, top: [] }, top: [] })
    ChannelsCheckText(held.list, "", "no names, no list")
    if ChannelHoldingsText(invalid) = invalid then ChannelsCheckText("", "", "nothing airing, nothing held") else ChannelsCheckText("held", "", "nothing airing, nothing held")
    ChannelsCheckText(ChannelPropertiesCode({ rules: { seedText: "1234567890123456789" } }), "7EF6-73A5", "the matching code is Fire's scheduleCodeOf")
    ChannelsCheckText(ChannelPropertiesCode({ kind: "leftovers" }), "", "no rules, no code")
    ChannelsCheckText(ChannelPropertiesRuns(ChannelPropertiesOrdered(invalid, { rules: { ordering: { mode: "rotation" } } })), "Order: Rotation" + day, "a custom channel's order comes from its rules")
    ChannelsCheckText(ChannelPropertiesPlays(invalid, "leftovers", invalid).join("|"), "Plays what has no channel of its own", "a leftovers channel says Fire's sentence")
    ChannelsCheckText(ChannelPropertiesPersonality(recipe), Chr(8220) + "Synthetic cartoons." + Chr(8221), "the recipe's line is quoted")
    ChannelsCheckText(ChannelPropertiesPersonality(invalid), "", "no recipe, no line")
    long = []
    ChannelPropertiesLine(long, "Tags", [String(200, "a")])
    ChannelsCheckText(len(long[0]).toStr(), "105", "a long row is cut")
    ChannelsCheckText(ChannelPropertiesKidsText({ kid: false, ceiling: "G" }), "", "a grown-up channel has no kids tag")
    ChannelsCheckText(ChannelPropertiesKidsText({ kid: true, ceiling: invalid }), "Tots", "a kids channel with no ceiling is Tots")
    ChannelsCheckText(ChannelPropertiesKidsText({ kid: true, ceiling: "PG" }), "Tots " + Chr(183) + " up to PG", "and with one says it")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "on", reason: invalid }), "in today's guide", "an On channel with something to air")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "on", reason: "AllExcluded" }), "not in today's guide: Everything that fits is excluded", "an On channel with nothing to air says why")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "on", reason: "SomethingNew" }), "not in today's guide", "an unknown reason is left out, not shown blank")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "off" }), "Off" + dot + "you switched it off", "an Off channel")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "shelf", shelfReason: "optIn" }), "Not switched on" + dot + "Stays off until you switch it on", "a shelved channel says why")
    ChannelsCheckText(ChannelPropertiesStatusText({ group: "shelf", shelfReason: invalid }), "Not switched on", "a shelved channel with no reason")
    ' The row carries what the sheet needs: the kind, and the ceiling a leftovers channel has.
    ctx = { catalog: catalog, built: invalid, kids: invalid }
    kidsLeft = ChannelsRowOf({ id: "leftovers:odds-and-ends", state: "on", defaultNumber: invalid, numberOverride: invalid, source: { kind: "leftovers", recipeKey: "odds-and-ends", maxRating: "PG" } }, ctx)
    ChannelsCheckText(kidsLeft.kind, "leftovers", "a leftovers row carries its kind")
    ChannelsCheckText(kidsLeft.ceiling, "PG", "and its ceiling")
    customRow = ChannelsRowOf({ id: "custom-1", state: "on", defaultNumber: invalid, numberOverride: invalid, source: { kind: "custom", rules: {} } }, ctx)
    ChannelsCheckText(customRow.kind, "custom", "a custom row carries its kind")
    ChannelsCheck(customRow.ceiling = invalid, "and has no ceiling")
end sub

sub ChannelsTestTexts()
    ChannelsCheckText(ChannelsReasonText("CollectionsNotSynced"), "Still reading your collections", "the collections reason")
    ChannelsCheckText(ChannelsReasonText("NoMatches"), "Nothing in your libraries fits this channel", "the no matches reason")
    ChannelsCheckText(ChannelsReasonText("NothingMadeForKids"), "No rated kids' titles fit this channel", "the not for kids reason")
    ChannelsCheckText(ChannelsReasonText("ChildrensRatingsOnly"), "Kids' titles air on the Tots channels", "the childrens-only reason")
    ChannelsCheckText(ChannelsReasonText("AllExcluded"), "Everything that fits is excluded", "the all excluded reason")
    ChannelsCheckText(ChannelsReasonText("AllBlockedByCeiling"), "All above the rating limit, or unrated", "the ceiling reason")
    ChannelsCheckText(ChannelsReasonText("EmptyToday"), "Nothing to air today; back when there is", "the empty today reason")
    ChannelsCheckText(ChannelsReasonText("SomethingElse"), "", "an unknown reason says nothing")
    ChannelsCheckText(ChannelsReasonText(invalid), "", "no reason says nothing")

    ChannelsCheckText(ChannelsShelfText("empty"), "Nothing in your libraries fits this channel yet", "the empty shelf")
    ChannelsCheckText(ChannelsShelfText("tooThin"), "Not enough left once other channels take their shows", "the thin shelf")
    ChannelsCheckText(ChannelsShelfText("belowCap"), "Fits, but your lineup is full. Switch it on to add it.", "the below cap shelf")
    ChannelsCheckText(ChannelsShelfText("optIn"), "Stays off until you switch it on", "the opt-in shelf")
    ChannelsCheckText(ChannelsShelfText("nope"), "", "an unknown shelf reason says nothing")
    ChannelsCheckText(ChannelsShelfText(invalid), "", "no shelf reason says nothing")

    ChannelsCheckText(ChannelsChoiceText("watch"), "Watch", "the watch choice")
    ChannelsCheckText(ChannelsChoiceText("switchOn"), "Switch on", "the switch on choice")
    ChannelsCheckText(ChannelsChoiceText("switchOff"), "Switch off", "the switch off choice")
    ChannelsCheckText(ChannelsChoiceText("changeNumber"), "Change number", "the change number choice")
    ChannelsCheckText(ChannelsChoiceText("defaultNumber"), "Default number", "the default number choice")
    ChannelsCheckText(ChannelsChoiceText("cancel"), "Cancel", "the cancel choice")
    ChannelsCheckText(ChannelPropertiesBackText(true), "Back  Return to the guide", "the guide's sheet goes back to the guide")
    ChannelsCheckText(ChannelPropertiesBackText(false), "Back  Return to Channels", "the list's sheet goes back to the list")
    ChannelsCheckText(ChannelsChoiceText("confirm"), "", "the confirm choice is the panel's own label")
    ChannelsCheckText(ChannelsChoiceText("nope"), "", "an unknown choice says nothing")

    ChannelsCheckText(ChannelsConfirmText({ kind: "confirmOptIn" }), "Switch on", "the consent question's yes")
    ChannelsCheckText(ChannelsConfirmText({ kind: "swap" }), "Swap", "the swap question's yes")
    ChannelsCheckText(ChannelsConfirmText(invalid), "Reset", "the reset question's yes")
    ChannelsCheckText(ChannelsConfirmText({ kind: "actions" }), "Reset", "and any other panel's")

    ChannelsCheckText(ChannelsGroupTitle("on"), "On the air", "the On group")
    ChannelsCheckText(ChannelsGroupTitle("shelf"), "More channels", "the shelf group")
    ChannelsCheckText(ChannelsGroupTitle("off"), "Switched off", "the Off group")
    ChannelsCheckText(ChannelsGroupTitle("nope"), "", "an unknown group says nothing")
    counts = ChannelsGroupCounts([{ group: "on" }, { group: "on" }, { group: "off" }])
    ChannelsCheckText(counts.on.toStr() + " " + counts.off.toStr() + " " + counts.count().toStr(), "2 1 2", "each group's rows are counted")
    ChannelsCheckText(ChannelsGroupFlag("on", 12), "ON THE AIR " + Chr(183) + " 12", "a group flag is in capitals with its count")

    ChannelsCheckText(ChannelsKidsBandText(), "Numbers 1 to 33 are for Tots channels.", "the kids band message")
    ChannelsCheckText(ChannelsLastOnText(), "Keep at least one channel on.", "the last on message")
    ChannelsCheckText(ChannelsNoNumberText(), "There is no free number for this channel.", "the no free number message")
    ChannelsCheckText(ChannelsFailedText(), "Something went wrong. Nothing was changed.", "the failure message")
    ChannelsCheckText(ChannelsRangeText(), "Choose a number from 1 to 999.", "the number range message")
    ChannelsCheckText(ChannelsOptInText("Kids"), "Kids shows adult content. Switch it on?", "the consent question")
    ChannelsCheckText(ChannelsSwapText(5, "Kids"), "Channel 5 is Kids. Swap numbers?", "the swap question")
    ChannelsCheckText(ChannelsResetText(), "Reset channels? Your numbers and switched-off channels on this TV will be lost.", "the reset question")
end sub

' --- the number picker --------------------------------------------------------------------------------------------------

sub ChannelsTestLeftovers()
    catalog = ChannelsTestCatalog()
    recipe = catalog.leftovers[0]
    id = LineupLeftoversId(recipe.key)
    ctx = ChannelsTestCtx(catalog, { channels: [ChannelsTestBuiltChannel(id, invalid)], shelf: {} })
    made = ChannelsManagedLineup(ctx, [])
    ChannelsCheck(made.ok, "the lineup with the Odds & Ends builds")
    if not made.ok then return
    rows = ChannelsRowsOf(made.value, ctx)
    row = ChannelsTestRow(rows, id)
    ChannelsCheckText(row.name, recipe.name, "an Odds & Ends row has the catalog's name")
    ChannelsCheckText(row.group, "on", "and is on by default")
    ChannelsCheckWhole(row.number, recipe.number, "at its own number")
    ChannelsCheck(row.reason = invalid, "one the lineup airs has no reason")
    ChannelsCheckText(ChannelsActionsOf(row).join(","), "watch,switchOff", "it is watched or switched off, not renumbered")
    idle = ChannelsTestRow(rows, LineupLeftoversId(catalog.leftovers[1].key))
    ChannelsCheckText(idle.reason, "NoMatches", "one the lineup does not air says so")
    off = ChannelsManagedLineup(ctx, [{ id: id, state: "userHidden", numberOverride: invalid, optInConfirmed: false }])
    ChannelsCheck(off.ok, "with a stored off")
    if off.ok
        ChannelsCheckText(ChannelsTestChannel(off.value, id).state, "userHidden", "the stored off is kept")
        ChannelsCheckText(ChannelsActionsOf(ChannelsTestRow(ChannelsRowsOf(off.value, ctx), id)).join(","), "switchOn", "and switched back on")
    end if
    swapped = ChannelsChoicesAfter({ channels: [{ id: id, state: "on", numberOverride: 40, chosenByViewer: true }] }, [], invalid, false)
    ChannelsCheck(swapped[0].numberOverride = invalid, "no number is stored for an Odds & Ends channel")
end sub

sub ChannelsTestPicker()
    picker = ChannelsPickerOf(5)
    ChannelsCheckWhole(picker.at, 0, "the picker starts on the first digit")
    ChannelsCheckText(ChannelsTestPickerDigits(picker), "005", "the digits are zero-padded")
    ChannelsCheckWhole(ChannelsPickerValue(picker), 5, "the picker's value is the number")

    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerOf(invalid)), "000", "no number is zero")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerOf(1234)), "999", "a number past the last is clamped")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerOf(0)), "000", "zero is zero")

    stepped = ChannelsPickerKey(picker, "up")
    ChannelsCheckText(ChannelsTestPickerDigits(stepped), "105", "up steps the focused digit")
    ChannelsCheckWhole(stepped.at, 0, "and the focus stays")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerKey(picker, "down")), "905", "down at 0 wraps to 9")

    right = ChannelsPickerKey(ChannelsPickerKey(picker, "right"), "right")
    ChannelsCheckWhole(right.at, 2, "right moves the focus")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerKey(right, "right")), "005", "right at the last digit goes nowhere")
    ChannelsCheckWhole(ChannelsPickerKey(right, "right").at, 2, "and the focus stays")
    ChannelsCheckWhole(ChannelsPickerKey(picker, "left").at, 0, "left at the first digit goes nowhere")

    nines = ChannelsPickerOf(9)
    last = ChannelsPickerKey(ChannelsPickerKey(nines, "right"), "right")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerKey(last, "up")), "000", "up at 9 wraps to 0")
    ChannelsCheckText(ChannelsTestPickerDigits(ChannelsPickerKey(last, "down")), "008", "down at 9 steps to 8")
    ChannelsCheckWhole(ChannelsPickerValue(ChannelsPickerOf(999)), 999, "999 is the biggest")
    ChannelsCheckWhole(ChannelsPickerValue(ChannelsPickerKey(ChannelsPickerOf(990), "right")), 990, "moving the focus keeps the value")
end sub

' --- the keys -----------------------------------------------------------------------------------------------------------

sub ChannelsTestKeys(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    kidId = LineupStarterId(recipes.kid.key)
    grownId = LineupStarterId(recipes.grown.key)
    grown2Id = LineupStarterId(recipes.grown2.key)
    optInId = LineupStarterId(recipes.optIn.key)

    built = { channels: [
        ChannelsTestBuiltChannel(kidId, invalid),
        ChannelsTestBuiltChannel(grownId, invalid),
        ChannelsTestBuiltChannel(grown2Id, invalid)
    ], shelf: {} }
    ctx = ChannelsTestCtx(catalog, built)
    screen = ChannelsOpen(ctx, [])
    ChannelsCheck(screen.lineup <> invalid, "the screen opens with a lineup")
    ChannelsCheckWhole(screen.rows.count(), catalog.recipes.count(), "a row per recipe")
    ChannelsCheckText(screen.focus, kidId, "the focus starts on the first row")
    ChannelsCheck(screen.panel = invalid, "no panel is open")
    ChannelsCheck(screen.picker = invalid, "no picker is open")
    ChannelsCheckText(screen.message, "", "nothing has gone wrong")
    ChannelsCheck(screen.changed = false, "and nothing has changed")

    ' moving and clamping
    ChannelsCheckText(ChannelsKey(screen, "up", ctx).screen.focus, kidId, "up at the first row goes nowhere")
    ' The "New channel" row (#67), there only when the builder can open
    adding = ChannelsScreenCopy(screen)
    adding.canAdd = true
    onNew = ChannelsKey(adding, "up", ctx).screen
    ChannelsCheckText(onNew.focus, "new", "up from the first row is New channel")
    ChannelsCheckText(ChannelsKey(onNew, "up", ctx).screen.focus, "new", "and stays at the top")
    ChannelsCheckText(ChannelsKey(onNew, "down", ctx).screen.focus, kidId, "down goes back to the first row")
    ChannelsCheckList(ChannelsTestEffectKinds(ChannelsKey(onNew, "OK", ctx).effects), ["new"], "OK on it opens the builder")
    ' Fire's "Use my collections" switch heads the list, above New channel; OK flips it and asks for it to be saved
    switching = ChannelsScreenCopy(adding)
    switching.household = true
    onSwitch = ChannelsKey(ChannelsKey(switching, "up", ctx).screen, "up", ctx).screen
    ChannelsCheckText(onSwitch.focus, "household", "up from New channel is the switch")
    ChannelsCheckText(ChannelsKey(onSwitch, "up", ctx).screen.focus, "household", "and stays at the top")
    ChannelsCheckText(ChannelsKey(onSwitch, "down", ctx).screen.focus, "new", "down goes back to New channel")
    flipped = ChannelsKey(onSwitch, "OK", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(flipped.effects), ["household"], "OK asks for the flag to be saved")
    ChannelsCheckText(ChannelsHouseholdEntry(flipped.screen.household).text, "Use my collections: Off", "and the line says Off")
    ChannelsCheckText(ChannelsHouseholdEntry(flipped.effects[0].on).text, "Use my collections: Off", "the value saved is the new one")
    ChannelsCheckText(ChannelsHouseholdEntry(true).status, "Built-in channels can use collections you made. Changes start at 06:00 tomorrow.", "the line says when a change starts")
    switching.canAdd = false
    ChannelsCheckText(ChannelsKey(switching, "up", ctx).screen.focus, "household", "with no New channel row, up from the first row is the switch")
    onSwitch = ChannelsKey(switching, "up", ctx).screen
    onSwitch.rows = []
    ChannelsCheckText(ChannelsKey(onSwitch, "down", ctx).screen.focus, "reset", "with no New channel row and no rows, down from the switch is Reset")
    screen = ChannelsKey(screen, "down", ctx).screen
    ChannelsCheckText(screen.focus, screen.rows[1].id, "down moves to the next row")
    for hop = 1 to screen.rows.count()
        screen = ChannelsKey(screen, "down", ctx).screen
    end for
    ChannelsCheckText(screen.focus, "reset", "down to the end lands on the Reset channels row")
    ChannelsCheckText(ChannelsKey(screen, "down", ctx).screen.focus, "reset", "down at the end goes nowhere")
    screen = ChannelsKey(screen, "up", ctx).screen
    ChannelsCheckText(screen.focus, screen.rows[screen.rows.count() - 1].id, "up returns to the last row")

    ' back leaves the screen
    outcome = ChannelsKey(screen, "back", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["close"], "back from the list closes the screen")

    ' the actions panel opens, moves and closes
    screen = ChannelsOpen(ctx, [])
    outcome = ChannelsKey(screen, "OK", ctx)
    screen = outcome.screen
    ChannelsCheckText(ChannelsTestPanelKind(screen), "actions", "OK opens the actions panel")
    ChannelsCheckText(screen.panel.id, kidId, "the panel is for the focused row")
    ChannelsCheckWhole(screen.choice, 0, "the first action is focused")
    ChannelsCheckList(ChannelsPanelChoices(screen), ["watch", "switchOff", "changeNumber", "about"], "the actions of an On row")
    ChannelsCheckWhole(ChannelsKey(screen, "down", ctx).screen.choice, 1, "down moves the choice")
    ChannelsCheckWhole(ChannelsKey(ChannelsKey(screen, "down", ctx).screen, "up", ctx).screen.choice, 0, "up moves it back")
    ChannelsCheckWhole(ChannelsKey(screen, "up", ctx).screen.choice, 0, "up at the first choice goes nowhere")
    ' About this channel opens the sheet (#270): the same row's actions less About, Back returns to the list.
    aboutScreen = ChannelsChoiceKey(screen, "about", ctx).screen
    ChannelsCheckText(ChannelsTestPanelKind(aboutScreen), "about", "About this channel opens the properties sheet")
    ChannelsCheckText(aboutScreen.panel.id, kidId, "for the same row")
    ChannelsCheckList(ChannelsPanelChoices(aboutScreen), ["watch", "switchOff", "changeNumber"], "it offers the actions less About")
    ChannelsCheckWhole(aboutScreen.choice, 0, "with the first focused")
    ChannelsCheck(ChannelsKey(aboutScreen, "back", ctx).screen.panel = invalid, "Back closes the sheet")
    screen = ChannelsKey(screen, "back", ctx).screen
    ChannelsCheck(screen.panel = invalid, "back closes the panel")
    ChannelsCheckText(screen.focus, kidId, "and the focus stays on the row")

    ' the guide menu's About opens the sheet on that channel
    screen = ChannelsOpen(ctx, [])
    ChannelsShowAbout(screen, "no-such-channel")
    ChannelsCheck(screen.panel = invalid, "an unknown channel leaves the list")
    ChannelsShowAbout(screen, kidId)
    ChannelsCheckText(screen.panel.kind, "about", "the sheet is open")
    ChannelsCheckText(screen.panel.id, kidId, "on the asked channel")
    ChannelsCheckText(screen.focus, kidId, "with the focus on its row")
    back = ChannelsKey(screen, "back", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(back.effects), ["close"], "Back on the guide's sheet leaves the screen")
    ChannelsCheck(back.effects[0].toGuide = true, "back to the guide")
    screen = ChannelsOpen(ctx, [])
    ChannelsShowAbout(screen, kidId)
    choices = ChannelsPanelChoices(screen)
    for at = 0 to choices.count() - 1
        if choices[at] = "changeNumber" then screen.choice = at
    end for
    picker = ChannelsKey(screen, "OK", ctx).screen
    ChannelsCheckText(picker.panel.kind, "number", "the sheet leads to the picker")
    again = ChannelsKey(picker, "back", ctx)
    ChannelsCheckText(again.screen.panel.kind, "about", "Back on the picker is the sheet again")
    ChannelsCheckList(ChannelsTestEffectKinds(again.effects), [], "and nothing closes")
    screen = again.screen
    for at = 0 to choices.count() - 1
        if choices[at] = "switchOff" then screen.choice = at
    end for
    off = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(off.effects), ["save"], "an action on the guide's sheet saves and stays")
    ChannelsCheckText(off.screen.panel.kind, "about", "on the sheet")
    refused = { screen: { panel: invalid, message: "No" }, effects: [] }
    ChannelsKeepSheet(refused, { kind: "about", id: kidId }, "OK")
    ChannelsCheckText(refused.screen.panel.kind, "about", "a refusal stays on the sheet")
    ChannelsCheckList(ChannelsTestEffectKinds(refused.effects), [], "a refusal closes nothing")
    cancelled = { screen: { panel: invalid, message: "" }, effects: [] }
    ChannelsKeepSheet(cancelled, { kind: "about", id: kidId }, "OK")
    ChannelsCheck(cancelled.effects[0].toGuide = true, "Cancel on the sheet returns to the guide")

    ' watch
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsKey(screen, "OK", ctx).screen
    outcome = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["watch", "close"], "watch tunes the channel and leaves")
    ChannelsCheckText(outcome.effects[0].channelId, kidId, "the channel tuned is the row's")
    ChannelsCheck(outcome.screen.panel = invalid, "the panel is closed")

    ' switching off
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsKey(screen, "OK", ctx).screen
    screen = ChannelsKey(screen, "down", ctx).screen
    outcome = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["save"], "switching off saves the choices")
    screen = outcome.screen
    ChannelsCheck(screen.changed, "the screen is marked changed")
    ChannelsCheckText(screen.focus, kidId, "the focus follows the row")
    ChannelsCheckText(ChannelsTestRow(screen.rows, kidId).group, "off", "the row moves to Off")
    saved = ChannelsTestChoice(outcome.effects[0].choices, kidId)
    ChannelsCheck(saved <> invalid, "the saved choices hold the row")
    ChannelsCheckText(saved.state, "userHidden", "stored as hidden")
    ChannelsCheck(saved.optInConfirmed = false, "with no consent")

    ' the last on channel
    lastCtx = ChannelsTestCtx(catalog, { channels: [ChannelsTestBuiltChannel(kidId, invalid)], shelf: {} })
    screen = ChannelsOpen(lastCtx, [])
    screen = ChannelsKey(screen, "OK", lastCtx).screen
    screen = ChannelsKey(screen, "down", lastCtx).screen
    outcome = ChannelsKey(screen, "OK", lastCtx)
    ChannelsCheck(outcome.effects.count() = 0, "a refused switch off has no effects")
    ChannelsCheckText(outcome.screen.message, "Keep at least one channel on.", "the last on channel stays on")
    ChannelsCheck(outcome.screen.panel = invalid, "the panel is closed")
    ChannelsCheckText(ChannelsTestRow(outcome.screen.rows, kidId).group, "on", "the row stays on")
    screen = ChannelsKey(outcome.screen, "down", lastCtx).screen
    ChannelsCheckText(screen.message, "", "the next key clears the message")

    ' switching on the opt-in channel
    emptyCtx = ChannelsTestCtx(catalog, { channels: [], shelf: {} })
    screen = ChannelsOpen(emptyCtx, [])
    screen = ChannelsTestFocusRow(screen, optInId, emptyCtx)
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    ChannelsCheckList(ChannelsPanelChoices(screen), ["switchOn", "changeNumber", "about"], "the actions of a row on the shelf")
    outcome = ChannelsKey(screen, "OK", emptyCtx)
    screen = outcome.screen
    ChannelsCheck(outcome.effects.count() = 0, "a switch on without consent changes nothing")
    ChannelsCheckText(ChannelsTestPanelKind(screen), "confirmOptIn", "the consent question opens")
    ChannelsCheckWhole(screen.choice, 1, "and starts on Cancel")
    ChannelsCheckList(ChannelsPanelChoices(screen), ["confirm", "cancel"], "the question's choices")
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    ChannelsCheck(screen.panel = invalid, "Cancel closes the question")
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    outcome = ChannelsKey(screen, "back", emptyCtx)
    ChannelsCheck(outcome.screen.panel = invalid and outcome.effects.count() = 0, "Back closes the consent question and changes nothing")
    screen = outcome.screen
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    screen = ChannelsKey(screen, "OK", emptyCtx).screen
    ChannelsCheckText(ChannelsTestPanelKind(screen), "confirmOptIn", "the question opens again")
    screen = ChannelsKey(screen, "up", emptyCtx).screen
    ChannelsCheckWhole(screen.choice, 0, "up focuses the confirmation")
    outcome = ChannelsKey(screen, "OK", emptyCtx)
    screen = outcome.screen
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["save"], "the confirmed switch on saves")
    confirmed = ChannelsTestChoice(outcome.effects[0].choices, optInId)
    ChannelsCheck(confirmed <> invalid, "the saved choices hold the channel")
    ChannelsCheck(confirmed.optInConfirmed = true, "with the viewer's consent")
    ChannelsCheckText(confirmed.state, "on", "and switched on")
    ChannelsCheckText(ChannelsTestRow(screen.rows, optInId).group, "on", "the row moves to On")

    ' Watch tunes the row's channel and leaves the screen
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "watch", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["watch", "close"], "Watch tunes and leaves")
    ChannelsCheckText(outcome.effects[0].channelId, grownId, "it tunes the row's channel")

    ' a new number
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "changeNumber", ctx)
    screen = outcome.screen
    ChannelsCheckText(ChannelsTestPanelKind(screen), "number", "the number picker opens")
    ChannelsCheckWhole(ChannelsPickerValue(screen.picker), recipes.grown.number, "the picker starts on the row's number")
    freeNumber = ChannelsTestFreeNumber(screen.lineup)
    moves = ChannelsTestNumberKeys(screen.picker, freeNumber)
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    ChannelsCheckWhole(ChannelsPickerValue(screen.picker), freeNumber, "the picker shows the number chosen")
    outcome = ChannelsKey(screen, "OK", ctx)
    screen = outcome.screen
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["save"], "the new number is saved")
    grownRow = ChannelsTestRow(screen.rows, grownId)
    ChannelsCheckWhole(grownRow.number, freeNumber, "the row takes the new number")
    ChannelsCheck(grownRow.hasOverride, "and says the number is the viewer's")
    saved = ChannelsTestChoice(outcome.effects[0].choices, grownId)
    ChannelsCheckWhole(saved.numberOverride, freeNumber, "the override is stored")
    ChannelsCheckText(screen.focus, grownId, "the focus stays on the row")

    ' a number another channel holds
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "changeNumber", ctx)
    screen = outcome.screen
    held = recipes.grown2.number
    moves = ChannelsTestNumberKeys(screen.picker, held)
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    outcome = ChannelsKey(screen, "OK", ctx)
    screen = outcome.screen
    ChannelsCheck(outcome.effects.count() = 0, "a number another channel holds changes nothing yet")
    ChannelsCheckText(ChannelsTestPanelKind(screen), "swap", "the swap question opens")
    ChannelsCheckWhole(screen.panel.number, held, "and names the number")
    ChannelsCheckText(screen.panel.holder, grown2Id, "and the channel that holds it")
    ChannelsCheckText(screen.panel.holderName, recipes.grown2.name, "by name")
    ChannelsCheck(screen.panel.toDefault = false, "and it is not the default number")
    ChannelsCheckWhole(screen.choice, 0, "Swap is focused")
    outcome = ChannelsKey(screen, "back", ctx)
    ChannelsCheck(outcome.screen.panel = invalid and outcome.effects.count() = 0, "Back closes the swap question and changes nothing")
    ChannelsCheckWhole(ChannelsTestRow(outcome.screen.rows, grownId).number, recipes.grown.number, "the row keeps its number")
    screen = ChannelsTestChoose(ChannelsTestFocusRow(ChannelsOpen(ctx, []), grownId, ctx), "changeNumber", ctx).screen
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    screen = ChannelsKey(screen, "OK", ctx).screen
    outcome = ChannelsKey(screen, "OK", ctx)
    screen = outcome.screen
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["save"], "the swap is saved")
    ChannelsCheckWhole(ChannelsTestRow(screen.rows, grownId).number, held, "the edited row takes the number")
    ChannelsCheckWhole(ChannelsTestRow(screen.rows, grown2Id).number, recipes.grown.number, "and the holder takes the old one")

    ' the kids band
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "changeNumber", ctx)
    screen = outcome.screen
    moves = ChannelsTestNumberKeys(screen.picker, 5)
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    outcome = ChannelsKey(screen, "OK", ctx)
    ChannelsCheck(outcome.effects.count() = 0, "a number in the kids band changes nothing")
    ChannelsCheckText(outcome.screen.message, "Numbers 1 to 33 are for Tots channels.", "and says so")
    ChannelsCheck(outcome.screen.panel = invalid, "the picker is closed")

    ' a number outside the range
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "changeNumber", ctx)
    screen = outcome.screen
    moves = ChannelsTestNumberKeys(screen.picker, 0)
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    outcome = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckText(outcome.screen.message, "Choose a number from 1 to 999.", "a number from 1 to 999")
    ChannelsCheck(outcome.screen.panel = invalid, "the picker is closed")

    ' back to the default number
    screen = ChannelsOpen(ctx, [])
    screen = ChannelsTestFocusRow(screen, grownId, ctx)
    outcome = ChannelsTestChoose(screen, "changeNumber", ctx)
    screen = outcome.screen
    freeNumber = ChannelsTestFreeNumber(screen.lineup)
    moves = ChannelsTestNumberKeys(screen.picker, freeNumber)
    for each move in moves.keys
        screen = ChannelsKey(screen, move, ctx).screen
    end for
    screen = ChannelsKey(screen, "OK", ctx).screen
    ChannelsCheck(ChannelsTestRow(screen.rows, grownId).hasOverride, "the row has a number of the viewer's")
    ChannelsCheckList(ChannelsPanelChoices(ChannelsKey(screen, "OK", ctx).screen), ["watch", "switchOff", "changeNumber", "defaultNumber", "about"], "and offers the default number")
    outcome = ChannelsTestChoose(screen, "defaultNumber", ctx)
    screen = outcome.screen
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["save"], "going back to the default is saved")
    grownRow = ChannelsTestRow(screen.rows, grownId)
    ChannelsCheckWhole(grownRow.number, recipes.grown.number, "the row is back on its default")
    ChannelsCheck(grownRow.hasOverride = false, "and the override is gone")

    ' the reset question
    screen = ChannelsOpen(ctx, [])
    for hop = 1 to screen.rows.count()
        screen = ChannelsKey(screen, "down", ctx).screen
    end for
    ChannelsCheckText(screen.focus, "reset", "the Reset channels row is last")
    screen = ChannelsKey(screen, "OK", ctx).screen
    ChannelsCheck(screen.confirmingReset, "the reset question opens")
    ChannelsCheckWhole(screen.choice, 1, "and starts on Cancel")
    ChannelsCheckList(ChannelsPanelChoices(screen), ["confirm", "cancel"], "the question's choices")
    screen = ChannelsKey(screen, "OK", ctx).screen
    ChannelsCheck(screen.confirmingReset = false, "Cancel closes the question")
    screen = ChannelsKey(screen, "OK", ctx).screen
    ChannelsCheck(screen.confirmingReset, "the question opens again")
    screen = ChannelsKey(screen, "up", ctx).screen
    ChannelsCheckWhole(screen.choice, 0, "up focuses Reset")
    outcome = ChannelsKey(screen, "OK", ctx)
    ChannelsCheckList(ChannelsTestEffectKinds(outcome.effects), ["reset", "close"], "Reset forgets the choices and leaves the screen")
    ChannelsCheck(outcome.screen.confirmingReset = false, "and the question is closed")
end sub

' The rows' index by ID and their serial (ChannelsSetRows): the focus is found through the index, navigation keeps the rows and their
' serial, an edit gives new rows and a new serial, and an ID differing only in case is not the same row.
sub ChannelsTestRowIndex(catalog as object)
    recipes = ChannelsTestRecipes(catalog)
    if recipes = invalid
        return
    end if
    grownId = LineupStarterId(recipes.grown.key)
    grown2Id = LineupStarterId(recipes.grown2.key)
    built = { channels: [ChannelsTestBuiltChannel(grownId, invalid), ChannelsTestBuiltChannel(grown2Id, invalid)], shelf: {} }
    ctx = ChannelsTestCtx(catalog, built)
    screen = ChannelsOpen(ctx, [])
    ChannelsCheck(type(screen.rowIndex) = "roAssociativeArray", "the open screen has a row index")
    ChannelsCheckWhole(screen.rowIndex.count(), screen.rows.count(), "with an entry per row")
    ChannelsCheckWhole(screen.rowsSerial, 1, "and its rows are the first set")
    allAt = true
    for at = 0 to screen.rows.count() - 1
        if screen.rowIndex.lookup(screen.rows[at].id) <> at
            allAt = false
        end if
    end for
    ChannelsCheck(allAt, "each row's index is its position")
    last = screen.rows.count() - 1
    screen.focus = screen.rows[last].id
    ChannelsCheckWhole(ChannelsFocusIndex(screen), last, "the focus is found through the index")
    screen.focus = UCase(screen.rows[last].id)
    if screen.focus <> screen.rows[last].id or LCase(screen.focus) <> screen.focus
        ChannelsCheckWhole(ChannelsFocusIndex(screen), 0, "an ID differing only in case is not that row")
    end if
    screen.focus = "reset"
    ChannelsCheckWhole(ChannelsFocusIndex(screen), screen.rows.count(), "the Reset row stands after the rows")

    screen = ChannelsOpen(ctx, [])
    moved = ChannelsKey(screen, "down", ctx).screen
    ChannelsCheckWhole(moved.rowsSerial, screen.rowsSerial, "moving keeps the rows' serial")
    ChannelsCheckText(moved.focus, screen.rows[1].id, "and moves through the index")

    ' switching the second grown-up channel off is an edit: new rows, a new serial, a fresh index
    screen = ChannelsTestFocusRow(screen, grown2Id, ctx)
    serialBefore = screen.rowsSerial
    screen = ChannelsTestChoose(screen, "switchOff", ctx).screen
    ChannelsCheck(screen.rowsSerial > serialBefore, "an edit gives the rows a new serial")
    ChannelsCheckWhole(screen.rowIndex.lookup(grown2Id), ChannelsFocusIndex(screen), "and the index follows the new rows")
end sub

' The window of the list that is drawn (ChannelsWindow): the focus is never clipped out of it.
sub ChannelsTestWindow()
    last20 = ChannelsWindow(20, 19)
    ChannelsCheckWhole(last20.last - last20.first + 1, 12, "20 entries, focus last: 12 are drawn")
    ChannelsCheckWhole(last20.focus, 11, "and the focus is on the last of them")
    ChannelsCheckWhole(last20.first, 8, "and the window starts at 8")
    full12 = ChannelsWindow(12, 11)
    ChannelsCheckWhole(full12.last - full12.first + 1, 12, "12 entries, focus last: all 12 are drawn")
    ChannelsCheckWhole(full12.focus, 11, "and the focus is on the last row")
    top = ChannelsWindow(20, 0)
    ChannelsCheckWhole(top.first, 0, "focus on the first entry: the window starts at 0")
    ChannelsCheckWhole(top.focus, 0, "and the focus is the first drawn")
    middle = ChannelsWindow(20, 10)
    ChannelsCheckWhole(middle.focus, 5, "focus in the middle: five rows down")
    ' the window starts to scroll at the sixth row
    five = ChannelsWindow(20, 5)
    ChannelsCheckWhole(five.first, 0, "focus on the sixth entry: the window has not scrolled yet")
    six = ChannelsWindow(20, 6)
    ChannelsCheckWhole(six.first, 1, "focus on the seventh entry: the window scrolls by one")
    ChannelsCheckWhole(six.focus, 5, "and the focus stays five rows down")
    short = ChannelsWindow(3, 2)
    ChannelsCheckWhole(short.last - short.first + 1, 3, "a short list is drawn whole")
    ChannelsCheckWhole(short.focus, 2, "with the focus where it was")
end sub
