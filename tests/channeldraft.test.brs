' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' Headless test for the channel builder's draft (issue #67), ChannelDraft.bs. Ported from the reference's ChannelDraftTest.kt and
' DraftChoicesTest.kt, same names and same data. Test data is synthetic.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Equal values: invalid, text (by code point), numbers, booleans and lists of them.
function same(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid
        return a = invalid and b = invalid
    end if
    return FormatJson([a]) = FormatJson([b])
end function

sub eq(name as string, actual as dynamic, expected as dynamic)
    ok = same(actual, expected)
    if not ok
        print "     got: " + FormatJson([actual]) + " expected: " + FormatJson([expected])
    end if
    check(name, ok)
end sub

function draft(changes as object) as object
    base = ChannelDraftNew(invalid)
    base.name = "Mine"
    base.sources = [{ kind: "genre", key: "Comedy", label: "Comedy" }]
    base.number = 600
    return ChannelDraftWith(base, changes)
end function

function filters(changes as object) as object
    return ChannelDraftWith(ChannelDraftNoFilters(), changes)
end function

function keptOf(items as object) as object
    return { fromName: "Western", items: items }
end function

function problemAt(tier as dynamic, number as integer) as dynamic
    return ChannelDraftProblem(draft({ tier: tier, number: number, numberChosen: true }))
end function

sub draftTests()
    eq("a saveable draft has no problems", ChannelDraftProblems(draft({})), [])
    eq("a saveable draft has no problem", ChannelDraftProblem(draft({})), invalid)

    bad = draft({ name: " ", sources: [], filters: filters({ yearFrom: 1990, minMinutes: 90, maxMinutes: 30 }), seriesCap: 11 })
    eq("problems in step order", ChannelDraftProblems(bad), ["noSources", "yearsIncomplete", "minutesReversed", "capOutOfRange", "nameEmpty"])
    eq("problem is the name first", ChannelDraftProblem(bad), "nameEmpty")

    for each other in [draft({}), draft({ name: "" }), draft({ sources: [] }), draft({ filters: filters({ yearFrom: 2000, yearTo: 1990 }) }), draft({ number: 5, numberChosen: true })]
        check("problems are empty exactly when problem is invalid", (ChannelDraftProblem(other) = invalid) = (ChannelDraftProblems(other).count() = 0))
    end for

    check("shuffle shows caps", ChannelDraftShowsCaps(draft({ order: "shuffle" })))
    check("rotation shows caps", ChannelDraftShowsCaps(draft({ order: "rotation" })))
    check("in order hides caps", not ChannelDraftShowsCaps(draft({ order: "inOrder" })))
    kept = keptOf([{ kind: "order", mode: "chronological" }])
    check("a kept order hides caps", not ChannelDraftShowsCaps(draft({ order: invalid, kept: kept })))
    check("a chosen order shows them again", ChannelDraftShowsCaps(draft({ order: "shuffle", kept: kept })))

    uncapped = draft({ order: invalid, kept: keptOf([{ kind: "noCaps" }]), seriesCap: invalid, filmCap: invalid })
    eq("kept uncapped: no series limit", ChannelDraftShownSeriesCap(uncapped), invalid)
    eq("kept uncapped: no film limit", ChannelDraftShownFilmCap(uncapped), invalid)
    chosen = ChannelDraftWith(uncapped, { seriesCap: 4, filmCap: 2 })
    eq("chosen series cap", ChannelDraftShownSeriesCap(chosen), 4)
    eq("chosen film cap", ChannelDraftShownFilmCap(chosen), 2)
    eq("default series cap", ChannelDraftShownSeriesCap(draft({})), 3)
    eq("default film cap", ChannelDraftShownFilmCap(draft({})), 1)

    check("a shuffle reshuffles", ChannelDraftCanReshuffle(draft({ order: "shuffle" })))
    check("a rotation does not", not ChannelDraftCanReshuffle(draft({ order: "rotation" })))
    check("in order does not", not ChannelDraftCanReshuffle(draft({ order: "inOrder" })))
    check("a kept order does not", not ChannelDraftCanReshuffle(draft({ order: invalid, kept: keptOf([{ kind: "order", mode: "randomInOrder" }]) })))
    check("a kept uncapped shuffle does", ChannelDraftCanReshuffle(draft({ order: invalid, kept: keptOf([{ kind: "noCaps" }]) })))

    check("a source is a pool", ChannelDraftHasPool(draft({})))
    check("nothing is no pool", not ChannelDraftHasPool(draft({ sources: [] })))
    check("a kept year range is a pool", ChannelDraftHasPool(draft({ sources: [], kept: keptOf([{ kind: "yearsSource", from: 1980, to: 1989 }]) })))

    check("nothing kept, nothing replaceable", not ChannelDraftKeepsReplaceable(draft({})))
    check("a kept order is replaceable", ChannelDraftKeepsReplaceable(draft({ order: invalid, kept: keptOf([{ kind: "order", mode: "chronological" }]) })))
    check("kept uncapped is replaceable", ChannelDraftKeepsReplaceable(uncapped))
    check("a short day is replaceable in order", ChannelDraftKeepsReplaceable(draft({ order: "inOrder", kept: keptOf([{ kind: "epochHours", hours: 12 }]) })))
    check("a short day is not when caps are written", not ChannelDraftKeepsReplaceable(draft({ kept: keptOf([{ kind: "epochHours", hours: 12 }]) })))
    fixed = draft({ kept: keptOf([{ kind: "blockLength", n: 4 }, { kind: "backToBackOff" }, { kind: "filler" }, { kind: "otherSettings" }, { kind: "yearsSource", from: 1980, to: 1989 }]) })
    check("settings with no control are not replaceable", not ChannelDraftKeepsReplaceable(fixed))
    eq("they stay in force", ChannelDraftKeptInForce(fixed).count(), 5)
    check("a replaced order is not replaceable", not ChannelDraftKeepsReplaceable(draft({ kept: keptOf([{ kind: "order", mode: "chronological" }]) })))

    eq("cap range first", ChannelDraftCapRange().first, 1)
    eq("cap range last", ChannelDraftCapRange().last, 10)

    kids = ChannelDraftWithTier(draft({ filters: filters({ maxRating: "R" }) }), "tots", 5)
    eq("kids on: tier", kids.tier, "tots")
    eq("kids on: number", kids.number, 5)
    check("kids on: not picked", not kids.numberChosen)
    eq("kids on: ceiling held", kids.filters.maxRating, "PG")
    eq("no ceiling becomes PG", ChannelDraftWithTier(draft({}), "tots", 5).filters.maxRating, "PG")
    for each rating in ["G", "TV-Y7"]
        eq("a kids choice stays " + rating, ChannelDraftWithTier(draft({ filters: filters({ maxRating: rating }) }), "tots", 5).filters.maxRating, rating)
    end for

    off = ChannelDraftWithTier(draft({ tier: "tots", filters: filters({ maxRating: "G" }) }), invalid, 610)
    eq("kids off: tier", off.tier, invalid)
    eq("kids off: number", off.number, 610)
    eq("kids off: ceiling", off.filters.maxRating, "G")

    loose = draft({ filters: filters({ maxRating: "R" }) })
    eq("kids tier holds at PG", ChannelDraftWithTier(loose, "kids", 40).filters.maxRating, "PG")
    eq("teens holds at TV-14", ChannelDraftWithTier(loose, "teens", 70).filters.maxRating, "TV-14")
    eq("teens with no ceiling is TV-14", ChannelDraftWithTier(draft({}), "teens", 70).filters.maxRating, "TV-14")
    eq("teens tier", ChannelDraftWithTier(loose, "teens", 70).tier, "teens")
    eq("the draft given is not changed", loose.filters.maxRating, "R")
    for each rating in ["PG", "TV-PG", "PG-13", "TV-14", "G", "TV-Y7-FV"]
        eq("teens keeps " + rating, ChannelDraftWithTier(draft({ filters: filters({ maxRating: rating }) }), "teens", 70).filters.maxRating, rating)
    end for
    eq("kids keeps G", ChannelDraftWithTier(draft({ filters: filters({ maxRating: "G" }) }), "kids", 40).filters.maxRating, "G")
    eq("kids holds TV-14 at PG", ChannelDraftWithTier(draft({ filters: filters({ maxRating: "TV-14" }) }), "kids", 40).filters.maxRating, "PG")

    for each pair in [["tots", 33], ["kids", 34], ["kids", 66], ["teens", 67], ["teens", 99], [invalid, 100]]
        eq("number in its band " + pair[1].toStr(), problemAt(pair[0], pair[1]), invalid)
    end for
    eq("tots above band", problemAt("tots", 34), "kidsNumberOutsideBand")
    for each pair in [["kids", 33], ["kids", 67], ["teens", 66], ["teens", 100]]
        eq("tier outside band " + pair[1].toStr(), problemAt(pair[0], pair[1]), "tierNumberOutsideBand")
    end for
    for each number in [1, 33]
        eq("grown-up in tots " + number.toStr(), problemAt(invalid, number), "grownUpNumberInKidsBand")
    end for
    for each number in [34, 66, 99]
        eq("grown-up in young " + number.toStr(), problemAt(invalid, number), "grownUpNumberInYoungBand")
    end for
    eq("a found number is never a problem", ChannelDraftProblem(draft({ tier: "teens", number: 5 })), invalid)
end sub

sub choiceTests()
    eq("grown-up ceilings", ChannelRatingCeilings(invalid), ["TV-Y", "TV-Y7", "TV-PG", "PG-13", "TV-14", "R", "TV-MA", "TV-X"])
    eq("tots ceilings", ChannelRatingCeilings("tots"), ["G", "TV-Y7", "PG"])
    eq("kids ceilings", ChannelRatingCeilings("kids"), ["G", "TV-Y7", "PG"])
    eq("teens ceilings", ChannelRatingCeilings("teens"), ["TV-Y", "TV-Y7", "TV-PG", "PG-13", "TV-14"])

    eq("TV-Y7-FV place", ChannelCeilingPlace("TV-Y7-FV", invalid), 1)
    eq("PG place", ChannelCeilingPlace("PG", invalid), 2)
    eq("no ceiling place", ChannelCeilingPlace(invalid, invalid), invalid)
    eq("tots PG place", ChannelCeilingPlace("PG", "tots"), 2)
    eq("tots TV-PG place", ChannelCeilingPlace("TV-PG", "tots"), 2)
    eq("teens PG place", ChannelCeilingPlace("PG", "teens"), 2)
    eq("teens TV-14 place", ChannelCeilingPlace("TV-14", "teens"), 4)
    eq("teens no ceiling place", ChannelCeilingPlace(invalid, "teens"), invalid)

    eq("custom numbers first", LineupCustomNumbers().first, 600)
    eq("custom numbers last", LineupCustomNumbers().last, 899)
    eq("tots numbers last", ChannelTierNumbers("tots").last, 33)

    check("AU-PG is allowed for teens", ChannelCeilingAllowed("AU-PG", "teens"))
    eq("AU-PG choice", ChannelCeilingFor("AU-PG", "teens"), "TV-PG")
    eq("AU-PG place", ChannelCeilingPlace("AU-PG", "teens"), 2)
    eq("R choice", ChannelCeilingFor("R", "teens"), "TV-14")
    eq("Approved choice", ChannelCeilingFor("Approved", "teens"), "TV-14")
    check("AU-MA15+ is not allowed", not ChannelCeilingAllowed("AU-MA15+", "teens"))

    ' The port's own: a name is counted in code points.
    smile = Chr(128512)
    long = ""
    for i = 1 to 100
        long = long + smile
    end for
    eq("100 code points fit", ChannelDraftNameProblem(draft({ name: long })), invalid)
    eq("101 do not", ChannelDraftNameProblem(draft({ name: long + "a" })), "nameTooLong")
end sub

sub main()
    m.total = 0
    m.failed = 0
    draftTests()
    choiceTests()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
