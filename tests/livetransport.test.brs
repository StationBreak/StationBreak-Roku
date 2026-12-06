' Headless test for src/source/playback/LiveTransport.bs: pause, back and skip ahead on a live channel (spec 20, ADR-0021) against the
' owner's rules. A 60-minute block from T0 with media starting at 0; all times are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function t0() as double
    return 1762578000000#
end function

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function block() as object
    return { startMs: t0(), endMs: t0() + minutes(60), itemId: "aaaaaaaabbbbbbbbccccccccdddddddd", mediaStartOffsetMs: 0#, isBreak: false }
end function

function kinds(actions as object) as string
    text = ""
    for each action in actions
        text = text + action.kind + ";"
    end for
    return text
end function

sub main()
    m.total = 0
    m.failed = 0
    now = t0() + minutes(20)

    ' ---- Pause and play ----
    t = LiveTransportNew(block())
    check("a new transport is live", not LiveTransportIsBehind(t) and LiveTransportLine(t, now, invalid) = "")
    check("pause holds the picture", kinds(LiveTransportToggle(t, now, minutes(20))) = "pause;")
    check("paused is behind", LiveTransportIsBehind(t) and t.paused)
    later = now + minutes(5)
    check("the schedule runs on while paused: 5 min behind", LiveTransportBehindMs(t, later, invalid) = minutes(5))
    check("the line says paused and how far behind", LiveTransportLine(t, later, invalid) = "Paused " + Chr(183) + " 5 min behind")
    check("play carries on from the paused place", kinds(LiveTransportToggle(t, later, minutes(20))) = "resume;" and not t.paused and LiveTransportIsBehind(t))
    check("playing behind keeps the distance", LiveTransportBehindMs(t, later + minutes(1), invalid) = minutes(5))
    check("the line says behind live", LiveTransportLine(t, later, invalid) = "Behind live " + Chr(183) + " 5 min behind")

    ' ---- Back ----
    t = LiveTransportNew(block())
    LiveTransportStepKey(t, "back", now, minutes(20))
    LiveTransportStepKey(t, "back", now + 100#, minutes(20))
    check("steps wait for the release", kinds(LiveTransportTick(t, now + 200#, minutes(20))) = "")
    seek = LiveTransportStepReleased(t, now + 600#)
    check("two back presses settle into one seek 20 s back", kinds(seek) = "seek;" and seek[0].toMs = minutes(20) - 20000#)
    check("a back step puts the viewer behind", LiveTransportIsBehind(t) and not t.paused)
    t = LiveTransportNew(block())
    LiveTransportStepKey(t, "back", t0() + 5000#, 5000#)
    check("back never goes before the block's in-point", LiveTransportStepReleased(t, t0() + 6000#)[0].toMs = 0#)
    joined = block()
    joined.mediaStartOffsetMs = minutes(30)
    t = LiveTransportNew(joined)
    LiveTransportStepKey(t, "back", t0() + 1000#, minutes(30) + 1000#)
    check("back stops at the block's in-point (a split item's media start)", LiveTransportStepReleased(t, t0() + 2000#)[0].toMs = minutes(30))

    ' ---- Ahead ----
    t = LiveTransportNew(block())
    check("ahead while live does nothing", kinds(LiveTransportStepKey(t, "ahead", now, minutes(20))) = "" and t.settle.target = invalid)
    LiveTransportToggle(t, now, minutes(20))
    LiveTransportToggle(t, now + 20000#, minutes(20))
    LiveTransportStepKey(t, "ahead", now + 20000#, minutes(20))
    live = LiveTransportStepReleased(t, now + 20500#)
    check("ahead from 20 s behind reaches live: goLive", kinds(live) = "goLive;" and not LiveTransportIsBehind(t))
    t = LiveTransportNew(block())
    LiveTransportToggle(t, now, minutes(20))
    later = now + minutes(10)
    LiveTransportStepKey(t, "ahead", later, minutes(20))
    ahead = LiveTransportStepReleased(t, later + 500#)
    check("ahead from 10 min behind steps 30 s and stays paused", kinds(ahead) = "seek;" and ahead[0].toMs = minutes(20) + 30000# and t.paused)

    ' ---- Catch-up ----
    t = LiveTransportNew(block())
    LiveTransportToggle(t, now, minutes(20))
    LiveTransportToggle(t, now + minutes(5), minutes(20))
    check("before the cut: nothing", kinds(LiveTransportTick(t, t0() + minutes(60), minutes(55))) = "")
    check("a behind play that reaches the block's cut catches up", kinds(LiveTransportTick(t, t0() + minutes(65), minutes(60))) = "catchUp;")
    t = LiveTransportNew(block())
    LiveTransportToggle(t, now, minutes(20))
    check("a paused place past its slot waits for Play", kinds(LiveTransportTick(t, t0() + minutes(90), invalid)) = "")
    check("live never catches up by itself", kinds(LiveTransportTick(LiveTransportNew(block()), t0() + minutes(59), minutes(59))) = "")

    ' ---- A slate has no media ----
    slate = { startMs: t0(), endMs: t0() + minutes(30), itemId: invalid, mediaStartOffsetMs: 0# }
    t = LiveTransportNew(slate)
    check("a slate block has in-point and cut 0", TransportInPointMs(slate) = 0# and TransportCutMs(slate) = 0#)
    check("not behind is no line", LiveTransportLine(invalid, now, invalid) = "")

    ' Left and Right scrub while PAUSED, as Fire (OverlayKeys.kt: "paused with none [overlay up], they are the transport's"; Select plays). While live or behind and playing they are not the transport's.
    scrubNow = t0() + minutes(30)
    scrubLive = LiveTransportNew(block())
    check("scrub: live, Left is not a scrub (it is the last channel)", LiveTransportScrubDirection(scrubLive, "left") = invalid and LiveTransportScrubDirection(scrubLive, "right") = invalid)
    LiveTransportToggle(scrubLive, scrubNow, minutes(30))
    check("scrub: paused, Left steps back and Right steps ahead", LiveTransportScrubDirection(scrubLive, "left") = "back" and LiveTransportScrubDirection(scrubLive, "right") = "ahead")
    check("scrub: paused, no other key is a scrub", LiveTransportScrubDirection(scrubLive, "up") = invalid and LiveTransportScrubDirection(scrubLive, "OK") = invalid and LiveTransportScrubDirection(scrubLive, "rewind") = invalid and LiveTransportScrubDirection(scrubLive, "") = invalid)
    check("scrub: paused, Select plays", LiveTransportOkPlays(scrubLive))
    LiveTransportToggle(scrubLive, scrubNow + 1000#, minutes(30))
    check("scrub: playing behind live, Left and Right are not the transport's and Select is not play", LiveTransportScrubDirection(scrubLive, "left") = invalid and LiveTransportScrubDirection(scrubLive, "right") = invalid and not LiveTransportOkPlays(scrubLive))
    check("scrub: no transport is no scrub", LiveTransportScrubDirection(invalid, "left") = invalid and not LiveTransportOkPlays(invalid) and LiveTransportScrubDirection({}, "left") = invalid)
    ' The steps the keys ask for are the same steps the media keys take: ten seconds back, thirty ahead, settled on the release.
    steps = LiveTransportNew(block())
    LiveTransportToggle(steps, scrubNow, minutes(30))
    LiveTransportStepKey(steps, LiveTransportScrubDirection(steps, "left"), scrubNow + 100#, minutes(30))
    check("scrub: Left from a pause aims ten seconds back", steps.settle.target <> invalid and steps.settle.target.toMs = minutes(30) - 10000#)
    LiveTransportStepKey(steps, LiveTransportScrubDirection(steps, "right"), scrubNow + 200#, minutes(30))
    check("scrub: Right then steps ahead from the same aim, clamped at live (ten seconds back and thirty ahead is past live)", steps.settle.target.toMs = minutes(30) + 200#)
    steps2 = LiveTransportNew(block())
    LiveTransportToggle(steps2, scrubNow, minutes(10))
    LiveTransportStepKey(steps2, LiveTransportScrubDirection(steps2, "right"), scrubNow + 100#, minutes(10))
    check("scrub: Right far behind live steps thirty seconds ahead", steps2.settle.target.toMs = minutes(10) + 30000#)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
