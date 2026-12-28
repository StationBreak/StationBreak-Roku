' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test of the channel builder's steps in ChannelsTask.bs (#67): one press at a time, and the save, over a stand-in
' section. Synthetic names only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function server() as string
    return "0000000000000000000000000000005e"
end function

function user() as string
    return "0000000000000000000000000000005f"
end function

function fakeSection() as object
    return {
        values: {},
        writes: 0,
        flushFails: false,
        GetKeyList: function()
            list = []
            for each key in m.values
                list.push(key)
            end for
            return list
        end function,
        Exists: function(key)
            return m.values.doesExist(key)
        end function,
        Read: function(key)
            if m.values.doesExist(key) then return m.values[key]
            return ""
        end function,
        Write: function(key, value)
            m.writes = m.writes + 1
            m.values[key] = value
            return true
        end function,
        Delete: function(key)
            m.values.delete(key)
            return true
        end function,
        Flush: function()
            return not m.flushFails
        end function
    }
end function

sub press(key as string, text = invalid as dynamic)
    m.seq = m.seq + 1
    stepped = builderPress(m.builder, { key: key, text: text, seq: m.seq }, m.screen, m.section, m.ctx, m.entries)
    m.builder = stepped.builder
    m.screen = stepped.screen
    m.view = stepped.view
    m.watch = stepped.watch
end sub

' Ticks the one genre and goes on to the name page.
sub toName()
    m.builder = BuilderOpen({ lineup: m.screen.lineup, catalog: m.ctx.catalog, entries: m.entries }, builderSeed())
    for each key in ["down", "down", "down", "right", "OK", "down", "OK", "down", "down", "down", "down", "down", "OK"]
        press(key)
    end for
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.seq = 0
    m.top = { utcOffsetMinutes: 0, pickers: { collections: [], tags: [], genres: [{ key: "Drama", label: "Drama" }] }, libraries: { listed: [{ id: "a", name: "Films" }, { id: "b", name: "Shows" }], choice: { state: "chosen", ids: ["b"] } } }
    m.entries = builderEntriesOf()
    check("only the chosen libraries are listed", m.entries.libraries.count() = 1 and m.entries.libraries[0].key = "b")
    m.section = fakeSection()
    ' No Odds & Ends here: they are on by default, and the last-channel check below needs a channel that is alone.
    catalog = {}
    catalog.append(StarterCatalog().value)
    catalog.leftovers = []
    m.ctx = { catalog: catalog, built: { channels: [], shelf: {} }, nowMs: 1000000#, boundaryMs: 2000000#, serverId: server(), userId: user(), custom: [], registry: {
        GetSpaceAvailable: function()
            return 100000
        end function
    } }
    m.screen = ChannelsOpen(m.ctx, [])
    rows = m.screen.rows.count()

    toName()
    check("Next leads to the name page", m.view.builder.rows[0].focus and m.view.builder.button.text = "Save and watch")
    m.top.nowSeconds = 1000
    asked = builderPreviewRequest(m.builder, m.screen, m.ctx, 3)
    check("the preview request names the draft, its number and the clock", asked.seq = 3 and asked.number = 600 and asked.nowSeconds = 1000 and not asked.target.edit)
    press("named", invalid)
    check("a name that is not text changes nothing", m.builder.draft.name = "Drama")
    press("named", "  Mine  ")
    check("the typed name is trimmed", m.view.builder.rows[0].value = "Mine")
    press("OK")
    check("OK on the name row asks for the keyboard", m.view.editName.text = "Mine" and m.view.editName.seq = m.seq)

    m.section.flushFails = true
    press("down")
    press("down")
    press("OK")
    check("a save that fails keeps the pages and says so", m.builder <> invalid and m.view.builder.note = "Couldn't save the channel. Try again." and m.screen.rows.count() = rows)

    m.section.flushFails = false
    press("OK")
    check("a save that works closes them", m.builder = invalid and m.view = invalid)
    check("and lists the new channel", m.screen.rows.count() = rows + 1)
    check("and stores it", CustomChannelsRead(m.section, server(), user()).value.count() = 1)
    saved = CustomChannelsRead(m.section, server(), user()).value[0].id
    check("and asks to watch it", m.watch = saved)

    ' The wait for the lineup that has the new channel.
    playing = { id: "a" }
    wait = { id: saved, from: "a" }
    late = WatchNewStep(wait, playing, [playing], [playing])
    check("a lineup from before the save keeps waiting", late.watch.id = saved and late.channel = invalid)
    check("then it is tuned", WatchNewStep(wait, playing, [playing, { id: saved }], []).channel.id = saved)
    check("not once the viewer has moved on", WatchNewStep(wait, { id: "b" }, [{ id: saved }], []).channel = invalid)
    empty = WatchNewStep(wait, playing, [playing], [playing, { id: saved }])
    check("nothing to air ends the wait", empty.watch = invalid and empty.channel = invalid)

    toName()
    press("back")
    press("back")
    press("back")
    press("up")
    press("OK")
    check("Leave closes the pages", m.builder = invalid)
    ' The viewer's own channel: edit, save, reshuffle, delete.
    id = CustomChannelsRead(m.section, server(), user()).value[0].id
    list = ChannelsScreenCopy(m.screen)
    list.focus = id
    list.canAdd = false
    list = ChannelsKey(list, "OK", m.ctx).screen
    check("no Edit when the builder cannot open", not ChannelsIsInList(ChannelsPanelChoices(list), "edit"))
    list.canAdd = true
    choices = ChannelsPanelChoices(list)
    check("Edit when it can", ChannelsIsInList(choices, "edit"))
    for i = 0 to choices.count() - 1
        if choices[i] = "edit" then list.choice = i
    end for
    outcome = ChannelsKey(list, "OK", m.ctx)
    check("OK on Edit asks for the builder", outcome.effects.count() = 1 and outcome.effects[0].kind = "edit" and outcome.effects[0].channelId = id)
    entered = builderEnter(outcome.effects[0], outcome.screen, m.ctx, m.entries)
    check("which opens the sheet", entered.builder.step = "sheet" and entered.view.builder.heading = "Edit channel")
    m.builder = entered.builder
    for each key in ["down", "down", "down", "right"]
        press(key)
    end for
    check("the sheet edits the order", m.builder.draft.order = "rotation" and m.view.builder.heading = "Edit channel")
    for i = 1 to 5
        press("down")
    end for
    check("on Save", m.builder.focus = "sheet:save")
    press("OK")
    own = CustomChannelsRead(m.section, server(), user()).value
    check("saving an edit keeps one channel with the new order", m.builder = invalid and own.count() = 1 and own[0].source.rules.ordering.mode = "rotation")

    m.builder = builderOpenOwn(m.screen, builderContext(m.screen, m.ctx, m.entries, id), id)
    for i = 1 to 3
        press("down")
    end for
    press("left")
    for i = 1 to 5
        press("down")
    end for
    press("OK")
    seed = CustomChannelsRead(m.section, server(), user()).value[0].source.rules.seedText
    m.builder = builderOpenOwn(m.screen, builderContext(m.screen, m.ctx, m.entries, id), id)
    for i = 1 to 12
        press("down")
    end for
    press("up")
    check("an untouched Shuffle offers Reshuffle", m.builder.focus = "sheet:reshuffle")
    press("OK")
    check("Reshuffle stores a new seed and stays", m.builder.message = "Reshuffled" and CustomChannelsRead(m.section, server(), user()).value[0].source.rules.seedText <> seed)
    press("down")
    press("OK")
    press("up")
    press("OK")
    check("the last channel on cannot be deleted, and it says why", m.builder.message = ChannelsLastOnText())
    ' Another channel on, then it can.
    for each row in m.screen.rows
        if row.id <> id
            other = builderApply({ kind: "switchOn", id: row.id, confirmedOptIn: true }, m.screen, m.section, m.ctx)
            if other.failed = ""
                m.screen = other.screen
                exit for
            end if
        end if
    end for
    press("OK")
    press("up")
    press("OK")
    check("Delete removes it", m.builder = invalid and CustomChannelsRead(m.section, server(), user()).value.count() = 0 and m.screen.rows.count() = rows)

    ' Copy to customise.
    builtIn = invalid
    for each row in m.screen.rows
        if builtIn = invalid and row.kind = "starter" and row.group = "on" then builtIn = row
    end for
    list = ChannelsOpen(m.ctx, [])
    list.canAdd = true
    list.panel = { kind: "actions", id: builtIn.id }
    check("a built-in offers a copy", ChannelsIsInList(ChannelsPanelChoices(list), "copy"))
    before = CustomChannelsRead(m.section, server(), user()).value.count()
    entered = builderEnter({ kind: "copy", channelId: builtIn.id }, m.screen, m.ctx, m.entries)
    check("which opens a loading page", entered.builder.step = "loading" and entered.view.builder.heading = "Copy to customise")
    check("that only Back leaves", BuilderKey(entered.builder, "OK", m.ctx).screen.step = "loading" and BuilderKey(entered.builder, "back", m.ctx).effects[0].kind = "close")
    asked = builderPreviewRequest(entered.builder, m.screen, m.ctx, 9)
    check("and asks LineupTask for the recipe", asked.copyOf = entered.builder.copy.key and asked.seq = 9)
    text = DraftPreviewRecipeRules(asked.copyOf, server(), 0, SyntheticSnapshotOf().value, m.ctx.catalog)
    sheet = builderSheetOfCopy(entered.builder, { rulesText: text }, m.screen, m.ctx, m.entries)
    check("the answer opens its sheet under its name", sheet.step = "sheet" and sheet.draft.name = builtIn.name and BuilderView(sheet, m.ctx).heading = "Copy to customise")
    check("an unreadable answer says so", builderSheetOfCopy(entered.builder, { rulesText: "" }, m.screen, m.ctx, m.entries).message <> "" and builderSheetOfCopy(entered.builder, { state: "unavailable" }, m.screen, m.ctx, m.entries).message <> "")
    ' A kid channel\'s copy is a Tots one; an After Hours copy stays marked adult when saved.
    kidRow = invalid
    lateRow = invalid
    for each row in m.screen.rows
        if row.kind = "starter"
            if kidRow = invalid and KidStatusIsKidChannel(ChannelsLineupChannel(m.screen.lineup, row.id)) then kidRow = row
            if row.id = "starter:after-hours" then lateRow = row
        end if
    end for
    kidPage = builderCopyOf(m.screen, m.ctx, m.entries, kidRow.id)
    check("a kid channel copies as Tots", kidPage.copy.tier = "tots" and not kidPage.copy.adult)
    kidSheet = builderSheetOfCopy(kidPage, { rulesText: DraftPreviewRecipeRules(kidPage.copy.key, server(), 0, SyntheticSnapshotOf().value, m.ctx.catalog) }, m.screen, m.ctx, m.entries)
    check("at a Tots number", kidSheet.draft.tier = "tots" and kidSheet.draft.number < 34)
    latePage = builderCopyOf(m.screen, m.ctx, m.entries, lateRow.id)
    check("After Hours is adult", latePage.copy.adult and latePage.copy.tier = invalid)
    lateSheet = builderSheetOfCopy(latePage, { rulesText: DraftPreviewRecipeRules(latePage.copy.key, server(), 0, SyntheticSnapshotOf().value, m.ctx.catalog) }, m.screen, m.ctx, m.entries)
    lateEdit = BuilderEdit(lateSheet.draft, "custom:late", 0, lateSheet.origin)
    check("and its copy is saved marked adult", lateEdit <> invalid and ChannelIsMarkedAdult(lateEdit.rules))
    check("with no Delete", not ChannelsIsInList(BuilderSheetRows(sheet), "delete"))
    saved = builderSave(sheet.draft, invalid, sheet.origin, m.screen, m.section, m.ctx)
    check("saving adds a channel and keeps the built-in", saved.failed = "" and CustomChannelsRead(m.section, server(), user()).value.count() = before + 1 and ChannelsRowById(saved.screen.rows, builtIn.id) <> invalid)

    ' Each run of one number band inside a group opens with its flag, and its rows carry the band's stripe (Fire).
    banded = ChannelsScreenCopy(m.screen)
    banded.rows = [
        { id: "a", group: "on", number: 5, name: "One", kid: false, reason: invalid, markKey: invalid, state: "on" },
        { id: "b", group: "on", number: 6, name: "Two", kid: false, reason: invalid, markKey: invalid, state: "on" },
        { id: "c", group: "on", number: 120, name: "Three", kid: false, reason: invalid, markKey: invalid, state: "on" },
        { id: "d", group: "off", number: 130, name: "Four", kid: false, reason: invalid, markKey: invalid, state: "off" }
    ]
    banded.canAdd = false
    banded.household = invalid
    drawn = channelsList(banded)
    kinds = ""
    for each entry in drawn.entries
        kinds = kinds + entry.kind + " "
    end for
    check("a band flag opens each run, again in each group: " + kinds, kinds = "heading band row row band row heading band row reset ")
    check("the flag names its band, the row's stripe follows it and Adults has none", drawn.entries[1].text = "TOTS " + Chr(183) + " 1-33" and drawn.entries[2].stripe = "bandTots" and drawn.entries[5].stripe = "")
    check("focus positions skip the flags", drawn.at["b"] = 3 and drawn.at["c"] = 5)
    ' "Use my collections": OK saves the flag, the drawn line follows it, and closing asks for the lineup to be built again.
    m.ctx.household = HouseholdFlagRead(m.section, server(), user())
    screen = ChannelsOpen(m.ctx, [])
    screen.focus = "household"
    check("the switch starts on, on the first line", screen.household and channelsView(screen, channelsList(screen)).entries[0].text = "Use my collections: On")
    list = channelsList(screen)
    flipped = ChannelsKey(screen, "OK", m.ctx)
    done = channelsEffects(flipped.effects, m.section, m.ctx, flipped.screen)
    check("OK saves the flag off", done.failed = "" and not HouseholdFlagRead(m.section, server(), user()))
    check("the line drawn from the same list says Off", channelsView(flipped.screen, list).entries[0].text = "Use my collections: Off")
    channelsEffects(ChannelsKey(flipped.screen, "back", m.ctx).effects, m.section, m.ctx, flipped.screen)
    check("closing says the lineup must be built again", m.top.effect.kind = "close" and m.top.effect.changed)
    m.section.flushFails = true
    failed = ChannelsKey(flipped.screen, "OK", m.ctx)
    check("a save that does not reach the store says so", channelsEffects(failed.effects, m.section, m.ctx, failed.screen).failed <> "")
    ' runChannels keeps the screen from before the press when a save fails: the press must not have changed it.
    check("the screen before a failed save still says what is stored", not flipped.screen.household and channelsView(flipped.screen, list).entries[0].text = "Use my collections: Off")
    m.section.flushFails = false
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
