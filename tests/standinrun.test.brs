' Headless tests of source/playback/StandInLay.bs and StandInRun.bs (Roku item 6, 6c-4): how a pick is laid over its dead block, where a viewer joins it, and the run of stand-ins for a dead
' block (Fire's DeadItems.fillIn, BuiltInScheduleSource.standInsOf and BuiltInScheduleSourceStandInTest at REFERENCE_COMMIT). Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function hourMs() as double
    return 3600000#
end function

function itemOf(n as integer, runtimeMs as double) as object
    return { id: "item" + n.toStr(), runtimeMs: runtimeMs }
end function

function idsOf(pieces as object) as string
    out = ""
    for each piece in pieces
        out = out + piece.id + ","
    end for
    return out
end function

' The block of the tests: 10:00 to 12:30 of a made-up day, 2.5 hours, and its start as the sitting's time.
function blockStart() as double
    return 1760000000000#
end function

function blockEnd() as double
    return blockStart() + 2.5# * hourMs()
end function

' A run asking with request 1 at the block's start; the answer of a pick of three one-hour items.
function runOf() as object
    return StandInRunNew("starter:test", blockStart(), blockEnd(), "dead", blockStart(), 1)
end function

function answerOf(requestId as integer) as object
    return { requestId: requestId, ok: true, items: [itemOf(1, hourMs()), itemOf(2, hourMs()), itemOf(3, hourMs())] }
end function

sub Main()
    m.total = 0
    m.failed = 0
    start = blockStart()
    finish = blockEnd()

    ' ---- StandInLay: from the block's start, clipped to its end, contiguous (BuiltInScheduleSourceStandInTest.standInsCoverTheBlockFromItsStart) ----
    pieces = StandInLay([itemOf(1, hourMs()), itemOf(2, hourMs()), itemOf(3, hourMs())], start, finish)
    check("three one-hour items cover a two and a half hour block with three pieces", pieces.count() = 3)
    check("the first piece starts at the block's start", pieces[0].startMs = start)
    check("the last is clipped to the block's end", pieces[2].endMs = finish and pieces[2].endMs - pieces[2].startMs = 1800000#)
    contiguous = true
    for i = 1 to pieces.count() - 1
        if pieces[i].startMs <> pieces[i - 1].endMs
            contiguous = false
        end if
    end for
    check("each piece starts where the one before ended", contiguous)
    check("a piece names the block it fills", pieces[0].forBlockStartMs = start and pieces[2].forBlockStartMs = start)
    check("a whole item is a piece of its runtime", pieces[1].endMs - pieces[1].startMs = hourMs() and pieces[0].id = "item1")
    check("the items beyond the block's end are not laid", idsOf(StandInLay([itemOf(1, hourMs()), itemOf(2, hourMs()), itemOf(3, hourMs())], start, start + 2# * hourMs())) = "item1,item2,")
    check("an item longer than the block is one clipped piece", StandInLay([itemOf(1, 5# * hourMs())], start, finish)[0].endMs = finish)
    check("no items lay nothing", StandInLay([], start, finish).count() = 0)
    check("an empty block lays nothing", StandInLay([itemOf(1, hourMs())], start, start).count() = 0)

    ' ---- StandInPieceAt: a piece holds its start and not its end ----
    check("the block's start is at the first piece's position 0", StandInPieceAt(pieces, start).positionMs = 0# and StandInPieceAt(pieces, start).piece.id = "item1")
    mid = StandInPieceAt(pieces, start + hourMs() + 600000#)
    check("a time inside a piece joins it that far in", mid.piece.id = "item2" and mid.positionMs = 600000#)
    check("a piece's end belongs to the next piece", StandInPieceAt(pieces, start + hourMs()).piece.id = "item2" and StandInPieceAt(pieces, start + hourMs()).positionMs = 0#)
    check("the block's end is in no piece", StandInPieceAt(pieces, finish) = invalid)
    check("a time before the block is in no piece", StandInPieceAt(pieces, start - 1#) = invalid)
    check("no pieces hold nothing", StandInPieceAt([], start) = invalid)
    check("a pick that ran out leaves the rest of the block without a piece", StandInPieceAt(StandInLay([itemOf(1, hourMs())], start, finish), start + 2# * hourMs()) = invalid)

    ' ---- the numbers ----
    check("two stand-ins may fail for one dead block (Fire's standInAttempts)", StandInAttempts() = 2)
    check("the give-up is Roku's own five minutes, in one place", StandInGiveUpMs() = 300000#)

    ' ---- the request ----
    cover = runOf()
    request = StandInRunRequest(cover)
    check("the request asks for the whole dead block, only", request.requestId = 1 and request.channelId = "starter:test" and MsPartsJoin(request.blockStartHi, request.blockStartLo) = start and MsPartsJoin(request.lengthHi, request.lengthLo) = 2.5# * hourMs() and request.only = true)
    check("the dead item is excluded from the start", request.exclude.count() = 1 and request.exclude[0] = "dead")
    request.exclude.push("x")
    check("the request's list is its own (a change to it is not the run's)", cover.exclude.count() = 1)
    check("a dead item that is not text is no exclusion", StandInRunNew("c", start, finish, invalid, start, 1).exclude.count() = 0)
    check("a new run is asking", cover.status = "asking" and cover.failures = 0 and cover.askedAtMs = start)

    ' ---- the answer: stale ones are ignored, the good one joins the piece on at the clock ----
    check("an answer for another request is ignored", StandInRunOnAnswer(cover, answerOf(2), start).kind = "ignore" and cover.status = "asking")
    check("an answer with request id 0 is ignored", StandInRunOnAnswer(cover, answerOf(0), start).kind = "ignore" and cover.status = "asking")
    check("an answer with no id is ignored", StandInRunOnAnswer(cover, { ok: true, items: [] }, start).kind = "ignore")
    check("an answer that is not an object is ignored", StandInRunOnAnswer(cover, invalid, start).kind = "ignore" and StandInRunOnAnswer(cover, "x", start).kind = "ignore")
    joinAt = start + hourMs() + 300000#
    play = StandInRunOnAnswer(cover, answerOf(1), joinAt)
    check("the answer joins the piece on at the sitting's time, that far in", play.kind = "play" and play.piece.id = "item2" and play.positionMs = 300000# and cover.status = "playing")
    check("a second answer to the same request is ignored (the run is playing)", StandInRunOnAnswer(cover, answerOf(1), joinAt).kind = "ignore")

    ' ---- a piece that ends by itself goes on to the next ----
    following = StandInRunOnPieceOver(cover, start + 2# * hourMs(), false, 2)
    check("a piece that reached its end goes on to the next at its start", following.kind = "play" and following.piece.id = "item3" and following.positionMs = 0# and cover.failures = 0)
    over = StandInRunOnPieceOver(cover, finish, false, 2)
    check("the last piece's end is the end of the block", over.kind = "done" and cover.status = "done")
    check("a step after done is ignored", StandInRunOnPieceOver(cover, finish, true, 3).kind = "ignore" and StandInRunOnDeadline(cover, finish).kind = "ignore")

    ' ---- a failed piece is excluded and the pick asked again; two failures and the ident card holds ----
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start + 600000#)
    again = StandInRunOnPieceOver(cover, start + 1200000#, true, 2)
    check("a failed piece asks again", again.kind = "ask" and cover.status = "asking" and cover.failures = 1 and cover.requestId = 2)
    check("the new request excludes the dead item and the failed piece", again.request.requestId = 2 and again.request.exclude.count() = 2 and again.request.exclude[1] = "item1" and again.request.only = true)
    check("the new request is for the whole block again", MsPartsJoin(again.request.blockStartHi, again.request.blockStartLo) = start and MsPartsJoin(again.request.lengthHi, again.request.lengthLo) = 2.5# * hourMs())
    check("the old pick's answer is now stale", StandInRunOnAnswer(cover, answerOf(1), start + 1300000#).kind = "ignore")
    second = StandInRunOnAnswer(cover, { requestId: 2, ok: true, items: [itemOf(4, hourMs()), itemOf(5, hourMs()), itemOf(6, hourMs())] }, start + 1300000#)
    check("the new answer joins at the clock", second.kind = "play" and second.piece.id = "item4" and second.positionMs = 1300000#)
    ident = StandInRunOnPieceOver(cover, start + 1400000#, true, 3)
    check("the second failure holds the ident card (Fire's two attempts)", ident.kind = "ident" and cover.status = "ident" and cover.failures = 2)
    check("nothing more is asked, and a late answer is ignored", StandInRunOnAnswer(cover, answerOf(3), start + 1500000#).kind = "ignore" and StandInRunOnPieceOver(cover, start + 1500000#, true, 4).kind = "ignore")

    ' ---- the end of the block, no stand-in, the pick running out ----
    cover = runOf()
    check("a failure once the block is over is done, not another ask", StandInRunOnPieceOver(StandInRunWithPlaying(), finish, true, 2).kind = "done")
    cover = runOf()
    check("ok false is no stand-in: the ident card holds", StandInRunOnAnswer(cover, { requestId: 1, ok: false, items: [] }, start).kind = "ident" and cover.status = "ident")
    cover = runOf()
    check("an answer with no items list is no stand-in", StandInRunOnAnswer(cover, { requestId: 1, ok: true }, start).kind = "ident")
    cover = runOf()
    check("an answer after the block is over is done", StandInRunOnAnswer(cover, answerOf(1), finish).kind = "done" and cover.status = "done")
    cover = runOf()
    check("a pick that ran out leaves the clock without a piece: the ident card", StandInRunOnAnswer(cover, { requestId: 1, ok: true, items: [itemOf(1, hourMs())] }, start + 2# * hourMs()).kind = "ident")
    cover = runOf()
    StandInRunOnAnswer(cover, { requestId: 1, ok: true, items: [itemOf(1, hourMs())] }, start + 600000#)
    check("a piece that ends where the pick ran out holds the ident card", StandInRunOnPieceOver(cover, start + hourMs(), false, 2).kind = "ident")

    ' ---- the deadline: the timer is authoritative (StandInRunOnDeadline is its firing), then the ident card, and the block is not asked again ----
    cover = runOf()
    check("the wait running out holds the ident card, whatever the sitting clock says", StandInRunOnDeadline(cover, start + 1000#).kind = "ident" and cover.status = "ident")
    check("a late answer after the give-up is ignored", StandInRunOnAnswer(cover, answerOf(1), start + 301000#).kind = "ignore" and cover.status = "ident")
    cover = runOf()
    check("the block's end ends the wait as done", StandInRunOnDeadline(cover, finish).kind = "done")
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start)
    check("a deadline while playing is ignored", StandInRunOnDeadline(cover, start + 900000#).kind = "ignore" and cover.status = "playing")
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start + 100000#)
    reasked = StandInRunOnPieceOver(cover, start + 400000#, true, 2)
    check("a re-ask is asking again, so a later firing of the (re-armed) timer gives up", reasked.kind = "ask" and StandInRunOnDeadline(cover, start + 400001#).kind = "ident")

    ' ---- an answer fits only the request the run waits on (a stale one is never held) ----
    cover = runOf()
    check("the answer of the current request fits", StandInRunAnswerFits(cover, answerOf(1)))
    check("another request's, id 0, a missing or a text id, and not an object do not fit", not StandInRunAnswerFits(cover, answerOf(2)) and not StandInRunAnswerFits(cover, answerOf(0)) and not StandInRunAnswerFits(cover, { ok: true, items: [] }) and not StandInRunAnswerFits(cover, { requestId: "1", ok: true, items: [] }) and not StandInRunAnswerFits(cover, invalid) and not StandInRunAnswerFits(cover, "x"))
    StandInRunOnAnswer(cover, answerOf(1), start)
    check("nothing fits once the run is playing", not StandInRunAnswerFits(cover, answerOf(1)))
    cover = runOf()
    check("a re-asked run takes only the new id", StandInRunOnAnswer(cover, answerOf(1), start).kind = "play" and StandInRunOnPieceOver(cover, start + 600000#, true, 4).kind = "ask" and not StandInRunAnswerFits(cover, answerOf(1)) and StandInRunAnswerFits(cover, answerOf(4)))

    ' ---- a piece that ends inside the early margin is not replayed (the join is at its end or later) ----
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start + 600000#)
    gone = StandInRunOnPieceOver(cover, start + hourMs() - 500#, false, 2)
    check("a finish 500 ms before the slot's end goes on to the next piece, from its start", gone.kind = "play" and gone.piece.id = "item2" and gone.positionMs = 0#)
    cover = StandInRunNew("c", start, start + 90000#, "dead", start, 1)
    StandInRunOnAnswer(cover, { requestId: 1, ok: true, items: [itemOf(1, 60000#), itemOf(2, 30000#)] }, start + 1000#)
    shortOne = StandInRunOnPieceOver(cover, start + 59000#, false, 2)
    check("a piece shorter than the margin's neighbour is never picked twice", shortOne.kind = "play" and shortOne.piece.id = "item2" and shortOne.positionMs = 0#)
    cover = StandInRunNew("c", start, start + 90000#, "dead", start, 1)
    StandInRunOnAnswer(cover, { requestId: 1, ok: true, items: [itemOf(1, 90000#)] }, start + 1000#)
    check("the last piece finishing a moment early is the block's end, not a replay", StandInRunOnPieceOver(cover, start + 89000#, false, 2).kind = "done")

    ' ---- the send step: the scene's tick sends when the task can take it, waits otherwise, sends again when it was lost; no lineup result is needed ----
    cover = runOf()
    check("a fresh request is sent to an idle task", StandInRunSendStep(cover, "stop", start) = "send" and StandInRunSendStep(cover, "init", start) = "send")
    check("a fresh request waits while the task runs (another block's pick, or a build)", StandInRunSendStep(cover, "run", start) = "wait")
    StandInRunMarkSent(cover, start)
    check("a sent request is in flight", StandInRunInFlight(cover))
    check("a sent request waits while the task runs, and for the grace after it was sent", StandInRunSendStep(cover, "run", start + 60000#) = "wait" and StandInRunSendStep(cover, "stop", start + 2999#) = "wait")
    check("a sent request the idle task has not answered after the grace is sent again", StandInRunSendStep(cover, "stop", start + 3000#) = "send")
    check("the grace is three seconds", StandInSentGraceMs() = 3000#)
    check("only a run that is asking sends", StandInRunSendStep(StandInRunNew("c", start, finish, "d", start, 1), "stop", start) = "send")
    StandInRunOnAnswer(cover, answerOf(1), start + 5000#)
    check("a run that is playing sends nothing and is not in flight", StandInRunSendStep(cover, "stop", start + 9000#) = "none" and not StandInRunInFlight(cover))
    check("no run is not in flight", not StandInRunInFlight(invalid))
    cover = runOf()
    StandInRunMarkSent(cover, start)
    StandInRunOnAnswer(cover, answerOf(1), start)
    StandInRunOnPieceOver(cover, start + 600000#, true, 2)
    check("a re-ask is a fresh request: not sent yet, so it is sent to an idle task", not cover.sent and StandInRunSendStep(cover, "stop", start + 700000#) = "send")
    check("a request is sent to the task at once after another block's answer left it idle (case A: B waits for A's pick)", StandInRunSendStep(runOf(), "run", start) = "wait" and StandInRunSendStep(runOf(), "stop", start) = "send")

    ' ---- a piece that ends early is a failed piece (Fire's Held.Ended); one that ends at its slot's end is not ----
    check("the early-end margin is two seconds, in one place", StandInEarlyEndMs() = 2000#)
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start + 600000#)
    pieceEnd = start + hourMs()
    check("a finish well before the slot's end is early", StandInRunPieceEndedEarly(cover, pieceEnd - 2001#) and StandInRunPieceEndedEarly(cover, start + 700000#))
    check("a finish within two seconds of the slot's end, at it or after it is not early", not StandInRunPieceEndedEarly(cover, pieceEnd - 2000#) and not StandInRunPieceEndedEarly(cover, pieceEnd) and not StandInRunPieceEndedEarly(cover, pieceEnd + 5000#))
    check("a run that is not playing a piece ends none early", not StandInRunPieceEndedEarly(runOf(), start) and not StandInRunPieceEndedEarly(StandInRunNew("c", start, finish, "d", start, 1), 0#))

    ' ---- only a session's own lineup asks for stand-ins ----
    check("a session with a session and time left asks", StandInRunWanted("session", true, finish, start))
    check("the made-up library, the demo and no mode never ask", not StandInRunWanted("synthetic", true, finish, start) and not StandInRunWanted("standin", true, finish, start) and not StandInRunWanted("", true, finish, start))
    check("no session, no block end, or a block that is over never ask", not StandInRunWanted("session", false, finish, start) and not StandInRunWanted("session", true, invalid, start) and not StandInRunWanted("session", true, finish, finish) and not StandInRunWanted("session", true, finish, finish + 1#))

    ' ---- a block that is over settles the run at once: no request outlives it, nothing stays in flight ----
    cover = runOf()
    StandInRunMarkSent(cover, start)
    check("before the block's end the run goes on", StandInRunBlockOver(cover, finish - 1#).kind = "ignore" and StandInRunInFlight(cover))
    check("at the block's end an asking run is done, and no longer in flight or sending", StandInRunBlockOver(cover, finish).kind = "done" and cover.status = "done" and not StandInRunInFlight(cover) and StandInRunSendStep(cover, "stop", start + 99999#) = "none")
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), start)
    check("a run that is playing is not settled by the block-over check (the piece and the block timer end it)", StandInRunBlockOver(cover, finish + 1#).kind = "ignore" and cover.status = "playing")
    check("a done or ident run ignores it", StandInRunBlockOver(StandInRunWithIdent(), finish + 1#).kind = "ignore")

    ' ---- a duplicate or a second answer: the same id twice is the same answer, a held one is only replaced by a fitting one ----
    cover = runOf()
    check("a second answer of the same id still fits while the run is asking (the scene holds the later equal one)", StandInRunAnswerFits(cover, answerOf(1)) and StandInRunAnswerFits(cover, answerOf(1)))
    StandInRunOnAnswer(cover, answerOf(1), start)
    check("once applied, a duplicate of it is ignored and changes nothing", StandInRunOnAnswer(cover, answerOf(1), start + 1000#).kind = "ignore" and cover.status = "playing" and cover.piece.id = "item1")
    cover = runOf()
    check("an answer of another id never replaces the one the run waits on", not StandInRunAnswerFits(cover, answerOf(7)) and StandInRunAnswerFits(cover, answerOf(1)))

    ' ---- ask now or wait ----
    check("a request is sent when the task is idle", StandInAskNow("stop") = "send" and StandInAskNow("init") = "send")
    check("a request waits while the task runs a build", StandInAskNow("run") = "park")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' A run that is playing its first piece, joined at the block's start.
function StandInRunWithPlaying() as object
    cover = runOf()
    StandInRunOnAnswer(cover, answerOf(1), blockStart())
    return cover
end function

function StandInRunWithIdent() as object
    cover = runOf()
    StandInRunOnDeadline(cover, blockStart() + 1000#)
    return cover
end function
