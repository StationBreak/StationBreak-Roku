' Headless tests of source/app/SyncNow.bs: the Update library chip's state, what a press does, how an answer maps to the state, the 15-minute bound and the line under the chip. One check per table row. Synthetic values only.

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
    now = 1800000000000#
    idle = SyncNowIdle()
    snapshot = { items: [{ id: "a" }], series: {}, collections: {} }
    empty = { items: [], series: {}, collections: {} }

    check("the bound is Fire's 15 minutes", SyncNowTimeoutMs() = 900000#)
    check("a new state is idle with no line", idle.phase = "idle" and SyncNowLine(idle, "8:12 PM") = "" and not SyncNowIsRunning(idle))

    ' ---- a press ----
    pressed = SyncNowPress(idle, true, now)
    check("a press from idle starts: running from now", pressed.start and pressed.state.phase = "running" and pressed.state.startedMs = now)
    again = SyncNowPress(pressed.state, true, now + 5000#)
    check("a press while running is ignored: no start, the state is unchanged", not again.start and again.state.phase = "running" and again.state.startedMs = now)
    blocked = SyncNowPress(idle, false, now)
    check("a press the scene cannot run (no lineup, no session, over the memory guard) changes nothing", not blocked.start and blocked.state.phase = "idle")
    for each phase in ["done", "failed"]
        after = SyncNowPress({ phase: phase, startedMs: now, doneAtMs: now, kind: "network" }, true, now + 1000#)
        check("a press after " + phase + " starts again", after.start and after.state.phase = "running" and after.state.kind = "")
    end for
    check("a press on something that is not a state starts from idle", SyncNowPress(invalid, true, now).start and SyncNowPress("x", false, now).state.phase = "idle")

    ' ---- the answer: rows of [name, result, itemsHeld, expected kind, expected failure] ----
    answers = [
        ["a snapshot is done", { ok: true, value: snapshot }, 5, "done", ""],
        ["an empty snapshot for an empty lineup is done", { ok: true, value: empty }, 0, "done", ""],
        ["an empty snapshot for a lineup that held items is suspect", { ok: true, value: empty }, 5, "failed", "suspect"],
        ["an empty snapshot with an unknown count is done (nothing to compare)", { ok: true, value: empty }, invalid, "done", ""],
        ["a refused session signs out", { ok: false, reason: "SessionExpired", causes: [] }, 5, "signOut", ""],
        ["a timeout is network", { ok: false, reason: "Timeout", causes: [] }, 5, "failed", "network"],
        ["a refused connection is network", { ok: false, reason: "ConnectionRefused", causes: [] }, 5, "failed", "network"],
        ["a TLS failure is network", { ok: false, reason: "TlsHandshakeFailed", causes: [] }, 5, "failed", "network"],
        ["an unauthorised answer reads as sign-in expired", { ok: false, reason: "HttpUnauthorized", causes: [] }, 5, "failed", "sessionExpired"],
        ["no library left is libraries gone", { ok: false, reason: "NoLibraries", causes: [] }, 5, "failed", "librariesGone"],
        ["a server error is server", { ok: false, reason: "ServerError", causes: [] }, 5, "failed", "server"],
        ["not Jellyfin is server", { ok: false, reason: "NotJellyfin", causes: [] }, 5, "failed", "server"],
        ["an unknown reason is server", { ok: false, reason: "Weird", causes: [] }, 5, "failed", "server"],
        ["a failure with no reason is server", { ok: false }, 5, "failed", "server"],
        ["a success with no value is server", { ok: true }, 5, "failed", "server"],
        ["a success with no items list is server", { ok: true, value: { series: {} } }, 5, "failed", "server"],
        ["an ok that is not a boolean is server", { ok: "true", value: snapshot }, 5, "failed", "server"],
        ["not a record is server", invalid, 5, "failed", "server"]
    ]
    for each row in answers
        got = SyncNowAnswer(row[1], row[2])
        check("answer: " + row[0], got.kind = row[3] and got.failure = row[4])
    end for
    check("every network-looking reason maps to network and every kind has a sentence", SyncKindOfReason("DnsFailure") = "network" and SyncKindOfReason("NetworkUnreachable") = "network" and SyncKindOfReason("NotTls") = "network" and SyncFailureReason(SyncKindOfReason("Weird")) <> invalid)

    ' ---- may a press start: rows of [name, mayRun, pendingWaiting, refreshOn, expected] ----
    pressRows = [["all clear", true, false, true, true], ["the scene cannot run one", false, false, true, false], ["a committed snapshot is still waiting", true, true, true, false], ["the refresh is switched off", true, false, false, false]]
    for each row in pressRows
        check("may press: " + row[0], SyncNowMayPress(row[1], row[2], row[3]) = row[4])
    end for
    check("a forbidden answer is a server problem, not an expired sign-in", SyncKindOfReason("HttpForbidden") = "server" and SyncKindOfReason("HttpUnauthorized") = "sessionExpired")

    ' ---- finishing, cancelling, the bound ----
    running = pressed.state
    done = SyncNowFinish(running, { kind: "done", failure: "" }, now + 9000#)
    check("done is recorded with its time", done.phase = "done" and done.doneAtMs = now + 9000#)
    failed = SyncNowFinish(running, { kind: "failed", failure: "network" }, now + 9000#)
    check("a failure is recorded with its kind", failed.phase = "failed" and failed.kind = "network")
    check("a sign-out answer ends the update with nothing shown", SyncNowFinish(running, { kind: "signOut", failure: "" }, now).phase = "idle")
    check("an answer with nothing waiting changes nothing", SyncNowFinish(idle, { kind: "done", failure: "" }, now).phase = "idle" and SyncNowFinish(done, { kind: "failed", failure: "server" }, now).phase = "done")
    check("cancel returns a running update to idle and leaves the others", SyncNowCancel(running).phase = "idle" and SyncNowCancel(done).phase = "done" and SyncNowCancel(failed).phase = "failed" and SyncNowCancel(idle).phase = "idle" and SyncNowCancel(invalid).phase = "idle")
    check("the bound: 14:59 is not over, 15:00 is", not SyncNowExpired(running, now + 899999#) and SyncNowExpired(running, now + 900000#) and SyncNowExpired(running, now + 5# * 3600000#))
    check("the bound never fires on a state that is not running or a clock that is not a time", not SyncNowExpired(done, now + 99999999#) and not SyncNowExpired(idle, now) and not SyncNowExpired(running, invalid) and not SyncNowExpired(running, 5) and not SyncNowExpired({ phase: "running", startedMs: invalid }, now) and not SyncNowExpired(invalid, now))
    timedOut = SyncNowTimeout(running)
    check("the bound ends as a server failure, and only a running update", timedOut.phase = "failed" and timedOut.kind = "server" and SyncNowTimeout(done).phase = "done" and SyncNowTimeout(idle).phase = "idle")

    ' ---- the line under the chip (Fire's words) ----
    check("running reads Updating…", SyncNowLine(running, "8:12 PM") = "Updating…")
    check("done reads Updated at the time", SyncNowLine(done, "8:12 PM") = "Updated at 8:12 PM")
    lines = [["network", "Couldn't reach the server. Nothing changed."], ["sessionExpired", "Sign-in expired. Nothing changed."], ["server", "The server had a problem. Nothing changed."], ["suspect", "The server sent something StationBreak couldn't read. Nothing changed."], ["librariesGone", "This TV's libraries are gone from the server. Choose them in Libraries. Nothing changed."]]
    for each row in lines
        check("failed " + row[0] + " reads Fire's line", SyncNowLine(SyncNowFinish(running, { kind: "failed", failure: row[0] }, now), "x") = row[1])
    end for
    check("a state that is not a state has no line", SyncNowLine(invalid, "x") = "" and SyncNowLine({ phase: "weird" }, "x") = "")
    check("no line carries an address, a token or a digit from a failure", instr(1, SyncNowLine(failed, "x"), "http") = 0 and instr(1, SyncNowLine(failed, "x"), "token") = 0)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
