' The library pick's step marker, run: render cut from the compiled LibraryPickerScene, with the rows and Stan stood in for.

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
    for each name in ["list", "button", "panel", "notice", "next", "headline", "subtitle", "stepMarker"]
        m[name] = {}
    end for
    listed = LibraryPickerListed(LibraryPickerNew(), 1, [{ id: "00000000000000000000000000000001", name: "Films", kind: "movies" }], { state: "absent", ids: [] }).state
    draw(LibraryPickerModeFirst(), listed)
    check("the first pick shows its step", m.stepMarker.visible)
    draw(LibraryPickerModeChange(), listed)
    check("the Libraries screen from the guide does not", not m.stepMarker.visible)
    draw(LibraryPickerModeFirst(), LibraryPickerLoading(1))
    check("nor the loading line", not m.stepMarker.visible)
    draw(LibraryPickerModeFirst(), LibraryPickerListed(LibraryPickerNew(), 1, [], { state: "absent", ids: [] }).state)
    check("nor the no-libraries panel", not m.stepMarker.visible)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
