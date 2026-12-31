' Headless tests of source/app/KeptTune.bs and platform/KeptTuneStore.bs (#259): the cold-start record. The made-up stand-in lineup only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The programme on air as text, so two lineups can be compared.
function onAir(channel as object, atMs as double) as string
    what = GuideWhatsOn(channel, atMs)
    if what = invalid then return "nothing"
    if what.item = invalid then return "card"
    return what.item.itemId + "@" + KeptTuneWhole(what.offsetMs)
end function

function sameAiring(kept as object, full as object, atMs as double) as boolean
    for each channel in kept.channels
        for each source in full.channels
            if source.id = channel.id
                if onAir(channel, atMs) <> onAir(source, atMs) then return false
            end if
        end for
    end for
    return true
end function

function fakeSection(space as integer) as object
    section = { value: "", space: space }
    section.Read = function(key as string) as string
        return m.value
    end function
    section.Write = function(key as string, value as string) as boolean
        m.value = value
        return true
    end function
    section.Delete = function(key as string) as boolean
        m.value = ""
        return true
    end function
    section.Flush = function() as boolean
        return true
    end function
    section.GetSpaceAvailable = function() as integer
        return m.space
    end function
    return section
end function

sub Main()
    m.total = 0
    m.failed = 0
    nowMs = 1800000000000#
    full = DemoLineup(nowMs, 0)
    order = GuideFlipOrder(full)
    first = order[1].id
    text = KeptTuneEncode(full, "server", "user", "", first, nowMs, KeptTuneMaxChars())
    check("a record is made within the cap", text <> invalid and len(text) <= KeptTuneMaxChars())
    kept = KeptTuneDecode(text, "server", "user", "")
    check("it reads back", kept <> invalid)
    check("every channel is kept, the current one first", kept.channels.count() = order.count() and kept.channels[0].id = first)
    check("the same programme at the same offset is on each channel now", sameAiring(kept, full, nowMs) and onAir(kept.channels[0], nowMs) <> "nothing")
    check("and twenty minutes on", sameAiring(kept, full, nowMs + 1200000#))
    on = GuideWhatsOn(kept.channels[0], nowMs)
    check("the programme on air has a title and a runtime", on.item <> invalid and kept.items.doesExist(on.item.itemId) and kept.items[on.item.itemId].title <> "")
    check("another account reads nothing", KeptTuneDecode(text, "server", "other", "") = invalid and KeptTuneDecode(text, "other", "user", "") = invalid)
    check("another Family Mode record reads nothing", KeptTuneDecode(text, "server", "user", "{}") = invalid)
    check("damage reads nothing", KeptTuneDecode("", "server", "user", "") = invalid and KeptTuneDecode(text + Chr(10) + "x", "server", "user", "") = invalid)
    small = KeptTuneEncode(full, "server", "user", "", first, nowMs, 250)
    smallKept = KeptTuneDecode(small, "server", "user", "")
    check("a small cap keeps the current channel and drops far ones", len(small) <= 250 and smallKept.channels[0].id = first and smallKept.channels.count() < order.count())
    check("a cap nothing fits gives no record", KeptTuneEncode(full, "server", "user", "", first, nowMs, 60) = invalid)

    roomy = fakeSection(20000)
    check("a record is stored when there is room", KeptTuneStoreSave(roomy, roomy, text) and roomy.value = text)
    tight = fakeSection(len(text) + 100)
    tight.value = "old"
    check("without room for the sign-in reserve the slot is emptied", not KeptTuneStoreSave(tight, tight, text) and tight.value = "")
    KeptTuneStoreClear(roomy)
    check("clear empties the slot", roomy.value = "")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
