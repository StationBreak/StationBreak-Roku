' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore

' Headless test for the paused reporting and the lifecycle of src/source/playback/ReportWorker.bs and WatchLedger.bs:
' the port of the Vega OS port's pausedReporting.test.ts and reporterLifecycle.test.ts (themselves ported from the
' Kotlin). Every `it(...)` of the TypeScript becomes a `sub` of `check(...)` calls named after it, so each test reads
' as its call list and its times. The rig, the fake server and the helpers are those of tests/reportworker.test.brs;
' the fields and builders only these tests need (a failing Playing, a paused/unpaused pair, the ledger keys) sit with
' them.
'
' The worker is synchronous: its host owns the clock and the timer. This rig is that host, with a virtual clock in
' `rig.now`. TestAt hands the worker every timer tick due up to a wall time, each at its own time; every other event
' is handled at once, stamped with the rig's time. The fake server is the rig itself: a function called as
' `server.reportStart(r)` sees `m` = that AA, so the recorded calls and the configured answers live on it.
'
' Prints one FAIL line per failed check, a TESTS line (the test subs that ran) and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The rig: the fake server, the virtual clock and the worker under test, in one AA.
function TestRig(over as object) as object
    config = ReportingConfigNew(over)
    rig = {
        now: 0#,
        calls: [],
        userDataQueue: [],
        userDataPositionMs: 0#,
        userDataPlayed: false,
        stopHangs: false,
        progressHangs: false,
        progressResult: invalid,
        startResult: invalid,
        callTimeout: config.callTimeout,
        ended: false,
        reportStart: TestServerReportStart,
        reportProgress: TestServerReportProgress,
        reportStopped: TestServerReportStopped,
        userData: TestServerUserData,
        markPlayed: TestServerMarkPlayed
    }
    rig.worker = ReportWorkerNew(rig, invalid, config)
    return rig
end function

' One userdata call: the queued answer when there is one (an invalid entry is a call that threw), else the configured
' item state.
function TestServerUserData(itemId as string) as object
    m.calls.push({ kind: "userdata", atMs: m.now, item: itemId, posMs: 0#, paused: false, failed: false })
    if m.userDataQueue.Count() > 0
        result = m.userDataQueue[0]
        m.userDataQueue.Delete(0)
        return result
    end if
    return { ok: true, value: { positionMs: m.userDataPositionMs, played: m.userDataPlayed } }
end function

' One Playing: recorded, then answered (or the configured failure).
function TestServerReportStart(report as object) as object
    m.calls.push({ kind: "start", atMs: m.now, item: report.itemId, posMs: report.positionMs, paused: report.isPaused, failed: false })
    if m.startResult <> invalid
        return m.startResult
    end if
    return { ok: true, value: invalid }
end function

' One Progress: recorded, then answered — a hang is the call timeout reaching the transport and coming back as one.
function TestServerReportProgress(report as object) as object
    m.calls.push({ kind: "progress", atMs: m.now, item: report.itemId, posMs: report.positionMs, paused: report.isPaused, failed: false })
    if m.progressHangs
        m.now = m.now + m.callTimeout
        return { ok: false, reason: "Timeout" }
    end if
    if m.progressResult <> invalid
        return m.progressResult
    end if
    return { ok: true, value: invalid }
end function

' One Stopped: recorded, then answered (or left hanging until the call timeout).
function TestServerReportStopped(report as object, failed as boolean) as object
    m.calls.push({ kind: "stopped", atMs: m.now, item: report.itemId, posMs: report.positionMs, paused: report.isPaused, failed: failed })
    if m.stopHangs
        m.now = m.now + m.callTimeout
        return { ok: false, reason: "Timeout" }
    end if
    return { ok: true, value: invalid }
end function

' One markPlayed: recorded, then answered.
function TestServerMarkPlayed(itemId as string) as object
    m.calls.push({ kind: "played", atMs: m.now, item: itemId, posMs: 0#, paused: false, failed: false })
    return { ok: true, value: invalid }
end function

' Handles `event` unless a Close already ended the run: the host stops pumping once handle returns false.
sub TestPost(rig as object, event as object)
    if rig.ended then return
    if not ReportWorkerHandle(rig.worker, event) then rig.ended = true
end sub

' Advances the virtual time to `ms`: every timer tick due on the way is handled at its own time, then `now` is `ms`.
sub TestAt(rig as object, ms as double)
    while true
        at = ReportWorkerNextTickAt(rig.worker)
        if at = invalid then exit while
        if at > ms then exit while
        if rig.ended then exit while
        rig.now = at
        TestPost(rig, { type: "Tick", visitId: ReportWorkerOpenVisitId(rig.worker), at: at, fromTimer: true })
    end while
    rig.now = ms
end sub

' The viewer began sitting `id`.
sub TestSitting(rig as object, id as integer)
    TestPost(rig, { type: "Sitting", id: id, at: rig.now })
end sub

' The viewer tuned to item `item`, the block of channel c1 that started at `blockStartMs`, from media position
' `fromMs`; its runtime is `runtime` (invalid when unknown).
sub TestVisit(rig as object, sittingId as integer, item as string, blockStartMs as double, runtime as dynamic, fromMs as double)
    key = { channelId: "c1", blockStartMs: blockStartMs, itemId: item }
    target = { itemId: item, sourceId: "s1", playSessionId: "p1", playMethod: "DirectPlay", runtime: runtime }
    TestPost(rig, { type: "Visit", sittingId: sittingId, key: key, target: target, fromMs: fromMs, at: rig.now })
end sub

sub TestLeave(rig as object)
    TestPost(rig, { type: "Leave", at: rig.now })
end sub

' A stall with no position of its own: the derived one stands.
sub TestStall(rig as object)
    TestPost(rig, { type: "Stall", at: rig.now, positionMs: invalid })
end sub

' A resume with no position of its own: play goes on from where it stopped.
sub TestResumed(rig as object)
    TestPost(rig, { type: "Resumed", at: rig.now, fromMs: invalid })
end sub

' The viewer paused; `positionMs` is the player's exact position when known.
sub TestPaused(rig as object, positionMs as dynamic)
    TestPost(rig, { type: "Paused", positionMs: positionMs, at: rig.now })
end sub

' The viewer played on again.
sub TestUnpaused(rig as object)
    TestPost(rig, { type: "Unpaused", at: rig.now })
end sub

' A seek began; `positionMs` is the player's exact position just before it when known.
sub TestSeeking(rig as object, positionMs as dynamic)
    TestPost(rig, { type: "Seeking", positionMs: positionMs, at: rig.now })
end sub

' The seek is done at `toMs`.
sub TestSeeked(rig as object, toMs as double)
    TestPost(rig, { type: "Seeked", toMs: toMs, at: rig.now })
end sub

' A snapshot from an earlier screen stop is seeded into the ledger.
sub TestSeed(rig as object, held as object)
    TestPost(rig, { type: "Seed", snapshot: held, at: rig.now })
end sub

sub TestClose(rig as object)
    TestPost(rig, { type: "Close", at: rig.now })
end sub

' The setup of the paused tests: a reported visit (resume point 7 s, Playing at 30 s) with the viewer at 45 s.
sub TestPlaying(rig as object)
    rig.userDataPositionMs = 7000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 45000#)
end sub

' An airing key for the ledger tests: item `itemId` in the block of `channelId` that began at `blockStartMs`.
function TestKey(itemId as string, blockStartMs as double, channelId as string) as object
    return { channelId: channelId, blockStartMs: blockStartMs, itemId: itemId }
end function

' A recorded server call, its flags at their defaults.
function TestCall(kind as string, atMs as double, item as string, posMs as double) as object
    return { kind: kind, atMs: atMs, item: item, posMs: posMs, paused: false, failed: false }
end function

' A recorded server call with its flags given (a Progress carries paused, a Stopped carries failed).
function TestFlagCall(kind as string, atMs as double, item as string, posMs as double, paused as boolean, failed as boolean) as object
    return { kind: kind, atMs: atMs, item: item, posMs: posMs, paused: paused, failed: failed }
end function

' True when two recorded calls are the same call.
function TestSameCall(got as dynamic, want as object) as boolean
    if got = invalid then return false
    return got.kind = want.kind and got.atMs = want.atMs and got.item = want.item and got.posMs = want.posMs and got.paused = want.paused and got.failed = want.failed
end function

' True when two lists of recorded calls are the same, in order.
function TestSameCalls(got as object, want as object) as boolean
    if got.Count() <> want.Count() then return false
    for i = 0 to got.Count() - 1
        if not TestSameCall(got[i], want[i]) then return false
    end for
    return true
end function

' The calls of `kind`, in order.
function TestCalls(rig as object, kind as string) as object
    out = []
    for each held in rig.calls
        if held.kind = kind then out.push(held)
    end for
    return out
end function

' The kinds of the calls made, in order.
function TestKinds(rig as object) as object
    out = []
    for each held in rig.calls
        out.push(held.kind)
    end for
    return out
end function

' True when the kinds of the calls made are exactly `want`, in order.
function TestSameKinds(rig as object, want as object) as boolean
    got = TestKinds(rig)
    if got.Count() <> want.Count() then return false
    for i = 0 to got.Count() - 1
        if got[i] <> want[i] then return false
    end for
    return true
end function

' How many calls of `kind` were made.
function TestCount(rig as object, kind as string) as integer
    n = 0
    for each held in rig.calls
        if held.kind = kind then n = n + 1
    end for
    return n
end function

' True when no call of `kind` was made.
function TestNone(rig as object, kind as string) as boolean
    return TestCount(rig, kind) = 0
end function

' The calls of `kind` whose paused flag is set, in order.
function TestPausedProgresses(rig as object) as object
    out = []
    for each held in rig.calls
        if held.kind = "progress" and held.paused then out.push(held)
    end for
    return out
end function

' True when no Progress was made at or after `atMs`.
function TestNoProgressFrom(rig as object, atMs as double) as boolean
    for each held in rig.calls
        if held.kind = "progress" and held.atMs >= atMs then return false
    end for
    return true
end function

' The last call of `kind`, or invalid.
function TestLast(rig as object, kind as string) as dynamic
    out = invalid
    for each held in rig.calls
        if held.kind = kind then out = held
    end for
    return out
end function

' The last call made, or invalid.
function TestLastCall(rig as object) as dynamic
    if rig.calls.Count() = 0 then return invalid
    return rig.calls[rig.calls.Count() - 1]
end function

' The call at `index`, or invalid.
function TestCallAt(rig as object, index as integer) as dynamic
    if index < 0 or index >= rig.calls.Count() then return invalid
    return rig.calls[index]
end function

' The item of the call at `index`, or "" when there is no such call.
function TestItemAt(rig as object, index as integer) as string
    held = TestCallAt(rig, index)
    if held = invalid then return ""
    return held.item
end function

' The only call of `kind`, or invalid when there is not exactly one (as Kotlin's `single { }`).
function TestSingle(rig as object, kind as string) as dynamic
    found = invalid
    n = 0
    for each held in rig.calls
        if held.kind = kind
            n = n + 1
            found = held
        end if
    end for
    if n <> 1 then return invalid
    return found
end function

' The position a call carries, or -1 when there is no call.
function TestPosOf(held as dynamic) as double
    if held = invalid then return -1#
    return held.posMs
end function

' The position of the only call of `kind`, or -1 when there is not exactly one.
function TestOnlyPos(rig as object, kind as string) as double
    return TestPosOf(TestSingle(rig, kind))
end function

' The positions of the start and progress calls, in order.
function TestReportedPositions(rig as object) as object
    out = []
    for each held in rig.calls
        if held.kind = "start" or held.kind = "progress" then out.push(held.posMs)
    end for
    return out
end function

' True when one of the worker's log lines is exactly `text`.
function TestHasLine(rig as object, text as string) as boolean
    for each held in rig.worker.lines
        if held = text then return true
    end for
    return false
end function

' How many of the worker's log lines are exactly `text`.
function TestLineCount(rig as object, text as string) as integer
    n = 0
    for each held in rig.worker.lines
        if held = text then n = n + 1
    end for
    return n
end function

' How many of the worker's log lines begin with `prefix`.
function TestLinePrefixCount(rig as object, prefix as string) as integer
    n = 0
    for each held in rig.worker.lines
        if Left(held, Len(prefix)) = prefix then n = n + 1
    end for
    return n
end function

' The open airing as of the rig's time, capped at `atMostMs`; invalid when none is open (a reporter's snapshot).
function TestSnapshot(rig as object, atMostMs as double) as object
    if rig.worker.published = invalid then return invalid
    return WatchOpenAiringAt(rig.worker.published, rig.now, atMostMs)
end function

' The total length of the spans an airing holds, or -1 when there is no airing.
function TestSpansLength(airing as dynamic) as double
    if airing = invalid then return -1#
    total = 0#
    for each span in airing.spans
        total = total + (span.endMs - span.startMs)
    end for
    return total
end function

' True when every span an airing holds ends at or before `atMostMs` (false when there is no airing).
function TestSpansEndBy(airing as dynamic, atMostMs as double) as boolean
    if airing = invalid then return false
    for each span in airing.spans
        if span.endMs > atMostMs then return false
    end for
    return true
end function

' The 1-based position of `needle` in `text` at or after `from`, or 0 when it is not there.
function TestFind(text as string, needle as string, from as integer) as integer
    for i = from to Len(text) - Len(needle) + 1
        if Mid(text, i, Len(needle)) = needle then return i
    end for
    return 0
end function

' `text` split on `sep` (no String.Split to lean on).
function TestSplit(text as string, sep as string) as object
    parts = []
    if sep = "" then return parts
    at = 1
    while true
        found = TestFind(text, sep, at)
        if found = 0
            parts.push(Mid(text, at))
            exit while
        end if
        if found > at
            parts.push(Mid(text, at, found - at))
        else
            parts.push("")
        end if
        at = found + Len(sep)
    end while
    return parts
end function

' `text` is one or more lowercase letters.
function TestLowerAlpha(text as string) as boolean
    if Len(text) = 0 then return false
    for i = 1 to Len(text)
        c = Mid(text, i, 1)
        if c < "a" or c > "z" then return false
    end for
    return true
end function

' `text` is one or more lowercase letters or digits.
function TestLowerAlnum(text as string) as boolean
    if Len(text) = 0 then return false
    for i = 1 to Len(text)
        c = Mid(text, i, 1)
        if (c < "a" or c > "z") and (c < "0" or c > "9") then return false
    end for
    return true
end function

' True when every part of `parts` from `from` on reads `name=value`, both lowercase.
function TestLogParts(parts as object, from as integer) as boolean
    for i = from to parts.Count() - 1
        halves = TestSplit(parts[i], "=")
        if halves.Count() <> 2 then return false
        if not TestLowerAlpha(halves[0]) then return false
        if not TestLowerAlnum(halves[1]) then return false
    end for
    return true
end function

' True when `text` reads `report <kind>`, with only `name=value` pairs after it.
function TestLogLine(text as string) as boolean
    parts = TestSplit(text, " ")
    if parts.Count() < 2 then return false
    if parts[0] <> "report" then return false
    kind = parts[1]
    if kind <> "start" and kind <> "progress" and kind <> "stop" and kind <> "played" and kind <> "error"
        return false
    end if
    return TestLogParts(parts, 2)
end function

' paused check-ins carry isPaused at the safe position
sub pausedCheckInsCarryIsPausedAtTheSafePosition()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 60000#)
    check("pausedCheckInsCarryIsPaused: the paused check-in", TestSameCall(TestLastCall(rig), TestFlagCall("progress", 60000#, "a", 7000#, true, false)))
    check("pausedCheckInsCarryIsPaused: the Playing at the safe position", TestSameCall(TestSingle(rig, "start"), TestCall("start", 30000#, "a", 7000#)))
end sub

' paused check-ins stop at pauseReportMax
sub pausedCheckInsStopAtPauseReportMax()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 345000#)
    check("pausedCheckInsStopAtPauseReportMax: ten paused check-ins", TestPausedProgresses(rig).Count() = 10)
    TestAt(rig, 945000#)
    check("pausedCheckInsStopAtPauseReportMax: no check-in after the silence", TestCount(rig, "progress") = 10)
    check("pausedCheckInsStopAtPauseReportMax: the silence line", TestLineCount(rig, "report silent afterMs=315000") = 1)
    check("pausedCheckInsStopAtPauseReportMax: one silence line", TestLinePrefixCount(rig, "report silent") = 1)
end sub

' play after the silence sends a fresh Playing at once
sub playAfterTheSilenceSendsAFreshPlayingAtOnce()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 465000#)
    before = rig.calls.Count()
    TestUnpaused(rig)
    TestAt(rig, 465000#)
    check("playAfterTheSilence: the fresh Playing at once", TestSameCall(TestCallAt(rig, before), TestCall("start", 465000#, "a", 7000#)))
    check("playAfterTheSilence: one more call", rig.calls.Count() = before + 1)
    TestAt(rig, 510000#)
    check("playAfterTheSilence: the first check-in after", TestSameCall(TestCallAt(rig, before + 1), TestCall("progress", 480000#, "a", 7000#)))
    check("playAfterTheSilence: the second check-in after", TestSameCall(TestCallAt(rig, before + 2), TestCall("progress", 510000#, "a", 7000#)))
    check("playAfterTheSilence: no further calls", rig.calls.Count() = before + 3)
end sub

' play within the window sends no second Playing
sub playWithinTheWindowSendsNoSecondPlaying()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 165000#)
    TestUnpaused(rig)
    TestAt(rig, 195000#)
    last = TestLastCall(rig)
    check("playWithinTheWindow: one Playing", TestCount(rig, "start") = 1)
    check("playWithinTheWindow: the last check-in in the window", TestSameCall(last, TestCall("progress", 180000#, "a", 7000#)))
    check("playWithinTheWindow: the last call not paused", last.paused = false)
end sub

' a pause before the first Playing sends nothing until play
sub aPauseBeforeTheFirstPlayingSendsNothingUntilPlay()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataPositionMs = 7000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 10000#)
    TestPaused(rig, invalid)
    TestAt(rig, 600000#)
    check("aPauseBeforeTheFirstPlaying: nothing while paused", rig.calls.Count() = 0)
    TestUnpaused(rig)
    TestAt(rig, 629999#)
    check("aPauseBeforeTheFirstPlaying: still nothing", rig.calls.Count() = 0)
    TestAt(rig, 630000#)
    check("aPauseBeforeTheFirstPlaying: userdata then Playing", TestSameKinds(rig, ["userdata", "start"]))
    check("aPauseBeforeTheFirstPlaying: the Playing", TestSameCall(TestLastCall(rig), TestCall("start", 630000#, "a", 7000#)))
end sub

' leave after the silence still sends a failed Stopped
sub leaveAfterTheSilenceStillSendsAFailedStop()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 465000#)
    TestLeave(rig)
    TestAt(rig, 470000#)
    check("leaveAfterTheSilence: the failed Stopped", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 465000#, "a", 7000#, false, true)))
    check("leaveAfterTheSilence: no check-in after the silence", TestNoProgressFrom(rig, 360000#))
end sub

' a leave after a failed fresh Playing still sends a failed Stopped
sub aLeaveAfterAFailedFreshPlayingStillSendsAFailedStop()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 465000#)
    rig.startResult = { ok: false, reason: "Timeout" }
    TestUnpaused(rig)
    TestAt(rig, 465000#)
    check("aLeaveAfterAFailedFreshPlaying: the Playing", TestSameCall(TestLastCall(rig), TestCall("start", 465000#, "a", 7000#)))
    TestLeave(rig)
    TestAt(rig, 470000#)
    check("aLeaveAfterAFailedFreshPlaying: the failed Stopped", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 465000#, "a", 7000#, false, true)))
end sub

' a pause after a failed fresh Playing sends nothing until play
sub aPauseAfterAFailedFreshPlayingSendsNothingUntilPlay()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 465000#)
    rig.startResult = { ok: false, reason: "Timeout" }
    TestUnpaused(rig)
    TestAt(rig, 465000#)
    TestPaused(rig, invalid)
    before = rig.calls.Count()
    TestAt(rig, 900000#)
    check("aPauseAfterAFailedFreshPlaying: nothing while paused", rig.calls.Count() = before)
    rig.startResult = invalid
    TestUnpaused(rig)
    TestAt(rig, 900000#)
    check("aPauseAfterAFailedFreshPlaying: the fresh Playing", TestSameCall(TestLastCall(rig), TestCall("start", 900000#, "a", 7000#)))
end sub

' a paused check-in logs only labels and numbers
sub aPausedCheckInLogsOnlyLabelsAndNumbers()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    TestAt(rig, 60000#)
    check("aPausedCheckInLogsOnlyLabelsAndNumbers: the log line", TestHasLine(rig, "report progress paused=1 pos=7000"))
end sub

' a session error still halts while paused
sub aSessionErrorStillHaltsWhilePaused()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPlaying(rig)
    TestPaused(rig, invalid)
    rig.progressResult = { ok: false, reason: "SessionExpired" }
    TestAt(rig, 60000#)
    TestAt(rig, 300000#)
    check("aSessionErrorStillHaltsWhilePaused: one check-in", TestCount(rig, "progress") = 1)
end sub

' a seek or a pause with no visit is ignored
sub aSeekOrAPauseWithNoVisitIsIgnored()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestPaused(rig, invalid)
    TestSeeking(rig, invalid)
    TestSeeked(rig, 1000#)
    TestUnpaused(rig)
    TestAt(rig, 100000#)
    check("aSeekOrAPauseWithNoVisitIsIgnored", rig.calls.Count() = 0)
end sub

' a snapshot taken before the pause is handled never counts past the place
sub aSnapshotTakenBeforeThePauseIsHandledNeverCountsPastThePlace()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 600000#)
    ' Paused at media 10:00; the screen keeps running while the pause is queued behind it.
    TestPaused(rig, 600000#)
    rig.now = 900000#
    place = 600000#
    snapshot = TestSnapshot(rig, place)
    check("aSnapshotTakenBeforeThePause: a snapshot", snapshot <> invalid)
    check("aSnapshotTakenBeforeThePause: never past the place", TestSpansLength(snapshot) <= place)
    check("aSnapshotTakenBeforeThePause: no span past the place", TestSpansEndBy(snapshot, place))
end sub

' a leave then a visit to another airing sends Stopped for the first then Playing for the second
sub aLeaveThenAVisitToAnotherAiringSendsStoppedForTheFirstThenPlayingForTheSecond()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 31000#)
    TestLeave(rig)
    TestAt(rig, 32000#)
    TestVisit(rig, 1, "b", 1#, invalid, 0#)
    TestAt(rig, 32000#)
    check("aLeaveThenAVisit: the calls", TestSameKinds(rig, ["userdata", "start", "stopped", "userdata", "start"]))
    check("aLeaveThenAVisit: the first airing", TestItemAt(rig, 2) = "a")
    check("aLeaveThenAVisit: the second airing", TestItemAt(rig, 4) = "b")
end sub

' a leave sends Stopped at once
sub aLeaveSendsStoppedAtOnce()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 31000#)
    TestLeave(rig)
    TestAt(rig, 31000#)
    check("aLeaveSendsStoppedAtOnce: the Stopped", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 31000#, "a", 0#, false, true)))
end sub

' a call that throws is logged and the next tick still reports
sub aCallThatThrowsIsLoggedAndTheNextTickStillReports()
    m.tests = m.tests + 1
    rig = TestRig({})
    ' The first user data read throws: an invalid answer is what the worker logs as an exception.
    rig.userDataQueue.push(invalid)
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    TestAt(rig, 60000#)
    check("aCallThatThrows: the exception logged", TestHasLine(rig, "report error kind=exception"))
    check("aCallThatThrows: the Playing on the next tick", TestSameCall(TestSingle(rig, "start"), TestCall("start", 60000#, "a", 0#)))
end sub

' dwell is what is left of startAfter since the sitting began
sub dwellIsWhatIsLeftOfStartAfterSinceTheSittingBegan()
    m.tests = m.tests + 1
    ledger = WatchLedgerNew(ReportingConfigNew(invalid))
    t0 = 0#
    WatchLedgerSittingStarted(ledger, 1, t0)
    check("dwellIsWhatIsLeft: at the sitting", WatchLedgerDwell(ledger, 1, t0) = 30000#)
    check("dwellIsWhatIsLeft: twenty seconds in", WatchLedgerDwell(ledger, 1, t0 + 20000#) = 10000#)
    check("dwellIsWhatIsLeft: at the threshold", WatchLedgerDwell(ledger, 1, t0 + 30000#) = 0#)
    check("dwellIsWhatIsLeft: well past it", WatchLedgerDwell(ledger, 1, t0 + 90000#) = 0#)
    check("dwellIsWhatIsLeft: another sitting", WatchLedgerDwell(ledger, 2, t0 + 90000#) = 30000#)
end sub

' entering a later block of a channel drops its earlier blocks
sub enteringALaterBlockOfAChannelDropsItsEarlierBlocks()
    m.tests = m.tests + 1
    ledger = WatchLedgerNew(ReportingConfigNew(invalid))
    t0 = 0#
    WatchLedgerEnter(ledger, TestKey("a", 0#, "c1"), t0, 0#)
    WatchLedgerEnter(ledger, TestKey("a", 0#, "c2"), t0, 0#)
    check("enteringALaterBlock: two airings", WatchLedgerSize(ledger) = 2)
    WatchLedgerEnter(ledger, TestKey("b", 1#, "c1"), t0, 0#)
    check("enteringALaterBlock: still two airings", WatchLedgerSize(ledger) = 2)
    check("enteringALaterBlock: the earlier block dropped", WatchLedgerWatched(ledger, TestKey("a", 0#, "c1"), t0) = 0#)
end sub

' the ledger never holds more than its cap
sub theLedgerNeverHoldsMoreThanItsCap()
    m.tests = m.tests + 1
    ledger = WatchLedgerNew(ReportingConfigNew(invalid))
    t0 = 0#
    for i = 0 to WatchLedgerMaxEntries() + 50 - 1
        WatchLedgerEnter(ledger, TestKey("a", 0#, "c" + i.toStr()), t0, 0#)
    end for
    check("theLedgerNeverHoldsMoreThanItsCap", WatchLedgerSize(ledger) = WatchLedgerMaxEntries())
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.tests = 0
    pausedCheckInsCarryIsPausedAtTheSafePosition()
    pausedCheckInsStopAtPauseReportMax()
    playAfterTheSilenceSendsAFreshPlayingAtOnce()
    playWithinTheWindowSendsNoSecondPlaying()
    aPauseBeforeTheFirstPlayingSendsNothingUntilPlay()
    leaveAfterTheSilenceStillSendsAFailedStop()
    aLeaveAfterAFailedFreshPlayingStillSendsAFailedStop()
    aPauseAfterAFailedFreshPlayingSendsNothingUntilPlay()
    aPausedCheckInLogsOnlyLabelsAndNumbers()
    aSessionErrorStillHaltsWhilePaused()
    aSeekOrAPauseWithNoVisitIsIgnored()
    aSnapshotTakenBeforeThePauseIsHandledNeverCountsPastThePlace()
    aLeaveThenAVisitToAnotherAiringSendsStoppedForTheFirstThenPlayingForTheSecond()
    aLeaveSendsStoppedAtOnce()
    aCallThatThrowsIsLoggedAndTheNextTickStillReports()
    dwellIsWhatIsLeftOfStartAfterSinceTheSittingBegan()
    enteringALaterBlockOfAChannelDropsItsEarlierBlocks()
    theLedgerNeverHoldsMoreThanItsCap()
    print "TESTS ReportWorkerPausedTest " + m.tests.toStr()
    ' not ported: closeAndJoin sends the final Stopped even when the scope is cancelled right after (Kotlin scopes/cancellation)
    ' not ported: closeAndJoin cuts a hung call at its limit (an asynchronous job waiting on a hung call)
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
