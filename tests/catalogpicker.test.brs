' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test for the builder's source pickers (issue #67), CatalogPicker.bs. Ported from the reference's CatalogPickerTest.kt, same
' names and data where the port has the call. Test data is synthetic.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub eq(name as string, actual as dynamic, expected as dynamic)
    if actual = invalid or expected = invalid
        ok = actual = invalid and expected = invalid
    else
        ok = FormatJson([actual]) = FormatJson([expected])
    end if
    if not ok
        print "     got: " + FormatJson([actual]) + " expected: " + FormatJson([expected])
    end if
    check(name, ok)
end sub

function hexId(n as integer) as string
    return right(string(32, "0") + n.toStr(), 32)
end function

function film(n as integer, name as string, extra = {} as object) as object
    out = { id: hexId(n), libraryId: hexId(9), kind: "movie", name: name }
    out.append(extra)
    return out
end function

function labelsOf(entries as object) as object
    out = []
    for each entry in entries
        out.push(entry.label)
    end for
    return out
end function

function boxSet(n as integer, name as string) as object
    return { id: hexId(n), name: name }
end function

sub libraryTests()
    server = [{ id: hexId(2), name: "Other Library" }, { id: hexId(1), name: "Test Movies" }]
    eq("libraries use the server's names", labelsOf(CatalogPickerLibraries(server, invalid)), ["Other Library", "Test Movies"])
    chosen = {}
    chosen[hexId(1)] = true
    eq("only the chosen libraries", CatalogPickerLibraries(server, chosen), [{ key: hexId(1), label: "Test Movies" }])
    eq("an unreachable server", CatalogPickerLibraries(invalid, invalid), invalid)
    eq("no libraries", CatalogPickerLibraries([], invalid), [])
end sub

sub listTests()
    empty = TestSnapshotOf([], [], [])
    eq("no collections", CatalogPickerCollections(empty), [])
    eq("no genres", CatalogPickerNames(empty, "genres"), [])
    eq("no tags", CatalogPickerNames(empty, "tags"), [])
    eq("nothing found", CatalogPickerSearch(empty, "anything"), [])

    snapshot = TestSnapshotOf([film(1, "Film 1", { genres: ["Drama"] })], [{ id: hexId(5), genres: ["Comedy"], tags: ["kept"] }], [])
    eq("genres of items and series", labelsOf(CatalogPickerNames(snapshot, "genres")), ["Comedy", "Drama"])
    eq("tags are their own words", CatalogPickerNames(snapshot, "tags"), [{ key: "kept", label: "kept" }])

    snapshot = TestSnapshotOf([film(1, "a", { genres: ["drama", ""] }), film(2, "b", { genres: ["Drama"] }), film(3, "c", { genres: ["Gone"], deletedAtMs: 5# })], [], [])
    eq("one genre per folded name, first spelling; deleted left out", labelsOf(CatalogPickerNames(snapshot, "genres")), ["Drama"])

    snapshot = TestSnapshotOf([], [], [boxSet(1, "beta Set"), boxSet(2, "Alpha Set"), boxSet(3, "Gamma Set")])
    listed = CatalogPickerCollections(snapshot)
    eq("collections by folded name", labelsOf(listed), ["Alpha Set", "beta Set", "Gamma Set"])
    eq("collection key", listed[0].key, hexId(2))
end sub

sub searchTests()
    one = TestSnapshotOf([film(1, "Film One", { productionYear: 1999 })], [], [])
    eq("one letter finds nothing", CatalogPickerSearch(one, "F"), [])
    eq("one letter padded finds nothing", CatalogPickerSearch(one, "  F  "), [])
    eq("too long finds nothing", CatalogPickerSearch(one, string(65, "x")), [])
    eq("trimmed, capitals aside", labelsOf(CatalogPickerSearch(one, "  fi ")), ["Film One"])
    hit = CatalogPickerSearch(one, "Film")[0]
    eq("a film is a pick", hit.kind, "pick")
    eq("with its year", hit.year, 1999)

    mixed = TestSnapshotOf([film(1, "beta Film"), film(2, "Alpha Film"), film(3, "Gamma Film"), film(4, "Lost Film", { deletedAtMs: 1# }), film(5, "Film episode", { kind: "episode", seriesId: hexId(6) })], [{ id: hexId(6), name: "Film Show" }], [])
    eq("shows and films by folded name", labelsOf(CatalogPickerSearch(mixed, "Film")), ["Alpha Film", "beta Film", "Film Show", "Gamma Film"])
    eq("a show's kind", CatalogPickerSearch(mixed, "show")[0].kind, "show")

    many = []
    for i = 10 to 49
        many.push(film(i, "Title " + i.toStr()))
    end for
    found = CatalogPickerSearch(TestSnapshotOf(many, [], []), "title")
    eq("thirty at most", found.count(), 30)
    eq("the first by name", found[0].label, "Title 10")
end sub

sub labelTests()
    snapshot = TestSnapshotOf([film(1, "Film One", { studios: ["STUDIO A"] }), film(2, "Film Two", { studios: ["Studio A", "Studio B"] })], [{ id: hexId(5), name: "Show One" }], [boxSet(3, "Box Set 1")])
    labels = CatalogPickerLabels(snapshot, [{ id: hexId(7), name: "Test Movies" }])
    eq("library label", labels["library|" + hexId(7)], "Test Movies")
    eq("collection label", labels["collection|" + hexId(3)], "Box Set 1")
    eq("show label", labels["show|" + hexId(5)], "Show One")
    eq("film label", labels["pick|" + hexId(1)], "Film One")
    eq("an unknown film has none", labels.lookup("pick|" + hexId(8)), invalid)
    eq("no server, no library labels", CatalogPickerLabels(snapshot, invalid).lookup("library|" + hexId(7)), invalid)

    shown = CatalogPickerStudios(snapshot, ["studio a", "studio b", "studio unknown"])
    eq("studio a", shown["studio a"], "STUDIO A")
    eq("studio b", shown["studio b"], "Studio B")
    eq("an unknown studio as stored", shown["studio unknown"], "studio unknown")
    padded = TestSnapshotOf([film(1, "Film One", { studios: [" Studio A" + Chr(9)] })], [], [])
    eq("a spelling is cleaned", CatalogPickerStudios(padded, ["studio a"])["studio a"], "Studio A")
end sub

sub main()
    m.total = 0
    m.failed = 0
    libraryTests()
    listTests()
    searchTests()
    labelTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
