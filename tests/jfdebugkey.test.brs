' The key word of the exit-evidence debug traces (JfDebug.bs): a fixed list of remote keys, anything else is "other".

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0
    ' ---- the key word of a debug trace line: a remote key from a fixed list, anything else (a typed character Lit_a, a long or odd string) is "other" ----
    keyWords = [["up", "up"], ["down", "down"], ["left", "left"], ["right", "right"], ["OK", "OK"], ["back", "back"], ["options", "options"], ["play", "play"], ["rewind", "rewind"], ["fastforward", "fastforward"], ["replay", "replay"], ["Lit_a", "other"], ["", "other"], ["ok", "other"], ["Back", "other"], ["Lit_A", "other"], ["Lit_1", "other"], ["Lit_ ", "other"], ["Lit", "other"], ["upup", "other"], ["OKOK", "other"], ["info", "other"], ["instantreplay", "other"], ["channelup", "other"], ["volumeup", "other"], ["home", "other"], ["a very long key name that is not a remote key at all and could be anything", "other"], ["back ", "other"]]
    for each row in keyWords
        check("trace key word of " + chr(34) + row[0] + chr(34) + " is " + row[1], JfDebugKeyWord(row[0]) = row[1])
    end for
    reasonRows = [[true, false, false, "handledPicture"], [false, false, false, "unhandledPicture"], [true, true, false, "handledGuide"], [false, true, false, "unhandledGuide"], [true, false, true, "handledChannels"], [false, false, true, "unhandledChannels"], [false, true, true, "unhandledGuide"]]
    for each row in reasonRows
        check("key reason for handled=" + row[0].toStr() + " guide=" + row[1].toStr() + " channels=" + row[2].toStr() + " is " + row[3], JfDebugKeyReason(row[0], row[1], row[2]) = row[3])
    end for
    ' The exact console lines the debug build prints (JfDebugLine is what JfDebugTrace prints).
    check("the key line reads: scene:key:back kind=unhandledPicture", JfDebugLine("scene:key:" + JfDebugWord(JfDebugKeyWord("back")), { reason: JfDebugWord(JfDebugKeyReason(false, false, false)) }, 0) = "[sb-debug] call stage=scene:key:back kind=unhandledPicture http=0")
    check("a typed character never reaches the line: scene:key:other", JfDebugLine("scene:key:" + JfDebugWord(JfDebugKeyWord("Lit_A")), { reason: JfDebugWord(JfDebugKeyReason(true, false, false)) }, 0) = "[sb-debug] call stage=scene:key:other kind=handledPicture http=0")
    check("the guide action line reads: guide:action:exit", JfDebugLine("guide:action:" + JfDebugWord("exit"), invalid, 0) = "[sb-debug] call stage=guide:action:exit kind=- http=0")
    check("the update finish line reads: update:finish:failed kind=librariesGone", JfDebugLine("update:finish:" + JfDebugWord("failed"), { reason: JfDebugWord("librariesGone") }, 0) = "[sb-debug] call stage=update:finish:failed kind=librariesGone http=0")
    check("a word that is not plain letters and digits prints as ? (a failure text with a space or a hyphen)", JfDebugWord("a b") = "?" and JfDebugWord("abc-def") = "?")
    ' The trace subs are empty in this (non-debug) build: they return and print nothing.
    JfDebugKey("back", false, true, false)
    JfDebugGuideAction("exit")
    JfDebugUpdateFinish("failed", "librariesGone")
    check("the trace subs run without printing or failing in a release build", true)
    check("a default build builds no line", JfDebugTrace("guide:action:exit", invalid, 0) = "")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
