' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore

' Headless test for src/source/playback/ReportWorker.bs, the port of the Vega OS port's reportWorker.ts and
' reportCalls.ts and of its playbackReporter.test.ts. Every `it(...)` of the TypeScript becomes a `sub` of `check(...)`
' calls named after it, so each test reads as its call list and its times.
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

' One userdata call: the queued failure when there is one, else the configured item state.
function TestServerUserData(itemId as string) as object
    m.calls.push({ kind: "userdata", atMs: m.now, item: itemId, posMs: 0#, paused: false, failed: false })
    if m.userDataQueue.Count() > 0
        result = m.userDataQueue[0]
        m.userDataQueue.Delete(0)
        return result
    end if
    return { ok: true, value: { positionMs: m.userDataPositionMs, played: m.userDataPlayed } }
end function

' One Playing: recorded, then answered.
function TestServerReportStart(report as object) as object
    m.calls.push({ kind: "start", atMs: m.now, item: report.itemId, posMs: report.positionMs, paused: report.isPaused, failed: false })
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

sub TestClose(rig as object)
    TestPost(rig, { type: "Close", at: rig.now })
end sub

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

' a fresh tune sends nothing before 30 s then userdata and Playing at the safe position and check-ins
sub aFreshTuneSendsNothingBefore30sThenUserdataAndPlayingAndCheckIns()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataPositionMs = 7000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 29999#)
    check("aFreshTune: nothing before 30 s", rig.calls.Count() = 0)
    TestAt(rig, 30000#)
    check("aFreshTune: userdata then Playing", TestSameKinds(rig, ["userdata", "start"]))
    check("aFreshTune: Playing at the safe position", TestSameCall(TestLast(rig, "start"), TestCall("start", 30000#, "a", 7000#)))
    TestAt(rig, 60000#)
    TestAt(rig, 90000#)
    check("aFreshTune: the check-ins", TestSameCalls(TestCalls(rig, "progress"), [TestCall("progress", 60000#, "a", 7000#), TestCall("progress", 90000#, "a", 7000#)]))
    TestAt(rig, 91000#)
    TestLeave(rig)
    TestAt(rig, 93000#)
    check("aFreshTune: the Stopped at the leave", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 91000#, "a", 7000#, false, true)))
end sub

' an unwatched item reports position 0
sub anUnwatchedItemReportsPosition0()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    check("anUnwatchedItemReportsPosition0", TestOnlyPos(rig, "start") = 0#)
end sub

' a played item reports position 0 even with a resume point
sub aPlayedItemReportsPosition0EvenWithAResumePoint()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataPositionMs = 9000#
    rig.userDataPlayed = true
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    check("aPlayedItemReportsPosition0EvenWithAResumePoint", TestOnlyPos(rig, "start") = 0#)
end sub

' a settled sitting reports the next airing at once
sub aSettledSittingReportsTheNextAiringAtOnce()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 31000#)
    TestLeave(rig)
    TestVisit(rig, 1, "b", 1#, invalid, 0#)
    TestAt(rig, 31000#)
    check("aSettledSitting: the calls", TestSameKinds(rig, ["userdata", "start", "stopped", "userdata", "start"]))
    check("aSettledSitting: the next airing at once", TestSameCall(TestLastCall(rig), TestCall("start", 31000#, "b", 0#)))
end sub

' a retry of the same airing in the same sitting is one visit and one Playing
sub aRetryOfTheSameAiringInTheSameSittingIsOneVisitAndOnePlaying()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 10000#)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 40000#)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 70000#)
    check("aRetryOfTheSameAiring: one Playing", TestCount(rig, "start") = 1)
    check("aRetryOfTheSameAiring: one userdata", TestCount(rig, "userdata") = 1)
    check("aRetryOfTheSameAiring: one check-in", TestCount(rig, "progress") = 1)
end sub

' flipping away inside 30 s reports nothing and flipping back adds the watched time up
sub flippingAwayInside30sReportsNothingAndFlippingBackAddsTheWatchedTimeUp()
    m.tests = m.tests + 1
    rig = TestRig({ startAfter: 30000# })
    short = 100000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, short, 0#)
    TestAt(rig, 25000#)
    TestLeave(rig)
    TestAt(rig, 60000#)
    check("flippingAway: nothing inside 30 s", rig.calls.Count() = 0)

    TestSitting(rig, 2)
    ' live: the channel has moved on while the viewer was away, so this stretch of media is new
    TestVisit(rig, 2, "a", 0#, short, 60000#)
    TestAt(rig, 60000# + 64999#)
    ' 25 s + 65 s = 90 s needs the full runtime x 0.9; one millisecond short of it, nothing is marked
    check("flippingAway: one millisecond short marks nothing", TestNone(rig, "played"))
    TestAt(rig, 60000# + 65000#)
    TestLeave(rig)
    TestAt(rig, 60000# + 67000#)
    check("flippingAway: the mark", TestCount(rig, "played") = 1)
end sub

' a stall is not watched time and an open stall at leave is subtracted
sub aStallIsNotWatchedTimeAndAnOpenStallAtLeaveIsSubtracted()
    m.tests = m.tests + 1
    rig = TestRig({})
    runtime = 100000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, runtime, 0#)
    TestAt(rig, 20000#)
    TestStall(rig)
    TestAt(rig, 60000#)
    TestResumed(rig)
    TestAt(rig, 130000#)
    TestLeave(rig)
    TestAt(rig, 132000#)
    check("aStallIsNotWatchedTime: the mark at the threshold", TestCount(rig, "played") = 1)
end sub

' an open stall at leave subtracts
sub anOpenStallAtLeaveSubtracts()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, 100000#, 0#)
    TestAt(rig, 50000#)
    TestStall(rig)
    TestAt(rig, 200000#)
    TestLeave(rig)
    TestAt(rig, 202000#)
    check("anOpenStallAtLeaveSubtracts", TestNone(rig, "played"))
end sub

' at 90 percent watched the item is marked played once and later reports use position 0
sub at90PercentWatchedTheItemIsMarkedPlayedOnceAndLaterReportsUsePosition0()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataPositionMs = 11000#
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, 100000#, 0#)
    TestAt(rig, 30000#)
    TestAt(rig, 60000#)
    TestAt(rig, 90000#)
    TestAt(rig, 120000#)
    TestAt(rig, 121000#)
    TestLeave(rig)
    TestAt(rig, 123000#)
    check("at90Percent: marked played once", TestCount(rig, "played") = 1)
    positions = TestReportedPositions(rig)
    check("at90Percent: the resume point at first, then 0", positions.Count() >= 3 and positions[0] = 11000# and positions[1] = 11000# and positions[2] = 0#)
    check("at90Percent: the last check-in is at 0", TestPosOf(TestLast(rig, "progress")) = 0#)
    check("at90Percent: the Stopped", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 121000#, "a", 0#, false, true)))
end sub

' marking is gated on watched time not on a user data read
sub markingIsGatedOnWatchedTimeNotOnAUserDataRead()
    m.tests = m.tests + 1
    rig = TestRig({})
    for i = 0 to 2
        rig.userDataQueue.push({ ok: false, reason: "Unknown" })
    end for
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, 60000#, 0#)
    TestAt(rig, 60000#)
    TestLeave(rig)
    TestAt(rig, 62000#)
    check("markingIsGated: the mark", TestCount(rig, "played") = 1)
    check("markingIsGated: no Playing", TestNone(rig, "start"))
end sub

' an unknown runtime never marks played
sub anUnknownRuntimeNeverMarksPlayed()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 10# * 60000#)
    TestLeave(rig)
    TestAt(rig, 10# * 60000# + 2000#)
    check("anUnknownRuntimeNeverMarksPlayed", TestNone(rig, "played"))
end sub

' user data failing twice then succeeding starts reporting on the third tick
sub userDataFailingTwiceThenSucceedingStartsReportingOnTheThirdTick()
    m.tests = m.tests + 1
    rig = TestRig({})
    for i = 0 to 1
        rig.userDataQueue.push({ ok: false, reason: "Timeout" })
    end for
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    TestAt(rig, 60000#)
    check("userDataFailingTwice: no Playing yet", TestNone(rig, "start"))
    TestAt(rig, 90000#)
    check("userDataFailingTwice: Playing on the third tick", TestSameCall(TestLast(rig, "start"), TestCall("start", 90000#, "a", 0#)))
end sub

' user data is tried at most three times per visit
sub userDataIsTriedAtMostThreeTimesPerVisit()
    m.tests = m.tests + 1
    rig = TestRig({})
    for i = 0 to 9
        rig.userDataQueue.push({ ok: false, reason: "Timeout" })
    end for
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 300000#)
    check("userDataIsTriedAtMostThreeTimesPerVisit: three reads", TestCount(rig, "userdata") = 3)
    check("userDataIsTriedAtMostThreeTimesPerVisit: no Playing", TestNone(rig, "start"))
end sub

' a 401 stops all reporting for the run
sub a401StopsAllReportingForTheRun()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataQueue.push({ ok: false, reason: "SessionExpired" })
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    TestLeave(rig)
    TestSitting(rig, 2)
    TestVisit(rig, 2, "b", 0#, invalid, 0#)
    TestAt(rig, 200000#)
    check("a401StopsAllReportingForTheRun", TestSameKinds(rig, ["userdata"]))
end sub

' a Stopped that never returns times out at 5 s and the next Playing still goes out after it
sub aStoppedThatNeverReturnsTimesOutAt5sAndTheNextPlayingStillGoesOutAfterIt()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.stopHangs = true
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 31000#)
    TestLeave(rig)
    TestVisit(rig, 1, "b", 1#, invalid, 0#)
    TestAt(rig, 35999#)
    check("aStoppedThatNeverReturns: nothing more yet", TestSameKinds(rig, ["userdata", "start", "stopped"]))
    TestAt(rig, 36000#)
    check("aStoppedThatNeverReturns: the next Playing after it", TestSameKinds(rig, ["userdata", "start", "stopped", "userdata", "start"]))
    check("aStoppedThatNeverReturns: at its own time", TestSameCall(TestLastCall(rig), TestCall("start", 36000#, "b", 0#)))
    check("aStoppedThatNeverReturns: the timeout logged", TestHasLine(rig, "report error kind=timeout"))
end sub

' leave stall and resume keep their own timestamps behind a hung call
sub leaveStallAndResumeKeepTheirOwnTimestampsBehindAHungCall()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.progressHangs = true
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, 65500#, 0#)
    TestAt(rig, 40000#)
    TestStall(rig)
    TestAt(rig, 50000#)
    TestResumed(rig)
    TestAt(rig, 61000#)
    TestStall(rig)
    TestAt(rig, 62000#)
    TestResumed(rig)
    TestAt(rig, 70000#)
    TestLeave(rig)
    TestAt(rig, 80000#)
    ' watched = 70 - 10 - 1 = 59 s >= 0.9 x 65.5 s: judged at the events own times
    check("leaveStallAndResume: the mark", TestCount(rig, "played") = 1)
    check("leaveStallAndResume: the Stopped", TestSameCall(TestLastCall(rig), TestFlagCall("stopped", 70000#, "a", 0#, false, true)))
end sub

' a 401 of the HttpUnauthorized kind halts reporting too
sub a401OfTheHttpUnauthorizedKindHaltsReportingToo()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataQueue.push({ ok: false, reason: "HttpUnauthorized" })
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 300000#)
    check("a401OfTheHttpUnauthorizedKindHaltsReportingToo", TestSameKinds(rig, ["userdata"]))
end sub

' a 401 after Playing was sent halts check-ins and the final Stopped
sub a401AfterPlayingWasSentHaltsCheckInsAndTheFinalStopped()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.progressResult = { ok: false, reason: "SessionExpired" }
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 60000#)
    TestLeave(rig)
    TestSitting(rig, 2)
    TestVisit(rig, 2, "b", 0#, invalid, 0#)
    TestAt(rig, 300000#)
    check("a401AfterPlayingWasSent: no check-in and no Stopped", TestSameKinds(rig, ["userdata", "start", "progress"]))
end sub

' log lines carry only numbers and labels
sub logLinesCarryOnlyNumbersAndLabels()
    m.tests = m.tests + 1
    rig = TestRig({})
    rig.userDataPositionMs = 5000#
    rig.userDataQueue.push({ ok: false, reason: "Timeout" })
    TestSitting(rig, 1)
    TestVisit(rig, 1, "secret-item-id", 0#, 60000#, 0#)
    TestAt(rig, 60000#)
    TestAt(rig, 90000#)
    TestAt(rig, 120000#)
    TestLeave(rig)
    TestAt(rig, 123000#)
    lines = rig.worker.lines
    check("logLinesCarryOnlyNumbersAndLabels: some lines", lines.Count() > 0)
    shapeOk = true
    kinds = {}
    for each text in lines
        if not TestLogLine(text) then shapeOk = false
        parts = TestSplit(text, " ")
        kinds[parts[1]] = true
    end for
    check("logLinesCarryOnlyNumbersAndLabels: the shape", shapeOk)
    check("logLinesCarryOnlyNumbersAndLabels: the kinds", kinds.Count() = 5 and kinds["error"] = true and kinds["start"] = true and kinds["progress"] = true and kinds["played"] = true and kinds["stop"] = true)
end sub

' close sends the final Stopped and ignores later events
sub closeSendsTheFinalStoppedAndIgnoresLaterEvents()
    m.tests = m.tests + 1
    rig = TestRig({})
    TestSitting(rig, 1)
    TestVisit(rig, 1, "a", 0#, invalid, 0#)
    TestAt(rig, 30000#)
    TestClose(rig)
    TestAt(rig, 30000#)
    check("closeSendsTheFinalStopped: the calls", TestSameKinds(rig, ["userdata", "start", "stopped"]))
    TestVisit(rig, 1, "b", 1#, invalid, 0#)
    TestAt(rig, 200000#)
    check("closeSendsTheFinalStopped: later events ignored", rig.calls.Count() = 3)
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.tests = 0
    aFreshTuneSendsNothingBefore30sThenUserdataAndPlayingAndCheckIns()
    anUnwatchedItemReportsPosition0()
    aPlayedItemReportsPosition0EvenWithAResumePoint()
    aSettledSittingReportsTheNextAiringAtOnce()
    aRetryOfTheSameAiringInTheSameSittingIsOneVisitAndOnePlaying()
    flippingAwayInside30sReportsNothingAndFlippingBackAddsTheWatchedTimeUp()
    aStallIsNotWatchedTimeAndAnOpenStallAtLeaveIsSubtracted()
    anOpenStallAtLeaveSubtracts()
    at90PercentWatchedTheItemIsMarkedPlayedOnceAndLaterReportsUsePosition0()
    markingIsGatedOnWatchedTimeNotOnAUserDataRead()
    anUnknownRuntimeNeverMarksPlayed()
    userDataFailingTwiceThenSucceedingStartsReportingOnTheThirdTick()
    userDataIsTriedAtMostThreeTimesPerVisit()
    a401StopsAllReportingForTheRun()
    aStoppedThatNeverReturnsTimesOutAt5sAndTheNextPlayingStillGoesOutAfterIt()
    leaveStallAndResumeKeepTheirOwnTimestampsBehindAHungCall()
    a401OfTheHttpUnauthorizedKindHaltsReportingToo()
    a401AfterPlayingWasSentHaltsCheckInsAndTheFinalStopped()
    logLinesCarryOnlyNumbersAndLabels()
    closeSendsTheFinalStoppedAndIgnoresLaterEvents()
    print "TESTS ReportWorkerTest " + m.tests.toStr()
    ' not ported: leave stall and resume queued behind a hung call keep their own timestamps (needs an async queue; on Roku the scene
    ' stamps every event when it sends it, and the Task handles them in order after the call returns)
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
