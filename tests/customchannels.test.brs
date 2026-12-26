' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test of the viewer's own channels in the registry (#67): CustomChannels.bs over a stand-in section and registry.
' Synthetic IDs and names only.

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

' A budget over `space` free bytes with nothing to evict.
function budgetOf(space as integer) as object
    registry = { space: space, GetSpaceAvailable: function()
            return m.space
        end function }
    evict = function(section, keepKey)
        return false
    end function
    evictable = function(section, keepKey)
        return 0
    end function
    return RegistryBudgetNew(registry, invalid, "choices", evict, evictable, 4096)
end function

function rulesText(version as string, name as string) as string
    text = "{'formatVersion':" + version + ",'name':'" + name + "','seed':'18446744073709551615','sources':[{'type':'genre','name':'Drama'}],'timing':{'broadcastDay':{'utcOffsetMinutes':60,'start':'06:00'}}}"
    return text.replace("'", Chr(34))
end function

function channelOf(id as string, number as integer, state as string, source as object) as object
    return LineupChannelNew({ id: id, defaultNumber: invalid, numberOverride: number, state: state, source: source, onSinceMs: 7# }).value
end function

function own(n as integer, name as string) as object
    parsed = RulesReadText(rulesText("1", "x"))
    parsed.rules.name = name
    return channelOf("custom:" + n.toStr(), 600 + n, "on", LineupCustomNew(parsed.rules).value)
end function

sub testRoundTrip()
    section = fakeSection()
    check("nothing stored is no channels", CustomChannelsRead(section, server(), user()).value.count() = 0)
    second = own(2, "Line one" + Chr(10) + "  two " + Chr(34) + "quoted" + Chr(34))
    second = channelOf(second.id, 602, "userHidden", second.source)
    check("two channels save", CustomChannelsWrite(section, server(), user(), [own(1, "Mine"), second], budgetOf(20000)) = "")
    text = section.Read(CustomChannelsKey(server(), user()))
    check("no line breaks are stored", Instr(1, text, Chr(10)) = 0)
    loaded = CustomChannelsRead(section, server(), user())
    check("they read back", loaded.ok)
    channels = loaded.value
    check("both", channels.count() = 2)
    check("id and number", channels[0].id = "custom:1" and LineupChannelNumber(channels[0]) = 601)
    check("state", channels[1].state = "userHidden")
    check("marked as the viewer's", channels[0].chosenByViewer = true)
    check("name", channels[0].source.rules.name = "Mine")
    check("a name with a line break and quotes is unchanged", channels[1].source.rules.name = second.source.rules.name)
    check("the seed is unchanged", channels[0].source.rules.seedText = "18446744073709551615")
    check("saving what was read changes nothing", CustomChannelsEncode(channels).value = text)
    check("another account has none", CustomChannelsRead(section, server(), server()).value.count() = 0)
end sub

sub testNewerRulesAreKept()
    section = fakeSection()
    newer = rulesText("999", "Later")
    unusable = channelOf("custom:9", 609, "on", LineupUnusableNew(newer).value)
    check("saves", CustomChannelsWrite(section, server(), user(), [unusable, own(1, "Mine")], invalid) = "")
    channels = CustomChannelsRead(section, server(), user()).value
    check("unreadable rules are an unusable channel", channels[0].source.kind = "unusable")
    check("with their text", channels[0].source.rawJson = newer)
    check("the other one still reads", channels[1].source.kind = "custom")
    check("written back unchanged", CustomChannelsWrite(section, server(), user(), channels, invalid) = "")
    check("still there", CustomChannelsRead(section, server(), user()).value[0].source.rawJson = newer)
end sub

sub testRefusals()
    section = fakeSection()
    key = CustomChannelsKey(server(), user())
    check("no account", CustomChannelsWrite(section, "x", user(), [own(1, "a")], invalid) = "failed")
    check("no account reads as not ok", not CustomChannelsRead(section, "x", user()).ok)
    starter = channelOf("starter:western", 310, "on", own(1, "a").source)
    check("not a custom ID", CustomChannelsWrite(section, server(), user(), [starter], invalid) = "failed")
    check("the same ID twice", CustomChannelsWrite(section, server(), user(), [own(1, "a"), own(1, "b")], invalid) = "failed")
    many = []
    for n = 1 to 21
        many.push(own(n, "a"))
    end for
    check("too many", CustomChannelsWrite(section, server(), user(), many, invalid) = "tooMany")
    check("too big", CustomChannelsWrite(section, server(), user(), [own(1, String(9000, "a"))], invalid) = "tooBig")
    check("too big in bytes, not characters", CustomChannelsWrite(section, server(), user(), [own(1, String(5000, Chr(233)))], invalid) = "tooBig")
    check("no room", CustomChannelsWrite(section, server(), user(), [own(1, "a")], budgetOf(4100)) = "noRoom")
    check("nothing was written", section.writes = 0)

    for each damaged in ["", "not json", "{}", "{" + Chr(34) + "v" + Chr(34) + ":2," + Chr(34) + "channels" + Chr(34) + ":[]}"]
        section.values[key] = damaged
        check("a damaged value does not read", not CustomChannelsRead(section, server(), user()).ok)
        check("and is not written over", CustomChannelsWrite(section, server(), user(), [own(1, "a")], invalid) = "failed" and section.values[key] = damaged)
    end for
end sub

sub testRemovingAndFlushFailure()
    section = fakeSection()
    key = CustomChannelsKey(server(), user())
    CustomChannelsWrite(section, server(), user(), [own(1, "a")], invalid)
    before = section.values[key]
    section.flushFails = true
    check("a refused flush fails", CustomChannelsWrite(section, server(), user(), [own(2, "b")], invalid) = "failed")
    check("and puts the value back", section.values[key] = before)
    check("a refused delete too", CustomChannelsWrite(section, server(), user(), [], invalid) = "failed" and section.values[key] = before)
    section.flushFails = false
    check("none removes the value", CustomChannelsWrite(section, server(), user(), [], invalid) = "" and not section.Exists(key))
end sub

sub testSaveWithChoices()
    section = fakeSection()
    key = CustomChannelsKey(server(), user())
    choices = [{ id: "starter:western", state: "userHidden", numberOverride: invalid, optInConfirmed: false }]
    CustomChannelsWrite(section, server(), user(), [own(1, "a")], invalid)
    before = section.values[key]
    check("both save", CustomChannelsSaveWithChoices(section, server(), user(), choices, [own(2, "b")], [own(1, "a")], invalid) and section.values[key] <> before and section.Exists(ViewerChoicesKey(server(), user())))
    before = section.values[key]
    check("choices that are not saved fail", not CustomChannelsSaveWithChoices(section, server(), user(), "bad", [own(3, "c")], [own(2, "b")], invalid))
    check("and the channels are put back", section.values[key] = before)
    stored = section.values[ViewerChoicesKey(server(), user())]
    check("channels that are not saved fail", not CustomChannelsSaveWithChoices(section, server(), user(), [], [own(1, "a"), own(1, "b")], [], invalid))
    check("and the choices are left alone", section.values[ViewerChoicesKey(server(), user())] = stored)
end sub

sub main()
    m.total = 0
    m.failed = 0
    testRoundTrip()
    testNewerRulesAreKept()
    testRefusals()
    testRemovingAndFlushFailure()
    testSaveWithChoices()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
