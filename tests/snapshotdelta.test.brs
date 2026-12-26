' Headless tests of source/app/SnapshotDelta.bs: the id listings and changed pages applied to the kept raw lists. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function hid(n as integer) as string
    return Right("0000000000000000000000000000000" + n.toStr(), 32)
end function

function itemOf(n as integer, name as string, seriesId = invalid as dynamic) as object
    return { id: hid(n), name: name, libraryId: hid(900), seriesId: seriesId }
end function

function boxOf(n as integer, name as string, movies as object, series as object) as object
    return { id: hid(n), name: name, movies: movies, episodes: [], series: series, seasons: [hid(77)] }
end function

function keptLists() as object
    return {
        items: [itemOf(1, "a"), itemOf(2, "b"), itemOf(3, "c", hid(500))],
        series: [{ id: hid(500), name: "s" }, { id: hid(501), name: "t" }],
        collections: [boxOf(700, "box", [hid(1), hid(2), hid(40)], [hid(501)]), boxOf(701, "other", [hid(3)], [])]
    }
end function

function same() as object
    return { itemIds: { "00000000000000000000000000000900": [hid(1), hid(2), hid(3)] }, seriesIds: [hid(500), hid(501)], collectionIds: [hid(700), hid(701)], items: [], series: [], collections: [] }
end function

function idsOf(records as object) as string
    out = ""
    for each record in records
        out = out + Right(record.id, 3) + " "
    end for
    return out
end function

sub main()
    m.total = 0
    m.failed = 0

    r = SnapshotDeltaApply(keptLists(), same())
    check("nothing changed: the lists are as they were", r.ok and r.missing.items.count() + r.missing.series.count() + r.missing.collections.count() = 0 and FormatJson(r.raw) = FormatJson(keptLists()))

    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(3), hid(4)]
    d.items = [itemOf(1, "renamed"), itemOf(4, "new"), itemOf(5, "listed nowhere")]
    r = SnapshotDeltaApply(keptLists(), d)
    check("an item is replaced in place, a new one added, a gone one and an unlisted one left out", r.ok and idsOf(r.raw.items) = "001 003 004 " and r.raw.items[0].name = "renamed")
    check("a gone item leaves every box set that held it; a member the library never held stays", FormatJson(r.raw.collections[0].movies) = FormatJson([hid(1), hid(40)]) and r.raw.collections[0].seasons.count() = 1 and r.raw.collections[1].movies.count() = 1)

    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(2), hid(3), hid(4)]
    d.collectionIds = [hid(700), hid(701), hid(702)]
    r = SnapshotDeltaApply(keptLists(), d)
    check("listed but never read is reported, not invented", r.ok and FormatJson(r.missing.items) = FormatJson([hid(4)]) and FormatJson(r.missing.collections) = FormatJson([hid(702)]) and r.raw.items.count() = 3 and r.raw.collections.count() = 2)

    d = same()
    d.seriesIds = [hid(502)]
    r = SnapshotDeltaApply(keptLists(), d)
    check("an unlisted series stays while an episode names it, and goes otherwise, with its membership", r.ok and idsOf(r.raw.series) = "500 " and r.raw.collections[0].series.count() = 0 and r.missing.series.count() = 2)

    d = same()
    d.collectionIds = [hid(700)]
    d.collections = [boxOf(700, "box2", [hid(3)], [])]
    d.series = [{ id: hid(500), name: "s2" }]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a changed box set replaces its members, a deleted one goes, a changed series is taken", r.ok and r.raw.collections.count() = 1 and r.raw.collections[0].name = "box2" and r.raw.collections[0].movies.count() = 1 and r.raw.series[0].name = "s2")

    d = same()
    d.items = [itemOf(1, "a")]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a record the server saved again, unchanged, is no change", r.ok and FormatJson(r.raw) = FormatJson(keptLists()))

    d = same()
    d.itemIds["00000000000000000000000000000900"] = []
    r = SnapshotDeltaApply(keptLists(), d)
    check("an empty listing for a library that had items is not believed", not r.ok and r.reason = "emptyList")

    d = same()
    d.itemIds = {}
    r = SnapshotDeltaApply(keptLists(), d)
    check("a library with kept items and no listing is not emptied", not r.ok and r.reason = "noListing")

    d = same()
    d.seriesIds = []
    d.collectionIds = []
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(3)]
    r = SnapshotDeltaApply(keptLists(), d)
    check("an empty series or box set listing removes none of them, and the items still go", r.ok and r.raw.series.count() = 2 and r.raw.collections.count() = 2 and r.raw.items.count() = 2)

    kept = keptLists()
    kept.collections[0].episodes = [hid(3)]
    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(2)]
    r = SnapshotDeltaApply(kept, d)
    check("a gone episode leaves a box set", r.ok and r.raw.collections[0].episodes.count() = 0)

    d = same()
    d.collections = [boxOf(701, "renamed", [hid(3)], [])]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a changed box set alone is a change", r.ok and r.raw.collections[1].name = "renamed")

    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(2), hid(3), hid(4)]
    d.items = [itemOf(4, "episode of an unread series", hid(600))]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a series an episode names with no record is asked for", r.ok and FormatJson(r.missing.series) = FormatJson([hid(600)]))

    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(3)]
    d.itemIds["00000000000000000000000000000901"] = [hid(2)]
    r = SnapshotDeltaApply(keptLists(), d)
    check("an item now listed only under another library is read again, and keeps its memberships", r.ok and FormatJson(r.missing.items) = FormatJson([hid(2)]) and r.raw.collections[0].movies.count() = 3)

    ' #405: what only a changed page brings.
    d = same()
    d.seriesIds = [hid(500), hid(501), hid(502)]
    d.series = [{ id: hid(502), name: "new show" }]
    d.collectionIds = [hid(700), hid(701), hid(702)]
    d.collections = [boxOf(702, "new box", [hid(1)], [hid(502)])]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a new series and box set from a changed page are added at the end", r.ok and idsOf(r.raw.series) = "500 501 502 " and idsOf(r.raw.collections) = "700 701 702 " and r.missing.series.count() + r.missing.collections.count() = 0)

    d = same()
    d.itemIds["00000000000000000000000000000900"] = [hid(1), hid(2), hid(3), hid(4)]
    d.items = [itemOf(4, "episode of a new series", hid(600))]
    d.series = [{ id: hid(600), name: "hidden show" }]
    r = SnapshotDeltaApply(keptLists(), d)
    check("a series an episode names, in no listing but in the changed pages, is taken and not asked for", r.ok and idsOf(r.raw.series) = "500 501 600 " and r.missing.series.count() = 0)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
