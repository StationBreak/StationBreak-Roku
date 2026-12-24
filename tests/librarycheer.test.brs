' The library pick's cheer, run: onCheerDone and drawStan cut from the compiled LibraryPickerScene (the scene cannot run headlessly as a whole).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub render()
    drawStan()
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.stan = { cue: "", visible: true }
    m.cheer = { control: "" }
    m.pk = { phase: LibraryPickerPhaseChoosing() }
    startCheer({ route: "listed" })
    check("the first pick starts the two seconds and cheers", m.cheer.control = "start" and m.stan.cue = "librariesIn")
    startCheer({ route: LibraryPickerRouteLoading() })
    check("still asking the server, no cheer yet", m.cheer.control = "stop" and not m.cheering and m.stan.cue <> "librariesIn")
    m.stan.visible = false
    startCheer({ route: "listed" })
    check("with no Stan (the Libraries screen), no cheer", m.cheer.control = "stop" and not m.cheering)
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
