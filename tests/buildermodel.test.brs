' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test of the channel builder's three pages (#67): BuilderModel.bs.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function ctxOf() as object
    entries = [{ key: "Comedy", label: "Comedy" }, { key: "Drama", label: "Drama" }]
    return { lineup: { channels: [] }, catalog: { recipes: [], retiredNumbers: [], leftovers: [], everKidSafeKeys: [], kidsKeysNowFamily: [] }, entries: { libraries: invalid, collections: [], tags: [], genres: entries } }
end function

' Presses `keys` in turn; { screen, effects } with every effect seen.
function press(screen as object, keys as object) as object
    effects = []
    for each key in keys
        out = BuilderKey(screen, key, m.ctx)
        screen = out.screen
        effects.append(out.effects)
    end for
    return { screen: screen, effects: effects }
end function

sub main()
    m.total = 0
    m.failed = 0
    m.ctx = ctxOf()
    open = BuilderOpen(m.ctx, U64FromDecimal("7"))
    check("opens on the first tab with a free number", open.step = "sources" and open.focus = "tab:libraries" and open.draft.number = 600)
    check("back with nothing chosen closes", press(open, ["back"]).effects[0].kind = "close")
    check("an unreadable list has nothing to move onto", press(open, ["right"]).screen.focus = "tab:libraries")
    check("Next without a source stays", press(open, ["down", "down", "down", "down", "OK"]).screen.step = "sources")

    genres = press(open, ["down", "down", "down"]).screen
    check("down the tabs", genres.tab = "genres")
    onEntry = press(genres, ["right", "down"]).screen
    check("right onto the entries", onEntry.focus = "entry:Drama")
    ticked = press(onEntry, ["OK"]).screen
    check("OK ticks", ticked.draft.sources.count() = 1 and ticked.draft.sources[0].kind = "genre")
    check("and unticks", press(ticked, ["OK"]).screen.draft.sources.count() = 0)
    check("the screen given is not changed", onEntry.draft.sources.count() = 0)

    asked = press(ticked, ["back"])
    check("back with a source asks, on keep", asked.screen.confirm = "leave" and asked.screen.focus = "choice:1" and asked.effects.count() = 0)
    check("keep goes back to where it was", press(asked.screen, ["OK"]).screen.focus = "entry:Drama")
    check("leave closes", press(asked.screen, ["up", "OK"]).effects[0].kind = "close")

    play = press(ticked, ["down", "OK"]).screen
    check("down off the list to Next, then on", play.step = "play" and play.focus = "play:order")
    check("order turns and stops", press(play, ["right", "right", "right"]).screen.draft.order = "inOrder")
    check("OK goes round", press(play, ["OK", "OK", "OK"]).screen.draft.order = "shuffle")
    check("In order has no caps rows", BuilderPlayRows(press(play, ["right", "right"]).screen.draft).count() = 2)
    check("a cap turns", press(play, ["down", "right"]).screen.draft.seriesCap = 4)

    family = press(play, ["down", "down", "down", "OK"]).screen
    check("family on is Tots at a Tots number", family.draft.tier = "tots" and family.draft.number < 34)
    check("off asks first", press(family, ["OK"]).screen.confirm = "familyOff")
    check("keeping it keeps it", press(family, ["OK", "OK"]).screen.draft.tier = "tots")
    check("turning it off gives a custom number", press(family, ["OK", "up", "OK"]).screen.draft.number = 600)
    check("the cap turns the tier", press(family, ["down", "right"]).screen.draft.tier = "kids")

    named = press(play, ["down", "down", "down", "down", "down", "OK"]).screen
    check("the name starts from the first source", named.step = "name" and named.draft.name = "Drama")
    check("number steps to the next free", press(named, ["down", "right"]).screen.draft.number = 601)
    check("and not below the first", press(named, ["down", "left"]).screen.draft.number = 600)
    edit = press(named, ["OK"])
    check("OK on the name asks for the keyboard", edit.effects[0].kind = "editName" and edit.effects[0].text = "Drama" and edit.effects[0].title = "Name")
    saved = press(named, ["down", "down", "OK"])
    check("Save and watch saves", saved.effects[0].kind = "save" and saved.effects[0].draft.name = "Drama")
    blank = press(BuilderNamed(named, "  "), ["down", "down", "OK"])
    check("a blank name is refused", blank.effects.count() = 0 and blank.screen.message = "Give the channel a name.")
    check("back walks the pages", press(named, ["back"]).screen.step = "play" and press(named, ["back", "back"]).screen.step = "sources")
    ' The drawn view.
    view = BuilderView(ticked, m.ctx)
    check("the view names the page", view.heading = "New channel  " + Chr(183) + "  Sources" and view.tabs.count() = 5)
    check("a ticked row says so and keeps the focus", view.rows[1].value = "Selected" and view.rows[1].focus and not view.button.dim)
    check("a picker entry follows the library unless it is a picked film", BuilderEntryIsLive("genres", { key: "a" }) and BuilderEntryIsLive("titles", { kind: "show" }) and not BuilderEntryIsLive("titles", { kind: "pick" }) and not BuilderEntryIsLive("titles", { key: "a" }))
    check("an unreadable list says so", BuilderView(open, m.ctx).note = "This list can't be read right now")
    check("a question keeps the second answer focused", BuilderView(asked.screen, m.ctx).question.choice = 1)
    playView = BuilderView(play, m.ctx)
    check("the play page", playView.rows.count() = 5 and playView.rows[0].value = "Shuffle" and playView.rows[1].value = "3")
    named = BuilderView(press(play, ["down", "down", "down", "down", "down", "OK"]).screen, m.ctx)
    check("the name page", named.rows[0].value = "Drama" and named.rows[1].value = "600" and named.button.text = "Save and watch")

    long = ctxOf()
    for i = 1 to 20
        long.entries.genres.push({ key: "g" + i.toStr(), label: "g" + i.toStr() })
    end for
    far = {}
    far.append(genres)
    far.focus = "entry:g20"
    window = BuilderView(far, long).rows
    check("a long list is windowed to the focus", window.count() = BuilderListRows() and window[window.count() - 1].focus)

    edit = BuilderEdit(ticked.draft, "custom:x", 60)
    added = LineupEditsApply({ channels: [], retired: [] }, edit, 0#, 1#, m.ctx.catalog)
    check("the draft's edit is an addCustom the lineup takes", edit.kind = "addCustom" and edit.number = 600 and added.applied)

    ' The sheet of an existing channel.
    stored = BuilderEdit(ticked.draft, "custom:x", 60).rules
    stored.name = "Mine"
    sheet = BuilderOpenEdit(m.ctx, "custom:x", stored, 600)
    check("the sheet shows the stored channel", sheet.step = "sheet" and sheet.draft.name = "Mine" and sheet.draft.sources[0].label = "Drama" and not BuilderChanged(sheet))
    check("an untouched Shuffle offers Reshuffle", BuilderSheetRows(sheet).count() = 11 and BuilderSheetRows(sheet)[9] = "reshuffle")
    check("back from an untouched sheet closes", press(sheet, ["back"]).effects[0].kind = "close")
    turned = press(sheet, ["down", "down", "down", "right"]).screen
    check("a change takes Reshuffle away", turned.draft.order = "rotation" and BuilderSheetRows(turned).count() = 10)
    check("and back asks to keep editing", BuilderView(press(turned, ["back"]).screen, m.ctx).question.choices[1] = "Keep editing")
    onSources = press(sheet, ["down", "OK"]).screen
    check("Sources opens the pickers and back returns", onSources.step = "sources" and press(onSources, ["back"]).screen.focus = "sheet:sources")
    atDelete = sheet
    for i = 1 to 12
        atDelete = press(atDelete, ["down"]).screen
    end for
    asking = press(atDelete, ["OK"]).screen
    check("Delete asks first, on Cancel", asking.confirm = "delete" and asking.focus = "choice:1")
    check("and then deletes", press(asking, ["up", "OK"]).effects[0].kind = "delete")
    replace = BuilderReplaceEdit(turned.draft, "custom:x", stored, 60)
    check("saving an edit replaces the channel", replace.kind = "replaceCustom" and replace.number = 600)
    check("the sheet's view is windowed", BuilderView(atDelete, m.ctx).rows.count() = BuilderListRows())

    ' The preview's key and words.
    check("no preview without a source", BuilderPreviewKey(open) = "" and BuilderView(open, m.ctx).preview = "")
    check("the key follows the draft", BuilderPreviewKey(ticked) <> "" and BuilderPreviewKey(ticked) <> BuilderPreviewKey(press(play, ["right"]).screen))
    check("counting until answered", BuilderView(ticked, m.ctx).preview = "Counting what fits" + Chr(8230))
    check("the answer's words", BuilderPreviewText({ state: "ready", count: 12, minutes: 330, next: ["A", "B"] }) = "12 fit, 5 h 30 min of programmes" + Chr(10) + "Up next: A, B")
    check("nothing fits", BuilderPreviewText({ state: "nothingFits" }) = "Nothing in your libraries fits this channel yet")

    ' Only include.
    narrow = press(play, ["down", "down", "down", "down", "OK"]).screen
    check("Only include opens from the play page", narrow.step = "narrow" and narrow.focus = "narrow:years")
    check("back returns to its row", press(narrow, ["back"]).screen.focus = "play:narrow")
    years = press(narrow, ["right", "right"]).screen
    check("years step by decade", years.draft.filters.yearFrom = 1930 and years.draft.filters.yearTo = 1939)
    check("left of the first is any", press(years, ["left", "left", "left"]).screen.draft.filters.yearFrom = invalid)
    check("runtime", press(narrow, ["down", "right"]).screen.draft.filters.maxMinutes = 30)
    check("only films first", press(narrow, ["down", "down", "right"]).screen.draft.filters.only = "films")
    rated = press(narrow, ["down", "down", "down", "left"]).screen
    check("a grown-up channel starts at any and steps down", rated.draft.filters.maxRating <> invalid)
    check("and up again to any", press(rated, ["right"]).screen.draft.filters.maxRating = invalid)
    genre = press(narrow, ["down", "down", "down", "down", "down", "OK"]).screen
    check("a genre ticks", genre.draft.filters.genres.count() = 1)
    check("and unticks", press(genre, ["OK"]).screen.draft.filters.genres.count() = 0)
    check("the preview follows the filters", BuilderPreviewKey(genre) <> BuilderPreviewKey(narrow))

    fromSheet = press(sheet, ["down", "down", "OK"]).screen
    check("Only include opens from the sheet", fromSheet.step = "narrow")
    changed = press(fromSheet, ["down", "down", "right", "back"]).screen
    check("a filter alone is a change to the edited channel", changed.focus = "sheet:narrow" and BuilderChanged(changed) and press(changed, ["back"]).screen.confirm = "leave")
    teens = press(narrow, ["down", "down", "down"]).screen
    teens.draft = ChannelDraftWithTier(teens.draft, "tots", 10)
    for i = 1 to 12
        teens = press(teens, ["right"]).screen
    end for
    ceilings = ChannelRatingCeilings("tots")
    check("a family ceiling stops at its highest, never any", RulesStrEq(teens.draft.filters.maxRating, ceilings[ceilings.count() - 1]))
    odd = press(narrow, []).screen
    odd.draft = ChannelDraftWith(odd.draft, { filters: ChannelDraftWith(odd.draft.filters, { yearFrom: 1994, yearTo: 1996 }) })
    check("a stored range that is no choice steps to the first", press(odd, ["right"]).screen.draft.filters.yearFrom = 1920)

    ' Shows and films by name.
    titles = press(open, ["down", "down", "down", "down"]).screen
    check("the fifth tab is Shows and films", titles.tab = "titles" and titles.focus = "tab:titles")
    asked = press(titles, ["right", "OK"])
    check("OK on the search asks for the keyboard", asked.effects[0].kind = "editName" and asked.effects[0].title = "Search by name")
    searching = BuilderNamed(asked.screen, "Du")
    check("a search alone asks LineupTask", BuilderPreviewKey(searching) <> "" and BuilderView(searching, m.ctx).note = "Searching" + Chr(8230) and BuilderView(searching, m.ctx).preview = "")
    check("one letter finds nothing", BuilderNamed(asked.screen, "D").found.count() = 0)
    found = BuilderAnswer(searching, { search: "Du", hits: [{ key: "i1", label: "Dune", kind: "pick", year: 2021 }], names: {}, state: "" })
    rows = BuilderView(found, m.ctx).rows
    check("a hit is listed with its year", rows.count() = 2 and rows[1].text = "Dune" and rows[1].value = "2021")
    picked = press(found, ["down", "OK"]).screen
    check("OK picks it", picked.draft.sources[0].kind = "pick" and BuilderView(picked, m.ctx).rows[1].value = "Selected" and BuilderView(picked, m.ctx).rows.count() = 2)
    check("an old search's answer is not shown", BuilderAnswer(searching, { search: "Dx", hits: [], state: "" }).found = invalid)
    relabelled = BuilderAnswer(picked, { names: { i1: "Dune (1984)" }, state: "" })
    check("a picked title takes the library's name", relabelled.draft.sources[0].label = "Dune (1984)")

    ' Leaving out.
    atRow = press(narrow, ["down", "down", "down", "down"]).screen
    leaving = press(atRow, ["OK"]).screen
    check("Leave out opens the pickers", leaving.leavingOut and leaving.step = "sources" and Instr(1, BuilderView(leaving, m.ctx).heading, "Leave out") > 0)
    entry = press(leaving, ["right", "OK"]).screen
    check("a tick there is left out, not added", entry.draft.leaveOut.count() = 1 and entry.draft.sources.count() = leaving.draft.sources.count() and BuilderView(entry, m.ctx).rows[0].value = "Left out")
    back = press(entry, ["back"]).screen
    check("back returns to its row", not back.leavingOut and back.focus = "narrow:leaveOut")
    check("what is left out redoes the preview", BuilderPreviewKey(back) <> BuilderPreviewKey(atRow))

    opened = BuilderOpenEdit(m.ctx, "custom:x", stored, 600)
    left = {}
    left.append(opened)
    left.draft = ChannelDraftWith(opened.draft, { leaveOut: [{ kind: "pick", key: "i9", label: "i9" }] })
    check("leaving out alone is a change to the edited channel", BuilderChanged(left))
    check("a left-out title takes the library\'s name", BuilderAnswer(left, { names: { i9: "Heat" }, state: "" }).draft.leaveOut[0].label = "Heat")
    both = press(entry, []).screen
    check("a source can be both picked and left out, as in Fire", both.draft.sources.count() = 1 and both.draft.leaveOut.count() = 1)

    ' Kept settings of a copy.
    keptRules = {}
    keptRules.append(stored)
    keptRules.ordering = ChannelDraftWith(keptRules.ordering, { mode: "chronological", caps: invalid })
    copy = BuilderOpenCopy(m.ctx, keptRules, "Classics", invalid, 600, false, ChannelDraftNew(1#).seed)
    copy.draft = ChannelDraftWith(copy.draft, { seed: ticked.draft.seed })
    check("a copy says what it keeps", Instr(1, BuilderView(copy, m.ctx).note, "Kept from Classics: Order: by air date") = 1)
    check("and offers the builder\'s settings", (BuilderIndexOf(BuilderSheetRows(copy), "useBuilder") > 0))
    copy.focus = "sheet:useBuilder"
    plain = press(copy, ["OK"]).screen
    check("which replace the kept order", plain.draft.order = "shuffle" and plain.focus = "sheet:number" and Instr(1, BuilderView(plain, m.ctx).note, "by air date") = 0 and BuilderIndexOf(BuilderSheetRows(plain), "useBuilder") = -1)
    check("with the default limits", plain.draft.seriesCap = ChannelDraftDefaultSeriesCap() and plain.draft.filmCap = ChannelDraftDefaultFilmCap())
    for each kept in [{ kind: "noCaps" }, { kind: "epochHours", hours: 12 }] ' the day blocks hold only while no caps are written
        held = BuilderOpenCopy(m.ctx, stored, "Classics", invalid, 600, false, ticked.draft.seed)
        held.draft = ChannelDraftWith(held.draft, { order: invalid, seriesCap: invalid, filmCap: invalid, kept: { fromName: "Classics", items: [kept, { kind: "noCaps" }] } })
        held.focus = "sheet:useBuilder"
        replaced = press(held, ["OK"]).screen
        check("a kept " + kept.kind + " is replaced too", BuilderIndexOf(BuilderSheetRows(held), "useBuilder") > 0 and BuilderIndexOf(BuilderSheetRows(replaced), "useBuilder") = -1)
    end for
    edited = BuilderOpenEdit(m.ctx, "custom:x", keptRules, 600)
    check("an edit names nobody", Instr(1, BuilderView(edited, m.ctx).note, "Kept from the channel this was copied from") = 1)

    three = [{ label: "A", forKids: false }, { label: "B", forKids: true }, { label: "C", forKids: false }]
    check("two are named and the rest counted", BuilderSkippedText(three) = Chr(10) + "Skipped for Tots: A (Not made for kids), B (Rated above the kids limit) and 1 more")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
