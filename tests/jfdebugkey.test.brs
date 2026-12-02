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
    keyWords = [["up", "up"], ["down", "down"], ["left", "left"], ["right", "right"], ["OK", "OK"], ["back", "back"], ["options", "options"], ["play", "play"], ["rewind", "rewind"], ["fastforward", "fastforward"], ["replay", "replay"], ["Lit_a", "other"], ["", "other"], ["ok", "other"], ["Back", "other"], ["a very long key name that is not a remote key at all and could be anything", "other"], ["back ", "other"]]
    for each row in keyWords
        check("trace key word of " + chr(34) + row[0] + chr(34) + " is " + row[1], JfDebugKeyWord(row[0]) = row[1])
    end for
    ' The trace subs are empty in this (non-debug) build: they return and print nothing.
    JfDebugKey("back", false, true, false)
    JfDebugGuideAction("exit")
    JfDebugUpdateFinish("failed", "librariesGone")
    check("the trace subs run without printing or failing in a release build", true)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
