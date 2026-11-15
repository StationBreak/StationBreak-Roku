' Device timing for the rules format 5 best-fit (src/source/core/Breaks.bs), the open item from the security review of
' the spread day end: "Time one worst-case off-grid day on a low-end device before shipping."
' Synthetic weights only (a fixed LCG). Prints one TIMING line per run to the debug console (port 8085), then DONE.
'
' Worst case: 64 candidates (the cap), all with even whole-second weights, and an odd budget, so the exact budget is
' never reached, the early stop never fires, and every step walks every sum reached so far.

sub Main()
    print "START break-fit timing"
    budgets = [86399, 43199, 9001]
    for each budget in budgets
        for attempt = 1 to 3
            timeCase("even-plain", evenWeights(64, 1200, 7200), invalid, budget)
        end for
        for attempt = 1 to 3
            timeCase("even-grouped", evenWeights(64, 1200, 7200), groupsOf(64, 8), budget)
        end for
    end for
    ' Short items fill the sums fastest: the most sums per step.
    for attempt = 1 to 3
        timeCase("even-short", evenWeights(64, 120, 1800), invalid, 86399)
    end for
    ' A mixed pool (odd and even weights), where the early stop can fire: the usual case.
    for attempt = 1 to 3
        timeCase("mixed", mixedWeights(64, 1200, 7200), invalid, 86400)
    end for
    print "DONE break-fit timing"
    while true
        sleep(1000)
    end while
end sub

sub timeCase(name as string, weightsMs as object, groupKeys as object, budgetSeconds as integer)
    clock = CreateObject("roTimespan")
    clock.mark()
    if groupKeys = invalid
        fit = SchedBestFit(weightsMs, budgetSeconds * 1000#)
    else
        fit = SchedBestGroupedFit(groupKeys, weightsMs, budgetSeconds * 1000#)
    end if
    ms = clock.totalMilliseconds()
    total = 0
    if fit <> invalid
        for each position in fit
            total = total + SchedBreaksSeconds(weightsMs[position])
        end for
    end if
    print "TIMING case=" + name + " n=" + weightsMs.count().toStr() + " budget=" + budgetSeconds.toStr() + " best=" + total.toStr() + " ms=" + ms.toStr()
end sub

function lcgNext(state as object) as integer
    state.x = (state.x * 75 + 74) mod 65537
    return state.x
end function

' count whole-second weights in [lo, hi] seconds, all even, in ms.
function evenWeights(count as integer, lo as integer, hi as integer) as object
    state = {x: 2026}
    out = []
    for i = 1 to count
        s = lo + (lcgNext(state) mod (hi - lo))
        if s mod 2 = 1
            s = s + 1
        end if
        out.push(s * 1000#)
    end for
    return out
end function

function mixedWeights(count as integer, lo as integer, hi as integer) as object
    state = {x: 4242}
    out = []
    for i = 1 to count
        out.push((lo + (lcgNext(state) mod (hi - lo))) * 1000#)
    end for
    return out
end function

' Synthetic lower-case hex group keys, `groups` of them, candidates dealt round-robin.
function groupsOf(count as integer, groups as integer) as object
    out = []
    for i = 0 to count - 1
        out.push("0000000000000000000000000000000" + StrI(i mod groups, 16).trim())
    end for
    return out
end function
