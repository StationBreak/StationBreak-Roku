' Headless tests of source/app/SyncRefresh.bs: when the stay-current refresh starts and what it does with the answer. One check per table row. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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
        ["not a record is kept", "x", "keep"],
        ["invalid is kept", invalid, "keep"]
    ]
    for each row in outcomes
        check("answer: " + row[0], SyncRefreshOutcome(row[1]) = row[2])
    end for
    check("a refused session's answer carries nothing that could be shown or traced", SyncRefreshOutcome({ ok: false, reason: "SessionExpired", causes: [] }) = "signOut")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
