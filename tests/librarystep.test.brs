' The library pick's step marker and problem details, run: render cut from the compiled LibraryPickerScene, with the rows and Stan stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub syncRows()
end sub

sub drawStan()
end sub

sub draw(mode as string, state as object)
    m.top.mode = mode
    m.pk = state
    render()
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.top = { mode: "", route: {} }
    for each name in ["list", "button", "panel", "notice", "next", "headline", "subtitle", "stepMarker", "spinner", "tomorrow"]
        m[name] = {}
    end for
    m.panel.width = 1040
    m.householdAtStart = true
    listed = LibraryPickerListed(LibraryPickerNew(), 1, [{ id: "00000000000000000000000000000001", name: "Films", kind: "movies" }], { state: "absent", ids: [] }).state
    draw(LibraryPickerModeFirst(), listed)
    check("the first pick shows its step", m.stepMarker.visible)
    draw(LibraryPickerModeChange(), listed)
    check("the Libraries screen from the guide does not", not m.stepMarker.visible)
    draw(LibraryPickerModeFirst(), LibraryPickerLoading(1))
    check("nor the loading line", not m.stepMarker.visible)
    check("which spins, centred over its words", m.spinner.visible and m.spinner.control = "start" and m.spinner.translation[0] = 594)
    draw(LibraryPickerModeFirst(), LibraryPickerListed(LibraryPickerNew(), 1, [], { state: "absent", ids: [] }).state)
    check("nor the no-libraries panel", not m.stepMarker.visible)
    check("and the spinner stops", not m.spinner.visible and m.spinner.control = "stop")
    check("which has Fire's details line", instr(1, m.panel.text, chr(10) + "No usable libraries") > 0)
    draw(LibraryPickerModeFirst(), LibraryPickerWith(listed, { phase: LibraryPickerPhaseSaveFailed(), word: "failed" }))
    check("a failed save says why under the button", m.next.text = "Settings not saved")
    draw(LibraryPickerModeFirst(), listed)
    check("and the next show says what comes next again", m.next.text = LibraryPickerNextText())
    off = LibraryPickerToggleHousehold(listed).state
    draw(LibraryPickerModeChange(), off)
    check("switching collections on the Libraries screen says it takes effect tomorrow", m.tomorrow.visible)
    draw(LibraryPickerModeChange(), LibraryPickerToggleHousehold(off).state)
    check("and switching back takes the line away", not m.tomorrow.visible)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
