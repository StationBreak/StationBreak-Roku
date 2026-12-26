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
end sub

' Ticks the one genre and goes on to the name page.
sub toName()
    m.builder = BuilderOpen({ lineup: m.screen.lineup, catalog: m.ctx.catalog, entries: m.entries }, builderSeed())
    for each key in ["down", "down", "down", "right", "OK", "down", "OK", "down", "down", "down", "down", "OK"]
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
    m.ctx = { catalog: StarterCatalog().value, built: { channels: [], shelf: {} }, nowMs: 1000000#, boundaryMs: 2000000#, serverId: server(), userId: user(), custom: [], registry: {
        GetSpaceAvailable: function()
            return 100000
        end function
    } }
    m.screen = ChannelsOpen(m.ctx, [])
    rows = m.screen.rows.count()

    toName()
    check("Next leads to the name page", m.view.builder.rows[0].focus and m.view.builder.button.text = "Save")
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

    toName()
    press("back")
    press("back")
    press("back")
    press("up")
    press("OK")
    check("Leave closes the pages", m.builder = invalid)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
