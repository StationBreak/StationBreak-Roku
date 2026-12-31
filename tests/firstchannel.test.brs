' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The channel a sitting starts on (app/FirstChannel.bs). Only synthetic ids.

sub check(name as string, ok as boolean)
    m.ran = m.ran + 1
    if ok
        print "PASS " + name
    else
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function channelOf(number as integer, ceiling as dynamic) as object
    return { number: number, identity: { ceiling: ceiling } }
end function

function fakeSection() as object
    return {
        values: {},
        Read: function(key as string) as string
            if m.values.doesExist(key) then return m.values[key]
            return ""
        end function,
        Write: function(key as string, value as string) as boolean
            m.values[key] = value
            return true
        end function,
        Delete: function(key as string) as boolean
            return m.values.delete(key)
        end function,
        flushes: true,
        Flush: function() as boolean
            return m.flushes
        end function
    }
end function

function fakeRegistry() as object
    return {
        space: 30000,
        GetSpaceAvailable: function() as integer
            return m.space
        end function
    }
end function

sub main()
    m.ran = 0
    m.failed = 0
    order = [channelOf(1, "TV-Y"), channelOf(2, "G"), channelOf(40, "PG"), channelOf(41, "TV-PG"), channelOf(80, "R")]
    check("first: the lowest PG channel, not the little kids' ones", FirstChannel(order).number = 40)
    check("first: with no PG channel, the lowest below PG", FirstChannel([channelOf(1, "R"), channelOf(2, "G"), channelOf(3, "TV-Y")]).number = 2)
    check("first: else the lowest, with or without a ceiling or an identity", FirstChannel([{ number: 5 }, channelOf(6, invalid), channelOf(7, "R")]).number = 5)
    check("first: none of an empty lineup", FirstChannel([]) = invalid)
    lineup = { channels: [{ id: "a", number: 1 }, { id: "b", number: 40 }, { id: "gone", number: 50, hidden: "EmptyToday" }, { id: "locked", number: 90, hidden: "FamilyLock" }, { id: "c", number: 80 }] }
    shown = [lineup.channels[0], lineup.channels[1], lineup.channels[4]]
    check("sitting: the saved channel", SittingChannel(shown, lineup, { number: 80, id: "c" }).id = "c")
    check("sitting: one that left goes to the next number on, by its listed number", SittingChannel(shown, lineup, { number: 2, id: "gone" }).id = "c")
    check("sitting: one no longer listed uses the saved number", SittingChannel(shown, lineup, { number: 20, id: "deleted" }).id = "b")
    check("sitting: one past Family Mode's cap gives the first allowed", SittingChannel(shown, lineup, { number: 90, id: "locked" }).id = "a")
    check("sitting: with none saved, the first channel", SittingChannel(shown, lineup, invalid).id = "a")

    server = "0123456789abcdef0123456789abcdef"
    user = "fedcba9876543210fedcba9876543210"
    section = fakeSection()
    registry = fakeRegistry()
    check("store: nothing kept", LastChannelStoreLoadIn(section, server, user) = invalid)
    saved = LastChannelStoreSaveIn(section, registry, server, user, 40, "b")
    kept = LastChannelStoreLoadIn(section, server, user)
    check("store: the number and id come back", saved and kept.number = 40 and kept.id = "b")
    check("store: another account reads nothing", LastChannelStoreLoadIn(section, user, server) = invalid)
    check("store: an id that would break the value is refused", not LastChannelStoreSaveIn(section, registry, server, user, 40, "x|y"))

    check("sitting: nothing to start on in an empty order", SittingChannel([], lineup, { number: 90, id: "locked" }) = invalid)
    for each damaged in ["junk", section.values.channel + "|x", section.values.channel.replace("|40|", "|40x|"), section.values.channel.replace("|40|", "|0|")]
        bad = fakeSection()
        bad.values.channel = damaged
        check("store: a damaged value reads as none", LastChannelStoreLoadIn(bad, server, user) = invalid)
    end for
    full = fakeRegistry()
    full.space = 100
    check("store: a full registry keeps nothing", not LastChannelStoreSaveIn(fakeSection(), full, server, user, 40, "b"))
    refused = fakeSection()
    refused.flushes = false
    check("store: a refused flush keeps nothing", not LastChannelStoreSaveIn(refused, registry, server, user, 40, "b") and refused.values.count() = 0)

    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
