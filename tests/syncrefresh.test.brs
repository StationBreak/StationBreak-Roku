' Headless tests of source/app/SyncRefresh.bs: when the stay-current refresh starts and what it does with the answer. One check per table row. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function bigSnapshot(count as integer) as object
    items = []
    for i = 1 to count
        items.push(i)
    end for
    return { items: items, series: {}, collections: {} }
end function

sub main()
    m.total = 0
    m.failed = 0
    interval = SyncRefreshIntervalNow()
    cap = SyncRefreshMaxItems()

    check("the refresh is on, with Fire's 6 hours", SyncRefreshOn() and interval = SyncRefreshIntervalMs() and interval > 0)
    check("the memory guard is a positive count", cap > 0)

    ' ---- the tick: rows of [name, interval, mode, loadState, hasSession, running, itemsHeld, expected] ----
    ticks = [
        ["ready, signed in, idle: start", interval, "session", "ready", true, false, 500, "start"],
        ["a library at the cap still refreshes", interval, "session", "ready", true, false, cap, "start"],
        ["an empty library refreshes (0 items held)", interval, "session", "ready", true, false, 0, "start"],
        ["one over the cap skips", interval, "session", "ready", true, false, cap + 1, "skip"],
        ["a walk already running skips", interval, "session", "ready", true, true, 500, "skip"],
        ["no session skips", interval, "session", "ready", false, false, 500, "skip"],
        ["the refresh off (interval 0) skips", 0#, "session", "ready", true, false, 500, "skip"],
        ["a negative interval skips", -1#, "session", "ready", true, false, 500, "skip"],
        ["an invalid interval skips", invalid, "session", "ready", true, false, 500, "skip"],
        ["an Integer interval is not a time: skips", 21600000, "session", "ready", true, false, 500, "skip"],
        ["an item count that is not known skips", interval, "session", "ready", true, false, invalid, "skip"],
        ["a count that is not a whole number skips", interval, "session", "ready", true, false, 2.5, "skip"],
        ["a negative count skips", interval, "session", "ready", true, false, -1, "skip"],
        ["a string count skips", interval, "session", "ready", true, false, "5", "skip"],
        ["synthetic mode skips", interval, "synthetic", "ready", true, false, 500, "skip"],
        ["stand-in mode skips", interval, "standin", "ready", true, false, 500, "skip"],
        ["no mode skips", interval, "", "ready", true, false, 500, "skip"],
        ["an invalid mode skips", interval, invalid, "ready", true, false, 500, "skip"]
    ]
    for each row in ticks
        check("tick: " + row[0], SyncRefreshTick(row[1], row[2], row[3], row[4], row[5], row[6]) = row[7])
    end for
    for each state in ["loading", "picking", "choosing", "failed", "refused", "expired", "", "Ready", invalid]
        check("tick: skips while the load state is " + FormatJson(state), SyncRefreshTick(interval, "session", state, true, false, 500) = "skip")
    end for

    ' ---- the answer: rows of [name, result, expected] ----
    snapshot = { items: [], series: {}, collections: {} }
    outcomes = [
        ["a snapshot is applied", { ok: true, value: snapshot }, "apply"],
        ["a refused session signs out", { ok: false, reason: "SessionExpired", causes: [] }, "signOut"],
        ["a timeout is kept (old snapshot stays)", { ok: false, reason: "Timeout", causes: [] }, "keep"],
        ["a server error is kept", { ok: false, reason: "ServerError", causes: [] }, "keep"],
        ["no libraries left is kept", { ok: false, reason: "NoLibraries", causes: [] }, "keep"],
        ["a cancel is kept", { ok: false, reason: "Cancelled", causes: [] }, "keep"],
        ["a failure with no reason is kept", { ok: false }, "keep"],
        ["a failure with a reason that is not text is kept", { ok: false, reason: 5 }, "keep"],
        ["a typo of the reason is kept, never a sign-out", { ok: false, reason: "sessionexpired" }, "keep"],
        ["a success with no value is kept", { ok: true }, "keep"],
        ["a success whose value has no items list is kept", { ok: true, value: { series: {} } }, "keep"],
        ["a success whose items are not a list is kept", { ok: true, value: { items: "x" } }, "keep"],
        ["an ok that is not a boolean is kept", { ok: "true", value: snapshot }, "keep"],
        ["a snapshot at the memory guard is applied", { ok: true, value: bigSnapshot(cap) }, "apply"],
        ["a snapshot one over the memory guard is kept (the copies at the hand-off would be too many)", { ok: true, value: bigSnapshot(cap + 1) }, "keep"],
        ["an empty snapshot is still a trial (the trial decides, not this)", { ok: true, value: { items: [], series: {}, collections: {} } }, "apply"],
        ["not a record is kept", "x", "keep"],
        ["invalid is kept", invalid, "keep"]
    ]
    for each row in outcomes
        check("answer: " + row[0], SyncRefreshOutcome(row[1]) = row[2])
    end for
    check("a refused session's answer carries nothing that could be shown or traced", SyncRefreshOutcome({ ok: false, reason: "SessionExpired", causes: [] }) = "signOut")

    ' ---- busy: a walk or trial running, or a committed snapshot still WAITING for the lineup task, blocks a new background walk ----
    busyRows = [["nothing running, nothing waiting", false, false, false], ["a walk or trial running", true, false, true], ["a committed snapshot waiting (a joined update must not end through a background walk)", false, true, true], ["both", true, true, true]]
    for each row in busyRows
        check("busy: " + row[0], SyncRefreshBusy(row[1], row[2]) = row[3])
    end for
    check("a tick with a snapshot waiting skips, and starts once nothing waits", SyncRefreshTick(interval, "session", "ready", true, SyncRefreshBusy(false, true), 500) = "skip" and SyncRefreshTick(interval, "session", "ready", true, SyncRefreshBusy(false, false), 500) = "start")
    check("an unknown item count (unreachable on air, but fail safe) blocks both a tick and a manual run", SyncRefreshTick(interval, "session", "ready", true, false, invalid) = "skip" and not SyncRefreshMayRun("session", "ready", true, invalid))

    ' ---- a stuck node: rows of [name, startedMs, nowMs, interval, expected] ----
    start = 1000000#
    stuckRows = [
        ["not busy long enough", start, start + interval, interval, false],
        ["just under two intervals", start, start + 2# * interval - 1#, interval, false],
        ["two intervals is stuck", start, start + 2# * interval, interval, true],
        ["many intervals is stuck", start, start + 9# * interval, interval, true],
        ["no start time is never stuck", invalid, start + 9# * interval, interval, false],
        ["an Integer start is not a time", 5, start + 9# * interval, interval, false],
        ["an invalid clock is never stuck", start, invalid, interval, false],
        ["an interval of 0 never drops anything", start, start + 9# * interval, 0#, false],
        ["a negative interval never drops anything", start, start + 9# * interval, -1#, false]
    ]
    for each row in stuckRows
        check("stuck: " + row[0], SyncRefreshIsStuck(row[1], row[2], row[3]) = row[4])
    end for

    ' ---- a big drop waits for a second agreeing refresh: rows of [name, held, new, previous wait, expected] ----
    drops = [
        ["the same size is accepted", 1000, 1000, invalid, "accept"],
        ["growth is accepted", 1000, 1500, invalid, "accept"],
        ["a small drop is accepted", 1000, 600, invalid, "accept"],
        ["exactly half is accepted", 1000, 500, invalid, "accept"],
        ["one under half waits", 1000, 499, invalid, "wait"],
        ["a rescan to nothing waits", 1000, 0, invalid, "wait"],
        ["a second refresh that agrees (within a tenth) is accepted", 1000, 105, 100, "accept"],
        ["a second refresh at exactly a tenth is accepted", 1000, 110, 100, "accept"],
        ["a second refresh that is a bit more than a tenth off waits again", 1000, 112, 100, "wait"],
        ["a second refresh that recovered is accepted as no drop", 1000, 900, 100, "accept"],
        ["a small library is not judged (too noisy)", 10, 1, invalid, "accept"],
        ["a count that is not a whole number waits", 1000, "5", invalid, "wait"],
        ["an unknown held count waits", invalid, 5, invalid, "wait"],
        ["a negative count waits", 1000, -1, invalid, "wait"]
    ]
    for each row in drops
        check("drop: " + row[0], SyncRefreshDropVerdict(row[1], row[2], row[3]) = row[4])
    end for

    ' ---- may a refresh run at all (the tick and the Update library chip share this): rows of [name, mode, loadState, hasSession, itemsHeld, expected] ----
    mayRows = [
        ["ready, signed in, a normal library", "session", "ready", true, 500, true],
        ["an empty library", "session", "ready", true, 0, true],
        ["at the guard", "session", "ready", true, cap, true],
        ["over the guard", "session", "ready", true, cap + 1, false],
        ["no session", "session", "ready", false, 500, false],
        ["not ready (refused: the OK key retries)", "session", "refused", true, 500, false],
        ["not ready (failed)", "session", "failed", true, 500, false],
        ["not session mode", "standin", "ready", true, 500, false],
        ["an unknown item count", "session", "ready", true, invalid, false],
        ["a negative item count", "session", "ready", true, -1, false]
    ]
    for each row in mayRows
        check("may run: " + row[0], SyncRefreshMayRun(row[1], row[2], row[3], row[4]) = row[5])
    end for

    ' ---- the timer is armed again only for a ready session mode on the same sign-in ----
    rearm = [["ready, session, same sign-in", "session", "ready", true, true], ["another sign-in", "session", "ready", false, false], ["not ready", "session", "loading", true, false], ["refused", "session", "refused", true, false], ["not session mode", "standin", "ready", true, false], ["no mode", invalid, invalid, true, false]]
    for each row in rearm
        check("rearm: " + row[0], SyncRefreshRearmWanted(row[1], row[2], row[3]) = row[4])
    end for

    ' ---- the trial: a refreshed snapshot may replace the lineup's only if the engine built a lineup from it with something to flip through ----
    built = { source: "snapshot", lineup: {}, model: {}, revision: 1 }
    trials = [
        ["a lineup with channels commits", built, 3, "commit"],
        ["a lineup with one channel commits", built, 1, "commit"],
        ["a lineup with nothing to flip through (empty) is discarded", built, 0, "discard"],
        ["a negative count is discarded", built, -1, "discard"],
        ["a refused lineup is discarded", { source: "refused", lineup: invalid, model: invalid, revision: 1 }, 0, "discard"],
        ["a refused lineup is discarded even with a count", { source: "refused", lineup: invalid }, 4, "discard"],
        ["a stand-in lineup is discarded", { source: "demo", lineup: {}, model: {} }, 4, "discard"],
        ["a made-up library's lineup is discarded", { source: "synthetic", lineup: {} }, 4, "discard"],
        ["a result with no source is discarded", { lineup: {} }, 4, "discard"],
        ["a source that is not text is discarded", { source: 5 }, 4, "discard"],
        ["a count that is not a whole number is discarded", built, "3", "discard"],
        ["an unknown count is discarded", built, invalid, "discard"],
        ["not a record is discarded", "x", 3, "discard"],
        ["invalid is discarded", invalid, 3, "discard"]
    ]
    for each row in trials
        check("trial: " + row[0], SyncRefreshTrialVerdict(row[1], row[2]) = row[3])
    end for

    ' ---- an unchanged library rebuilds nothing (#259) ----
    check("the same fingerprint is the same library", SyncRefreshSame("abc", "abc"))
    check("another fingerprint is not", not SyncRefreshSame("abc", "abd"))
    check("a missing fingerprint is not the same", not SyncRefreshSame(invalid, invalid) and not SyncRefreshSame("abc", invalid) and not SyncRefreshSame(invalid, "abc") and not SyncRefreshSame("", ""))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
