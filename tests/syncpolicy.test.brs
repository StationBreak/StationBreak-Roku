' Headless tests of source/app/SyncPolicy.bs: how a sync ends (retry, stop), when a refresh is due, what it runs and the Update library lines. One check per table row, so a failure names the row.
' Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function samePlan(a as object, b as object) as boolean
    return a.incremental = b.incremental and a.reconcile = b.reconcile
end function

function planText(p as object) as string
    return "{inc " + p.incremental.toStr() + ", rec " + p.reconcile.toStr() + "}"
end function

function digitsIn(text as string) as boolean
    for i = 1 to len(text)
        code = asc(mid(text, i, 1))
        if code >= 48 and code <= 57
            return true
        end if
    end for
    return false
end function

sub main()
    m.total = 0
    m.failed = 0
    nan = 0# / 0#
    inf = 1# / 0#

    ' ---- how a sync ends: rows of [outcome, priorFailures, expected verdict] ----
    cap = SyncMaxServerAttempts()
    verdicts = [
        [SyncOutcomeCompleted(), 0, "success"], [SyncOutcomeCompleted(), 7, "success"], [SyncOutcomeCompleted(), invalid, "success"],
        [SyncKindNetwork(), 0, "retry"], [SyncKindNetwork(), 3, "retry"], [SyncKindNetwork(), 500, "retry"], [SyncKindNetwork(), 5&, "retry"],
        [SyncKindNetwork(), invalid, "failure"], [SyncKindNetwork(), -1, "failure"], [SyncKindNetwork(), "1", "failure"], [SyncKindNetwork(), 1.5, "failure"], [SyncKindNetwork(), nan, "failure"],
        [SyncKindSessionExpired(), 0, "failure"], [SyncKindLibrariesGone(), 0, "failure"], [SyncOutcomeCancelled(), 0, "failure"],
        [SyncKindServer(), 0, "retry"], [SyncKindServer(), 1, "retry"], [SyncKindServer(), cap - 1, "retry"], [SyncKindServer(), cap, "failure"], [SyncKindServer(), cap + 6, "failure"],
        [SyncKindSuspect(), 0, "retry"], [SyncKindSuspect(), cap - 1, "retry"], [SyncKindSuspect(), cap, "failure"],
        [SyncKindCacheRace(), 0, "retry"], [SyncKindCacheRace(), cap - 1, "retry"], [SyncKindCacheRace(), cap, "failure"],
        [SyncKindServer(), invalid, "failure"], [SyncKindServer(), -1, "failure"], [SyncKindServer(), "1", "failure"],
        ["Network", 0, "failure"], ["weird", 0, "failure"], ["", 0, "failure"], [invalid, 0, "failure"], [7, 0, "failure"]
    ]
    for each row in verdicts
        check("verdict " + FormatJson(row[0]) + " after " + FormatJson(row[1]) + " is " + row[2], SyncVerdict(row[0], row[1]) = row[2])
    end for
    check("the cap is Fire's 3: three retries, a fourth run, then stop", cap = 3)
    check("there are six failure kinds", SyncFailureKinds().count() = 6)
    for each kind in SyncFailureKinds()
        check(kind + " never reads as a success", SyncVerdict(kind, 0) <> "success" and SyncVerdict(kind, 99) <> "success")
    end for

    ' ---- times: only a finite Double or LongInteger is a time ----
    hour = 3600000#
    interval = SyncRefreshIntervalMs()
    check("the default interval is Fire's 6 hours", interval = 6# * hour)
    check("the default interval is above zero, so the planners run on it", SyncPlanPeriodic(interval).reconcile)
    now = 1800000000000#
    nowLong = 1800000000000&
    check("a Double and a LongInteger are times", SyncIsMs(now) and SyncIsMs(nowLong) and SyncIsMs(0#) and SyncIsMs(-5#))
    badTimes = [["Integer", 7], ["String", "7"], ["invalid", invalid], ["boolean", true], ["NaN", nan], ["Infinity", inf], ["minus Infinity", -inf], ["array", [1]]]
    for each row in badTimes
        check("a " + row[0] + " is not a time", not SyncIsMs(row[1]))
    end for
    ' ---- the type NAME of a time, as a device gives it: a Double stored in an AA, array or node field reads roFloat and is exact (Roku #74), so the name is tested with the value, in rows (headless cannot produce the quirk) ----
    kindRows = [
        ["Double", now, true], ["roDouble", now, true], ["LongInteger", nowLong, true], ["roLongInteger", nowLong, true],
        ["roFloat", now, true], ["roFloat", 0#, true],
        ["Float", now, false], ["Integer", 7, false], ["roInt", 7, false], ["roInteger", 7, false], ["String", 7, false], ["roString", 7, false], ["Invalid", 7, false], ["roAssociativeArray", 7, false], ["Boolean", 7, false], ["", 7, false]
    ]
    for each row in kindRows
        check("type name " + row[0] + " is " + row[2].toStr() + " as a time", SyncIsMsKind(row[0]) = row[2] and (SyncIsMsOf(row[0], row[1]) = row[2]))
    end for
    check("a roFloat-named value is still checked for being finite: NaN and Infinity are not times", not SyncIsMsOf("roFloat", nan) and not SyncIsMsOf("roFloat", inf) and not SyncIsMsOf("roFloat", -inf) and not SyncIsMsOf("Double", nan))
    check("an unboxed Float variable is not a time, and a Float taken from a computed single is rejected too", not SyncIsMs(CSng(now)) and not SyncIsMsOf("Float", now))
    check("the stale verdict decides the same for the device's roFloat-named times as for Doubles", SyncIsStale(now - 7# * hour, now, interval) and SyncIsMsOf(type(now), now))
    check("a LongInteger now is the same as a Double now", SyncIsStale(nowLong - 7# * hour, nowLong, interval) = SyncIsStale(now - 7# * hour, now, interval) and SyncIsStale(nowLong - 7# * hour, nowLong, interval))

    ' ---- when a refresh is due: rows of [last, now, interval, expected stale] ----
    stale = [
        ["fresh (an hour old)", now - hour, now, interval, false],
        ["last == now is fresh", now, now, interval, false],
        ["exactly the interval is fresh", now - interval, now, interval, false],
        ["a millisecond over the interval is stale", now - interval - 1#, now, interval, true],
        ["a millisecond under is fresh", now - interval + 1#, now, interval, false],
        ["a 1 ms interval: 1 ms old is fresh", now - 1#, now, 1#, false],
        ["a 1 ms interval: 2 ms old is stale", now - 2#, now, 1#, true],
        ["a last success ahead of now (the clock went back) is stale", now + 1#, now, interval, true],
        ["a LongInteger last success, over", now - 7# * hour, now, interval, true],
        ["an Integer last success is not a time: never stale", 12, now, interval, false],
        ["an invalid last success: never stale", invalid, now, interval, false],
        ["an invalid now: never stale", now - 99# * hour, invalid, interval, false],
        ["a NaN now: never stale", now - 99# * hour, nan, interval, false],
        ["an Integer now: never stale", now - 99# * hour, 5, interval, false],
        ["an interval of 0 is off", now - 99# * hour, now, 0#, false],
        ["a negative interval is off", now - 99# * hour, now, -5#, false],
        ["an invalid interval is off", now - 99# * hour, now, invalid, false],
        ["a NaN interval is off", now - 99# * hour, now, nan, false],
        ["an Infinity interval is off", now - 99# * hour, now, inf, false],
        ["an Integer interval is off", now - 99# * hour, now, 5, false]
    ]
    for each row in stale
        check("stale: " + row[0], SyncIsStale(row[1], row[2], row[3]) = row[4])
    end for

    ' ---- what an open starts: rows of [name, last, firstRunning, running, now, interval, expected incremental, expected reconcile] ----
    opens = [
        ["fresh: reconcile only", now - hour, false, false, now, interval, false, true],
        ["stale: both", now - 7# * hour, false, false, now, interval, true, true],
        ["the clock went back: both", now + hour, false, false, now, interval, true, true],
        ["a sync is running: nothing", now - 7# * hour, false, true, now, interval, false, false],
        ["the first sync is running: nothing", now - 7# * hour, true, false, now, interval, false, false],
        ["both running flags: nothing", now - 7# * hour, true, true, now, interval, false, false],
        ["no sync has ended yet: nothing", invalid, false, false, now, interval, false, false],
        ["an Integer last success is no sync yet: nothing", 12, false, false, now, interval, false, false],
        ["an invalid now: reconcile only, never the incremental", now - 99# * hour, false, false, invalid, interval, false, true],
        ["a NaN now: reconcile only", now - 99# * hour, false, false, nan, interval, false, true],
        ["the refresh is off (interval 0): nothing", now - 99# * hour, false, false, now, 0#, false, false],
        ["a negative interval: nothing", now - 99# * hour, false, false, now, -1#, false, false],
        ["an invalid interval: nothing", now - 99# * hour, false, false, now, invalid, false, false],
        ["an Integer interval: nothing", now - 99# * hour, false, false, now, 21600000, false, false],
        ["a NaN interval: nothing", now - 99# * hour, false, false, now, nan, false, false],
        ["an Infinity interval: nothing", now - 99# * hour, false, false, now, inf, false, false]
    ]
    for each row in opens
        got = SyncPlanOnOpen(row[1], row[2], row[3], row[4], row[5])
        check("open: " + row[0] + " (got " + planText(got) + ")", got.incremental = row[6] and got.reconcile = row[7])
    end for

    ' ---- the periodic job: rows of [name, interval, expected] ----
    periodic = [["the default interval: both", interval, true], ["interval 0: off", 0#, false], ["interval -1: off", -1#, false], ["an invalid interval: off", invalid, false], ["a NaN interval: off", nan, false], ["an Infinity interval: off", inf, false], ["an Integer interval: off", 5, false]]
    for each row in periodic
        got = SyncPlanPeriodic(row[1])
        check("periodic: " + row[0], got.incremental = row[2] and got.reconcile = row[2])
    end for
    check("none runs nothing and both runs both", samePlan(SyncPlanNone(), { incremental: false, reconcile: false }) and samePlan(SyncPlanBoth(), { incremental: true, reconcile: true }))

    ' ---- a library served from the kept copy: walked again at once only when old (#259) ----
    savedAt = 1800000000000#
    keptRows = [["just saved", savedAt, false], ["six hours old", savedAt + interval, false], ["older than six hours", savedAt + interval + 1#, true], ["saved ahead of the clock", savedAt - 1#, true]]
    for each row in keptRows
        check("kept walk: " + row[0], SyncKeptNeedsWalk(savedAt, row[1]) = row[2])
    end for
    check("kept walk: an unreadable save time walks", SyncKeptNeedsWalk(invalid, savedAt))

    ' ---- the words under the Update library row (Fire's strings, verbatim) ----
    check("running and done", SyncRunningLine() = "Updating…" and SyncDoneLine("8:12 PM") = "Updated at 8:12 PM")
    lines = [
        [SyncKindNetwork(), "Couldn't reach the server."], [SyncKindSessionExpired(), "Sign-in expired."], [SyncKindServer(), "The server had a problem."],
        [SyncKindCacheRace(), "The server had a problem."], [SyncKindSuspect(), "The server sent something StationBreak couldn't read."],
        [SyncKindLibrariesGone(), "This TV's libraries are gone from the server. Choose them in Libraries."]
    ]
    for each row in lines
        check(row[0] + ": the reason-only line", SyncFailureLine(row[0], false) = row[1])
        check(row[0] + ": the nothing-changed line", SyncFailureLine(row[0], true) = row[1] + " Nothing changed.")
    end for
    for each kind in SyncFailureKinds()
        check(kind + " has an explicit sentence", SyncFailureReason(kind) <> invalid)
        for each changed in [true, false]
            text = SyncFailureLine(kind, changed)
            check(kind + " line (" + changed.toStr() + ") carries no address, token, id or number", instr(1, text, "http") = 0 and instr(1, text, "token") = 0 and instr(1, text, "://") = 0 and not digitsIn(text))
        end for
    end for
    check("a cancel and an unknown kind have no sentence of their own and read as a server problem (a Roku choice)", SyncFailureReason(SyncOutcomeCancelled()) = invalid and SyncFailureReason("weird") = invalid and SyncFailureReason(invalid) = invalid and SyncFailureLine(SyncOutcomeCancelled(), true) = "The server had a problem. Nothing changed." and SyncFailureLine("Network", false) = "The server had a problem.")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
