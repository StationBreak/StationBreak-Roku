' Headless test for src/source/app/ViewerChoices.bs: the viewer's channel choices, their checks and their registry text. The registry
' section is a stand-in with Read, Write, Delete, Exists and Flush. All IDs are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function server() as string
    return "aaaaaaaabbbbbbbbccccccccdddddddd"
end function

function user() as string
    return "11111111222222223333333344444444"
end function

function fakeSection() as object
    return {
        values: {},
        refuseWrite: false,
        refuseFlush: false,
        Read: function(key as string) as string
            if m.values.doesExist(key)
                return m.values[key]
            end if
            return ""
        end function,
        Write: function(key as string, value as string) as boolean
            if m.refuseWrite
                return false
            end if
            m.values[key] = value
            return true
        end function,
        Delete: function(key as string) as boolean
            m.values.delete(key)
            return true
        end function,
        Exists: function(key as string) as boolean
            return m.values.doesExist(key)
        end function,
        Flush: function() as boolean
            return not m.refuseFlush
        end function,
        GetKeyList: function() as object
            keys = []
            for each key in m.values
                keys.push(key)
            end for
            return keys
        end function,
    }
end function

function sample() as object
    return [
        { id: "starter:western", state: "on", numberOverride: 7, optInConfirmed: true },
        { id: "starter:mystery", state: "userHidden", numberOverride: invalid },
        { id: "starter:night-owl", state: "shelf", numberOverride: 640 },
    ]
end function

sub main()
    m.total = 0
    m.failed = 0
    nl = Chr(10)

    ' ---- Checks ----
    checked = ViewerChoicesCheck(sample())
    check("a good list passes", checked <> invalid and checked.count() = 3)
    check("the checked list holds only the four fields", checked[0].count() = 4)
    check("an absent confirmation is false", checked[1].optInConfirmed = false)
    check("a confirmation needs the on state", ViewerChoicesCheck([{ id: "starter:a", state: "userHidden", numberOverride: invalid, optInConfirmed: true }]) = invalid)
    check("a confirmation that is not a flag fails", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: invalid, optInConfirmed: "yes" }]) = invalid)
    check("not a list fails", ViewerChoicesCheck({}) = invalid and ViewerChoicesCheck(invalid) = invalid)
    check("an empty list passes", ViewerChoicesCheck([]) <> invalid)
    check("an ID with upper case fails", ViewerChoicesCheck([{ id: "starter:West", state: "on", numberOverride: invalid }]) = invalid)
    check("an ID with a space fails", ViewerChoicesCheck([{ id: "starter: x", state: "on", numberOverride: invalid }]) = invalid)
    check("an empty ID fails", ViewerChoicesCheck([{ id: "", state: "on", numberOverride: invalid }]) = invalid)
    check("a 65-character ID fails", ViewerChoicesCheck([{ id: String(65, "a"), state: "on", numberOverride: invalid }]) = invalid)
    check("a 64-character ID passes", ViewerChoicesCheck([{ id: String(64, "a"), state: "on", numberOverride: invalid }]) <> invalid)
    check("an unknown state fails", ViewerChoicesCheck([{ id: "starter:a", state: "off", numberOverride: invalid }]) = invalid)
    check("a number 0 fails", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: 0 }]) = invalid)
    check("a number 1000 fails", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: 1000 }]) = invalid)
    check("a number 999 passes", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: 999 }]) <> invalid)
    check("a text number fails", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: "7" }]) = invalid)
    check("a fractional number fails", ViewerChoicesCheck([{ id: "starter:a", state: "on", numberOverride: 7.5 }]) = invalid)
    dupId = [{ id: "starter:a", state: "on", numberOverride: invalid }, { id: "starter:a", state: "userHidden", numberOverride: invalid }]
    check("an ID twice fails", ViewerChoicesCheck(dupId) = invalid)
    dupNumber = [{ id: "starter:a", state: "on", numberOverride: 5 }, { id: "starter:b", state: "on", numberOverride: 5 }]
    check("a number twice fails", ViewerChoicesCheck(dupNumber) = invalid)
    many = []
    for index = 1 to 101
        many.push({ id: "starter:c" + index.toStr(), state: "on", numberOverride: invalid })
    end for
    check("more than 100 choices fails", ViewerChoicesCheck(many) = invalid)
    check("a choice that is not an object fails", ViewerChoicesCheck(["starter:a"]) = invalid)

    ' ---- Text ----
    text = ViewerChoicesEncode(checked)
    check("the stored text", text = "choices 1" + nl + "starter:western on 7 optIn" + nl + "starter:mystery userHidden - -" + nl + "starter:night-owl shelf 640 -" + nl)
    back = ViewerChoicesDecode(text)
    check("the text reads back the same", back <> invalid and back.count() = 3 and back[0].numberOverride = 7 and back[1].numberOverride = invalid and back[2].state = "shelf" and back[0].optInConfirmed = true and back[1].optInConfirmed = false)
    check("no choices reads as an empty list", ViewerChoicesDecode("choices 1" + nl) <> invalid and ViewerChoicesDecode("choices 1" + nl).count() = 0)
    check("another format fails", ViewerChoicesDecode("choices 2" + nl) = invalid)
    check("text without the last line break fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 7 -") = invalid)
    check("a leading zero fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 07 -" + nl) = invalid)
    check("a four-digit number fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 1234 -" + nl) = invalid)
    check("a sign fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on -5 -" + nl) = invalid)
    check("an extra field fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 7 - x" + nl) = invalid)
    check("a blank line fails", ViewerChoicesDecode("choices 1" + nl + nl + "starter:a on 7 -" + nl) = invalid)
    check("the old three-field line fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 7" + nl) = invalid)
    check("an unknown consent word fails", ViewerChoicesDecode("choices 1" + nl + "starter:a on 7 yes" + nl) = invalid)
    check("a confirmation on a hidden channel fails", ViewerChoicesDecode("choices 1" + nl + "starter:a userHidden - optIn" + nl) = invalid)
    rows = "choices 1" + nl
    for index = 1 to 101
        rows = rows + "a" + index.toStr() + " on - -" + nl
    end for
    check("more than 100 stored lines fail", ViewerChoicesDecode(rows) = invalid)
    check("text past the cap fails", ViewerChoicesDecode("choices 1" + nl + String(4100, "a")) = invalid)
    check("not text fails", ViewerChoicesDecode(invalid) = invalid)

    ' ---- Store ----
    section = fakeSection()
    check("the key needs canonical IDs", ViewerChoicesKey("x", user()) = invalid and ViewerChoicesKey(server(), invalid) = invalid)
    check("the key is per account", ViewerChoicesKey(server(), user()) = "choices." + server() + "." + user())
    check("nothing stored reads as no choices", ViewerChoicesRead(section, server(), user()).count() = 0)
    check("a write is kept", ViewerChoicesWrite(section, server(), user(), sample(), invalid))
    check("and reads back", ViewerChoicesRead(section, server(), user()).count() = 3)
    check("another user has none", ViewerChoicesRead(section, server(), "99999999222222223333333344444444").count() = 0)
    section.values[ViewerChoicesKey(server(), user())] = "garbage"
    check("unreadable text reads as no choices", ViewerChoicesRead(section, server(), user()).count() = 0)
    check("a bad list is not written", not ViewerChoicesWrite(section, server(), user(), dupId, invalid))
    check("bad IDs are not written", not ViewerChoicesWrite(section, "x", user(), sample(), invalid))
    ViewerChoicesWrite(section, server(), user(), sample(), invalid)
    check("an empty list removes the value", ViewerChoicesWrite(section, server(), user(), [], invalid) and not section.Exists(ViewerChoicesKey(server(), user())))
    ViewerChoicesWrite(section, server(), user(), sample(), invalid)
    check("forget removes the value", ViewerChoicesForget(section, server(), user()) and not section.Exists(ViewerChoicesKey(server(), user())))
    section.refuseWrite = true
    check("a refused write is false", not ViewerChoicesWrite(section, server(), user(), sample(), invalid))
    section.refuseWrite = false
    section.refuseFlush = true
    check("a refused flush is false", not ViewerChoicesWrite(section, server(), user(), sample(), invalid))
    check("unknown accounts read invalid", ViewerChoicesRead(section, invalid, user()) = invalid)

    ' ---- Lookups ----
    check("the choice for an ID", ViewerChoicesFor(checked, "starter:mystery").state = "userHidden")
    check("no choice for another ID", ViewerChoicesFor(checked, "starter:other") = invalid)
    lineup = { channels: [
        { id: "starter:a", state: "on", numberOverride: 9, chosenByViewer: true },
        { id: "starter:b", state: "on", numberOverride: invalid, chosenByViewer: false },
        { id: "starter:c", state: "userHidden", numberOverride: invalid, chosenByViewer: true },
    ] }
    of = ViewerChoicesOfLineup(lineup)
    check("a lineup's choices are its chosen channels", of.count() = 2 and of[0].id = "starter:a" and of[0].numberOverride = 9 and of[1].state = "userHidden" and of[0].optInConfirmed = false)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
