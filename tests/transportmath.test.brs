' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore

' Headless test for src/source/playback/TransportMath.bs, the port of the Kotlin Transport.kt (`TransportMath`,
' `returnTo` and `TransportView`) and StepSettle.kt, one to one. Every Kotlin @Test becomes a block of check(...) calls
' named after it, so each test reads as its arithmetic: TestT0 is the clock origin (T0) and TestMinutes(n) is n media
' or wall minutes. Prints one FAIL line per failed check, a TESTS line (the test subs that ran) and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The clock origin of the Kotlin tests (T0: 1_800_000_000_000 ms).
function TestT0() as double
    return 1800000000000#
end function

' `minutes` media or wall minutes as milliseconds (the Kotlin `minutes * MIN`).
function TestMinutes(minutes as double) as double
    return minutes * 60000#
end function

' A program block airing from wall minute `startMin` to `endMin`, its media starting at `mediaStartMin`.
function TestBlock(startMin as double, endMin as double, mediaStartMin as double) as object
    return {
        startMs: TestT0() + TestMinutes(startMin),
        endMs: TestT0() + TestMinutes(endMin),
        itemId: "item",
        mediaStartOffsetMs: TestMinutes(mediaStartMin)
    }
end function

' The block of the Kotlin tests (`program(0, 60, 1)`): a program on air from the origin to minute 60, media from 0.
function TestProgram() as object
    return TestBlock(0#, 60#, 0#)
end function

' A paused place: channel c1, `block`, media position `mediaMs`.
function TestPlace(block as object, mediaMs as double) as object
    return { channelId: "c1", block: block, mediaMs: mediaMs }
end function

' True when `place` is a place on `block` at media `mediaMs` of channel c1.
function TestSamePlace(place as dynamic, block as object, mediaMs as double) as boolean
    if place = invalid
        return false
    end if
    if place.channelId <> "c1"
        return false
    end if
    if place.mediaMs <> mediaMs
        return false
    end if
    return place.block.startMs = block.startMs
end function

' The transport view of the Kotlin TransportViewTest: 10 minutes into a block that started 15 minutes before the
' origin, nothing drifting.
function TestView(paused as boolean, seeking as boolean) as object
    return {
        paused: paused,
        seeking: seeking,
        seekable: true,
        visible: true,
        mediaMs: TestMinutes(10#),
        targetMs: invalid,
        asOfMs: TestT0(),
        blockStartMs: TestT0() - TestMinutes(15#),
        inPointMs: 0#,
        cutMs: TestMinutes(60#),
        driftMs: 0#
    }
end function

' The step settle over the stock defaults: settle 400 ms (LiveTimings.flipSettle), fallback 1000 ms
' (LiveTimings.flipReleaseFallback).
function TestStepSettle() as object
    return StepSettleNew(400#, 1000#)
end function

' True when `target` is the settled place { toMs, live } with the given `toMs` and `live`.
function TestSameTarget(target as dynamic, toMs as double, live as boolean) as boolean
    if target = invalid
        return false
    end if
    if target.toMs <> toMs
        return false
    end if
    return target.live = live
end function

' The place arithmetic of pause and seek (spec 20, ADR-0021): all in media milliseconds.

sub backClampsAtTheInPoint()
    m.tests = m.tests + 1
    block = TestProgram()
    inPoint = TransportInPointMs(block)
    check("backClampsAtTheInPoint: back before the in-point clamps to it", TransportBack(inPoint - 5000#, inPoint) = inPoint)
    check("backClampsAtTheInPoint: back inside the block steps back", TransportBack(inPoint + 5000#, inPoint) = inPoint + 5000#)
end sub

sub backIsTheBlockStartNotTheJoinPoint()
    m.tests = m.tests + 1
    block = TestProgram()
    ' The viewer joined 30 minutes in, but back goes to the block's start (media 0), not to where they joined.
    joinedAt = TransportLiveMs(block, TestT0() + TestMinutes(30#))
    check("backIsTheBlockStartNotTheJoinPoint: the join is 30 minutes in", joinedAt = TestMinutes(30#))
    check("backIsTheBlockStartNotTheJoinPoint: back from there goes to the block start", TransportBack(joinedAt - TestMinutes(10#) - TestMinutes(30#), TransportInPointMs(block)) = 0#)
    check("backIsTheBlockStartNotTheJoinPoint: back below zero clamps at the block start", TransportBack(0# - TestMinutes(10#), TransportInPointMs(block)) = 0#)
end sub

sub aheadClampsAtTheLesserOfLiveAndCut()
    m.tests = m.tests + 1
    check("aheadClampsAtTheLesserOfLiveAndCut: ahead past live stops at live", TransportAhead(TestMinutes(25#), TestMinutes(20#), TestMinutes(60#)) = TestMinutes(20#))
    check("aheadClampsAtTheLesserOfLiveAndCut: ahead past the cut stops at the cut", TransportAhead(TestMinutes(70#), TestMinutes(80#), TestMinutes(60#)) = TestMinutes(60#))
    check("aheadClampsAtTheLesserOfLiveAndCut: ahead inside both is unchanged", TransportAhead(TestMinutes(10#), TestMinutes(20#), TestMinutes(60#)) = TestMinutes(10#))
end sub

sub reachesLiveOnlyWhenTheLiveClampHits()
    m.tests = m.tests + 1
    check("reachesLiveOnlyWhenTheLiveClampHits: past live", TransportReachesLive(TestMinutes(25#), TestMinutes(20#), TestMinutes(60#)))
    check("reachesLiveOnlyWhenTheLiveClampHits: exactly live", TransportReachesLive(TestMinutes(20#), TestMinutes(20#), TestMinutes(60#)))
    check("reachesLiveOnlyWhenTheLiveClampHits: short of live", not TransportReachesLive(TestMinutes(10#), TestMinutes(20#), TestMinutes(60#)))
    ' The block has ended: live is past the cut, so the clamp is the cut and it is not live.
    check("reachesLiveOnlyWhenTheLiveClampHits: live past the cut", not TransportReachesLive(TestMinutes(70#), TestMinutes(80#), TestMinutes(60#)))
end sub

sub behindIsNeverNegative()
    m.tests = m.tests + 1
    check("behindIsNeverNegative: behind", TransportBehindMs(20000#, 15000#) = 5000#)
    check("behindIsNeverNegative: never negative", TransportBehindMs(15000#, 20000#) = 0#)
end sub

sub liveIsNotCappedAtTheCut()
    m.tests = m.tests + 1
    block = TestProgram()
    check("liveIsNotCappedAtTheCut: the cut", TransportCutMs(block) = TestMinutes(60#))
    check("liveIsNotCappedAtTheCut: live past the cut", TransportLiveMs(block, TestT0() + TestMinutes(75#)) = TestMinutes(75#))
end sub

sub aSplitItemsInPointIsItsMediaStart()
    m.tests = m.tests + 1
    split = TestBlock(0#, 30#, 40#)
    check("aSplitItemsInPointIsItsMediaStart: the in-point", TransportInPointMs(split) = TestMinutes(40#))
    check("aSplitItemsInPointIsItsMediaStart: the cut", TransportCutMs(split) = TestMinutes(70#))
end sub

' The return rules (ADR-0021, amendment to ADR-0017, 2): a fresh sitting at the clock time, no drift.

sub aPlaceWhoseBlockHasNotStartedIsDropped()
    m.tests = m.tests + 1
    ' Paused in a sitting running 5 minutes ahead, on a block that starts at minute 60; back at minute 58.
    later = TestBlock(60#, 120#, 0#)
    check("aPlaceWhoseBlockHasNotStartedIsDropped", TransportReturnTo(TestPlace(later, TestMinutes(1#)), TestT0() + TestMinutes(58#)) = invalid)
end sub

sub aPlaceAheadOfLiveIsClampedToLive()
    m.tests = m.tests + 1
    block = TestProgram()
    place = TestPlace(block, TestMinutes(25#))
    check("aPlaceAheadOfLiveIsClampedToLive", TestSamePlace(TransportReturnTo(place, TestT0() + TestMinutes(20#)), block, TestMinutes(20#)))
end sub

sub aPlaceInAnEndedBlockIsKeptBehind()
    m.tests = m.tests + 1
    block = TestProgram()
    place = TestPlace(block, TestMinutes(50#))
    check("aPlaceInAnEndedBlockIsKeptBehind: an ended block keeps the place", TestSamePlace(TransportReturnTo(place, TestT0() + TestMinutes(90#)), block, TestMinutes(50#)))
    ' Behind on a block still on air is kept too.
    behind = TestPlace(block, TestMinutes(10#))
    check("aPlaceInAnEndedBlockIsKeptBehind: behind on air is kept too", TestSamePlace(TransportReturnTo(behind, TestT0() + TestMinutes(30#)), block, TestMinutes(10#)))
end sub

sub aPlaceAtTheCutIsDropped()
    m.tests = m.tests + 1
    block = TestProgram()
    check("aPlaceAtTheCutIsDropped: at the cut", TransportReturnTo(TestPlace(block, TestMinutes(60#)), TestT0() + TestMinutes(90#)) = invalid)
    check("aPlaceAtTheCutIsDropped: past the cut", TransportReturnTo(TestPlace(block, TestMinutes(61#)), TestT0() + TestMinutes(90#)) = invalid)
end sub

' The "N min behind" the transport strip shows is TransportViewBehindMs read at the clock's time (spec 20).

sub behindGrowsWhilePausedAndHoldsWhilePlayingBehind()
    m.tests = m.tests + 1
    ' At T0 live is 15 min into the block and the picture sits at 10 min: 5 min behind.
    paused = TestView(true, false)
    check("behindGrowsWhilePausedAndHoldsWhilePlayingBehind: five behind while paused", TransportViewBehindMs(paused, TestT0()) = TestMinutes(5#))
    check("behindGrowsWhilePausedAndHoldsWhilePlayingBehind: ten behind five minutes on", TransportViewBehindMs(paused, TestT0() + TestMinutes(5#)) = TestMinutes(10#))
    playing = TestView(false, false)
    check("behindGrowsWhilePausedAndHoldsWhilePlayingBehind: five behind while playing", TransportViewBehindMs(playing, TestT0()) = TestMinutes(5#))
    check("behindGrowsWhilePausedAndHoldsWhilePlayingBehind: still five behind five minutes on", TransportViewBehindMs(playing, TestT0() + TestMinutes(5#)) = TestMinutes(5#))
end sub

sub behindHoldsStillWhileSeekingAndIsNeverNegative()
    m.tests = m.tests + 1
    seeking = TestView(false, true)
    check("behindHoldsStillWhileSeekingAndIsNeverNegative: holds still while seeking", TransportViewBehindMs(seeking, TestT0() + TestMinutes(5#)) = TestMinutes(10#))
    check("behindHoldsStillWhileSeekingAndIsNeverNegative: never negative", TransportViewBehindMs(TestView(true, false), TestT0() - TestMinutes(20#)) = 0#)
end sub

' The Back and Ahead settle (spec 20): the flip's rule (#430, R55) on a clock the test moves.

sub whileTheKeyIsDownOnlyTheReleaseFallbackSettles()
    m.tests = m.tests + 1
    settle = TestStepSettle()
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: the press steps", StepSettleKey(settle, 0#, 0#))
    StepSettleAim(settle, -10000#, false)
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: the fallback is due at one second", settle.dueAtMs = 1000#)
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: not due at 999 ms", not StepSettleIsDue(settle, 999#))
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: due at 1000 ms", StepSettleIsDue(settle, 1000#))
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: the settled target", TestSameTarget(StepSettleTake(settle), -10000#, false))
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: the deadline is cleared", settle.dueAtMs = invalid)
    check("whileTheKeyIsDownOnlyTheReleaseFallbackSettles: the target is cleared", settle.target = invalid)
end sub

sub aTapSettlesFlipSettleAfterItsPress()
    m.tests = m.tests + 1
    settle = TestStepSettle()
    StepSettleKey(settle, 0#, 0#)
    StepSettleAim(settle, 5#, true)
    check("aTapSettlesFlipSettleAfterItsPress: not released at 100 ms", not StepSettleReleased(settle, 100#))
    check("aTapSettlesFlipSettleAfterItsPress: due at a flip settle after the press", settle.dueAtMs = 400#)
    check("aTapSettlesFlipSettleAfterItsPress: not due at 399 ms", not StepSettleIsDue(settle, 399#))
    check("aTapSettlesFlipSettleAfterItsPress: due at 400 ms", StepSettleIsDue(settle, 400#))
    check("aTapSettlesFlipSettleAfterItsPress: the settled target", TestSameTarget(StepSettleTake(settle), 5#, true))
end sub

' not ported: aRepeatPutsTheFallbackOffEvenWhenItDoesNotStep (no key repeats on Roku)
' not ported: aReleaseLongAfterTheLastRepeatSettlesAtOnce (no key repeats on Roku)

sub aStrayReleaseDoesNothing()
    m.tests = m.tests + 1
    settle = TestStepSettle()
    check("aStrayReleaseDoesNothing: the release does nothing", not StepSettleReleased(settle, 0#))
    check("aStrayReleaseDoesNothing: nothing waits", settle.dueAtMs = invalid)
end sub

' not ported: repeatsStepAtTheFlipPace (no key repeats on Roku)
' not ported: aRepeatWithNoKeyTimeStepsOnTheClock (no key repeats on Roku)

sub dropGivesBackThePendingTargetAndClearsTheDeadline()
    m.tests = m.tests + 1
    settle = TestStepSettle()
    StepSettleKey(settle, 0#, 0#)
    StepSettleAim(settle, 7#, false)
    check("dropGivesBackThePendingTargetAndClearsTheDeadline: the dropped target", TestSameTarget(StepSettleDrop(settle), 7#, false))
    check("dropGivesBackThePendingTargetAndClearsTheDeadline: the deadline is cleared", settle.dueAtMs = invalid)
    check("dropGivesBackThePendingTargetAndClearsTheDeadline: nothing left to drop", StepSettleDrop(settle) = invalid)
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.tests = 0
    backClampsAtTheInPoint()
    backIsTheBlockStartNotTheJoinPoint()
    aheadClampsAtTheLesserOfLiveAndCut()
    reachesLiveOnlyWhenTheLiveClampHits()
    behindIsNeverNegative()
    liveIsNotCappedAtTheCut()
    aSplitItemsInPointIsItsMediaStart()
    aPlaceWhoseBlockHasNotStartedIsDropped()
    aPlaceAheadOfLiveIsClampedToLive()
    aPlaceInAnEndedBlockIsKeptBehind()
    aPlaceAtTheCutIsDropped()
    behindGrowsWhilePausedAndHoldsWhilePlayingBehind()
    behindHoldsStillWhileSeekingAndIsNeverNegative()
    whileTheKeyIsDownOnlyTheReleaseFallbackSettles()
    aTapSettlesFlipSettleAfterItsPress()
    aStrayReleaseDoesNothing()
    dropGivesBackThePendingTargetAndClearsTheDeadline()
    print "TESTS TransportMathTest " + m.tests.toStr()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
