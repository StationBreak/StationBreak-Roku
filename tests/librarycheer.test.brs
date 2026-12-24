' The library pick's cheer, run: onCheerDone and drawStan cut from the compiled LibraryPickerScene (the scene cannot run headlessly as a whole).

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
    m.stan = { cue: "" }
    m.pk = { phase: LibraryPickerPhaseChoosing() }
    m.cheering = true
    drawStan()
    check("he cheers as the pick arrives", m.stan.cue = "librariesIn")
    onCheerDone()
    check("then asks what to show", not m.cheering and m.stan.cue = "librariesChoosing")
    m.pk = invalid
    m.stan.cue = "kept"
    drawStan()
    check("a hidden picker draws nothing", m.stan.cue = "kept")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
