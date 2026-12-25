' The library pick's row (LibraryRow.bs), run with stand-in nodes: where the name and the line under it go.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub draw(description as string, height = 104 as integer)
    m.name = {}
    m.kind = {}
    m.content = { title: "Synthetic", description: description }
    m.top = { height: height }
    drawText()
end sub

sub main()
    m.total = 0
    m.failed = 0

    '' Two lines did not fit 64 on a stick, so the sentence has 80.
    draw(LibraryPickerCollectionsBody(), 128)
    check("the collections sentence has room inside its row", m.kind.height = 80 and m.kind.translation[1] + m.kind.height <= 128 and m.name.translation[1] + m.name.height <= m.kind.translation[1])
    draw("Movies")
    check("a kind word keeps its one line", m.kind.translation[1] = 46 and m.kind.height = 52 and m.kind.visible)
    draw("")
    check("no line: the name takes the row", m.name.height = 104 and not m.kind.visible)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
