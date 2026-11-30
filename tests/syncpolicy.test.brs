' Headless tests of source/app/SyncPolicy.bs: how a sync ends (retry, stop), when a refresh is due, what it runs and the Update library lines. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function plan(incremental as boolean, reconcile as boolean) as object
    return { incremental: incremental, reconcile: reconcile }
end function

function samePlan(a as object, b as object) as boolean
    return a.incremental = b.incremental and a.reconcile = b.reconcile
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- how a sync ends (Fire's SyncRetryPolicy) ----
    check("a completed sync is a success", SyncVerdict("completed", 0) = "success")
    check("a network failure retries for as long as it lasts", SyncVerdict("network", 0) = "retry" and SyncVerdict("network", 3) = "retry" and SyncVerdict("network", 500) = "retry")
    check("a rejected session and gone libraries stop at once, never retried", SyncVerdict("sessionExpired", 0) = "failure" and SyncVerdict("librariesGone", 0) = "failure")
    check("a cancel stops (the viewer's Retry starts it again)", SyncVerdict("cancelled", 0) = "failure")
    for each kind in ["server", "suspect", "cacheRace"]
        check(kind + " is retried up to the cap and then stops", SyncVerdict(kind, 0) = "retry" and SyncVerdict(kind, 1) = "retry" and SyncVerdict(kind, SyncMaxServerAttempts() - 1) = "retry" and SyncVerdict(kind, SyncMaxServerAttempts()) = "failure" and SyncVerdict(kind, 9) = "failure")
    end for
    check("the cap is Fire's 3", SyncMaxServerAttempts() = 3)
    check("anything that is not a known outcome stops, and a bad attempt count stops a retryable failure", SyncVerdict("weird", 0) = "failure" and SyncVerdict(invalid, 0) = "failure" and SyncVerdict(7, 0) = "failure" and SyncVerdict("server", invalid) = "failure" and SyncVerdict("server", -1) = "failure" and SyncVerdict("server", "1") = "failure")
    check("every failure kind has a verdict that is not success", SyncFailureKinds().count() = 6 and SyncVerdict(SyncFailureKinds()[0], 0) <> "success")
    for each kind in SyncFailureKinds()
        check(kind + " never reads as a success", SyncVerdict(kind, 0) <> "success" and SyncVerdict(kind, 99) <> "success")
    end for

    ' ---- when a refresh is due (Fire's SyncTriggerPolicy) ----
    hour = 3600000#
    interval = SyncRefreshIntervalMs()
    check("the interval is Fire's 6 hours, a double", interval = 6# * hour and type(interval) = "Double")
    now = 1800000000000#
    check("a sync 5 h 59 min old is fresh, 6 h exactly is fresh, a minute over is stale", not SyncIsStale(now - 6# * hour + 60000#, now, interval) and not SyncIsStale(now - 6# * hour, now, interval) and SyncIsStale(now - 6# * hour - 60000#, now, interval))
    check("a last success ahead of now (the clock went back) counts as stale", SyncIsStale(now + 1000#, now, interval))
    check("a time that is not a number is never stale, and an interval of 0 or less is off", not SyncIsStale(invalid, now, interval) and not SyncIsStale("x", now, interval) and not SyncIsStale(now - 99# * hour, now, 0#) and not SyncIsStale(now - 99# * hour, now, -5#) and not SyncIsStale(now - 99# * hour, invalid, interval))
    check("an open reconciles every time and runs the incremental pass only when stale", samePlan(SyncPlanOnOpen(now - hour, false, false, now, interval), plan(false, true)) and samePlan(SyncPlanOnOpen(now - 7# * hour, false, false, now, interval), plan(true, true)) and samePlan(SyncPlanOnOpen(now + hour, false, false, now, interval), plan(true, true)))
    check("an open starts nothing while a sync runs, while the first sync runs, or before any sync has ended", samePlan(SyncPlanOnOpen(now - 7# * hour, false, true, now, interval), SyncPlanNone()) and samePlan(SyncPlanOnOpen(now - 7# * hour, true, false, now, interval), SyncPlanNone()) and samePlan(SyncPlanOnOpen(invalid, false, false, now, interval), SyncPlanNone()))
    check("with the refresh off (interval 0) an open and the periodic job run nothing", samePlan(SyncPlanOnOpen(now - 99# * hour, false, false, now, 0#), SyncPlanNone()) and samePlan(SyncPlanPeriodic(0#), SyncPlanNone()) and samePlan(SyncPlanPeriodic(invalid), SyncPlanNone()))
    check("the periodic job runs both passes whatever the age", samePlan(SyncPlanPeriodic(interval), SyncPlanBoth()) and SyncPlanBoth().incremental and SyncPlanBoth().reconcile)
    check("none runs nothing", not SyncPlanNone().incremental and not SyncPlanNone().reconcile)

    ' ---- the words under the Update library row (Fire's strings, verbatim) ----
    check("running and done", SyncRunningLine() = "Updating…" and SyncDoneLine("8:12 PM") = "Updated at 8:12 PM")
    check("nothing changed lines", SyncFailureLine("network", true) = "Couldn't reach the server. Nothing changed." and SyncFailureLine("sessionExpired", true) = "Sign-in expired. Nothing changed." and SyncFailureLine("server", true) = "The server had a problem. Nothing changed." and SyncFailureLine("suspect", true) = "The server sent something StationBreak couldn't read. Nothing changed." and SyncFailureLine("librariesGone", true) = "This TV's libraries are gone from the server. Choose them in Libraries. Nothing changed.")
    check("reason-only lines (a run that may have written before failing)", SyncFailureLine("network", false) = "Couldn't reach the server." and SyncFailureLine("sessionExpired", false) = "Sign-in expired." and SyncFailureLine("server", false) = "The server had a problem." and SyncFailureLine("suspect", false) = "The server sent something StationBreak couldn't read." and SyncFailureLine("librariesGone", false) = "This TV's libraries are gone from the server. Choose them in Libraries.")
    check("a race reads as a server problem and an unknown kind too", SyncFailureLine("cacheRace", true) = SyncFailureLine("server", true) and SyncFailureLine("weird", false) = "The server had a problem." and SyncFailureLine(invalid, true) = "The server had a problem. Nothing changed.")
    check("no failure line carries an address, a token or an id", instr(1, SyncFailureLine("network", true), "http") = 0 and instr(1, SyncFailureLine("server", false), "token") = 0)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
