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

    named = press(play, ["down", "down", "down", "down", "OK"]).screen
    check("the name starts from the first source", named.step = "name" and named.draft.name = "Drama")
    check("number steps to the next free", press(named, ["down", "right"]).screen.draft.number = 601)
    check("and not below the first", press(named, ["down", "left"]).screen.draft.number = 600)
    edit = press(named, ["OK"])
    check("OK on the name asks for the keyboard", edit.effects[0].kind = "editName" and edit.effects[0].text = "Drama")
    saved = press(named, ["down", "down", "OK"])
    check("Save and watch saves", saved.effects[0].kind = "save" and saved.effects[0].draft.name = "Drama")
    blank = press(BuilderNamed(named, "  "), ["down", "down", "OK"])
    check("a blank name is refused", blank.effects.count() = 0 and blank.screen.message = "Give the channel a name.")
    check("back walks the pages", press(named, ["back"]).screen.step = "play" and press(named, ["back", "back"]).screen.step = "sources")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
