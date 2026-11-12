' Headless test for the play orders of the scheduler (issue #6, part 1): the golden vectors key-order.json, key-order-v2.json and
' key-order-v3.json (generated into out/ by scripts/gen-vectors.js as KeyOrderV1/V2/V3, read from the reference checkout at test
' time), then hand-written cases for "Verify your client" item 17 (rotation, inOrder, the capped shuffle) and item 22 (the curated
' worked example, up to the walk). scripts/test-runner.js runs this with the compiled core files and the generated data.
' Prints one FAIL line per failed check, a GENERATED line (how many checks the vectors made) and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' A check the vectors make: also counted, so the test can say every one the generator promised ran.
sub vcheck(name as string, ok as boolean)
    m.generated = m.generated + 1
    check(name, ok)
end sub

function idsOf(items as object) as object
    ids = []
    for each item in items
        ids.push(item.id)
    end for
    return ids
end function

function listsEqual(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if a[i] <> b[i]
            return false
        end if
    end for
    return true
end function

function listsOfListsEqual(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if not listsEqual(a[i], b[i])
            return false
        end if
    end for
    return true
end function

' The item IDs of each turn (an array of items), as an array of arrays.
function turnIds(turns as object) as object
    result = []
    for each turn in turns
        result.push(idsOf(turn))
    end for
    return result
end function

' The item IDs of each run ({ items, runtimeMs }).
function runIds(runs as object) as object
    result = []
    for each r in runs
        result.push(idsOf(r.items))
    end for
    return result
end function

' A flat [key, value, key, value, ...] list as an associative array (the IDs are lower-case, so safe as keys).
function mapOfFlat(flat as object) as object
    result = {}
    for i = 0 to flat.count() - 2 step 2
        result[flat[i]] = flat[i + 1]
    end for
    return result
end function

function sameOrBothMissing(a as dynamic, b as dynamic) as boolean
    if type(a) = "Invalid"
        return type(b) = "Invalid"
    end if
    if type(b) = "Invalid"
        return false
    end if
    return a = b
end function

' ---- the vectors ----

sub runShuffleV1(c as object, label as string)
    seedN = U64FromHex(c.seedNHex)
    if type(c.seedHex) <> "Invalid"
        derived = EpochSeed(U64FromHex(c.seedHex), c.n)
        ok = false
        if type(derived) <> "Invalid"
            ok = U64ToHex(derived) = c.seedNHex
        end if
        vcheck(label + ": seed_n from seed and n", ok)
    end if
    for each k in c.keys
        vcheck(label + ": key of " + k.id, U64ToHex(SchedShuffleKey(seedN, k.id)) = k.hex)
    end for
    order = SchedShuffle(c.items, seedN)
    vcheck(label + ": order", listsEqual(idsOf(order), c.order))
    vcheck(label + ": runs", listsOfListsEqual(runIds(SchedForm(order, c.blockLength)), c.runs))
end sub

sub runChronological(c as object, label as string)
    byId = {}
    for each item in c.items
        byId[item.id] = item
    end for
    for each k in c.keys
        ok = false
        if byId.doesExist(k.id)
            item = byId[k.id]
            undated = 0
            if type(item.dateText) = "Invalid"
                undated = 1
            end if
            ok = undated = k.undated and sameOrBothMissing(item.dateText, k.date)
        end if
        vcheck(label + ": undated flag and date of " + k.id, ok)
    end for
    order = SchedChronological(c.items)
    vcheck(label + ": order", listsEqual(idsOf(order), c.order))
    vcheck(label + ": runs", listsOfListsEqual(runIds(SchedForm(order, c.blockLength)), c.runs))
end sub

sub runRandomInOrder(c as object, label as string)
    seed = U64FromHex(c.seedHex)
    groups = SchedOrderingGroups(c.items, seed, SchedNoGroupRules())
    wantIds = []
    gotIds = []
    for each want in c.groups
        wantIds.push(want.groupId)
    end for
    for each got in groups
        gotIds.push(got.groupId)
    end for
    vcheck(label + ": groups in key order", listsEqual(gotIds, wantIds))
    for i = 0 to c.groups.count() - 1
        want = c.groups[i]
        keyOk = false
        itemsOk = false
        if i < groups.count()
            keyOk = groups[i].keyHex = want.hex
            itemsOk = listsEqual(idsOf(groups[i].items), want.itemIds)
        end if
        vcheck(label + ": key of " + want.groupId, keyOk)
        vcheck(label + ": items of " + want.groupId, itemsOk)
    end for
    turns = SchedRandomInOrderTurns(c.items, seed, c.blockLength)
    vcheck(label + ": order", listsEqual(idsOf(SchedFlatten(turns)), c.order))
    vcheck(label + ": turns", listsOfListsEqual(turnIds(turns), c.runs))
end sub

sub runRotation(c as object, label as string)
    seed = U64FromHex(c.seedHex)
    rules = SchedGroupRules(mapOfFlat(c.films), {})
    caps = c.caps
    groups = SchedOrderingGroups(c.items, seed, rules)
    wantIds = []
    gotIds = []
    for each want in c.groups
        wantIds.push(want.groupId)
    end for
    for each got in groups
        gotIds.push(got.groupId)
    end for
    vcheck(label + ": groups in key order", listsEqual(gotIds, wantIds))
    for i = 0 to c.groups.count() - 1
        want = c.groups[i]
        keyOk = false
        itemsOk = false
        capOk = false
        if i < groups.count()
            keyOk = groups[i].keyHex = want.hex
            itemsOk = listsEqual(idsOf(groups[i].items), want.itemIds)
            capOk = SchedGroupCap(rules, groups[i].items[0], caps) = want.cap
        end if
        vcheck(label + ": key of " + want.groupId, keyOk)
        vcheck(label + ": items of " + want.groupId, itemsOk)
        vcheck(label + ": cap of " + want.groupId, capOk)
    end for
    epochMs = 0# + c.epochHours * 3600000
    turns = SchedRotationTurns(c.items, seed, caps, rules, epochMs)
    vcheck(label + ": order", listsEqual(idsOf(SchedFlatten(turns)), c.order))
    vcheck(label + ": turns", listsOfListsEqual(turnIds(turns), c.runs))
end sub

sub runCappedShuffle(c as object, label as string)
    seedN = U64FromHex(c.seedNHex)
    derived = EpochSeed(U64FromHex(c.seedHex), c.n)
    seedOk = false
    if type(derived) <> "Invalid"
        seedOk = U64ToHex(derived) = c.seedNHex
    end if
    vcheck(label + ": seed_n from seed and n", seedOk)
    rules = SchedGroupRules(mapOfFlat(c.films), {})
    caps = c.caps
    for each k in c.keys
        vcheck(label + ": key of " + k.id, U64ToHex(SchedShuffleKey(seedN, k.id)) = k.hex)
    end for
    shuffled = SchedShuffle(c.items, seedN)
    vcheck(label + ": the version 1 shuffle order", listsEqual(idsOf(shuffled), c.shuffleOrder))
    for each want in c.groups
        members = []
        for each item in shuffled
            if SchedGroupId(rules, item) = want.groupId
                members.push(item)
            end if
        end for
        capOk = false
        if members.count() > 0
            capOk = SchedGroupCap(rules, members[0], caps) = want.cap
        end if
        vcheck(label + ": items of " + want.groupId + " in shuffle order", listsEqual(idsOf(members), want.itemIds))
        vcheck(label + ": cap of " + want.groupId, capOk)
    end for
    trace = []
    order = SchedCappedShuffle(c.items, seedN, caps, rules, trace)
    vcheck(label + ": the walk has one step per item", trace.count() = c.walk.count())
    for i = 0 to c.walk.count() - 1
        want = c.walk[i]
        ok = false
        if i < trace.count()
            got = trace[i]
            ok = got.n = want.n and sameOrBothMissing(got.tight, want.tight) and got.pick = want.pick and got.itemId = want.itemId
        end if
        vcheck(label + ": walk step " + i.toStr(), ok)
    end for
    vcheck(label + ": order", listsEqual(idsOf(order), c.order))
    vcheck(label + ": runs", listsOfListsEqual(runIds(SchedForm(order, c.blockLength)), c.runs))
end sub

sub runInOrder(c as object, label as string)
    groups = SchedInOrderGroups(c.items)
    flat = []
    for i = 0 to c.groups.count() - 1
        want = c.groups[i]
        ok = false
        if i < groups.count()
            got = groups[i]
            undated = 0
            if type(got.firstDate) = "Invalid"
                undated = 1
            end if
            ok = got.groupId = want.groupId and undated = want.undated and sameOrBothMissing(got.firstDate, want.date) and listsEqual(idsOf(got.items), want.itemIds)
        end if
        vcheck(label + ": group " + want.groupId + " (position, undated flag, date, items)", ok)
        for each id in want.itemIds
            flat.push(id)
        end for
    end for
    order = SchedInOrder(c.items)
    vcheck(label + ": order", listsEqual(idsOf(order), c.order))
    vcheck(label + ": groups, one after another", listsEqual(idsOf(order), flat))
    vcheck(label + ": runs", listsOfListsEqual(runIds(SchedForm(order, c.blockLength)), c.runs))
end sub

sub runCurated(c as object, label as string)
    seedN = U64FromHex(c.seedNHex)
    derived = EpochSeed(U64FromHex(c.seedHex), c.n)
    seedOk = false
    if type(derived) <> "Invalid"
        seedOk = U64ToHex(derived) = c.seedNHex
    end if
    vcheck(label + ": seed_n from seed and n", seedOk)
    rules = SchedGroupRules(mapOfFlat(c.films), mapOfFlat(c.weights))
    built = SchedCuratedGroups(c.items, seedN, rules)
    byId = {}
    builtIds = []
    for each g in built
        byId[g.id] = g
        builtIds.push(g.id)
    end for
    wantIds = []
    for each want in c.groups
        wantIds.push(want.groupId)
    end for
    vcheck(label + ": group IDs", listsEqual(SchedSort(builtIds, SchedCompareIds), wantIds))
    for each want in c.groups
        id = want.groupId
        keyOk = false
        sizeOk = false
        startOk = false
        weightOk = false
        kindOk = false
        passOk = false
        queueOk = false
        if byId.doesExist(id)
            g = byId[id]
            keyOk = g.keyHex = want.hex
            sizeOk = g.queue.count() = want.size
            startOk = g.startIndex = want.startIndex
            weightOk = g.weight = want.weight
            ' The vectors call a collection group of the curated walk a franchise.
            kindText = g.kind
            if kindText = SchedKindCollection()
                kindText = "franchise"
            end if
            kindOk = kindText = want.kind
            passOk = SchedStartPass(g) = want.startPass
            queueOk = listsEqual(idsOf(g.queue), want.queue)
        end if
        vcheck(label + ": key of " + id, keyOk)
        vcheck(label + ": size of " + id, sizeOk)
        vcheck(label + ": startIndex of " + id, startOk)
        vcheck(label + ": weight of " + id, weightOk)
        vcheck(label + ": kind of " + id, kindOk)
        vcheck(label + ": startPass of " + id, passOk)
        vcheck(label + ": queue of " + id, queueOk)
    end for
    tuning = { repeatGapMs: c.repeatGapMs, pairUpToMs: c.pairUpToMs, alignToGrid: c.alignToGrid, gridMs: 0# + c.gridMinutes * 60000 }
    trace = []
    runs = SchedCuratedRuns(c.items, seedN, rules, tuning, trace)
    vcheck(label + ": runs", listsOfListsEqual(runIds(runs), c.runs))
    flat = []
    for each r in runIds(runs)
        for each id in r
            flat.push(id)
        end for
    end for
    vcheck(label + ": order", listsEqual(flat, c.order))
    vcheck(label + ": walk length", trace.count() = c.walk.count())
    for i = 0 to c.walk.count() - 1
        want = c.walk[i]
        stepText = "walk step " + i.toStr()
        clockOk = false
        readyOk = false
        relaxedOk = false
        chosenOk = false
        runOk = false
        slotOk = false
        beforeOk = false
        afterOk = false
        if i < trace.count()
            got = trace[i]
            clockOk = got.clock = want.clock
            readyOk = listsEqual(SchedSort(got.ready, SchedCompareIds), SchedSort(want.ready, SchedCompareIds))
            relaxedOk = got.relaxed = want.relaxed
            chosenOk = got.chosen = want.chosen
            runOk = listsEqual(got.run, want.run)
            slotOk = got.slotMs = want.slot
            beforeOk = got.passBefore = want.passBefore
            afterOk = got.passAfter = want.passAfter
        end if
        vcheck(label + ": " + stepText + ", clock", clockOk)
        vcheck(label + ": " + stepText + ", ready", readyOk)
        vcheck(label + ": " + stepText + ", relaxed", relaxedOk)
        vcheck(label + ": " + stepText + ", chosen", chosenOk)
        vcheck(label + ": " + stepText + ", run", runOk)
        vcheck(label + ": " + stepText + ", slot", slotOk)
        vcheck(label + ": " + stepText + ", pass before", beforeOk)
        vcheck(label + ": " + stepText + ", pass after", afterOk)
    end for
end sub

sub runFile(fileName as string, cases as object)
    for each c in cases
        label = fileName + ": " + c.name
        mode = c.mode
        if mode = "shuffle"
            if type(c.caps) = "Invalid"
                runShuffleV1(c, label)
            else
                runCappedShuffle(c, label)
            end if
        else if mode = "chronological"
            runChronological(c, label)
        else if mode = "randomInOrder"
            runRandomInOrder(c, label)
        else if mode = "rotation"
            runRotation(c, label)
        else if mode = "inOrder"
            runInOrder(c, label)
        else if mode = "curated"
            runCurated(c, label)
        else
            check(label + ": a mode the test knows", false)
        end if
    end for
end sub

' ---- hand-written: items and helpers ----

' A 32-digit lower-case hex ID ending in the hex digits of n (n at most 65535).
function hexId(n as integer) as string
    digits = "0123456789abcdef"
    tail = ""
    value = n
    for i = 1 to 4
        tail = mid(digits, (value mod 16) + 1, 1) + tail
        value = value \ 16
    end for
    return "0000000000000000000000000000" + tail
end function

function mkEpisode(n as integer, seriesN as integer, premiere as dynamic, season as integer, episodeNo as integer, minutes as integer) as object
    return SchedItemOf(hexId(n), true, hexId(seriesN), premiere, invalid, season, episodeNo, 0# + minutes * 60000)
end function

function mkFilm(n as integer, premiere as dynamic, minutes as integer) as object
    return SchedItemOf(hexId(n), false, invalid, premiere, invalid, invalid, invalid, 0# + minutes * 60000)
end function

function namesOf(ids as object, names as object) as object
    result = []
    for each id in ids
        result.push(names[id])
    end for
    return result
end function

function reversed(items as object) as object
    result = []
    for i = items.count() - 1 to 0 step -1
        result.push(items[i])
    end for
    return result
end function

' ---- hand-written: Verify your client, item 17 ----

' rotation with the default caps (series 3, film 1): a show B of 2 episodes, a show A of 5 and a collection C of 3 films, with
' group keys that put them B, A, C (seed 13 does, for these IDs) gives B1 B2 A1 A2 A3 C1 A4 A5 C2 C3.
sub runItem17Rotation()
    names = {}
    pool = []
    seriesB = 11
    seriesA = 10
    collection = 12
    films = {}
    for k = 1 to 2
        pool.push(mkEpisode(100 + k, seriesB, "2020-01-0" + k.toStr(), 1, k, 30))
        names[hexId(100 + k)] = "B" + k.toStr()
    end for
    for k = 1 to 5
        pool.push(mkEpisode(200 + k, seriesA, "2020-02-0" + k.toStr(), 1, k, 30))
        names[hexId(200 + k)] = "A" + k.toStr()
    end for
    for k = 1 to 3
        pool.push(mkFilm(300 + k, "199" + k.toStr() + "-05-01", 90))
        names[hexId(300 + k)] = "C" + k.toStr()
        films[hexId(300 + k)] = hexId(collection)
    end for
    rules = SchedGroupRules(films, {})
    caps = { series: 3, film: 1 }
    seed = U64FromDecimal("13")
    wanted = ["B1", "B2", "A1", "A2", "A3", "C1", "A4", "A5", "C2", "C3"]
    groups = SchedOrderingGroups(pool, seed, rules)
    check("item 17 rotation: the group keys order B, A, C", groups[0].groupId = hexId(seriesB) and groups[1].groupId = hexId(seriesA) and groups[2].groupId = hexId(collection))
    order = SchedFlatten(SchedRotationTurns(pool, seed, caps, rules, 86400000#))
    check("item 17 rotation: B1 B2 A1 A2 A3 C1 A4 A5 C2 C3", listsEqual(namesOf(idsOf(order), names), wanted))
    check("item 17 rotation: the same whatever order the pool is given in", listsEqual(namesOf(idsOf(SchedFlatten(SchedRotationTurns(reversed(pool), seed, caps, rules, 86400000#))), names), wanted))
    turns = SchedRotationTurns(pool, seed, caps, rules, 86400000#)
    check("item 17 rotation: the turns are [B1 B2] [A1 A2 A3] [C1] [A4 A5] [C2] [C3]", turns.count() = 6 and turns[0].count() = 2 and turns[1].count() = 3 and turns[2].count() = 1 and turns[3].count() = 2 and turns[4].count() = 1 and turns[5].count() = 1)
end sub

' inOrder: a show whose first episode premiered in 2000 and a film premiered later that year, then a show whose first episode
' premiered in 2001, play as the first show start to finish, the film, then the second show.
sub runItem17InOrder()
    names = {}
    pool = []
    pool.push(mkEpisode(401, 21, "2000-03-01", 1, 1, 30))
    names[hexId(401)] = "Y1"
    pool.push(SchedItemOf(hexId(402), true, hexId(21), invalid, invalid, 1, 2, 1800000#))
    names[hexId(402)] = "Y2"
    pool.push(mkFilm(403, "2000-06-01", 90))
    names[hexId(403)] = "F"
    pool.push(mkEpisode(404, 22, "2001-01-01", 1, 1, 30))
    names[hexId(404)] = "X1"
    pool.push(mkEpisode(405, 22, "2001-01-08", 1, 2, 30))
    names[hexId(405)] = "X2"
    wanted = ["Y1", "Y2", "F", "X1", "X2"]
    check("item 17 inOrder: Y1 Y2 F X1 X2", listsEqual(namesOf(idsOf(SchedInOrder(pool)), names), wanted))
    check("item 17 inOrder: the same whatever order the pool is given in", listsEqual(namesOf(idsOf(SchedInOrder(reversed(pool))), names), wanted))
end sub

' The capped shuffle's worked example: show A of 5 (cap 2) and the films f and g as singles; the version 1 shuffle gives
' f A1 g A2 A3 A4 A5, and the capped walk gives A1 f A2 A3 g A4 A5, with the tight steps the spec gives.
sub runItem17CappedShuffle()
    names = {}
    order = []
    f = mkFilm(501, "2001-01-01", 90)
    g = mkFilm(502, "2001-01-02", 90)
    names[f.id] = "f"
    names[g.id] = "g"
    a = []
    for k = 1 to 5
        a.push(mkEpisode(510 + k, 23, "2002-01-0" + k.toStr(), 1, k, 30))
        names[hexId(510 + k)] = "A" + k.toStr()
    end for
    order = [f, a[0], g, a[1], a[2], a[3], a[4]]
    trace = []
    result = SchedPacedWalk(order, { series: 2, film: 1 }, SchedNoGroupRules(), trace)
    check("item 17 capped shuffle: A1 f A2 A3 g A4 A5", listsEqual(namesOf(idsOf(result), names), ["A1", "f", "A2", "A3", "g", "A4", "A5"]))
    tightSeries = []
    for each walkStep in trace
        tightSeries.push(type(walkStep.tight) <> "Invalid")
    end for
    check("item 17 capped shuffle: A is tight at N = 7, 5, 4, 2 and 1 and not at N = 6 and 3", listsEqual(tightSeries, [true, false, true, true, false, true, true]))
    check("item 17 capped shuffle: N counts down from 7", trace[0].n = 7 and trace[6].n = 1)
end sub

' ---- hand-written: Verify your client, item 22 (the curated worked example) ----

' Alignment to a 30-minute grid, both tunables at their defaults, every weight 1. Series A has four 22-minute episodes a1 to a4,
' series B two 45-minute episodes, the franchise C two 100-minute films, D a single 90-minute film. key mod 5400000 is 0, 100,
' 200 and 300 for A, B, C and D, so the starting passes are 0, 600, 1200 and 1800 (the spec writes them in units of 1/6 ms).
sub runItem22Curated()
    a = []
    for k = 1 to 4
        a.push(mkEpisode(600 + k, 31, invalid, 1, k, 22))
    end for
    b = [mkEpisode(611, 32, invalid, 1, 1, 45), mkEpisode(612, 32, invalid, 1, 2, 45)]
    c = [mkFilm(621, invalid, 100), mkFilm(622, invalid, 100)]
    d = [mkFilm(631, invalid, 90)]
    names = {}
    for k = 0 to 3
        names[a[k].id] = "a" + (k + 1).toStr()
    end for
    names[b[0].id] = "b1"
    names[b[1].id] = "b2"
    names[c[0].id] = "c1"
    names[c[1].id] = "c2"
    names[d[0].id] = "d"
    groups = [
        { id: hexId(31), key: U64FromDecimal("0"), keyHex: "", queue: a, weight: 1, pairs: true },
        { id: hexId(32), key: U64FromDecimal("100"), keyHex: "", queue: b, weight: 1, pairs: true },
        { id: hexId(33), key: U64FromDecimal("200"), keyHex: "", queue: c, weight: 1, pairs: false },
        { id: hexId(34), key: U64FromDecimal("300"), keyHex: "", queue: d, weight: 1, pairs: false }
    ]
    for each g in groups
        g.keyHex = U64ToHex(g.key)
    end for
    check("item 22: the starting passes are 0, 600, 1200 and 1800 (in units of 1/6 ms: 0, 3600, 7200 and 10800)", SchedStartPass(groups[0]) = 0# and SchedStartPass(groups[1]) = 600# and SchedStartPass(groups[2]) = 1200# and SchedStartPass(groups[3]) = 1800#)
    tuning = { repeatGapMs: 10800000#, pairUpToMs: 2100000#, alignToGrid: true, gridMs: 1800000# }
    trace = []
    runs = SchedWalkGroups(groups, tuning, trace)
    flat = []
    for each r in runs
        parts = []
        for each item in r.items
            parts.push(names[item.id])
        end for
        flat.push(parts)
    end for
    check("item 22: the cycle is [a1 a2] [b1] [c1] [d] [a3 a4] [b2] [c2]", listsOfListsEqual(flat, [["a1", "a2"], ["b1"], ["c1"], ["d"], ["a3", "a4"], ["b2"], ["c2"]]))
    clocks = []
    for each walkStep in trace
        clocks.push(walkStep.clock)
    end for
    check("item 22: the clocks of the trace are 0, 3600000, 7200000, 14400000, 19800000, 23400000 and 27000000", clocks.count() = 7 and clocks[0] = 0# and clocks[1] = 3600000# and clocks[2] = 7200000# and clocks[3] = 14400000# and clocks[4] = 19800000# and clocks[5] = 23400000# and clocks[6] = 27000000#)
    check("item 22: the slots are 60, 60, 120, 90 (rounded up to 90), 60, 60, 120 minutes", trace[0].slotMs = 3600000# and trace[1].slotMs = 3600000# and trace[2].slotMs = 7200000# and trace[3].slotMs = 5400000# and trace[4].slotMs = 3600000# and trace[5].slotMs = 3600000# and trace[6].slotMs = 7200000#)
    check("item 22: A pass after step 1 is 0 + 2640000*6 = 15840000; B after step 2 is 600 + 2700000*6 = 16200600", trace[0].passAfter = 15840000# and trace[1].passAfter = 16200600#)
    check("item 22: C after step 3 is 1200 + 6000000*6 = 36001200; D after step 4 is 1800 + 5400000*6 = 32401800; A after step 5 is 31680000", trace[2].passAfter = 36001200# and trace[3].passAfter = 32401800# and trace[4].passAfter = 31680000#)
    check("item 22: at step 2 A is not ready; at step 4 B is ready at exactly 10800000, A is ready and D (never aired, pass 1800) goes first", trace[1].ready.count() = 3 and trace[3].ready.count() = 3 and trace[3].chosen = hexId(34))
    check("item 22: no step is relaxed", not trace[0].relaxed and not trace[6].relaxed)
end sub

' ---- hand-written: the building blocks ----

sub runBlocks()
    ' A year with no premiere date is the date YYYY-01-01 with the year zero-padded to four digits.
    check("a production year of 99 is 0099-01-01", SchedItemOf(hexId(1), false, invalid, invalid, 99, invalid, invalid, 0#).dateText = "0099-01-01")
    check("a premiere date wins over the production year", SchedItemOf(hexId(1), false, invalid, "2001-02-03", 1999, invalid, invalid, 0#).dateText = "2001-02-03")
    check("no premiere and no year is undated", type(SchedItemOf(hexId(1), false, invalid, invalid, invalid, invalid, invalid, 0#).dateText) = "Invalid")

    ' The merge sort is stable and sorts ascending.
    pairs = [{ k: 2, tag: "a" }, { k: 1, tag: "b" }, { k: 2, tag: "c" }, { k: 1, tag: "d" }, { k: 0, tag: "e" }, { k: 2, tag: "f" }, { k: 1, tag: "g" }]
    sorted = SchedSort(pairs, compareByK)
    tags = ""
    for each p in sorted
        tags = tags + p.tag
    end for
    check("the merge sort is stable", tags = "ebdgacf")
    check("the merge sort leaves its input alone", pairs[0].tag = "a" and pairs.count() = 7)
    check("the merge sort of nothing is nothing", SchedSort([], compareByK).count() = 0)

    ' The unsigned remainder of a 64-bit key, with the high bit set.
    check("0xffffffffffffffff mod 5400000 is 3351615", SchedU64Mod(U64FromHex("ffffffffffffffff"), 5400000) = 3351615)

    ' The slot of a run rounds up to the grid; a run on a grid mark stays; unaligned it is the runtime.
    check("slot: 1 ms on a 30-minute grid is 30 minutes", SchedSlotMs(true, 1800000#, 1#) = 1800000#)
    check("slot: exactly 30 minutes stays 30 minutes", SchedSlotMs(true, 1800000#, 1800000#) = 1800000#)
    check("slot: 30 minutes and 1 ms is 60 minutes", SchedSlotMs(true, 1800000#, 1800001#) = 3600000#)
    check("slot: not aligned is the runtime", SchedSlotMs(false, 1800000#, 1800001#) = 1800001#)

    ' A rotation turn stops before the item that would make it longer than the epoch, and always holds one item
    ' (the spec's long-turn example is in key-order-v2.json; this is the one-item floor).
    films = {}
    pool = []
    for k = 1 to 2
        pool.push(mkFilm(700 + k, "200" + k.toStr() + "-01-01", 60 * 25))
        films[hexId(700 + k)] = hexId(70)
    end for
    turns = SchedRotationTurns(pool, U64FromDecimal("5"), { series: 3, film: 3 }, SchedGroupRules(films, {}), 86400000#)
    check("a rotation turn of two 25-hour films holds one film each (an over-long item still plays alone)", turns.count() = 2 and turns[0].count() = 1 and turns[1].count() = 1)
    check("a block length below 1 gives no turns and no runs", SchedRandomInOrderTurns(pool, U64FromDecimal("5"), 0).count() = 0 and SchedForm(pool, 0).count() = 0)
end sub

function compareByK(a as object, b as object) as integer
    if a.k < b.k
        return -1
    end if
    if a.k > b.k
        return 1
    end if
    return 0
end function

sub main()
    m.total = 0
    m.failed = 0
    m.generated = 0
    runFile("key-order.json", KeyOrderV1())
    runFile("key-order-v2.json", KeyOrderV2())
    runFile("key-order-v3.json", KeyOrderV3())
    print "GENERATED " + m.generated.toStr()
    check("every check the generator promised ran (" + m.generated.toStr() + " of " + KeyOrderCheckCount().toStr() + ")", m.generated = KeyOrderCheckCount())
    runItem17Rotation()
    runItem17InOrder()
    runItem17CappedShuffle()
    runItem22Curated()
    runBlocks()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
