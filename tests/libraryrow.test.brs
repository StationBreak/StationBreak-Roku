' The library pick's row (LibraryRow.bs), run with stand-in nodes: where the name and the line under it go.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub draw(description as string)
    m.name = {}
    m.kind = {}
    m.content = { title: "Synthetic", description: description }
    m.top = { height: 104 }
    drawText()
end sub

sub main()
    m.total = 0
    m.failed = 0

    ' Manrope at 22 takes about 30 a line.
    draw(LibraryPickerCollectionsBody())
    check("the collections sentence has room for two lines inside the row", m.kind.height >= 61 and m.kind.translation[1] + m.kind.height <= 104)
    draw("Movies")
    check("a kind word keeps its one line", m.kind.translation[1] = 46 and m.kind.height = 52 and m.kind.visible)
    draw("")
    check("no line: the name takes the row", m.name.height = 104 and not m.kind.visible)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
