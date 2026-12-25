' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test for a channel draft to rules and back (issue #67), DraftRules.bs. Ported from the reference's DraftRulesTest.kt, same
' names and same data. Rules are read from rules-file text and compared as RulesWrite writes them. Test data is synthetic.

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

function textOf(rules as dynamic) as string
    if rules = invalid
        return "invalid"
    end if
    written = RulesWrite(rules)
    if not written.ok
        return "unwritable: " + written.reason
    end if
    return written.value
end function

sub sameRules(name as string, actual as dynamic, expected as dynamic)
    a = textOf(actual)
    b = textOf(expected)
    if a <> b
        print "     got: " + a + " expected: " + b
    end if
    check(name, a = b)
end sub

function timingText(extra as string) as string
    return "{" + extra + q("broadcastDay") + ":{" + q("utcOffsetMinutes") + ":60," + q("start") + ":" + q("06:00") + "}}"
end function

function q(text as string) as string
    return Chr(34) + text + Chr(34)
end function

' Rules from a file text written with ' for ", or a failed check.
function read(text as string) as object
    read = RulesReadText(text.replace("'", Chr(34)))
    if read.rules = invalid
        print "     unreadable: " + text
        check("test rules read", false)
    end if
    return read.rules
end function

' A rules file of version `version`: `body` adds its own fields after the name and seed.
function file(version as integer, body as string) as object
    return read("{'formatVersion':" + version.toStr() + ",'name':'Western','seed':'42'," + body + "}")
end function

function day() as string
    return "'broadcastDay':{'utcOffsetMinutes':60,'start':'06:00'}"
end function

function keptRules() as object
    return file(1, "'sources':[{'type':'genre','name':'Western'},{'type':'yearRange','from':1960,'to':1969}],'maxRating':'PG','ordering':{'mode':'randomInOrder'},'timing':{'blockLength':3," + day() + "},'filler':{'mode':'padToGrid','source':{'type':'tag','name':'filler'}},'note':'x'")
end function

function plainShuffle() as object
    return file(1, "'sources':[{'type':'genre','name':'Western'},{'type':'yearRange','from':1960,'to':1969}],'maxRating':'PG','timing':{'blockLength':3," + day() + "}")
end function

function bareShuffle(epoch as string) as object
    return file(1, "'sources':[{'type':'genre','name':'Western'}],'maxRating':'PG','timing':{'alignToGrid':false," + epoch + day() + "}")
end function

function chronologicalRules(extra as string) as object
    return file(1, "'sources':[{'type':'genre','name':'Western'},{'type':'yearRange','from':1960,'to':1969}],'maxRating':'PG','ordering':{'mode':'chronological'},'timing':{'blockLength':3," + day() + "}" + extra)
end function

function seed42() as object
    return ParseSeed("42")
end function

function draft(changes as object) as object
    base = ChannelDraftNew(seed42())
    base.name = "Funny Films"
    base.sources = [{ kind: "genre", key: "Comedy", label: "Comedy" }]
    return ChannelDraftWith(base, changes)
end function

function filters(changes as object) as object
    return ChannelDraftWith(ChannelDraftNoFilters(), changes)
end function

function newRules(d as object) as dynamic
    return DraftRulesFor(d, 60, { edit: false, previous: invalid, adult: false }, false)
end function

function editRules(d as object, previous as object) as dynamic
    return DraftRulesFor(d, 60, { edit: true, previous: previous, adult: false }, false)
end function

function fromRules(rules as object) as object
    return ChannelDraftFromRules(rules, invalid, invalid)
end function

function keptKinds(items as object) as object
    out = []
    for each item in items
        out.push(item.kind)
    end for
    return out
end function

function has(items as object, kind as string) as boolean
    for each item in items
        if item.kind = kind
            return true
        end if
    end for
    return false
end function

sub newChannelTests()
    rules = newRules(draft({}))
    eq("default draft needs version 2", RulesRequiredVersion(rules), 2)
    eq("a new channel is written at the floor", rules.formatVersion, SpreadDayEndFormatVersion())
    eq("default draft shuffles", RulesOrderingMode(rules), "shuffle")
    eq("series cap 3", rules.ordering.caps.series, 3)
    eq("film cap 1", rules.ordering.caps.film, 1)
    check("the rules hold", RulesCheckChannelRules(rules) = "")

    rules = newRules(draft({ order: "inOrder" }))
    eq("in order", RulesOrderingMode(rules), "inOrder")
    eq("in order writes no caps", rules.ordering.caps, invalid)
    eq("in order needs version 2", RulesRequiredVersion(rules), 2)
    eq("in order version", rules.formatVersion, SpreadDayEndFormatVersion())

    timing = newRules(draft({})).timing
    eq("back to back", timing.alignToGrid, false)
    eq("24 hour epoch", timing.epochHours, 24)
    eq("day offset", timing.broadcastDay.utcOffsetMinutes, 60)
    eq("day start", timing.broadcastDay.start, "06:00")
    for each field in ["blockLength", "graceHours", "gridMinutes", "minRuntimeSeconds"]
        eq("no " + field, timing[field], invalid)
    end for

    eq("empty filters are left out", newRules(draft({})).filters, invalid)
    eq("genre filter", newRules(draft({ filters: filters({ genres: ["Drama"], only: "films" }) })).filters.genres, ["Drama"])
    eq("films filter", newRules(draft({ filters: filters({ only: "films" }) })).filters.kind, "movie")
    eq("shows filter", newRules(draft({ filters: filters({ only: "shows" }) })).filters.kind, "episode")
    eq("name is trimmed", newRules(draft({ name: "  Funny Films " })).name, "Funny Films")
    eq("the draft's seed", textOf(newRules(draft({ seed: ParseSeed("9") }))).instr(q("seed") + ": " + q("9")) >= 0, true)
end sub

sub keptTests()
    chronological = chronologicalRules("")
    rules = editRules(fromRules(chronological), chronological)
    eq("no v2 feature stays version 1", rules.formatVersion, 1)
    sameRules("unchanged chronological", rules, chronological)

    d = fromRules(plainShuffle())
    check("no caps is kept", has(d.kept.items, "noCaps"))
    rules = editRules(d, plainShuffle())
    eq("uncapped copy stays version 1", rules.formatVersion, 1)
    sameRules("uncapped copy unchanged", rules, plainShuffle())

    for each capped in [editRules(ChannelDraftWith(d, { seriesCap: 3, filmCap: 1 }), plainShuffle()), editRules(ChannelDraftWith(d, { kept: invalid }), plainShuffle())]
        eq("caps applied: series", capped.ordering.caps.series, 3)
        eq("caps applied: film", capped.ordering.caps.film, 1)
        eq("caps need version 2", capped.formatVersion, 2)
    end for

    short = bareShuffle("'epochHours':12,")
    d = fromRules(short)
    check("a short epoch is kept", has(d.kept.items, "epochHours"))
    sameRules("short epoch unchanged", editRules(d, short), short)
    eq("caps on widen it", editRules(ChannelDraftWith(d, { seriesCap: 3, filmCap: 1 }), short).timing.epochHours, 24)
    eq("the builder's settings widen it", editRules(ChannelDraftWith(d, { kept: invalid }), short).timing.epochHours, 24)

    yearOnly = file(1, "'sources':[{'type':'yearRange','from':1950,'to':1959}],'timing':{'alignToGrid':false," + day() + "}")
    d = fromRules(yearOnly)
    eq("a year-only copy shows no source", d.sources.count(), 0)
    eq("and can be saved", ChannelDraftProblem(d), invalid)
    sameRules("year-only unchanged", editRules(d, yearOnly), yearOnly)
    eq("without the kept range there is no pool", ChannelDraftProblem(ChannelDraftWith(d, { kept: invalid })), "noSources")

    old = file(1, "'sources':[{'type':'genre','name':'Drama','futureSourceField':true}],'exclusions':[{'type':'tag','name':'Skip','futureExclusionField':'x'}],'timing':{'alignToGrid':false," + day() + "}")
    sameRules("unknown fields on sources survive", editRules(fromRules(old), old), old)

    old = file(1, "'sources':[{'type':'genre','name':'Drama','future':1},{'type':'tag','name':'x'},{'type':'genre','name':'Drama','future':2}],'exclusions':[{'type':'tag','name':'Skip','future':3},{'type':'tag','name':'Skip','future':4}],'timing':{'alignToGrid':false," + day() + "}")
    sameRules("duplicates keep their own fields", editRules(fromRules(old), old), old)

    eq("kept settings need their rules", newRules(fromRules(keptRules())), invalid)

    short = bareShuffle("'epochHours':12,")
    d = fromRules(short)
    eq("kept in force", keptKinds(ChannelDraftKeptInForce(d)), ["noCaps", "epochHours"])
    check("no caps shown", d.seriesCap = invalid and d.filmCap = invalid)
    capped = ChannelDraftWith(d, { seriesCap: 2, filmCap: 2 })
    eq("caps take their place", keptKinds(ChannelDraftKeptInForce(capped)), [])
    eq("chosen cap written", editRules(capped, short).ordering.caps.series, 2)

    stored = chronologicalRules("")
    d = fromRules(stored)
    eq("a kept order is none of the builder's", d.order, invalid)
    check("kept order in force", has(ChannelDraftKeptInForce(d), "order"))
    for each order in ["shuffle", "rotation", "inOrder"]
        eq("a chosen order is saved: " + order, RulesOrderingMode(editRules(ChannelDraftWith(d, { order: order }), stored)), order)
    end for
    eq("left alone it stays", RulesOrderingMode(editRules(d, stored)), "chronological")
    eq("renaming keeps it", RulesOrderingMode(editRules(ChannelDraftWith(d, { name: "Other" }), stored)), "chronological")
    eq("and writes no caps", editRules(d, stored).ordering.caps, invalid)
    eq("caps nobody writes are not checked", ChannelDraftProblem(ChannelDraftWith(d, { seriesCap: 11 })), invalid)

    d = fromRules(bareShuffle(""))
    eq("only no caps is kept", keptKinds(d.kept.items), ["noCaps"])
    eq("dropping the last kept item", ChannelDraftKeptInForce(ChannelDraftWith(d, { seriesCap: 3, filmCap: 1 })).count(), 0)
end sub

sub copyTests()
    d = fromRules(keptRules())
    eq("kept from", d.kept.fromName, "Western")
    for each kind in ["order", "blockLength", "yearsSource", "filler", "otherSettings"]
        check("kept " + kind, has(d.kept.items, kind))
    end for
    eq("no order of the builder's", d.order, invalid)
    eq("its source", d.sources, [{ kind: "genre", key: "Western", label: "Western" }])
    sameRules("a copy keeps what it cannot show", editRules(d, keptRules()), keptRules())

    rules = editRules(ChannelDraftWith(d, { kept: invalid }), keptRules())
    eq("the builder's order", RulesOrderingMode(rules), "shuffle")
    eq("the builder's sources", rules.sources.count(), 1)
    eq("no block length", rules.timing.blockLength, invalid)
    eq("back to back", rules.timing.alignToGrid, false)
    eq("no filler", rules.filler, invalid)
    eq("no extras", rules.extras.count(), 0)
    eq("version 2", rules.formatVersion, 2)

    busy = file(1, "'sources':[{'type':'genre','name':'Western'}],'maxRating':'PG','ordering':{'mode':'randomInOrder'},'timing':{'blockLength':3,'graceHours':2,'gridMinutes':15,'epochHours':12," + day() + "}")
    rules = editRules(ChannelDraftWith(fromRules(busy), { kept: invalid }), busy)
    eq("no grace", rules.timing.graceHours, invalid)
    eq("no grid", rules.timing.gridMinutes, invalid)
    eq("a whole day", rules.timing.epochHours, 24)

    stale = file(1, "'sources':[{'type':'genre','name':'Western'}],'timing':{'alignToGrid':false," + day() + "},'filters':{}")
    rules = editRules(ChannelDraftWith(fromRules(stale), { filters: filters({ yearFrom: 1990, yearTo: 1999 }) }), stale)
    eq("real filters: version 2", rules.formatVersion, 2)
    eq("real filters: year", rules.filters.yearFrom, 1990)
    eq("the stale field is gone", rules.extras.count(), 0)

    stale = chronologicalRules(",'filters':{}")
    sameRules("a stale filters field survives a version 1 save", editRules(fromRules(stale), stale), stale)

    studio = file(3, "'sources':[{'type':'genre','name':'Western'},{'type':'studio','name':'Acme'}],'timing':{'alignToGrid':false,'epochHours':24," + day() + "}")
    d = fromRules(studio)
    check("a studio is kept", has(d.kept.items, "studioSource"))
    sameRules("a studio copy unchanged", editRules(d, studio), studio)
    eq("the builder's settings keep the studio", editRules(ChannelDraftWith(d, { kept: invalid }), studio).sources.count(), 1)
end sub

sub adultAndRoundTripTests()
    marked = file(1, "'sources':[{'type':'genre','name':'Western'}],'timing':{'alignToGrid':false," + day() + "},'stationbreakAdult':true")
    d = fromRules(marked)
    check("an adult draft", d.adult)
    check("the mark is not another setting", not has(d.kept.items, "otherSettings"))
    check("an edit stays adult", ChannelIsMarkedAdult(editRules(ChannelDraftWith(d, { kept: invalid, adult: false }), marked)))
    check("a copy stays adult", ChannelIsMarkedAdult(DraftRulesFor(ChannelDraftWith(d, { kept: invalid }), 60, { edit: false, previous: marked, adult: false }, false)))
    check("an adult built-in's copy", ChannelIsMarkedAdult(DraftRulesFor(draft({}), 60, { edit: false, previous: invalid, adult: true }, false)))
    check("a draft cannot mark itself", not ChannelIsMarkedAdult(newRules(draft({ adult: true }))))

    sources = [
        { kind: "library", key: "00000000000000000000000000000001", label: "L" },
        { kind: "collection", key: "00000000000000000000000000000002", label: "C" },
        { kind: "tag", key: "late", label: "late" },
        { kind: "genre", key: "Comedy", label: "Comedy" },
        { kind: "show", key: "00000000000000000000000000000003", label: "S" },
        { kind: "pick", key: "00000000000000000000000000000004", label: "P" }
    ]
    full = draft({ sources: sources, leaveOut: [sources[2]], order: "rotation", seriesCap: 7, filmCap: 9, filters: filters({ genres: ["Drama", "Crime"], yearFrom: 1970, yearTo: 1999, minMinutes: 20, maxMinutes: 90, only: "shows", maxRating: "PG" }) })
    built = newRules(full)
    written = RulesWrite(built)
    again = RulesReadText(written.value)
    eq("every source kind reads back", again.kind, "ok")
    sameRules("rules round trip through a draft", DraftRulesFor(fromRules(again.rules), 60, { edit: false, previous: invalid, adult: false }, false), built)

    many = []
    for i = 0 to 255
        many.push({ kind: "genre", key: "Source " + i.toStr(), label: "x" })
    end for
    eq("a draft at the source limit reads back", RulesReadText(RulesWrite(newRules(draft({ sources: many }))).value).kind, "ok")
end sub

sub main()
    m.total = 0
    m.failed = 0
    newChannelTests()
    keptTests()
    copyTests()
    adultAndRoundTripTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
