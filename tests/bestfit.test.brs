' Headless test for src/source/core/Breaks.bs, the port of Breaks.kt's bestFit and bestGroupedFit (through the Vega OS
' port breaks.ts and its test bestFit.test.ts, one to one). The fits return positions in the candidate list, so each
' `minutes(fit(...))` of the port's test becomes the positions the fit chose, and a RangeError becomes "the result is
' invalid". A minute, as the fits see it, is 60000 ms.
' Prints one FAIL line per failed check, a TESTS line (the test subs that ran) and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Integer list equality, for the positions and the weight lists.
function sameInts(a as object, b as object) as boolean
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

' `count` copies of `value`, as Kotlin's List(count) { value }.
function copies(count as integer, value as integer) as object
    out = []
    for i = 1 to count
        out.push(value)
    end for
    return out
end function

' The items of `a` followed by the items of `b`.
function joined(a as object, b as object) as object
    out = []
    for each value in a
        out.push(value)
    end for
    for each value in b
        out.push(value)
    end for
    return out
end function

' The first `count` items of `list`, as a list's slice(0, count).
function take(list as object, count as integer) as object
    out = []
    for i = 0 to count - 1
        out.push(list[i])
    end for
    return out
end function

' Kotlin's items(vararg minutes: Int): the weights the fits see, each runtime in milliseconds.
function weightsOfMinutes(minutes as object) as object
    out = []
    for each minute in minutes
        out.push(minute * 60000#)
    end for
    return out
end function

' The positions `first` to `last` inclusive.
function positionsFromTo(first as integer, last as integer) as object
    out = []
    for i = first to last
        out.push(i)
    end for
    return out
end function

' The Kotlin Long.MAX_VALUE, as the number closest to it.
function longMaxValue() as double
    return 9223372036854775807#
end function

' A deterministic draw in `first` to `last` inclusive, from the Park-Miller stream in m.random: deterministic draws, as
' the port's SeededGen draws from its KotlinRandom. BrightScript has neither that class nor closures, so a stream of its
' own stands in: the two randomized cases below check properties that hold for any deterministic stream.
function RandomNext(first as integer, last as integer) as integer
    ' Park-Miller (Lehmer) with Schrage's reduction, so every product stays inside a 32-bit Integer.
    hi = m.random \ 127773
    lo = m.random mod 127773
    state = 16807 * lo - 2836 * hi
    if state < 0
        state = state + 2147483647
    end if
    m.random = state
    return first + (state mod (last - first + 1))
end function

' items(7, 11, 4), 15 minutes: it fills exactly, so minutes(fit(...)) is [11, 4], positions 1 and 2.
sub itFillsExactlyWhenItCan()
    m.tests = m.tests + 1
    check("itFillsExactlyWhenItCan", sameInts(SchedBestFit(weightsOfMinutes([7, 11, 4]), 15# * 60000#), [1, 2]))
end sub

' items(5, 5, 10), 10 minutes: the two 5s win the tie, so the chosen set is the earlier one, candidates.slice(0, 2).
sub tiesGoToTheEarlierSet()
    m.tests = m.tests + 1
    check("tiesGoToTheEarlierSet", sameInts(SchedBestFit(weightsOfMinutes([5, 5, 10]), 10# * 60000#), [0, 1]))
end sub

sub nothingFitsGivesEmpty()
    m.tests = m.tests + 1
    check("nothingFitsGivesEmpty: nothing fits", sameInts(SchedBestFit(weightsOfMinutes([20, 30]), 10# * 60000#), []))
    check("nothingFitsGivesEmpty: no candidates", sameInts(SchedBestFit([], 10# * 60000#), []))
    check("nothingFitsGivesEmpty: a budget under a second counts as zero", sameInts(SchedBestFit([60000#], 999#), []))
end sub

' 64 one-minute items, then a 5-minute one. With 65 minutes the 65th would give 60 + 5, but it is past the cap.
sub onlyTheFirst64CandidatesCount()
    m.tests = m.tests + 1
    check("onlyTheFirst64CandidatesCount: the 65th is past the cap", sameInts(SchedBestFit(weightsOfMinutes(joined(copies(64, 1), [5])), 65# * 60000#), positionsFromTo(0, 63)))
    ' Items over the budget are not in the pool, so they do not use up the cap: 64 ones follow ten 100s.
    mixed = joined(joined(copies(10, 100), copies(64, 1)), [2])
    chosen = SchedBestFit(weightsOfMinutes(mixed), 66# * 60000#)
    check("onlyTheFirst64CandidatesCount: the mixed pool keeps 64", chosen.count() = 64)
    check("onlyTheFirst64CandidatesCount: the mixed pool keeps the 64 ones", sameInts(chosen, positionsFromTo(10, 73)))
end sub

' 1.001 s weighs 2 s; a 1.999 s budget is 1 s.
sub weightsRoundUpAndTheBudgetRoundsDown()
    m.tests = m.tests + 1
    check("weightsRoundUpAndTheBudgetRoundsDown: the weight rounds up", sameInts(SchedBestFit([1001#], 1999#), []))
    check("weightsRoundUpAndTheBudgetRoundsDown: the budget of 2 s takes it", sameInts(SchedBestFit([1001#], 2000#), [0]))
end sub

' A weight under one second: the TypeScript throws a RangeError, here the result is invalid.
sub aWeightUnderOneSecondIsRejected()
    m.tests = m.tests + 1
    check("aWeightUnderOneSecondIsRejected: bestFit", SchedBestFit([999#], 60000#) = invalid)
    check("aWeightUnderOneSecondIsRejected: bestGroupedFit", SchedBestGroupedFit(["a"], [0#], 60000#) = invalid)
end sub

' 1440 minutes is the whole day; with two days of budget only one day counts, so the extra minute is left out.
sub aBudgetOverADayCountsAsADayAndAHugeWeightDoesNotOverflow()
    m.tests = m.tests + 1
    c = weightsOfMinutes([1440, 1])
    check("aBudgetOverADayCountsAsADay: two days of budget count as one", sameInts(SchedBestFit(c, 2# * 1440# * 60000#), [0]))
    check("aBudgetOverADayCountsAsADay: the grouped fit counts them so too", sameInts(SchedBestGroupedFit(["a", "b"], c, 2# * 86400000#), [0]))
    check("aBudgetOverADayCountsAsADay: a huge weight does not overflow", sameInts(SchedBestFit([longMaxValue()], 86400000#), []))
    check("aBudgetOverADayCountsAsADay: a huge weight does not overflow in the grouped fit", sameInts(SchedBestGroupedFit(["a"], [longMaxValue()], 86400000#), []))
end sub

' 300 random pools: the fit sees the real runtime as the weight, so the chosen runtimes add up to no more than the
' budget, the positions ascend, and a second call repeats the first.
sub theRealSumNeverExceedsTheBudget()
    m.tests = m.tests + 1
    m.random = &h5eed
    for sample = 0 to 299
        count = RandomNext(1, 80)
        weights = []
        for i = 1 to count
            weights.push(0# + RandomNext(1000, 3600000))
        end for
        budget = 0# + RandomNext(0, 4000000)
        chosen = SchedBestFit(weights, budget)
        sum = 0#
        ascending = true
        at = -1
        for each position in chosen
            sum = sum + weights[position]
            if position <= at
                ascending = false
            end if
            at = position
        end for
        label = "theRealSumNeverExceedsTheBudget: case " + sample.toStr()
        check(label + ", the sum is within the budget", sum <= budget)
        check(label + ", the positions ascend", ascending)
        check(label + ", a second call repeats the first", sameInts(SchedBestFit(weights, budget), chosen))
    end for
end sub

' items(10, 3, 4) grouped a, a, b, 7 minutes: minutes(result) is [4], position 2.
sub groupedFitOnlyTakesPrefixes()
    m.tests = m.tests + 1
    check("groupedFitOnlyTakesPrefixes", sameInts(SchedBestGroupedFit(["a", "a", "b"], weightsOfMinutes([10, 3, 4]), 7# * 60000#), [2]))
end sub

' items(4, 3, 5, 6) grouped a, a, a, b, 12 minutes: minutes(result) is [4, 3, 5], positions 0, 1 and 2.
sub groupedFitChoosesAmongSeveralPrefixesOfOneGroup()
    m.tests = m.tests + 1
    check("groupedFitChoosesAmongSeveralPrefixesOfOneGroup", sameInts(SchedBestGroupedFit(["a", "a", "a", "b"], weightsOfMinutes([4, 3, 5, 6]), 12# * 60000#), [0, 1, 2]))
end sub

' 100 items of 1, 2 and 3 minutes grouped a, b, c by their place, with 10,000 minutes of budget.
sub theCapOnlyCutsAGroupsTail()
    m.tests = m.tests + 1
    weights = []
    groupKeys = []
    groupIds = ["a", "b", "c"]
    for i = 0 to 99
        weights.push((1 + (i mod 3)) * 60000#)
        groupKeys.push(groupIds[i mod 3])
    end for
    chosen = SchedBestGroupedFit(groupKeys, weights, 10000# * 60000#)
    ' The cap keeps the first 64 candidates; each group's kept items are a prefix of that group's candidates.
    check("theCapOnlyCutsAGroupsTail: the first 64 candidates", sameInts(chosen, positionsFromTo(0, 63)))
    for each group in groupIds
        all = []
        for i = 0 to 99
            if groupKeys[i] = group
                all.push(i)
            end if
        end for
        kept = []
        for each position in chosen
            if groupKeys[position] = group
                kept.push(position)
            end if
        end for
        check("theCapOnlyCutsAGroupsTail: group " + group + " keeps a prefix of its candidates", sameInts(kept, take(all, kept.count())))
    end for
end sub

' 300 random pools in four groups: the groups' kept items are prefixes of their candidates, within the budget.
sub groupedResultIsAPrefixPerGroupWithinBudget()
    m.tests = m.tests + 1
    m.random = &hbeef
    groupIds = ["a", "b", "c", "d"]
    for sample = 0 to 299
        count = RandomNext(1, 40)
        weights = []
        groupKeys = []
        for i = 1 to count
            weights.push(0# + RandomNext(1000, 1200000))
            groupKeys.push(groupIds[RandomNext(0, 3)])
        end for
        budget = 0# + RandomNext(0, 2000000)
        chosen = SchedBestGroupedFit(groupKeys, weights, budget)
        sum = 0#
        for each position in chosen
            sum = sum + weights[position]
        end for
        label = "groupedResultIsAPrefixPerGroupWithinBudget: case " + sample.toStr()
        check(label + ", the sum is within the budget", sum <= budget)
        for each group in groupIds
            all = []
            for i = 0 to count - 1
                if groupKeys[i] = group
                    all.push(i)
                end if
            end for
            kept = []
            for each position in chosen
                if groupKeys[position] = group
                    kept.push(position)
                end if
            end for
            check(label + ", group " + group + " keeps a prefix of its candidates", sameInts(kept, take(all, kept.count())))
        end for
    end for
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.tests = 0
    m.random = 1
    itFillsExactlyWhenItCan()
    tiesGoToTheEarlierSet()
    nothingFitsGivesEmpty()
    onlyTheFirst64CandidatesCount()
    weightsRoundUpAndTheBudgetRoundsDown()
    aWeightUnderOneSecondIsRejected()
    aBudgetOverADayCountsAsADayAndAHugeWeightDoesNotOverflow()
    theRealSumNeverExceedsTheBudget()
    groupedFitOnlyTakesPrefixes()
    groupedFitChoosesAmongSeveralPrefixesOfOneGroup()
    theCapOnlyCutsAGroupsTail()
    groupedResultIsAPrefixPerGroupWithinBudget()
    print "TESTS BestFitTest " + m.tests.toStr()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
