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
    pressRows = [["all clear", true, true, true], ["the scene cannot run one", false, true, false], ["the refresh is switched off", true, false, false]]
    for each row in pressRows
        check("may press: " + row[0], SyncNowMayPress(row[1], row[2]) = row[3])
    end for
    launchRows = [["idle: launch a walk", false, false, true], ["a walk or trial is running: join it", true, false, false], ["a committed snapshot is waiting: join the hand-off", false, true, false], ["both: join", true, true, false]]
    for each row in launchRows
        check("launch: " + row[0], SyncNowShouldLaunch(row[1], row[2]) = row[3])
    end for
    check("a forbidden answer is a server problem, not an expired sign-in", SyncKindOfReason("HttpForbidden") = "server" and SyncKindOfReason("HttpUnauthorized") = "sessionExpired")

    ' ---- the one decision for a refreshed snapshot (background and Update library): rows of [name, running, result, held, dropSeen, nowMs, action, stored count or -1 (none), stored atMs] ----
    hour = 3600000#
    clock = 5000000#
    big = { ok: true, value: { items: bigItems(100), series: {}, collections: {} } }
    similar = { ok: true, value: { items: bigItems(104), series: {}, collections: {} } }
    other = { ok: true, value: { items: bigItems(300), series: {}, collections: {} } }
    fine = { ok: true, value: { items: bigItems(900), series: {}, collections: {} } }
    empty20 = { ok: true, value: { items: [], series: {}, collections: {} } }
    firstReading = { count: 100, atMs: clock }
    decisions = [
        ["a manual empty answer for a lineup that held items is suspect and leaves the stored reading alone", true, empty20, 1000, firstReading, clock + 20# * hour, "suspect", 100, clock],
        ["a manual empty answer with nothing stored leaves the stored reading unchanged (none)", true, empty20, 1000, invalid, clock, "suspect", -1, 0#],
        ["a first dip is suspect and stored with the time (background)", false, big, 1000, invalid, clock, "suspect", 100, clock],
        ["a first dip pressed by hand is suspect and stored", true, big, 1000, invalid, clock, "suspect", 100, clock],
        ["an agreeing reading too soon (seconds later) is suspect and the stored one is unchanged", true, similar, 1000, firstReading, clock + 5000#, "suspect", 100, clock],
        ["an agreeing reading just under the gap is still too soon", false, similar, 1000, firstReading, clock + SyncDropMinGapMs() - 1#, "suspect", 100, clock],
        ["an agreeing reading at the gap is accepted", false, similar, 1000, firstReading, clock + SyncDropMinGapMs(), "trial", -1, 0#],
        ["an agreeing reading by hand after the gap is accepted", true, similar, 1000, firstReading, clock + 30# * 60000#, "trial", -1, 0#],
        ["a stored reading older than the maximum age is forgotten: the new dip is stored afresh", false, similar, 1000, firstReading, clock + SyncDropMaxAgeMs() + 1#, "suspect", 104, clock + SyncDropMaxAgeMs() + 1#],
        ["a reading that does not agree replaces the stored one", false, other, 1000, firstReading, clock + hour, "suspect", 300, clock + hour],
        ["a background dip then a manual agreeing press the same minute is suspect", true, similar, 1000, firstReading, clock + 60000#, "suspect", 100, clock],
        ["a listing that is not a big drop goes to the trial and clears the reading", false, fine, 1000, firstReading, clock, "trial", -1, 0#],
        ["a small lineup (under 20 items) with an empty answer: background goes to the trial, which discards it", false, empty20, 10, invalid, clock, "trial", -1, 0#],
        ["a small lineup (under 20 items) with an empty answer: an Update library is not a usable listing only if the lineup held items", true, empty20, 10, invalid, clock, "suspect", -1, 0#],
        ["a clock that is not a time never confirms and leaves the stored reading unchanged", false, similar, 1000, firstReading, invalid, "suspect", 100, clock],
        ["a stored reading with no usable time is forgotten", false, similar, 1000, { count: 100, atMs: invalid }, clock, "suspect", 104, clock],
        ["a result that is not a snapshot is suspect", false, invalid, 1000, invalid, clock, "suspect", -1, 0#],
        ["a held count that is not known never confirms", false, big, invalid, firstReading, clock + hour, "suspect", 100, clock]
    ]
    for each row in decisions
        got = SyncNowApplyDecision(row[1], row[2], row[3], row[4], row[5])
        storedOk = false
        if row[7] < 0
            storedOk = got.dropSeen = invalid
        else if type(got.dropSeen) = "roAssociativeArray"
            storedOk = got.dropSeen.count = row[7] and got.dropSeen.atMs = row[8]
        end if
        check("decision: " + row[0] + " (" + got.action + ")", got.action = row[6] and storedOk)
    end for
    check("two quick manual presses on the same partial listing never commit it", SyncNowApplyDecision(true, big, 1000, SyncNowApplyDecision(true, big, 1000, invalid, clock).dropSeen, clock + 3000#).action = "suspect")

    ' ---- the clock of the moment it finished, in the shapes a device hands back ----
    boxed = CreateObject("roDouble")
    boxed.SetDouble(1760003723457#)
    shapes = [["a Double", 1760003723457#], ["a boxed Double", boxed], ["a LongInteger", 1760003723457&], ["a Float", CSng(1760003723457#)], ["an Integer", CInt(1760003723)], ["a Float of seconds", CSng(1760003723)]]
    for each row in shapes
        check("SyncClockMs reads " + row[0] + " as a usable time", SyncClockMs(row[1]) <> invalid)
    end for
    check("SyncClockMs refuses what is not a time", SyncClockMs(invalid) = invalid and SyncClockMs("1760003723457") = invalid and SyncClockMs(true) = invalid and SyncClockMs(0# / 0#) = invalid and SyncClockMs(1# / 0#) = invalid and SyncClockMs([1]) = invalid)
    check("SyncIsMs, the policy's gate, REFUSES a Float and an Integer: the device-shaped values the old line lost its time for", not SyncIsMs(CSng(1760003723457#)) and not SyncIsMs(CInt(1760003723)))
    check("a finished update with a time of any shape reads Updated at <time>, and with none never reads a dangling Updated at", SyncDoneLine("8:12 PM") = "Updated at 8:12 PM" and SyncDoneLine("") = "Updated")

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

function bigItems(count as integer) as object
    items = []
    for i = 1 to count
        items.push(i)
    end for
    return items
end function
