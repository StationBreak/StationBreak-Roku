' Headless tests of source/core/CurationSelection.bs: the cases of SelectionTest.kt. Synthetic ids and names only; the builders
' are curation.helpers.brs. The reference's random libraries are replaced by ones from a small generator of this file.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function shows(lib as object, genre as string, count = 6 as integer, episodes = 3 as integer) as object
    out = []
    for i = 1 to count
        out.push(addShow(lib, episodes, { genres: [genre] }))
    end for
    return out
end function

function setOf(ids as object) as object
    out = {}
    for each id in ids
        out[id] = true
    end for
    return out
end function

function onIs(picked as object, wanted as object) as boolean
    ' The IDs in order: channel number order.
    return FormatJson(picked.on) = FormatJson(wanted)
end function

function reasonOf(picked as object, id as string) as string
    for each entry in picked.shelf
        if entry.id = id
            return entry.reason
        end if
    end for
    return ""
end function

function series(ids as object) as object
    out = []
    for each id in ids
        out.push(src("series", id))
    end for
    return out
end function

' A scripted homing: `statsFor(call, id)` gives a channel's stats by the number of the homing call.
function scripted(statsFor as function) as object
    return { calls: [], statsFor: statsFor, homes: scriptedHomes }
end function

function scriptedHomes(ids as object) as object
    homes = { homeOf: {}, stats: {}, candidates: {} }
    statsFor = m.statsFor
    for each id in ids
        homes.stats[id] = statsFor(m.calls.count(), id)
        homes.candidates[id] = 6
    end for
    m.calls.push(ids)
    return homes
end function

function stats(titles as integer, hours as double, qualifies = true as boolean, anchors = 0 as integer) as object
    return { titles: titles, totalMs: hours * hourMs(), cappedMs: hours * hourMs(), anchors: anchors, qualifies: qualifies }
end function

function bare(id as string, number as integer) as object
    return { id: id, number: number }
end function

function bFails(call as integer, id as string) as object
    hours# = 200
    if id = "a"
        hours# = 100
    else if id = "b"
        hours# = 99
    else
        hours# = 98
    end if
    return stats(6, hours#, not (call = 1 and id = "b"))
end function

function bFailsEven(call as integer, id as string) as object
    return stats(6, 20#, not (call = 1 and id = "b"))
end function

function liftedPin(call as integer, id as string) as object
    hours# = 30
    if id = "a"
        hours# = 70
    else if id = "b"
        hours# = 60
    else if id = "c"
        hours# = 50
    else if call >= 2
        hours# = 65
    end if
    return stats(6, hours#, not (call = 1 and id = "a"))
end function

' The best channel always fails the re-homing over the chosen set, so one is dropped every round, for ever.
function alwaysFails(call as integer, id as string) as object
    return stats(6, 50# - val(mid(id, 4), 10), call mod 2 = 0)
end function

sub scriptedTests()
    snap = TestSnapshotOf([], [], [])
    abc = [bare("a", 100), bare("b", 101), bare("c", 102)]
    script = scripted(bFails)
    picked = CurationSelect(snap, abc, {}, {}, 2, {}, script)
    check("a channel that loses its titles after re-homing is dropped", onIs(picked, ["a", "c"]) and reasonOf(picked, "b") = "tooThin")
    script = scripted(bFailsEven)
    CurationSelect(snap, [abc[2], abc[1], abc[0]], {}, {}, 2, {}, script)
    seen = []
    for each ids in script.calls
        seen.push(FormatJson(ids))
    end for
    check("each round re-homes over all but the dropped", seen.count() = 3 and seen[0] = FormatJson(setOf(["a", "b", "c"])) and seen[1] = FormatJson(setOf(["a", "b"])) and seen[2] = FormatJson(setOf(["a", "c"])))
    script = scripted(bFailsEven)
    picked = CurationSelect(snap, abc, { b: true }, {}, 1, {}, script)
    check("a pinned channel is never dropped", onIs(picked, ["a", "b"]) and script.calls.count() = 2 and reasonOf(picked, "c") = "belowCap")
    script = scripted(liftedPin)
    picked = CurationSelect(snap, [abc[0], abc[1], abc[2], bare("p", 103)], { p: true }, {}, 2, {}, script)
    check("a pin lifted into the top takes the next free channel's place", onIs(picked, ["b", "p"]) and reasonOf(picked, "a") = "tooThin" and reasonOf(picked, "c") = "belowCap" and script.calls.count() = 4)
    eight = []
    for i = 0 to 7
        eight.push(bare("ch-" + StrI(i).trim(), 100 + i))
    end for
    script = scripted(alwaysFails)
    picked = CurationSelect(snap, eight, {}, {}, 1, {}, script)
    check("it stops after six rounds", script.calls.count() = 12 and onIs(picked, ["ch-5"]))
end sub

' Five channels in genres of their own that fill, the earlier the stronger: 10, 9, 8, 7 and 6 titles.
function ranked(lib as object, extra as object) as object
    specs = []
    for i = 0 to 4
        specs.push({ id: "c" + StrI(i).trim(), number: 100 + i, genre: "G" + StrI(i).trim(), titles: 10 - i })
    end for
    specs.append(extra)
    pools = []
    for each spec in specs
        pools.push(shows(lib, spec.genre, spec.titles))
    end for
    snap = snapshotOf(lib)
    channels = []
    for i = 0 to specs.count() - 1
        channels.push(channel(snap, specs[i].id, specs[i].number, [specs[i].genre], itemsOf(lib, pools[i])))
    end for
    return [snap, channels]
end function

sub pinTests()
    made = ranked(library(), [])
    snap = made[0]
    c = made[1]
    picked = CurationSelect(snap, c, { c1: true }, {}, 3)
    check("a pinned channel inside the top uses a place", onIs(picked, ["c0", "c1", "c2"]) and picked.shelf.count() = 2)
    picked = CurationSelect(snap, c, { c4: true }, {}, 3)
    check("a pinned channel outside the top costs no place", onIs(picked, ["c0", "c1", "c2", "c4"]) and reasonOf(picked, "c3") = "belowCap")

    made = ranked(library(), [{ id: "thin", number: 110, genre: "Thin", titles: 2 }])
    picked = CurationSelect(made[0], made[1], { thin: true }, {}, 3)
    check("a pinned channel that does not qualify costs no place", onIs(picked, ["c0", "c1", "c2", "thin"]))

    made = ranked(library(), [{ id: "opt", number: 110, genre: "Opt", titles: 20 }])
    picked = CurationSelect(made[0], made[1], { opt: true }, { opt: true }, 3)
    check("a pinned opt-in channel is never ranked", onIs(picked, ["c0", "c1", "c2", "opt"]))
    unranked = CurationSelect(made[0], made[1], { opt: true }, {}, 3, { opt: true })
    check("unranked gives the selection of a pinned opt-in channel", FormatJson(unranked) = FormatJson(picked))
    taking = CurationSelect(made[0], made[1], { opt: true }, {}, 3)
    check("a ranked pin in the top takes a place", onIs(taking, ["c0", "c1", "opt"]))

    lib = library()
    drama = shows(lib, "Drama")
    snap = snapshotOf(lib)
    plain = channel(snap, "plain", 120, ["Drama"], itemsOf(lib, drama))
    holder = channel(snap, "holder", 115, ["Drama"], itemsOf(lib, drama), { anchors: series(drama) })
    picked = CurationSelect(snap, [plain, holder], { holder: true }, { holder: true }, 3)
    check("a pinned opt-in channel takes part in the homing", onIs(picked, ["holder"]) and reasonOf(picked, "plain") = "tooThin")
    unpinned = CurationSelect(snap, [plain, holder], {}, { holder: true }, 5)
    check("an unpinned opt-in channel takes no titles", onIs(unpinned, ["plain"]) and reasonOf(unpinned, "holder") = "optIn")
end sub

sub libraryTests()
    check("score: hours, anchors and titles", CurationChannelScore(stats(7, 12#, true, 2), CurationDefaults()) = 1200# + 1500# * 2 + 100# * 7)
    check("score: each capped", CurationChannelScore(stats(99, 500#, true, 9), CurationDefaults()) = 8000# + 6000# + 3000#)

    lib = library()
    comedy = shows(lib, "Comedy", 10)
    drama = shows(lib, "Drama")
    snap = snapshotOf(lib)
    broad = channel(snap, "broad", 100, ["Comedy"], itemsOf(lib, comedy))
    narrow = channel(snap, "narrow", 200, ["Drama"], itemsOf(lib, drama), { anchors: series([drama[0], drama[1], drama[2], drama[3]]) })
    picked = CurationSelect(snap, [broad, narrow], {}, {}, 1)
    check("a narrow anchored channel beats a broad one", onIs(picked, ["narrow"]) and reasonOf(picked, "broad") = "belowCap")

    lib = library()
    pools = []
    for i = 0 to 49
        pools.push(shows(lib, "G" + StrI(i).trim()))
    end for
    snap = snapshotOf(lib)
    channels = []
    wanted = []
    for i = 0 to 49
        channels.unshift(channel(snap, "ch-" + StrI(i).trim(), 100 + i, ["G" + StrI(i).trim()], itemsOf(lib, pools[i])))
        if i < 48
            wanted.push("ch-" + StrI(i).trim())
        end if
    end for
    picked = CurationSelect(snap, channels, {}, {}, 48)
    check("the top forty-eight go by number on ties", onIs(picked, wanted) and picked.shelf.count() = 2 and reasonOf(picked, "ch-48") = "belowCap" and reasonOf(picked, "ch-49") = "belowCap")

    lib = library()
    genres = ["Drama", "Comedy", "Mystery", "Western", "Horror", "Documentary", "Music", "Crime"]
    pools = []
    for each genre in genres
        pools.push(shows(lib, genre, 7))
    end for
    snap = snapshotOf(lib)
    channels = []
    for i = 0 to 7
        channels.push(channel(snap, "g-" + StrI(i).trim(), 100 + i, [genres[i]], itemsOf(lib, pools[i])))
    end for
    picked = CurationSelect(snap, channels, {}, {}, 48)
    check("a library with only genres fills the lineup", picked.on.count() = 8 and picked.shelf.count() = 0)

    lib = library()
    films = []
    for i = 1 to 4
        films.push(addFilm(lib, { genres: ["Western"] }))
    end for
    snap = snapshotOf(lib)
    niche = channel(snap, "niche", 200, ["Western"], itemsOf(lib, films), { niche: true })
    plain = channel(snap, "plain", 201, ["Western"], itemsOf(lib, films))
    check("a niche lane of four films is chosen", onIs(CurationSelect(snap, [niche], {}, {}, 5), ["niche"]))
    picked = CurationSelect(snap, [plain], {}, {}, 5)
    check("a standard one is too thin", picked.on.count() = 0 and reasonOf(picked, "plain") = "tooThin")

    lib = library()
    drama = shows(lib, "Drama")
    comedy = shows(lib, "Comedy")
    mystery = shows(lib, "Mystery", 2)
    horror = shows(lib, "Horror")
    snap = snapshotOf(lib)
    good = channel(snap, "good", 100, ["Drama"], itemsOf(lib, drama))
    over = channel(snap, "over", 101, ["Comedy"], itemsOf(lib, comedy))
    thin = channel(snap, "thin", 102, ["Mystery"], itemsOf(lib, mystery))
    none = channel(snap, "none", 103, ["Western"], [])
    opt = channel(snap, "opt", 104, ["Horror"], itemsOf(lib, horror))
    picked = CurationSelect(snap, [opt, none, thin, over, good], {}, { opt: true }, 1)
    check("shelf reasons", onIs(picked, ["good"]) and reasonOf(picked, "over") = "belowCap" and reasonOf(picked, "thin") = "tooThin" and reasonOf(picked, "none") = "empty" and reasonOf(picked, "opt") = "optIn")
    order = []
    for each entry in picked.shelf
        order.push(entry.id)
    end for
    check("the shelf is in number order", FormatJson(order) = FormatJson(["over", "thin", "none", "opt"]))
    picked = CurationSelect(snap, [over, good], {}, { gone: true, also: true }, 1)
    check("an opt-in starter that is no candidate is still shelved", picked.shelf.count() = 3 and picked.shelf[1].id = "also" and picked.shelf[2].id = "gone")

    lib = library()
    drama = shows(lib, "Drama")
    snap = snapshotOf(lib)
    decade = channel(snap, "decade", 300, [], itemsOf(lib, drama), { guestOnly: true })
    check("a guest-only channel can be selected", onIs(CurationSelect(snap, [decade], {}, {}, 5), ["decade"]))
    regular = channel(snap, "regular", 100, ["Drama"], itemsOf(lib, drama))
    check("and still qualifies when a regular one takes every home", onIs(CurationSelect(snap, [decade, regular], {}, {}, 5), ["regular", "decade"]))

    lib = library()
    tiny = []
    for i = 1 to 8
        tiny.push(addShow(lib, 2, { genres: ["Drama"], ms: 30000# }))
    end for
    anime = shows(lib, "Anime", 8)
    snap = snapshotOf(lib)
    c = channel(snap, "tiny", 100, ["Drama"], itemsOf(lib, tiny))
    check("nothing airable shelves as empty", reasonOf(CurationSelect(snap, [c], {}, {}, 5), "tiny") = "empty")
    c = channel(snap, "plain", 100, ["Anime"], itemsOf(lib, anime))
    check("all anime turned away shelves as empty", reasonOf(CurationSelect(snap, [c], {}, {}, 5), "plain") = "empty")

    lib = library()
    pool = []
    for i = 1 to 5
        pool.push(addShow(lib, 3, { genres: ["Family"], rating: "G" }))
    end for
    snap = snapshotOf(lib)
    kids = []
    for i = 0 to 2
        kids.push(channel(snap, "kid-" + StrI(i).trim(), 10 + i, ["Family"], itemsOf(lib, pool), { kid: true }))
    end for
    check("kid channels share the pool and each qualifies", onIs(CurationSelect(snap, kids, {}, {}, 5), ["kid-0", "kid-1", "kid-2"]))
end sub

sub orderTests()
    lib = library()
    pools = []
    for i = 0 to 4
        count = 6
        if i = 4
            count = 2
        end if
        pools.push(shows(lib, "G" + StrI(i).trim(), count))
    end for
    snap = snapshotOf(lib)
    channels = []
    for i = 0 to 4
        channels.unshift(channel(snap, "ch-" + StrI(i).trim(), 100 + i, ["G" + StrI(i).trim()], itemsOf(lib, pools[i])))
    end for
    picked = CurationSelect(snap, channels, {}, { "ch-0": true }, 2)
    order = []
    for each entry in picked.shelf
        order.push(entry.id)
    end for
    check("the results are in channel number order", onIs(picked, ["ch-1", "ch-2"]) and FormatJson(order) = FormatJson(["ch-0", "ch-3", "ch-4"]))
    picked = CurationSelect(snap, channels, { "zz": true, "aa": true, "ch-1": true }, {}, 1)
    check("a pinned ID that is no candidate comes last, in ID order", onIs(picked, ["ch-0", "ch-1", "aa", "zz"]) or onIs(picked, ["ch-1", "aa", "zz"]))

    ' An added (unranked) channel takes no place, strong or weak.
    for each added in [{ id: "strong", number: 110, genre: "Strong", titles: 20 }, { id: "weak", number: 111, genre: "Weak", titles: 7 }]
        made = ranked(library(), [added])
        pin = {}
        pin[added.id] = true
        picked = CurationSelect(made[0], made[1], pin, {}, 3, pin)
        check("an unranked pin takes no place: " + added.id, onIs(picked, ["c0", "c1", "c2", added.id]))
    end for

    lib = library()
    pools = []
    for i = 0 to 11
        pools.push(shows(lib, "G" + StrI(i mod 3).trim(), 6 + i mod 2))
    end for
    snap = snapshotOf(lib)
    channels = []
    backwards = []
    for i = 0 to 11
        c = channel(snap, "ch-" + StrI(i).trim(), 100 + i, ["G" + StrI(i mod 3).trim()], itemsOf(lib, pools[i]))
        channels.push(c)
        backwards.unshift(c)
    end for
    want = CurationSelect(snap, channels, { "ch-5": true }, { "ch-2": true }, 4)
    check("the selection is deterministic", FormatJson(CurationSelect(snap, backwards, { "ch-5": true }, { "ch-2": true }, 4)) = FormatJson(want))

    upper = CurationIdMap()
    upper["A"] = true
    upper["a"] = true
    check("channel IDs keep their case", upper.count() = 2)
end sub

' A homing that counts how often it is asked, to see how many rounds a selection took.
function counted(inner as object) as object
    return { calls: [], inner: inner, homes: countedHomes }
end function

function countedHomes(ids as object) as object
    m.calls.push(ids.count())
    inner = m.inner
    return inner.homes(ids)
end function

' Over any subset the reused lanes equal a fresh run, a channel's titles and capped time never fall, and what select chooses
' still qualifies over the chosen set.
sub subsetTests()
    genres = ["Drama", "Comedy", "Mystery", "Crime"]
    smaller = 0
    for seed = 1 to 4
        state = { seed: seed * 977 }
        lib = library()
        own = []
        all = []
        for i = 1 to 24
            first = roll(state, 4)
            picked = [genres[first]]
            if roll(state, 2) = 0
                picked.push(genres[(first + 1) mod 4])
            end if
            all.push(addShow(lib, 1 + roll(state, 4), { genres: picked, ms: hourMs() / (1 + roll(state, 2)) }))
            own.push(picked)
        end for
        kidShows = []
        for i = 1 to 8
            kidShows.push(addShow(lib, 3, { genres: ["Family"], rating: "G" }))
        end for
        snap = snapshotOf(lib)
        channels = []
        for i = 0 to 6
            genre = genres[i mod 4]
            picked = []
            for k = 0 to all.count() - 1
                if RulesNameIn(genre, own[k]) or roll(state, 3) = 0
                    picked.push(all[k])
                end if
            end for
            options = { guestOnly: i = 6 }
            if roll(state, 2) = 0 and picked.count() > 0
                options.anchors = [src("series", picked[0])]
            end if
            wanted = [genre]
            if i = 6
                wanted = []
            end if
            channels.push(channel(snap, "ch-" + StrI(i).trim(), 100 + i, wanted, itemsOf(lib, picked), options))
        end for
        six = [kidShows[0], kidShows[1], kidShows[2], kidShows[3], kidShows[4], kidShows[5]]
        channels.push(channel(snap, "kid-a", 10, ["Family"], itemsOf(lib, kidShows), { kid: true }))
        channels.push(channel(snap, "kid-b", 11, ["Family"], itemsOf(lib, six), { kid: true }))
        whole = CurationHomes(snap, channels)
        homing = CurationHoming(snap, channels)
        at = " for seed " + StrI(seed).trim()
        same = true
        never = true
        for round = 1 to 4
            subset = []
            for each c in channels
                if roll(state, 2) = 0
                    subset.push(c)
                end if
            end for
            over = homing.homes(CurationIdSet(subset))
            fresh = CurationHomes(snap, subset)
            same = same and over.stats.count() = subset.count() and FormatJson(over.homeOf) = FormatJson(fresh.homeOf)
            for each c in subset
                same = same and FormatJson(over.stats[c.id]) = FormatJson(fresh.stats[c.id])
                never = never and over.stats[c.id].titles >= whole.stats[c.id].titles and over.stats[c.id].cappedMs >= whole.stats[c.id].cappedMs
            end for
            if subset.count() < channels.count()
                smaller = smaller + 1
            end if
        end for
        check("reused lanes equal a fresh run over a subset" + at, same)
        check("removing channels never shrinks one" + at, never)
        chosen = CurationSelect(snap, channels, {}, {}, 1 + roll(state, 5))
        on = []
        for each c in channels
            if RulesNameIn(c.id, chosen.on)
                on.push(c)
            end if
        end for
        over = CurationHomes(snap, on)
        stands = true
        for each id in chosen.on
            stands = stands and over.stats[id].qualifies
        end for
        check("a chosen channel still qualifies" + at, stands)
    end for
    check("the subsets were real subsets", smaller > 10)
end sub

function roll(state as object, limit as integer) as integer
    state.seed = (state.seed * 75 + 74) mod 65537
    return state.seed mod limit
end function

' The ranking oracle over generated libraries and pin sets: the result is the pinned channels plus the free ones in the top
' `room` of one order of every qualifying channel, pinned opt-in ones left out, whatever order the input came in.
sub oracleTests()
    genres = ["Drama", "Comedy", "Mystery", "Crime"]
    inTopCases = 0
    outsideCases = 0
    for seed = 1 to 12
        state = { seed: seed * 613 }
        lib = library()
        all = []
        for i = 1 to 40
            all.push(addShow(lib, 2 + roll(state, 3), { genres: [genres[roll(state, 4)]] }))
        end for
        snap = snapshotOf(lib)
        channels = []
        backwards = []
        pinned = {}
        optIn = {}
        for i = 0 to 8
            picked = []
            take = 2 + roll(state, 30)
            for each title in all
                if roll(state, 3) <> 0 and picked.count() < take
                    picked.push(title)
                end if
            end for
            id = "ch-" + StrI(i).trim()
            c = channel(snap, id, 100 + i, [genres[i mod 4]], itemsOf(lib, picked))
            channels.push(c)
            backwards.unshift(c)
            if roll(state, 2) = 0
                pinned[id] = true
                if roll(state, 2) = 0
                    optIn[id] = true
                end if
            end if
        end for
        room = 1 + roll(state, 2)
        counting = counted(CurationHoming(snap, channels))
        got = CurationSelect(snap, channels, pinned, optIn, room, {}, counting)
        check("one round" + " for seed " + StrI(seed).trim(), counting.calls.count() <= 2)
        homes = CurationHomes(snap, channels)
        order = []
        for each c in channels
            if not optIn.doesExist(c.id)
                if homes.stats[c.id].qualifies
                    order.push({ score: CurationChannelScore(homes.stats[c.id], CurationDefaults()), channel: c })
                end if
            end if
        end for
        order = SchedSort(order, CurationRankOrder)
        wanted = {}
        wanted.append(pinned)
        for i = 0 to order.count() - 1
            if i < room
                wanted[order[i].channel.id] = true
            end if
        end for
        inTopPins = 0
        outside = false
        for i = 0 to order.count() - 1
            if pinned.doesExist(order[i].channel.id)
                if i < room
                    inTopPins = inTopPins + 1
                else
                    outside = true
                end if
            end if
        end for
        if inTopPins > 0
            inTopCases = inTopCases + 1
        end if
        if outside
            outsideCases = outsideCases + 1
        end if
        free = 0
        for each id in got.on
            if not pinned.doesExist(id)
                free = free + 1
            end if
        end for
        at = " for seed " + StrI(seed).trim()
        check("free picks and in-top pins fit the room" + at, free + inTopPins <= room)
        check("the result is the pins and the top of one order" + at, FormatJson(setOf(got.on)) = FormatJson(wanted))
        check("and does not depend on input order" + at, FormatJson(CurationSelect(snap, backwards, pinned, optIn, room)) = FormatJson(got))
    end for
    check("the seeds put pins both inside and outside the top", inTopCases > 1 and outsideCases > 0)
end sub

sub main()
    m.total = 0
    m.failed = 0
    scriptedTests()
    pinTests()
    libraryTests()
    orderTests()
    subsetTests()
    oracleTests()
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
