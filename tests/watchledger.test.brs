' Headless test for src/source/playback/WatchLedger.bs, the port of the Vega OS port's watchLedger.ts and its test
' watchLedger.test.ts (themselves ported from the Kotlin), one to one. Every `it(...)` of the TypeScript becomes a
' `sub` of `check(...)` calls named after it, so each test reads as its interval table: `TestMin` is the wall time
' from a zero origin, `TestMedia` the media time. Prints one FAIL line per failed check, a TESTS line (the test subs
' that ran) and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The wall time of `minutes` wall minutes from the zero origin.
function TestMin(minutes as integer) as double
    return 0# + minutes * 60000#
end function

' The media time of `minutes` media minutes.
function TestMedia(minutes as double) as double
    return minutes * 60000#
end function

' The airing of item "a" of channel c1, the block that started at the origin.
function TestKeyA() as object
    return { channelId: "c1", blockStartMs: 0#, itemId: "a" }
end function

' The airing of item "b" of channel c1, the block that started at the origin.
function TestKeyB() as object
    return { channelId: "c1", blockStartMs: 0#, itemId: "b" }
end function

' A ledger over the stock reporting config.
function TestLedger() as object
    return WatchLedgerNew(ReportingConfigNew({}))
end function

' Enters `key` at wall minute `atMin`, from media minute `fromMin`.
sub TestEnterAt(ledger as object, key as object, atMin as integer, fromMin as double)
    WatchLedgerEnter(ledger, key, TestMin(atMin), TestMedia(fromMin))
end sub

' True when `spans` are exactly the start/end pairs of `expected`, in order.
function TestSameSpans(spans as object, expected as object) as boolean
    if spans.Count() <> expected.Count()
        return false
    end if
    for i = 0 to spans.Count() - 1
        if spans[i].startMs <> expected[i].startMs
            return false
        end if
        if spans[i].endMs <> expected[i].endMs
            return false
        end if
    end for
    return true
end function

' live viewing counts wall time as before
sub liveViewingCountsWallTimeAsBefore()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 30#)
    WatchLedgerLeave(l, TestMin(10))
    check("liveViewingCountsWallTimeAsBefore", WatchLedgerWatched(l, TestKeyA(), TestMin(10)) = 10# * 60000#)
end sub

' the open interval counts up to now
sub theOpenIntervalCountsUpToNow()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 30#)
    check("theOpenIntervalCountsUpToNow", WatchLedgerWatched(l, TestKeyA(), TestMin(4)) = 4# * 60000#)
end sub

' rewatching after going back counts once
sub rewatchingAfterGoingBackCountsOnce()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(10), invalid)
    WatchLedgerSeeked(l, TestMin(10), TestMedia(8#))
    WatchLedgerLeave(l, TestMin(14))
    check("rewatchingAfterGoingBackCountsOnce", WatchLedgerWatched(l, TestKeyA(), TestMin(14)) = 12# * 60000#)
end sub

' skipping ahead counts nothing
sub skippingAheadCountsNothing()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(1), invalid)
    WatchLedgerSeeked(l, TestMin(1), TestMedia(6#))
    WatchLedgerLeave(l, TestMin(2))
    check("skippingAheadCountsNothing", WatchLedgerWatched(l, TestKeyA(), TestMin(2)) = 2# * 60000#)
end sub

' a seeks rebuffer counts nothing
sub aSeeksRebufferCountsNothing()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(5), invalid)
    WatchLedgerSeeked(l, TestMin(7), TestMedia(8#))
    WatchLedgerLeave(l, TestMin(10))
    check("aSeeksRebufferCountsNothing", WatchLedgerWatched(l, TestKeyA(), TestMin(10)) = 8# * 60000#)
end sub

' a seek back over watched time closes at the players own position so it counts once
sub aSeekBackOverWatchedTimeClosesAtThePlayersOwnPositionSoItCountsOnce()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    ' The player runs 2 s behind the derived position: at minute 10 it is at 9:58, and the seek closes there.
    WatchLedgerSeeking(l, TestMin(10), TestMedia(10#) - 2000#)
    WatchLedgerSeeked(l, TestMin(10), TestMedia(8#))
    WatchLedgerLeave(l, TestMin(11))
    ' 0 to 9:58, then 8:00 to 9:00 again, already watched: never the 2 s the player had not reached.
    check("aSeekBackOverWatchedTimeClosesAtThePlayersOwnPositionSoItCountsOnce", WatchLedgerWatched(l, TestKeyA(), TestMin(11)) = 10# * 60000# - 2000#)
end sub

' exact stop positions win over derived ones
sub exactStopPositionsWinOverDerivedOnes()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerStall(l, TestMin(10), TestMedia(9#))
    WatchLedgerResumed(l, TestMin(11), invalid)
    WatchLedgerLeave(l, TestMin(12))
    check("exactStopPositionsWinOverDerivedOnes: the resumed airing stops at the exact position", WatchLedgerWatched(l, TestKeyA(), TestMin(12)) = 10# * 60000#)

    p = TestLedger()
    TestEnterAt(p, TestKeyA(), 0, 0#)
    WatchLedgerPause(p, TestMin(5), TestMedia(4.5))
    check("exactStopPositionsWinOverDerivedOnes: the pause counts up to the exact position", WatchLedgerWatched(p, TestKeyA(), TestMin(5)) = 4.5# * 60000#)
    WatchLedgerUnpause(p, TestMin(6))
    WatchLedgerLeave(p, TestMin(7))
    check("exactStopPositionsWinOverDerivedOnes: and on from there", WatchLedgerWatched(p, TestKeyA(), TestMin(7)) = 5.5# * 60000#)
end sub

' a pause counts nothing
sub aPauseCountsNothing()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerPause(l, TestMin(5), invalid)
    WatchLedgerUnpause(l, TestMin(15))
    WatchLedgerLeave(l, TestMin(20))
    check("aPauseCountsNothing", WatchLedgerWatched(l, TestKeyA(), TestMin(20)) = 10# * 60000#)
end sub

' a stall resumed while paused counts nothing
sub aStallResumedWhilePausedCountsNothing()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerPause(l, TestMin(5), invalid)
    WatchLedgerStall(l, TestMin(6), invalid)
    WatchLedgerResumed(l, TestMin(7), invalid)
    WatchLedgerLeave(l, TestMin(20))
    check("aStallResumedWhilePausedCountsNothing", WatchLedgerWatched(l, TestKeyA(), TestMin(20)) = 5# * 60000#)
end sub

' a retry at the place counts the gap as nothing
sub aRetryAtThePlaceCountsTheGapAsNothing()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerStall(l, TestMin(5), invalid)
    WatchLedgerResumed(l, TestMin(6), TestMedia(5#))
    WatchLedgerLeave(l, TestMin(10))
    check("aRetryAtThePlaceCountsTheGapAsNothing", WatchLedgerWatched(l, TestKeyA(), TestMin(10)) = 9# * 60000#)
end sub

' flipping away and back unites the intervals
sub flippingAwayAndBackUnitesTheIntervals()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 10#)
    TestEnterAt(l, TestKeyB(), 5, 0#)
    TestEnterAt(l, TestKeyA(), 10, 12#)
    WatchLedgerLeave(l, TestMin(15))
    check("flippingAwayAndBackUnitesTheIntervals", WatchLedgerWatched(l, TestKeyA(), TestMin(15)) = 7# * 60000#)
end sub

' mark is due on the union
sub markIsDueOnTheUnion()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(10), invalid)
    WatchLedgerSeeked(l, TestMin(10), 0#)
    WatchLedgerSeeking(l, TestMin(20), invalid)
    WatchLedgerSeeked(l, TestMin(20), 0#)
    check("markIsDueOnTheUnion: ten minutes watched", WatchLedgerWatched(l, TestKeyA(), TestMin(30)) = 10# * 60000#)
    check("markIsDueOnTheUnion: not due at ten", WatchLedgerMarkDue(l, TestKeyA(), 20# * 60000#, TestMin(30)) = false)
    check("markIsDueOnTheUnion: eighteen minutes watched", WatchLedgerWatched(l, TestKeyA(), TestMin(38)) = 18# * 60000#)
    check("markIsDueOnTheUnion: due at eighteen", WatchLedgerMarkDue(l, TestKeyA(), 20# * 60000#, TestMin(38)) = true)
end sub

' intervals are clipped at zero
sub intervalsAreClippedAtZero()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(1), invalid)
    WatchLedgerSeeked(l, TestMin(1), -5000#)
    WatchLedgerLeave(l, TestMin(2))
    check("intervalsAreClippedAtZero", WatchLedgerWatched(l, TestKeyA(), TestMin(2)) = 1# * 60000#)
end sub

' an exact position below where the span began drops the span and never over-counts
sub anExactPositionBelowWhereTheSpanBeganDropsTheSpanAndNeverOverCounts()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 30#)
    WatchLedgerStall(l, TestMin(5), TestMedia(20#))
    WatchLedgerLeave(l, TestMin(6))
    check("anExactPositionBelowWhereTheSpanBeganDropsTheSpanAndNeverOverCounts", WatchLedgerWatched(l, TestKeyA(), TestMin(6)) = 0#)
end sub

' a seek during a pause counts only the time played before and after
sub aSeekDuringAPauseCountsOnlyTheTimePlayedBeforeAndAfter()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerPause(l, TestMin(4), TestMedia(4#))
    WatchLedgerSeeking(l, TestMin(5), invalid)
    WatchLedgerSeeked(l, TestMin(6), TestMedia(1#))
    WatchLedgerUnpause(l, TestMin(7))
    WatchLedgerLeave(l, TestMin(10))
    ' 0-4 before the pause, then 1-4 again after the seek and the unpause: all already watched, so 4 in all.
    check("aSeekDuringAPauseCountsOnlyTheTimePlayedBeforeAndAfter", WatchLedgerWatched(l, TestKeyA(), TestMin(10)) = 4# * 60000#)
end sub

' a stall during a seek then resumed runs from where the seek landed
sub aStallDuringASeekThenResumedRunsFromWhereTheSeekLanded()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(2), invalid)
    WatchLedgerStall(l, TestMin(3), invalid)
    WatchLedgerSeeked(l, TestMin(4), TestMedia(1#))
    WatchLedgerResumed(l, TestMin(5), invalid)
    WatchLedgerLeave(l, TestMin(8))
    ' 0-2 before the seek, then 1-4 once the stall is over: 1-2 is already watched, so 4 in all.
    check("aStallDuringASeekThenResumedRunsFromWhereTheSeekLanded", WatchLedgerWatched(l, TestKeyA(), TestMin(8)) = 4# * 60000#)
end sub

' anExactPositionAheadOfTheDerivedOneIsClamped
sub anExactPositionAheadOfTheDerivedOneIsClamped()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerStall(l, TestMin(5), TestMedia(7#))
    WatchLedgerLeave(l, TestMin(6))
    ' Never over-count: the player cannot have played more than the wall time since the span began.
    check("anExactPositionAheadOfTheDerivedOneIsClamped", WatchLedgerWatched(l, TestKeyA(), TestMin(6)) = 5# * 60000#)
end sub

' A kept place carries its airing's watched time across a screen stop (spec 20, ADR-0021 5).

' aSnapshotClosesTheOpenInterval
sub aSnapshotClosesTheOpenInterval()
    m.tests = m.tests + 1
    l = TestLedger()
    TestEnterAt(l, TestKeyA(), 0, 0#)
    WatchLedgerSeeking(l, TestMin(4), invalid)
    WatchLedgerSeeked(l, TestMin(4), TestMedia(10#))
    snap = WatchLedgerSnapshot(l, TestKeyA(), TestMin(7))
    spans = [{ startMs: 0#, endMs: TestMedia(4#) }, { startMs: TestMedia(10#), endMs: TestMedia(13#) }]
    spansOk = false
    markOk = false
    keyOk = false
    if snap <> invalid
        spansOk = TestSameSpans(snap.spans, spans)
        markOk = (snap.marked = false)
        keyOk = (WatchLedgerKeyId(snap.key) = WatchLedgerKeyId(TestKeyA()))
    end if
    check("aSnapshotClosesTheOpenInterval: the key", keyOk)
    check("aSnapshotClosesTheOpenInterval: the spans", spansOk)
    check("aSnapshotClosesTheOpenInterval: the mark", markOk)
    ' The snapshot is a copy: the ledger runs on as it was.
    check("aSnapshotClosesTheOpenInterval: the ledger runs on", WatchLedgerWatched(l, TestKeyA(), TestMin(10)) = 10# * 60000#)
    check("aSnapshotClosesTheOpenInterval: another airing has no snapshot", WatchLedgerSnapshot(l, TestKeyB(), TestMin(7)) = invalid)
end sub

' aSeedIsUnitedWithLaterViewing
sub aSeedIsUnitedWithLaterViewing()
    m.tests = m.tests + 1
    l = TestLedger()
    spans = [{ startMs: 0#, endMs: TestMedia(10#) }]
    WatchLedgerSeed(l, { key: TestKeyA(), spans: spans, marked: false })
    TestEnterAt(l, TestKeyA(), 0, 10#)
    WatchLedgerLeave(l, TestMin(5))
    check("aSeedIsUnitedWithLaterViewing", WatchLedgerWatched(l, TestKeyA(), TestMin(5)) = 15# * 60000#)
end sub

' aSeededMarkIsKept
sub aSeededMarkIsKept()
    m.tests = m.tests + 1
    l = TestLedger()
    spans = [{ startMs: 0#, endMs: TestMedia(30#) }]
    WatchLedgerSeed(l, { key: TestKeyA(), spans: spans, marked: true })
    check("aSeededMarkIsKept: the mark is kept", WatchLedgerIsMarked(l, TestKeyA()) = true)
    check("aSeededMarkIsKept: never due", WatchLedgerMarkDue(l, TestKeyA(), 30# * 60000#, TestMin(0)) = false)
    snap = WatchLedgerSnapshot(l, TestKeyA(), TestMin(0))
    marked = false
    if snap <> invalid
        marked = snap.marked
    end if
    check("aSeededMarkIsKept: the snapshot keeps it", marked = true)
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.tests = 0
    liveViewingCountsWallTimeAsBefore()
    theOpenIntervalCountsUpToNow()
    rewatchingAfterGoingBackCountsOnce()
    skippingAheadCountsNothing()
    aSeeksRebufferCountsNothing()
    aSeekBackOverWatchedTimeClosesAtThePlayersOwnPositionSoItCountsOnce()
    exactStopPositionsWinOverDerivedOnes()
    aPauseCountsNothing()
    aStallResumedWhilePausedCountsNothing()
    aRetryAtThePlaceCountsTheGapAsNothing()
    flippingAwayAndBackUnitesTheIntervals()
    markIsDueOnTheUnion()
    intervalsAreClippedAtZero()
    anExactPositionBelowWhereTheSpanBeganDropsTheSpanAndNeverOverCounts()
    aSeekDuringAPauseCountsOnlyTheTimePlayedBeforeAndAfter()
    aStallDuringASeekThenResumedRunsFromWhereTheSeekLanded()
    anExactPositionAheadOfTheDerivedOneIsClamped()
    aSnapshotClosesTheOpenInterval()
    aSeedIsUnitedWithLaterViewing()
    aSeededMarkIsKept()
    print "TESTS WatchLedgerTest " + m.tests.toStr()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
