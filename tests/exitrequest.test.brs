' Headless tests of source/app/ExitRequest.bs: which node events end the channel (main.bs). Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub Main()
    m.total = 0
    m.failed = 0
    check("exit: the exitRequested field set to true ends the channel", ExitRequestIs("exitRequested", true))
    check("exit: false does not", not ExitRequestIs("exitRequested", false))
    check("exit: another field does not", not ExitRequestIs("tuned", true) and not ExitRequestIs("rendered", true) and not ExitRequestIs("signOutRequested", true))
    check("exit: no field name does not", not ExitRequestIs(invalid, true) and not ExitRequestIs("", true))
    check("exit: data that is not a boolean does not", not ExitRequestIs("exitRequested", "true") and not ExitRequestIs("exitRequested", 1) and not ExitRequestIs("exitRequested", invalid))
    check("exit: a field name of another type does not", not ExitRequestIs(7, true))
    check("exit: the field name is exact", not ExitRequestIs("exitrequested", true) and not ExitRequestIs("exitRequested ", true))
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
