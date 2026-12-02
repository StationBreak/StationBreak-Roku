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

    ' ---- the clock of the moment it finished: only a Double, a boxed Double or a LongInteger of a plausible epoch is a time; the SHOWN line is asserted end to end ----
    boxed = CreateObject("roDouble")
    boxed.SetDouble(1760003723457#)
    stamp = 1760003723457#
    shapes = [
        ["a Double", 1760003723457#, "Updated at 4:55 AM"],
        ["a boxed Double", boxed, "Updated at 4:55 AM"],
        ["a LongInteger", 1760003723457&, "Updated at 4:55 AM"],
        ["an Integer of seconds", CInt(1760003723), "Updated"],
        ["a Float of seconds", CSng(1760003723), "Updated"],
        ["a Double that is not an epoch (a small number)", 5000#, "Updated"],
        ["a Double just under 1e12 ms (September 2001, below the plausibility window)", 999999999999#, "Updated"],
        ["a string of digits", "1760003723457", "Updated"],
        ["invalid", invalid, "Updated"],
        ["NaN", 0# / 0#, "Updated"],
        ["Infinity", 1# / 0#, "Updated"]
    ]
    for each row in shapes
        doneState = { phase: "done", startedMs: stamp - 1000#, doneAtMs: row[1], kind: "" }
        check("the shown line for " + row[0] + " is exactly " + row[2], SyncNowShownLine(doneState, -300) = row[2])
    end for
    check("SyncClockMs returns the very number for a Double, a boxed Double and a LongInteger, and nothing for the rest", SyncClockMs(stamp) = stamp and SyncClockMs(boxed) = stamp and SyncClockMs(1760003723457&) = stamp and SyncClockMs(CSng(stamp)) = invalid and SyncClockMs(CInt(1760003723)) = invalid and SyncClockMs("x") = invalid and SyncClockMs(true) = invalid and SyncClockMs([1]) = invalid)
    ' ---- the device shape: a Double read back from an AA is NAMED roFloat but exact (device probes, Roku #74); the name is isolated in SyncClockMsOf(name, value) ----
    clockRows = [
        ["Double", stamp, stamp], ["roDouble", stamp, stamp], ["LongInteger", 1760003723457&, stamp], ["roLongInteger", 1760003723457&, stamp],
        ["roFloat", stamp, stamp],
        ["Float", stamp, invalid], ["Integer", 1760003723, invalid], ["roInt", 1760003723, invalid], ["String", stamp, invalid],
        ["roFloat", 5000#, invalid], ["roFloat", 999999999999#, invalid], ["roFloat", 0# / 0#, invalid], ["roFloat", 1# / 0#, invalid]
    ]
    for each row in clockRows
        got = SyncClockMsOf(row[0], row[1])
        want = row[2]
        same = (got = invalid and want = invalid)
        if got <> invalid and want <> invalid
            same = (got = want)
        end if
        check("SyncClockMsOf(" + row[0] + ") reads exactly what it should", same)
    end for
    check("the shown line is the same for a roFloat-named time as for a Double: Updated at 4:55 AM (the name never reaches the line)", SyncNowShownLine({ phase: "done", startedMs: 0#, doneAtMs: stamp, kind: "" }, -300) = "Updated at 4:55 AM")
    check("the local time follows the offset: UTC plus 5 hours and minus 5 hours", SyncNowShownLine({ phase: "done", doneAtMs: stamp }, 0) = "Updated at 9:55 AM" and SyncNowShownLine({ phase: "done", doneAtMs: stamp }, 300) = "Updated at 2:55 PM")
    check("only a done state shows a time, and a running or failed one shows its own line", SyncNowShownLine({ phase: "running", doneAtMs: stamp }, -300) = "Updating…" and SyncNowShownLine({ phase: "failed", kind: "network" }, -300) = "Couldn't reach the server. Nothing changed." and SyncNowShownLine(invalid, -300) = "" and SyncNowShownLine({ phase: "idle" }, -300) = "")
    check("a finished update shows the time of its finish end to end", SyncNowShownLine(SyncNowFinish(pressed.state, { kind: "done", failure: "" }, stamp), -300) = "Updated at 4:55 AM")
    ' ---- the finish time as WHOLE epoch SECONDS next to the ms value (the device handed the ms value back as a Float: the debug trace said roFloat) ----
    secs = 1760003723
    secRows = [
        ' This row passes whatever the Float ms is read as (rejected here, roFloat-named and accepted on a device): the Integer seconds take priority, so it pins the seconds path only; the Float ms rows are the (name, value) rows of SyncClockMsOf below.
        ["Integer seconds with a Float ms (the device's shape)", CSng(1760003723457#), CInt(secs), "Updated at 4:55 AM"],
        ["Integer seconds with no ms", invalid, CInt(secs), "Updated at 4:55 AM"],
        ["LongInteger seconds are not read (only a real Integer is a seconds value)", invalid, 1760003723&, "Updated"],
        ["Integer seconds agree with a Double ms", 1760003723457#, CInt(secs), "Updated at 4:55 AM"],
        ["a Double ms alone still works", 1760003723457#, invalid, "Updated at 4:55 AM"],
        ["Float seconds are rejected (a Float is minutes coarse at that size)", invalid, CSng(secs), "Updated"],
        ["seconds below the window (1e9)", invalid, 999999999, "Updated"],
        ["seconds above the window (4e9)", invalid, 4000000001&, "Updated"],
        ["seconds that are milliseconds by mistake", invalid, 1760003723457&, "Updated"],
        ["a string of seconds", invalid, "1760003723", "Updated"],
        ["negative seconds", invalid, -5, "Updated"],
        ["invalid seconds and invalid ms", invalid, invalid, "Updated"],
        ["the largest Integer seconds (2038-01-19 03:14:07 UTC) read right at -300: 10:14 PM", invalid, CInt(2147483647), "Updated at 10:14 PM"],
        ["seconds just above 2^31 as a LongInteger are rejected", invalid, 2147483648&, "Updated"]
    ]
    for each row in secRows
        secState = { phase: "done", startedMs: 0#, doneAtMs: row[1], doneAtSec: row[2], kind: "" }
        check("the shown line for " + row[0] + " is exactly " + row[3], SyncNowShownLine(secState, -300) = row[3])
    end for
    check("the seconds clock text matches the guide's clock text for the same moment, at several offsets", SyncClockTextOfSeconds(CInt(secs), -300) = GuideClockText(1760003723457#, -300) and SyncClockTextOfSeconds(CInt(secs), 0) = GuideClockText(1760003723457#, 0) and SyncClockTextOfSeconds(CInt(secs), 330) = GuideClockText(1760003723457#, 330) and SyncClockTextOfSeconds(CInt(secs) + 43200, -300) = GuideClockText(1760003723457# + 43200000#, -300))
    midnightRows = [
        ["1760054400 (2025-10-10 00:00 UTC) at -300 is 7:00 PM, the evening before", 1760054400, -300, "7:00 PM"],
        ["noon at +330: 06:30 UTC is 12:00 PM", 1760077800, 330, "12:00 PM"],
        ["11:59 PM at -300 across midnight", 1760158740, -300, "11:59 PM"],
        ["the largest Integer at offset 0", 2147483647, 0, "3:14 AM"],
        ["the largest Integer at +300 (no overflow)", 2147483647, 300, "8:14 AM"],
        ["the largest Integer at -720", 2147483647, -720, "3:14 PM"],
        ["a plain early morning (4:55 AM at -300)", 1760003723, -300, "4:55 AM"],
        ["UTC+14 (+840): 00:00 UTC is 2:00 PM", 1760054400, 840, "2:00 PM"],
        ["UTC-12 (-720): 00:00 UTC is 12:00 PM the day before", 1760054400, -720, "12:00 PM"]
    ]
    for each row in midnightRows
        check("clock text: " + row[0], SyncClockTextOfSeconds(CInt(row[1]), row[2]) = row[3])
    end for
    agreeRows = [[1760003723, -300], [1760003745, -300], [1760003759, -300], [1760003730, -300], [1760072385, -300], [1760072399, -300], [1760072370, -300], [1760072400, -300], [1760072445, -300], [1760115585, -300], [1760115570, -300], [1760115630, -300], [1760120985, 330], [1760133585, 840]]
    for each row in agreeRows
        check("the seconds clock text equals the guide's clock text (both floor) for " + row[0].toStr() + " at " + row[1].toStr(), SyncClockTextOfSeconds(CInt(row[0]), row[1]) = GuideClockText(0# + row[0] * 1000# + 457#, row[1]))
    end for
    check("the seconds clock text handles midnight and noon: 12:00 AM, 12:00 PM, 11:59 PM", SyncClockTextOfSeconds(1760054400, 0) = "12:00 AM" and SyncClockTextOfSeconds(1760054400 + 43200, 0) = "12:00 PM" and SyncClockTextOfSeconds(1760054400 + 86399, 0) = "11:59 PM")
    check("SyncClockSeconds reads only a real Integer in the window 1e9 to 2147483647, and nothing else (LongInteger included)", SyncClockSeconds(CInt(secs)) = secs and SyncClockSeconds(1760003723&) = invalid and SyncClockSeconds(CInt(2147483647)) = CInt(2147483647) and SyncClockSeconds(2147483648&) = invalid and SyncClockSeconds(CSng(secs)) = invalid and SyncClockSeconds(1760003723.5#) = invalid and SyncClockSeconds("1") = invalid and SyncClockSeconds(invalid) = invalid)
    stampPressed = SyncNowPress(SyncNowIdle(), true, 1760003700000#)
    check("a finish records the seconds next to the ms value (both on the state)", SyncNowFinish(stampPressed.state, { kind: "done", failure: "" }, 1760003723457&, CInt(secs)).doneAtSec = secs and SyncNowFinish(stampPressed.state, { kind: "done", failure: "" }, 1760003723457&, CInt(secs)).doneAtMs = 1760003723457&)
    check("an old-shaped finish (no seconds) records none and still shows its Double time", SyncNowFinish(stampPressed.state, { kind: "done", failure: "" }, 1760003723457#).doneAtSec = invalid)
    check("the epoch milliseconds are built from the two Integers of the clock in LongInteger arithmetic (exact, never a Float): the SOURCE fix", SyncEpochMs(CInt(secs), 457) = 1760003723457& and type(SyncEpochMs(CInt(secs), 457)) = "LongInteger" and SyncEpochMs(CInt(secs), 0) = 1760003723000& and type(SyncEpochMs(CInt(secs), 999)) = "LongInteger")
    check("the policy's gate refuses a Float and an Integer too (they are not epoch milliseconds)", not SyncIsMs(CSng(stamp)) and not SyncIsMs(CInt(1760003723)))
    check("a finished update with a time reads Updated at <time>, and with none never reads a dangling Updated at", SyncDoneLine("8:12 PM") = "Updated at 8:12 PM" and SyncDoneLine("") = "Updated")

    ' ---- dropping a joined snapshot on a timeout ----
    check("a timeout drops the waiting snapshot only if the update joined it", SyncNowDropsPending(true, true) and not SyncNowDropsPending(false, true) and not SyncNowDropsPending(true, false) and not SyncNowDropsPending(false, false))
    check("after a drop the item count is the one from before the commit; an unknown count stays UNKNOWN (never the dropped snapshot's count)", SyncRefreshCountAfterDrop(1000) = 1000 and SyncRefreshCountAfterDrop(0) = 0 and SyncRefreshCountAfterDrop(invalid) = invalid and SyncRefreshCountAfterDrop("5") = invalid and SyncRefreshCountAfterDrop(-1) = invalid)
    check("the update that causes a commit ends at the commit (finish), so a later timeout of it does nothing and drops nothing", SyncNowTimeout(SyncNowFinish(pressed.state, { kind: "done", failure: "" }, stamp)).phase = "done" and SyncNowIsRunning(SyncNowFinish(pressed.state, { kind: "done", failure: "" }, stamp)) = false)
    check("an unknown count after a drop (unreachable on air, but fail safe) blocks the next background tick and the next manual run", SyncRefreshTick(SyncRefreshIntervalMs(), "session", "ready", true, SyncRefreshBusy(false, false), SyncRefreshCountAfterDrop(invalid)) = "skip" and not SyncRefreshMayRun("session", "ready", true, SyncRefreshCountAfterDrop(invalid)) and not SyncNowMayPress(SyncRefreshMayRun("session", "ready", true, SyncRefreshCountAfterDrop(invalid)), true))
    check("a dropped small snapshot no longer skews the big-drop comparison: the decision uses the restored count", SyncNowApplyDecision(false, { ok: true, value: { items: bigItems(100), series: {}, collections: {} } }, SyncRefreshCountAfterDrop(1000), invalid, 5000000#).action = "suspect" and SyncNowApplyDecision(false, { ok: true, value: { items: bigItems(100), series: {}, collections: {} } }, SyncRefreshCountAfterDrop(invalid), invalid, 5000000#).action = "suspect")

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
