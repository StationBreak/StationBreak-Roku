' Headless tests of source/ui/QuickConnectCopy.bs: the Quick Connect screen's words, Fire's own (quick_connect_*).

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
    check("headline is Fire's", QuickConnectHeadline() = "Sign in with Quick Connect")
    check("instructions are Fire's", QuickConnectInstructions() = "On another device signed in to this server, open Quick Connect in its settings and enter this code.")
    check("getting a code ends in an ellipsis", QuickConnectGettingCode() = "Getting a code" + chr(8230))
    check("waiting ends in an ellipsis", QuickConnectWaiting() = "Waiting for approval" + chr(8230))
    check("cancel is Fire's word", QuickConnectCancel() = "Cancel")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
