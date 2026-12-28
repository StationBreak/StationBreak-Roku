' Headless tests of source/core/ExtrasFilter.bs: the cases of ExtrasFilterTest.kt at Fire v1.0.0, with the same inputs and expected values. Synthetic names and ids.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function eid(n as integer) as string
    return Right(String(32, "0") + StrI(n, 16), 32)
end function

' One item and its episode number; `number` or `season` invalid leaves it out, and a film has neither.
function entry(n as integer, options = {} as object) as object
    made = { id: eid(n), runtimeMs: 1320000#, isEpisode: true, seriesId: eid(1280), name: invalid, season: 1, number: n }
    made.append(options)
    return made
end function

function filtered(entries as object) as object
    items = []
    details = {}
    for each e in entries
        item = { id: e.id, runtimeMs: e.runtimeMs, isEpisode: e.isEpisode, name: e.name, seriesId: invalid }
        if e.isEpisode
            item.seriesId = e.seriesId
            details[e.id] = { season: e.season, episode: e.number }
        end if
        items.push(item)
    end for
    return { snapshot: { items: items, details: details }, count: items.count() }
end function

function keptIds(entries as object) as string
    ids = []
    for each item in ExtrasFiltered(filtered(entries).snapshot).items
        ids.push(item.id)
    end for
    return ids.join(",")
end function

function ids(numbers as object) as string
    out = []
    for each n in numbers
        out.push(eid(n))
    end for
    return out.join(",")
end function

sub main()
    m.total = 0
    m.failed = 0
    names = ["NCOP1", "NCED 2", "Show A NCOP", "Show A (Creditless OP)", "Show A - NC OP2", "nc ed01", "OP1", "ED3", "Opening", "The Ending", "Trailer 1", "Show A Featurette", "Show A - Creditless Ending", "ncop"]
    for each name in names
        check("extra: " + name, keptIds([entry(1, { name: name, runtimeMs: 120000#, number: invalid })]) = "")
    end for
    for each name in ["OP", "ED", "Op Ed", "Show A OP", "Show A ED", "nc op", "nc ed", "Shop", "Opus 1", "Bed2x", "Send3"]
        check("not an extra: " + name, not ExtrasNamed(name))
    end for
    check("OP1 in a title", ExtrasNamed("Show A OP1"))
    check("ED2 in brackets", ExtrasNamed("Show A (ED2)"))
    check("no name matches nothing", keptIds([entry(1, { runtimeMs: 120000# })]) = ids([1]))
    check("a full episode called Opening Night airs", keptIds([entry(1, { name: "Opening Night" })]) = ids([1]))
    check("at ten minutes the name rule applies", keptIds([entry(2, { name: "Opening Night", runtimeMs: 600000# })]) = "")
    check("just over ten minutes it airs", keptIds([entry(3, { name: "Opening Night", runtimeMs: 600001# })]) = ids([3]))
    check("under a minute", keptIds([entry(1, { runtimeMs: 59999# }), entry(2, { runtimeMs: 60000# }), entry(3, { runtimeMs: 0# })]) = ids([2]))
    check("the limits are inclusive", keptIds([entry(1, { runtimeMs: 10800000# }), entry(2, { runtimeMs: 10800001# }), entry(3, { runtimeMs: 16200000#, isEpisode: false }), entry(4, { runtimeMs: 16200001#, isEpisode: false }), entry(5, { runtimeMs: 10800001#, isEpisode: false })]) = ids([1, 3, 5]))
    check("as long, the smaller id is kept", keptIds([entry(1, { number: 1 }), entry(2, { number: 1 }), entry(3, { number: 1, runtimeMs: 180000# })]) = ids([1]))
    check("as long, the smaller id wins whatever the order", keptIds([entry(2, { number: 1 }), entry(1, { number: 1 })]) = ids([1]))
    check("the longer copy is kept", keptIds([entry(1, { number: 7, runtimeMs: 1200000# }), entry(2, { number: 7, runtimeMs: 1500000# })]) = ids([2]))
    check("a copy is only against a survivor", keptIds([entry(1, { number: 1, runtimeMs: 10800001# }), entry(2, { number: 1 })]) = ids([2]))
    check("other seasons and series are not copies", keptIds([entry(1, { number: 1 }), entry(2, { number: 1, season: 2 }), entry(3, { number: 1, seriesId: eid(1281) })]) = ids([1, 2, 3]))
    unnumbered = [entry(1, { number: invalid }), entry(2, { number: invalid }), entry(3, { season: invalid, number: 1 }), entry(4, { season: invalid, number: 1 }), entry(5, { seriesId: invalid, number: 1 }), entry(6, { seriesId: invalid, number: 1 })]
    check("unnumbered episodes are never copies", keptIds(unnumbered) = ids([1, 2, 3, 4, 5, 6]))
    plain = filtered([entry(1)]).snapshot
    plain.marker = 1
    ExtrasFiltered(plain).marker = 2
    check("nothing dropped hands the same snapshot back", plain.marker = 2)
    mixed = filtered([entry(1), entry(2, { runtimeMs: 0# })]).snapshot
    cut = ExtrasFiltered(mixed)
    check("a cut snapshot leaves the input whole", mixed.items.count() = 2 and cut.items.count() = 1)
    check("and carries the other members", cut.details.count() = 2)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
