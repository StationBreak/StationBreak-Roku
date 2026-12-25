' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test for the lineup edits' switches and numbers (issue #67): SwitchOn (with confirmedOptIn), SwitchOff,
' SetNumber (with swapWith) and ClearNumber (with swapWith), in LineupEdits.bs.
'
' Ported one to one, same names and same data, from the reference's LineupEditsTest.kt: its own test catalog (western 310,
' mystery 205, spicy 330 opt-in, 301 retired), kidKey = StarterCatalog.EVER_KID_SAFE_KEYS.first(), nowMs 99 and
' boundaryMs 99 + DAY_MS. Each test is a `sub` named for it and is called from main() after begin("LineupEditsTest", name),
' which counts it. The tests that need an edit of the channel builder or UseMyCollections are comments ("not ported: ..."):
' customedits.test.brs has the builder's. The tests after those are
' this port's own (begin("Port", ...)): the shape an edit may have, where Kotlin's types decide instead. Test data is
' synthetic.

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
    if LineupIsWhole(actual)
        ok = actual = expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqStr(label as string, actual as dynamic, expected as string)
    ok = false
    if LineupIsText(actual)
        ok = RulesStrEq(actual, expected)
    end if
    if not ok
        print "     got: " + ToStrSafe(actual) + " expected: " + expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub isNone(label as string, actual as dynamic)
    check(m.name + ": " + label, actual = invalid)
end sub

function ToStrSafe(value as dynamic) as string
    if LineupIsText(value)
        return value
    end if
    return "<" + type(value) + ">"
end function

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

' The edit's "now": LineupEditsTest.apply's 99L.
function nowMs() as double
    return 99#
end function

' LineupEditsTest.apply's 99L + DAY_MS.
function boundaryMs() as double
    return 99# + dayMs()
end function

' LineupEditsTest's TestCatalog: three recipes and the retired number 301.
function testCatalog() as object
    return {
        recipes: [
            { key: "western", number: 310, band: "genre", optIn: false },
            { key: "mystery", number: 205, band: "drama", optIn: false },
            { key: "spicy", number: 330, band: "genre", optIn: true }
        ],
        retiredNumbers: [301],
        leftovers: [],
        everKidSafeKeys: ["saturday-morning"],
        kidsKeysNowFamily: []
    }
end function

' --- channels and lineups ----------------------------------------------------------------------------------------------------------

' The reference's `rules(listOf(Source.Genre("drama")))`: the edits never read the rules, only the catalog.
function someRules() as object
    return {}
end function

function starterSourceOf(key as string) as object
    return built("the source of " + key, LineupStarterNew({ recipeKey: key, edited: false, rules: someRules() }))
end function

function customSourceOf() as object
    return built("the custom source", LineupCustomNew(someRules()))
end function

function leftoversSourceOf(key as string) as object
    return built("the leftovers source of " + key, LineupLeftoversNew(key, invalid))
end function

' LineupEditsTest.starter(): the channel of recipe `key`, at `number`, in `state`, with `override` and `id` (invalid for the
' starter's own ID).
function starter(key as string, number as dynamic, state as string, override as dynamic, id as dynamic) as object
    channelId = id
    if channelId = invalid
        channelId = LineupStarterId(key)
    end if
    return built("the starter " + channelId, LineupChannelNew({
        id: channelId,
        defaultNumber: number,
        numberOverride: override,
        nameOverride: invalid,
        state: state,
        source: starterSourceOf(key),
        onSinceMs: 5#
    }))
end function

' starter(key, number): on, no override, the starter's own ID.
function onStarter(key as string, number as dynamic) as object
    return starter(key, number, "on", invalid, invalid)
end function

' LineupEditsTest.custom(): the user's own channel, `custom:<name>`, its number as the override.
function customChan(name as string, number as dynamic, state as string) as object
    return customWithId("custom:" + name, number, state)
end function

function customWithId(id as string, number as dynamic, state as string) as object
    return built("the custom channel " + id, LineupChannelNew({
        id: id,
        defaultNumber: invalid,
        numberOverride: number,
        nameOverride: invalid,
        state: state,
        source: customSourceOf(),
        onSinceMs: 5#
    }))
end function

' LineupEditsTest's odds channel: the leftovers "odds", no number, in `state`.
function leftoversChan(key as string, state as string) as object
    return built("the leftovers channel " + key, LineupChannelNew({
        id: LineupLeftoversId(key),
        defaultNumber: invalid,
        numberOverride: invalid,
        nameOverride: invalid,
        state: state,
        source: leftoversSourceOf(key),
        onSinceMs: 0#
    }))
end function

function lineupOf(channels as object) as object
    return built("the lineup", LineupNew({
        serverId: serverId(),
        userId: userId(),
        catalogVersion: 1,
        utcOffsetMinutes: 0,
        finalised: true,
        channels: channels
    }))
end function

function apply(lineup as object, edit as object) as object
    return LineupEditsApply(lineup, edit, nowMs(), boundaryMs(), testCatalog())
end function

function applied(lineup as object, edit as object) as object
    outcome = apply(lineup, edit)
    check(m.name + ": applied", outcome.applied)
    if not outcome.applied
        print "     refusal: " + ToStrSafe(outcome.refusal.kind)
        return lineup
    end if
    return outcome.lineup
end function

function refusal(lineup as object, edit as object) as object
    outcome = apply(lineup, edit)
    check(m.name + ": refused", not outcome.applied)
    if outcome.applied
        return { kind: "none" }
    end if
    return outcome.refusal
end function

function channelById(channels as object, id as string) as dynamic
    for each channel in channels
        if RulesStrEq(channel.id, id)
            return channel
        end if
    end for
    return invalid
end function

function byId(lineup as object, id as string) as dynamic
    return channelById(lineup.channels, id)
end function

' --- LineupEditsTest ---------------------------------------------------------------------------------------------------------------

sub switchOnTurnsAShelfOrHiddenChannelOnAndStampsTheTime()
    lineup = lineupOf([starter("western", 310, "shelf", invalid, invalid), starter("mystery", 205, "userHidden", invalid, invalid)])
    after = applied(applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false }), { kind: "switchOn", id: LineupStarterId("mystery"), confirmedOptIn: false })
    for each channelId in [LineupStarterId("western"), LineupStarterId("mystery")]
        eqStr("the state of " + channelId, byId(after, channelId).state, "on")
        isTrue("the time of " + channelId, byId(after, channelId).onSinceMs = 99#)
    end for
end sub

sub switchOnAnOnChannelChangesNothing()
    lineup = lineupOf([onStarter("western", 310)])
    isSame("nothing changes", applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false }), lineup)
end sub

sub switchOnGivesANumberlessKidChannelTheLowestFreeKidsNumber()
    kidKey = "saturday-morning"
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 1), starter("other", invalid, "on", 2, invalid), starter(kidKey, invalid, "shelf", invalid, invalid)])
    after = applied(lineup, { kind: "switchOn", id: LineupStarterId(kidKey), confirmedOptIn: false })
    eqInt("the number override", byId(after, LineupStarterId(kidKey)).numberOverride, 3)
    isNone("no default", byId(after, LineupStarterId(kidKey)).defaultNumber)
end sub

sub switchOnGivesAStarterTheLowestFreeNumberInItsRecipeBand()
    lineup = lineupOf([starter("western", invalid, "shelf", invalid, invalid), onStarter("other", 300), customChan("x", 303, "shelf")])
    after = applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false })
    eqInt("the number", LineupChannelNumber(byId(after, LineupStarterId("western"))), 302)
end sub

' 300 is another channel's default (although overridden away), 301 is retired.
sub switchOnSkipsDefaultAndRetiredNumbers()
    lineup = lineupOf([starter("western", invalid, "shelf", invalid, invalid), starter("other", 300, "on", 700, invalid)])
    after = applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false })
    eqInt("the number override", byId(after, LineupStarterId("western")).numberOverride, 302)
end sub

sub switchOnGivesGrownUpLeftoversTheGeneralBandAndACustomChannelItsOwnBand()
    odds = leftoversChan("odds", "shelf")
    mine = customChan("mine", invalid, "shelf")
    after = applied(applied(lineupOf([odds, mine]), { kind: "switchOn", id: LineupLeftoversId("odds"), confirmedOptIn: false }), { kind: "switchOn", id: "custom:mine", confirmedOptIn: false })
    eqInt("the leftovers number", LineupChannelNumber(byId(after, LineupLeftoversId("odds"))), 100)
    eqInt("the custom number", LineupChannelNumber(byId(after, "custom:mine")), LineupCustomNumbers().first)
end sub

' A starter whose recipe has left the catalog has no band.
sub switchOnFallsBackToTheLowestFreeNumberFrom100()
    lineup = lineupOf([starter("gone", invalid, "shelf", invalid, invalid), onStarter("other", 100), onStarter("more", 101)])
    after = applied(lineup, { kind: "switchOn", id: LineupStarterId("gone"), confirmedOptIn: false })
    eqInt("the number", LineupChannelNumber(byId(after, LineupStarterId("gone"))), 102)
end sub

sub switchOnWithNoFreeNumberIsRefused()
    kidKey = "saturday-morning"
    channels = []
    for n = 1 to 99
        channels.push(starter("k" + n.toStr(), n, "on", invalid, invalid))
    end for
    channels.push(starter(kidKey, invalid, "shelf", invalid, invalid))
    lineup = lineupOf(channels)
    eqStr("the refusal", refusal(lineup, { kind: "switchOn", id: LineupStarterId(kidKey), confirmedOptIn: false }).kind, "noFreeNumber")
end sub

sub switchOnIgnoresTheCap()
    channels = []
    for i = 0 to LineupCap() - 1
        channels.push(onStarter("k" + i.toStr(), 300 + i))
    end for
    channels.push(starter("western", invalid, "shelf", invalid, LineupStarterId("western")))
    lineup = lineupOf(channels)
    after = applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false })
    onCount = 0
    for each channel in after.channels
        if RulesStrEq(channel.state, "on")
            onCount = onCount + 1
        end if
    end for
    eqInt("the count", onCount, LineupCap() + 1)
end sub

sub switchOnRefusesAnUnusableChannel()
    bad = built("the bad channel", LineupChannelNew({
        id: "bad",
        defaultNumber: 5,
        numberOverride: invalid,
        nameOverride: invalid,
        state: "shelf",
        source: built("the unusable source", LineupUnusableNew("{}")),
        onSinceMs: 0#
    }))
    eqStr("the refusal", refusal(lineupOf([bad]), { kind: "switchOn", id: "bad", confirmedOptIn: false }).kind, "notSwitchable")
end sub

sub switchOnRefusesAnOptInStarterUnconfirmed()
    spicy = LineupStarterId("spicy")
    lineup = lineupOf([starter("spicy", 330, "shelf", invalid, invalid)])
    eqStr("the refusal", refusal(lineup, { kind: "switchOn", id: spicy, confirmedOptIn: false }).kind, "optInNotConfirmed")
    confirmed = applied(lineup, { kind: "switchOn", id: spicy, confirmedOptIn: true })
    eqStr("the state", byId(confirmed, spicy).state, "on")
end sub

sub anEditOfAnUnknownChannelIsRefused()
    lineup = lineupOf([onStarter("western", 310)])
    ghost = "ghost"
    edits = [
        { kind: "switchOn", id: ghost, confirmedOptIn: false },
        { kind: "switchOff", id: ghost },
        { kind: "setNumber", id: ghost, number: 5, swapWith: invalid },
        { kind: "clearNumber", id: ghost, swapWith: invalid }
    ]
    for each edit in edits
        eqStr("the refusal of " + edit.kind, refusal(lineup, edit).kind, "unknownChannel")
    end for
end sub

sub switchOffHidesAnOnOrShelvedChannel()
    other = LineupStarterId("other")
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205), starter("other", 300, "shelf", invalid, invalid)])
    after = applied(applied(lineup, { kind: "switchOff", id: LineupStarterId("western") }), { kind: "switchOff", id: other })
    eqStr("western", byId(after, LineupStarterId("western")).state, "userHidden")
    eqStr("other", byId(after, other).state, "userHidden")
    eqStr("mystery", byId(after, LineupStarterId("mystery")).state, "on")
end sub

sub switchOffRefusesTheLastOnChannel()
    lineup = lineupOf([onStarter("western", 310), starter("mystery", 205, "shelf", invalid, invalid)])
    eqStr("the refusal", refusal(lineup, { kind: "switchOff", id: LineupStarterId("western") }).kind, "lastOn")
end sub

' PR 5 final round, item 6: a channel the planner switched on for the boundary is not on the air yet, so switching it off
' takes nothing off the air: it goes back on the shelf even when it is the only channel switched on.
sub switchOffOfAChannelStartingAtTheBoundaryIsAllowedWhenItIsTheOnlyOneOn()
    starting = built("the starting channel", LineupChannelWith(onStarter("western", 310), { onSinceMs: 99# + dayMs() }))
    lineup = lineupOf([starting, starter("mystery", 205, "shelf", invalid, invalid)])
    after = applied(lineup, { kind: "switchOff", id: LineupStarterId("western") })
    eqStr("the state", byId(after, LineupStarterId("western")).state, "shelf")
    eqStr("the last-on refusal", refusal(lineupOf([onStarter("western", 310)]), { kind: "switchOff", id: LineupStarterId("western") }).kind, "lastOn")
end sub

' A viewer's SwitchOn of a channel the planner switched on for the boundary puts it on the air now, as the viewer's choice.
sub switchOnOfAChannelStartingAtTheBoundaryAirsItNow()
    starting = built("the starting channel", LineupChannelWith(onStarter("western", 310), { onSinceMs: 99# + dayMs() }))
    lineup = lineupOf([starting, onStarter("mystery", 205)])
    western = byId(applied(lineup, { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false }), LineupStarterId("western"))
    eqStr("the state", western.state, "on")
    isTrue("the time", western.onSinceMs = 99#)
    isTrue("chosen by the viewer", western.chosenByViewer)
    isFalse("does not start after the day", LineupStartsAfter(western, LineupDayEndingAt(99# + dayMs()).value))
end sub

' The consent gate comes first: an opt-in channel starting at the boundary is not put on the air without it.
sub switchOnOfAnOptInChannelStartingAtTheBoundaryStillNeedsTheConfirmation()
    starting = built("the starting channel", LineupChannelWith(starter("spicy", 330, "on", invalid, invalid), { onSinceMs: 99# + dayMs() }))
    lineup = lineupOf([starting, onStarter("mystery", 205)])
    spicy = LineupStarterId("spicy")
    eqStr("the refusal", refusal(lineup, { kind: "switchOn", id: spicy, confirmedOptIn: false }).kind, "optInNotConfirmed")
    isTrue("the time", byId(applied(lineup, { kind: "switchOn", id: spicy, confirmedOptIn: true }), spicy).onSinceMs = 99#)
end sub

sub setNumberRefusesZeroAnd1000()
    lineup = lineupOf([onStarter("western", 310)])
    eqStr("zero", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 0, swapWith: invalid }).kind, "outOfRange")
    eqStr("1000", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 1000, swapWith: invalid }).kind, "outOfRange")
    eqInt("999", LineupChannelNumber(byId(applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 999, swapWith: invalid }), LineupStarterId("western"))), 999)
end sub

sub setNumberRefusesTheKidsBandForAGrownUpStarter()
    lineup = lineupOf([onStarter("western", 310)])
    eqStr("the refusal", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 30, swapWith: invalid }).kind, "kidsBandOnly")
end sub

sub setNumberAllowsAKidChannelAbove99()
    kidKey = "saturday-morning"
    after = applied(lineupOf([onStarter(kidKey, 5), onStarter("western", 310)]), { kind: "setNumber", id: LineupStarterId(kidKey), number: 450, swapWith: invalid })
    eqInt("the number", LineupChannelNumber(byId(after, LineupStarterId(kidKey))), 450)
end sub

sub setNumberAllowsAKidChannelInsideTheKidsBand()
    kidKey = "saturday-morning"
    after = applied(lineupOf([onStarter(kidKey, 5)]), { kind: "setNumber", id: LineupStarterId(kidKey), number: 40, swapWith: invalid })
    eqInt("the number", LineupChannelNumber(byId(after, LineupStarterId(kidKey))), 40)
end sub

sub setNumberReportsTheHolderWithoutSwap()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205)])
    eqStr("the holder", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: invalid }).holder, LineupStarterId("mystery"))
end sub

sub setNumberChecksRangeAndKidsBandBeforeTaken()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 20)])
    eqStr("the refusal", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 20, swapWith: invalid }).kind, "kidsBandOnly")
end sub

sub setNumberWithTheMatchingSwapTradesNumbers()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205)])
    after = applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: LineupStarterId("mystery") })
    eqInt("western", LineupChannelNumber(byId(after, LineupStarterId("western"))), 205)
    eqInt("mystery", LineupChannelNumber(byId(after, LineupStarterId("mystery"))), 310)
end sub

sub everyViewerEditMarksTheChannel()
    channels = [
        starter("western", 310, "shelf", invalid, invalid),
        onStarter("western", 310),
        onStarter("western", 310),
        starter("western", 310, "on", 350, invalid)
    ]
    edits = [
        { kind: "switchOn", id: LineupStarterId("western"), confirmedOptIn: false },
        { kind: "switchOff", id: LineupStarterId("western") },
        { kind: "setNumber", id: LineupStarterId("western"), number: 350, swapWith: invalid },
        { kind: "clearNumber", id: LineupStarterId("western"), swapWith: invalid }
    ]
    for i = 0 to 3
        lineup = lineupOf([channels[i], onStarter("mystery", 205)])
        isFalse("not marked before", byId(lineup, LineupStarterId("western")).chosenByViewer)
        after = applied(lineup, edits[i])
        isTrue("marked by " + edits[i].kind, byId(after, LineupStarterId("western")).chosenByViewer)
        isFalse("the others left by " + edits[i].kind, byId(after, LineupStarterId("mystery")).chosenByViewer)
    end for
end sub

sub aSwapMarksBothChannels()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205), onStarter("other", 300)])
    after = applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: LineupStarterId("mystery") })
    isTrue("western", byId(after, LineupStarterId("western")).chosenByViewer)
    isTrue("mystery", byId(after, LineupStarterId("mystery")).chosenByViewer)
    isFalse("other", byId(after, LineupStarterId("other")).chosenByViewer)
end sub

' not ported: useMyCollectionsSetsTheFlagAndTheBasis (UseMyCollections, #67)
' not ported: theSameValueChangesNothing (UseMyCollections, #67)
' not ported: removingACustomChannelPrunesTheCurationBasis (no curation basis here)

sub onlyAStarterHoldsADayBoundaryFieldOrAShelfReason()
    mine = customChan("a", 650, "shelf")
    isFalse("a custom channel cannot leave", LineupChannelWith(mine, { leavesAtMs: 1# }).ok)
    isFalse("a custom channel cannot sit on the shelf for a reason", LineupChannelWith(mine, { shelfReason: "empty" }).ok)
    leaving = built("the leaving starter", LineupChannelWith(onStarter("western", 310), { leavesAtMs: 1# }))
    isTrue("a starter may leave", leaving.leavesAtMs = 1#)
end sub

sub swapWithAChannelThatNoLongerHoldsTheNumberIsRefused()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205), onStarter("other", 300)])
    eqStr("the holder", refusal(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: LineupStarterId("other") }).holder, LineupStarterId("mystery"))
end sub

sub swapRefusesSendingAGrownUpChannelIntoTheKidsBand()
    kidKey = "saturday-morning"
    lineup = lineupOf([onStarter(kidKey, 5), onStarter("western", 310)])
    eqStr("the refusal", refusal(lineup, { kind: "setNumber", id: LineupStarterId(kidKey), number: 310, swapWith: LineupStarterId("western") }).kind, "kidsBandOnly")
end sub

sub swapGivesTheHolderANumberWhenTheEditedChannelHadNone()
    lineup = lineupOf([starter("western", invalid, "shelf", invalid, invalid), onStarter("mystery", 205)])
    after = applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: LineupStarterId("mystery") })
    eqInt("western", LineupChannelNumber(byId(after, LineupStarterId("western"))), 205)
    ' 205 is now held, so the holder takes the next free number in its band.
    eqInt("mystery", LineupChannelNumber(byId(after, LineupStarterId("mystery"))), 200)
end sub

sub settingAChannelToItsOwnNumberChangesNothing()
    lineup = lineupOf([starter("western", 310, "on", 700, invalid)])
    isSame("nothing changes", applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 700, swapWith: invalid }), lineup)
end sub

sub anOverrideEqualToTheDefaultIsStoredAsNull()
    lineup = lineupOf([starter("western", 310, "on", 700, invalid)])
    isNone("no override", byId(applied(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 310, swapWith: invalid }), LineupStarterId("western")).numberOverride)
    moved = applied(lineupOf([onStarter("western", 310)]), { kind: "setNumber", id: LineupStarterId("western"), number: 320, swapWith: invalid })
    eqInt("the new override", byId(moved, LineupStarterId("western")).numberOverride, 320)
end sub

sub clearNumberGoesBackToTheDefault()
    lineup = lineupOf([starter("western", 310, "on", 700, invalid)])
    after = applied(lineup, { kind: "clearNumber", id: LineupStarterId("western"), swapWith: invalid })
    isNone("no override", byId(after, LineupStarterId("western")).numberOverride)
    eqInt("the number", LineupChannelNumber(byId(after, LineupStarterId("western"))), 310)
end sub

sub clearNumberWithoutADefaultChangesNothing()
    lineup = lineupOf([customChan("mine", 700, "shelf")])
    isSame("nothing changes", applied(lineup, { kind: "clearNumber", id: "custom:mine", swapWith: invalid }), lineup)
end sub

sub clearNumberReportsTheHolderOfTheDefault()
    lineup = lineupOf([starter("western", 310, "on", 700, invalid), starter("mystery", 205, "on", 310, invalid)])
    eqStr("the holder", refusal(lineup, { kind: "clearNumber", id: LineupStarterId("western"), swapWith: invalid }).holder, LineupStarterId("mystery"))
end sub

sub clearNumberWithSwapTradesNumbers()
    lineup = lineupOf([starter("western", 310, "on", 700, invalid), starter("mystery", 205, "on", 310, invalid)])
    after = applied(lineup, { kind: "clearNumber", id: LineupStarterId("western"), swapWith: LineupStarterId("mystery") })
    eqInt("western", LineupChannelNumber(byId(after, LineupStarterId("western"))), 310)
    eqInt("mystery", LineupChannelNumber(byId(after, LineupStarterId("mystery"))), 700)
end sub

' --- everyAppliedLineupKeepsTheInvariants (a deterministic generator over the four edits) ------------------------------------------

' A linear congruential generator, mod 65537 (no overflow: the state never leaves 0..65536, so state * 75 + 74 fits an Integer).
function rngNew() as object
    return { state: 1 }
end function

function rngNext(rng as object) as integer
    rng.state = (rng.state * 75 + 74) mod 65537
    return rng.state
end function

function rngBetween(rng as object, lo as integer, hi as integer) as integer
    span = hi - lo + 1
    return lo + (rngNext(rng) mod span)
end function

' LineupEditsTest.randomLineup(): 2 to 8 channels, each starter or custom, its number drawn once from a fixed pool.
function randomLineup(rng as object) as object
    count = rngBetween(rng, 2, 8)
    numbers = [1, 2, 3, 150, 205, 310, 311, 320, 700, 701, 4, 5, 6, 7, 8, 9, 10, 11, 12]
    kidKey = "saturday-morning"
    channels = []
    used = []
    for i = 0 to count - 1
        number = invalid
        if rngBetween(rng, 1, 100) <= 80
            candidate = numbers[rngBetween(rng, 0, numbers.count() - 1)]
            if not LineupEditsInList(used, candidate)
                number = candidate
                used.push(candidate)
            end if
        end if
        state = "shelf"
        if number <> invalid
            states = ["on", "shelf", "userHidden"]
            state = states[rngBetween(rng, 0, 2)]
        end if
        id = "c" + i.toStr()
        which = rngBetween(rng, 0, 2)
        if which = 0
            key = "k" + i.toStr()
            if i = 0
                key = kidKey
            end if
            channels.push(starter(key, number, state, invalid, id))
        else if which = 1
            channels.push(customWithId(id, number, state))
        else
            channels.push(starter("western", number, state, invalid, id))
        end if
    end for
    return lineupOf(channels)
end function

' LineupEditsTest.randomEdit(): one of the four edits, its ID and number drawn from the lineup (plus a ghost ID).
function randomEdit(rng as object, lineup as object) as object
    ids = []
    for each channel in lineup.channels
        ids.push(channel.id)
    end for
    ids.push("ghost")
    id = ids[rngBetween(rng, 0, ids.count() - 1)]
    holders = []
    for each channel in lineup.channels
        if LineupChannelNumber(channel) <> invalid
            holders.push(channel)
        end if
    end for
    number = rngBetween(rng, 0, 1001)
    if holders.count() > 0
        if rngBetween(rng, 1, 100) <= 60
            number = LineupChannelNumber(holders[rngBetween(rng, 0, holders.count() - 1)])
        end if
    end if
    swap = invalid
    if rngBetween(rng, 1, 100) <= 50
        swap = ids[rngBetween(rng, 0, ids.count() - 1)]
    end if
    which = rngBetween(rng, 0, 3)
    if which = 0
        return { kind: "switchOn", id: id, confirmedOptIn: rngBetween(rng, 1, 100) <= 50 }
    end if
    if which = 1
        return { kind: "switchOff", id: id }
    end if
    if which = 2
        return { kind: "setNumber", id: id, number: number, swapWith: swap }
    end if
    return { kind: "clearNumber", id: id, swapWith: swap }
end function

' Every channel of `a` has the ID of the channel at the same place in `b`.
function sameIds(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if not RulesStrEq(a[i].id, b[i].id)
            return false
        end if
    end for
    return true
end function

' No channel of `before` that is a kid one is not one after (the four edits never change a channel's kid status).
function kidStatusKept(before as object, after as object) as boolean
    for each old in before.channels
        new = channelById(after.channels, old.id)
        if new <> invalid
            if KidStatusIsKidChannel(old)
                if not KidStatusIsKidChannel(new)
                    return false
                end if
            end if
        end if
    end for
    return true
end function

' The reference runs 300 cases (CASES). The interpreter takes about 0.4 s an edit headless (each builds and checks a whole lineup and
' the kid status of every channel), so this port runs 20 cases of 12 edits each: 240 edits, seeded, the same every run.
sub everyAppliedLineupKeepsTheInvariants()
    appliedCount = 0
    refusedCount = 0
    rng = rngNew()
    for c = 0 to 19
        lineup = randomLineup(rng)
        for e = 0 to 11
            edit = randomEdit(rng, lineup)
            outcome = LineupEditsApply(lineup, edit, 7#, 7# + dayMs(), testCatalog())
            if outcome.applied
                ' Building a Lineup checks the invariants; this also checks nothing else was lost.
                isTrue("the lineup builds", LineupNew(outcome.lineup).ok)
                isTrue("the IDs are kept", sameIds(lineup.channels, outcome.lineup.channels))
                isTrue("the kid status is kept", kidStatusKept(lineup, outcome.lineup))
                lineup = outcome.lineup
                appliedCount = appliedCount + 1
            else
                refusedCount = refusedCount + 1
            end if
        end for
    end for
    isTrue("some edits applied", appliedCount > 0)
    isTrue("some edits refused", refusedCount > 0)
end sub

' --- this port's own ---------------------------------------------------------------------------------------------------------------

sub portAnUnknownEditKindIsRefused()
    lineup = lineupOf([onStarter("western", 310)])
    outcome = apply(lineup, { kind: "reseed", id: LineupStarterId("western") })
    isFalse("not applied", outcome.applied)
    eqStr("the kind", outcome.refusal.kind, "unknownEdit")
end sub

sub portAWrongShapedEditIsRefused()
    lineup = lineupOf([onStarter("western", 310)])
    noKind = { id: LineupStarterId("western") }
    badKind = { kind: 7, id: LineupStarterId("western") }
    badId = { kind: "switchOn", id: 7 }
    for each edit in [noKind, badKind, badId]
        outcome = apply(lineup, edit)
        isFalse("not applied", outcome.applied)
        eqStr("the kind", outcome.refusal.kind, "unknownEdit")
    end for
end sub

sub portANumberTakenRefusalCarriesTheHolder()
    lineup = lineupOf([onStarter("western", 310), onStarter("mystery", 205)])
    outcome = apply(lineup, { kind: "setNumber", id: LineupStarterId("western"), number: 205, swapWith: invalid })
    isFalse("not applied", outcome.applied)
    isTrue("the holder is there", outcome.refusal.doesExist("holder"))
    eqStr("the kind", outcome.refusal.kind, "numberTaken")
    eqStr("the holder", outcome.refusal.holder, LineupStarterId("mystery"))
end sub

' IDs that differ only in case are two channels (Lineup.bs): the case-sensitive sets and indexes keep them apart.
sub portIdsDifferingOnlyInCaseAreTwo()
    lower = starter("western", 310, "on", invalid, "starter:a")
    upper = starter("mystery", 205, "on", invalid, "starter:A")
    isTrue("both are unique IDs", LineupUniqueIds([lower, upper]))
    isFalse("the same ID twice is not", LineupUniqueIds([lower, lower]))
    isFalse("the texts are not the same", LineupEditsTextSame("starter:a", "starter:A"))
    isTrue("a text is the same as itself", LineupEditsTextSame("starter:a", "starter:a"))
    lineup = lineupOf([lower, upper])
    outcome = apply(lineup, { kind: "switchOff", id: "starter:A" })
    isTrue("applied", outcome.applied)
    eqStr("only the upper-case one is off", byId(outcome.lineup, "starter:A").state, "userHidden")
    eqStr("the lower-case one stays on", byId(outcome.lineup, "starter:a").state, "on")
    isTrue("only the upper-case one is marked", byId(outcome.lineup, "starter:A").chosenByViewer and not byId(outcome.lineup, "starter:a").chosenByViewer)
end sub

sub portANumberBelowTheFloorIsRefused()
    western = onStarter("western", 310)
    lineup = lineupOf([western, onStarter("mystery", 320)])
    found = refusal(lineup, { kind: "setNumber", id: western.id, number: 99, swapWith: invalid })
    isTrue("a grown-up starter below 100 is below its floor", found <> invalid and found.kind = "belowBand")
    isTrue("and names the general band", found <> invalid and found.needs = "general")
    eqInt("the band's first number stays open", byId(applied(lineup, { kind: "setNumber", id: western.id, number: 100, swapWith: invalid }), western.id).numberOverride, 100)
    young = onStarter("saturday-morning", 40)
    swapped = refusal(lineupOf([young, western]), { kind: "setNumber", id: young.id, number: 310, swapWith: western.id })
    isTrue("a swap never drops the holder below its floor", swapped <> invalid and swapped.kind = "belowBand" and swapped.needs = "general")
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    lineupGroup = "LineupEditsTest"
    own = "Port"
    for each group in [lineupGroup, own]
        m.tests[group] = 0
    end for

    begin(lineupGroup, "switchOnTurnsAShelfOrHiddenChannelOnAndStampsTheTime") : switchOnTurnsAShelfOrHiddenChannelOnAndStampsTheTime()
    begin(lineupGroup, "switchOnAnOnChannelChangesNothing") : switchOnAnOnChannelChangesNothing()
    begin(lineupGroup, "switchOnGivesANumberlessKidChannelTheLowestFreeKidsNumber") : switchOnGivesANumberlessKidChannelTheLowestFreeKidsNumber()
    begin(lineupGroup, "switchOnGivesAStarterTheLowestFreeNumberInItsRecipeBand") : switchOnGivesAStarterTheLowestFreeNumberInItsRecipeBand()
    begin(lineupGroup, "switchOnSkipsDefaultAndRetiredNumbers") : switchOnSkipsDefaultAndRetiredNumbers()
    begin(lineupGroup, "switchOnGivesGrownUpLeftoversTheGeneralBandAndACustomChannelItsOwnBand") : switchOnGivesGrownUpLeftoversTheGeneralBandAndACustomChannelItsOwnBand()
    begin(lineupGroup, "switchOnFallsBackToTheLowestFreeNumberFrom100") : switchOnFallsBackToTheLowestFreeNumberFrom100()
    begin(lineupGroup, "switchOnWithNoFreeNumberIsRefused") : switchOnWithNoFreeNumberIsRefused()
    begin(lineupGroup, "switchOnIgnoresTheCap") : switchOnIgnoresTheCap()
    begin(lineupGroup, "switchOnRefusesAnUnusableChannel") : switchOnRefusesAnUnusableChannel()
    begin(lineupGroup, "switchOnRefusesAnOptInStarterUnconfirmed") : switchOnRefusesAnOptInStarterUnconfirmed()
    begin(lineupGroup, "anEditOfAnUnknownChannelIsRefused") : anEditOfAnUnknownChannelIsRefused()
    begin(lineupGroup, "switchOffHidesAnOnOrShelvedChannel") : switchOffHidesAnOnOrShelvedChannel()
    begin(lineupGroup, "switchOffRefusesTheLastOnChannel") : switchOffRefusesTheLastOnChannel()
    begin(lineupGroup, "switchOffOfAChannelStartingAtTheBoundaryIsAllowedWhenItIsTheOnlyOneOn") : switchOffOfAChannelStartingAtTheBoundaryIsAllowedWhenItIsTheOnlyOneOn()
    begin(lineupGroup, "switchOnOfAChannelStartingAtTheBoundaryAirsItNow") : switchOnOfAChannelStartingAtTheBoundaryAirsItNow()
    begin(lineupGroup, "switchOnOfAnOptInChannelStartingAtTheBoundaryStillNeedsTheConfirmation") : switchOnOfAnOptInChannelStartingAtTheBoundaryStillNeedsTheConfirmation()
    begin(lineupGroup, "setNumberRefusesZeroAnd1000") : setNumberRefusesZeroAnd1000()
    begin(lineupGroup, "setNumberRefusesTheKidsBandForAGrownUpStarter") : setNumberRefusesTheKidsBandForAGrownUpStarter()
    begin(lineupGroup, "setNumberAllowsAKidChannelAbove99") : setNumberAllowsAKidChannelAbove99()
    begin(lineupGroup, "setNumberAllowsAKidChannelInsideTheKidsBand") : setNumberAllowsAKidChannelInsideTheKidsBand()
    begin(lineupGroup, "setNumberReportsTheHolderWithoutSwap") : setNumberReportsTheHolderWithoutSwap()
    begin(lineupGroup, "setNumberChecksRangeAndKidsBandBeforeTaken") : setNumberChecksRangeAndKidsBandBeforeTaken()
    begin(lineupGroup, "setNumberWithTheMatchingSwapTradesNumbers") : setNumberWithTheMatchingSwapTradesNumbers()
    begin(lineupGroup, "everyViewerEditMarksTheChannel") : everyViewerEditMarksTheChannel()
    begin(lineupGroup, "aSwapMarksBothChannels") : aSwapMarksBothChannels()
    begin(lineupGroup, "onlyAStarterHoldsADayBoundaryFieldOrAShelfReason") : onlyAStarterHoldsADayBoundaryFieldOrAShelfReason()
    begin(lineupGroup, "swapWithAChannelThatNoLongerHoldsTheNumberIsRefused") : swapWithAChannelThatNoLongerHoldsTheNumberIsRefused()
    begin(lineupGroup, "swapRefusesSendingAGrownUpChannelIntoTheKidsBand") : swapRefusesSendingAGrownUpChannelIntoTheKidsBand()
    begin(lineupGroup, "swapGivesTheHolderANumberWhenTheEditedChannelHadNone") : swapGivesTheHolderANumberWhenTheEditedChannelHadNone()
    begin(lineupGroup, "settingAChannelToItsOwnNumberChangesNothing") : settingAChannelToItsOwnNumberChangesNothing()
    begin(lineupGroup, "anOverrideEqualToTheDefaultIsStoredAsNull") : anOverrideEqualToTheDefaultIsStoredAsNull()
    begin(lineupGroup, "clearNumberGoesBackToTheDefault") : clearNumberGoesBackToTheDefault()
    begin(lineupGroup, "clearNumberWithoutADefaultChangesNothing") : clearNumberWithoutADefaultChangesNothing()
    begin(lineupGroup, "clearNumberReportsTheHolderOfTheDefault") : clearNumberReportsTheHolderOfTheDefault()
    begin(lineupGroup, "clearNumberWithSwapTradesNumbers") : clearNumberWithSwapTradesNumbers()
    begin(lineupGroup, "everyAppliedLineupKeepsTheInvariants") : everyAppliedLineupKeepsTheInvariants()

    begin(own, "port: an unknown edit kind is refused") : portAnUnknownEditKindIsRefused()
    begin(own, "port: a wrong-shaped edit is refused") : portAWrongShapedEditIsRefused()
    begin(own, "port: a numberTaken refusal carries the holder") : portANumberTakenRefusalCarriesTheHolder()
    begin(own, "port: IDs differing only in case are two") : portIdsDifferingOnlyInCaseAreTwo()
    begin(own, "portANumberBelowTheFloorIsRefused") : portANumberBelowTheFloorIsRefused()

    CustomEditsMain()

    for each group in [lineupGroup, own, "CustomEditsTest"]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
