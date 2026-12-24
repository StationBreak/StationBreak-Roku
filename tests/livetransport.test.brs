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
    check("the line says paused and how far behind", LiveTransportLine(t, later, invalid) = "Paused, 5 minutes behind")
    check("play carries on from the paused place", kinds(LiveTransportToggle(t, later, minutes(20))) = "resume;" and not t.paused and LiveTransportIsBehind(t))
    check("playing behind keeps the distance", LiveTransportBehindMs(t, later + minutes(1), invalid) = minutes(5))
    check("the line says behind live", LiveTransportLine(t, later, invalid) = "5 minutes behind")
    ' Fire's words (TransportStrip.kt, OffsetParts.kt at v1.0.0): the offset rounded to the nearest second, units not zero, singular or plural, joined by a space.
    check("offset words: hours, minutes and seconds", LiveTransportOffsetText(3600000# + 2# * 60000# + 10000#) = "1 hour 2 minutes 10 seconds")
    check("offset words: a zero unit is left out", LiveTransportOffsetText(2# * 3600000# + 5000#) = "2 hours 5 seconds" and LiveTransportOffsetText(60000#) = "1 minute")
    check("offset words: seconds alone, singular and plural", LiveTransportOffsetText(20000#) = "20 seconds" and LiveTransportOffsetText(1000#) = "1 second")
    check("offset words: rounded to the nearest second", LiveTransportOffsetText(1499#) = "1 second" and LiveTransportOffsetText(1500#) = "2 seconds" and LiveTransportOffsetText(59500#) = "1 minute")
    check("offset words: under half a second, or negative, is nothing", LiveTransportOffsetText(499#) = "" and LiveTransportOffsetText(-5000#) = "")
    playingT = LiveTransportNew(block())
    LiveTransportToggle(playingT, now, minutes(20))
    LiveTransportToggle(playingT, now + 70000#, minutes(20))
    check("the line: 1 minute 10 seconds behind while playing", LiveTransportLine(playingT, now + 72000#, invalid) = "1 minute 10 seconds behind")
    check("the strip goes 4 s after Play while the picture plays behind", LiveTransportLine(playingT, now + 73999#, invalid) <> "" and LiveTransportLine(playingT, now + 74000#, invalid) = "")
    shortT = LiveTransportNew(block())
    LiveTransportToggle(shortT, now, minutes(20))
    check("the line: paused 20 seconds behind", LiveTransportLine(shortT, now + 20000#, invalid) = "Paused, 20 seconds behind")
    check("the line: paused and under a second behind is just Paused", LiveTransportLine(shortT, now + 400#, invalid) = "Paused")
    LiveTransportToggle(shortT, now + 400#, minutes(20))
    check("the line: playing and under a second behind says nothing (a skip that reached live must not flash)", LiveTransportLine(shortT, now + 500#, invalid) = "")

    stepT = LiveTransportNew(block())
    LiveTransportToggle(stepT, now, minutes(20))
    LiveTransportToggle(stepT, now + 70000#, minutes(20))
    LiveTransportStepKey(stepT, "back", now + 90000#, invalid)
    check("a step brings the strip back", LiveTransportLine(stepT, now + 90001#, invalid) <> "")
    LiveTransportStepReleased(stepT, now + 91000#)
    check("the strip's 4 s start again at the step's seek", LiveTransportLine(stepT, now + 94999#, invalid) <> "" and LiveTransportLine(stepT, now + 95000#, invalid) = "")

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
    check("scrub: Right then steps ahead from the same aim, clamped at live (ten seconds back and thirty ahead is past live): the aim is live", steps.settle.target.toMs = minutes(30) + 200# and steps.settle.target.live = true)
    steps2 = LiveTransportNew(block())
    LiveTransportToggle(steps2, scrubNow, minutes(10))
    LiveTransportStepKey(steps2, LiveTransportScrubDirection(steps2, "right"), scrubNow + 100#, minutes(10))
    check("scrub: Right far behind live steps thirty seconds ahead", steps2.settle.target.toMs = minutes(10) + 30000#)

    ' ---- the step keys while paused, over a whole press and release (6f-2a review)
    tN = t0() + minutes(30)
    p1 = LiveTransportNew(block())
    LiveTransportToggle(p1, tN, minutes(20))
    LiveTransportStepKey(p1, "back", tN + 100#, minutes(20))
    check("release: a settled release is ONE seek to the aim", kinds(LiveTransportStepReleased(p1, tN + 600#)) = "seek;" and p1.mediaMs = minutes(20) - 10000# and p1.paused)
    check("release: a second release is nothing", kinds(LiveTransportStepReleased(p1, tN + 700#)) = "" and kinds(LiveTransportTick(p1, tN + 800#, invalid)) = "")
    LiveTransportStepKey(p1, "back", tN + 900#, minutes(20))
    check("stale player: the next step starts from the settled place, not the player's stale position (tap, wait over 400 ms, tap)", p1.settle.target.toMs = minutes(20) - 20000#)
    p2 = LiveTransportNew(block())
    LiveTransportToggle(p2, tN, minutes(29) + 50000#)
    LiveTransportStepKey(p2, "ahead", tN + 100#, minutes(29) + 50000#)
    check("live: Right from a pause near live aims at live", p2.settle.target.live = true)
    check("live: the release of that aim while PAUSED is a seek to the clamped live place and it stays paused (Fire: a paused settle is a seek, Paused stays paused)", kinds(LiveTransportStepReleased(p2, tN + 600#)) = "seek;" and p2.paused and LiveTransportIsBehind(p2))
    check("live: Play after that settle is only the resume", kinds(LiveTransportToggle(p2, tN + 5000#, minutes(29) + 50000#)) = "resume;" and not p2.paused)
    p2b = LiveTransportNew(block())
    LiveTransportToggle(p2b, tN, minutes(29) + 50000#)
    LiveTransportStepKey(p2b, "ahead", tN + 100#, minutes(29) + 50000#)
    LiveTransportStepKey(p2b, "ahead", tN + 700#, minutes(29) + 50000#)
    check("live: a second Right past the live edge is still one seek and still paused", kinds(LiveTransportStepReleased(p2b, tN + 1300#)) = "seek;" and p2b.paused)
    check("live: no second settle after the release", kinds(LiveTransportTick(p2b, tN + 3000#, minutes(29) + 50000#)) = "")
    ' the not-paused arm: pause, play, then Right near live goes live
    p2d = LiveTransportNew(block())
    LiveTransportToggle(p2d, tN, minutes(29) + 50000#)
    LiveTransportToggle(p2d, tN + 1000#, minutes(29) + 50000#)
    LiveTransportStepKey(p2d, "ahead", tN + 2000#, minutes(29) + 50000#)
    check("live: after Play, a Right that reaches live while the picture PLAYS is a goLive", kinds(LiveTransportStepReleased(p2d, tN + 2600#)) = "goLive;" and not LiveTransportIsBehind(p2d))
    ' a paused step that does not move the place is no seek (the stick finding on #241: a clamped step at the live edge left the player playing)
    pz = LiveTransportNew(block())
    LiveTransportToggle(pz, tN, minutes(29) + 50000#)
    LiveTransportStepKey(pz, "ahead", tN + 100#, minutes(29) + 50000#)
    LiveTransportStepReleased(pz, tN + 600#)
    placeAtEdge = pz.mediaMs
    LiveTransportStepKey(pz, "ahead", tN + 700#, minutes(29) + 50000#)
    check("zero move: Right again at the live edge, 0.1 s later, is no seek and the transport stays paused at the same place", kinds(LiveTransportStepReleased(pz, tN + 1300#)) = "" and pz.paused and pz.mediaMs = placeAtEdge)
    pz2 = LiveTransportNew(block())
    LiveTransportToggle(pz2, tN, minutes(20))
    LiveTransportStepKey(pz2, "back", tN + 100#, minutes(20))
    check("zero move: a step that really moves (10 s back) is still a seek", kinds(LiveTransportStepReleased(pz2, tN + 600#)) = "seek;")
    check("zero move: the least a paused step must move is one second", LiveTransportMinSeekMs() = 1000#)
    check("zero move: a transport that settled with no seek still asks the repause rule for a playing player, and not for a paused one", LiveTransportRepause(pz, "playing", true) and not LiveTransportRepause(pz, "paused", true))
    p2c = LiveTransportNew(block())
    LiveTransportToggle(p2c, tN, minutes(29) + 50000#)
    LiveTransportStepKey(p2c, "ahead", tN + 100#, minutes(29) + 50000#)
    check("live: the settle due on a clock tick while paused is a seek, not a goLive", kinds(LiveTransportTick(p2c, tN + 1500#, minutes(29) + 50000#)) = "seek;" and p2c.paused)
    ' Play pressed after a release that has not settled yet: the pending aim is settled FIRST, so the picture is not played from the old place and then jumped.
    p3 = LiveTransportNew(block())
    LiveTransportToggle(p3, tN, minutes(20))
    LiveTransportStepKey(p3, "back", tN + 100#, minutes(20))
    check("pending: a release inside the settle window is not due yet", kinds(LiveTransportStepReleased(p3, tN + 150#)) = "" and p3.settle.target <> invalid)
    check("pending: Play settles the aim first, then resumes (seek, then resume), at the aimed place", kinds(LiveTransportToggle(p3, tN + 200#, minutes(20))) = "seek;resume;" and not p3.paused and p3.mediaMs = minutes(20) - 10000#)
    check("pending: nothing is left for the tick to seek to while playing", p3.settle.target = invalid and kinds(LiveTransportTick(p3, tN + 900#, minutes(20))) = "")
    p4 = LiveTransportNew(block())
    LiveTransportToggle(p4, tN, minutes(29) + 50000#)
    LiveTransportStepKey(p4, "ahead", tN + 100#, minutes(29) + 50000#)
    check("pending: Play with an aim at live goes live and does not resume the old picture", kinds(LiveTransportToggle(p4, tN + 200#, minutes(29) + 50000#)) = "goLive;" and not LiveTransportIsBehind(p4))
    p5 = LiveTransportNew(block())
    LiveTransportToggle(p5, tN, minutes(20))
    check("pending: Play with nothing pending is only the resume", kinds(LiveTransportToggle(p5, tN + 1000#, minutes(20))) = "resume;")

    ' ---- the one route a key takes (the scene's transportKey and key-up call these)
    pausedT = LiveTransportNew(block())
    LiveTransportToggle(pausedT, tN, minutes(20))
    liveT = LiveTransportNew(block())
    behindT = LiveTransportNew(block())
    LiveTransportToggle(behindT, tN, minutes(20))
    LiveTransportToggle(behindT, tN + 1000#, minutes(20))
    check("route: paused, the media keys step and play toggles", LiveTransportKeyRoute(pausedT, "rewind").direction = "back" and LiveTransportKeyRoute(pausedT, "replay").direction = "back" and LiveTransportKeyRoute(pausedT, "fastforward").direction = "ahead" and LiveTransportKeyRoute(pausedT, "play").kind = "toggle")
    check("route: paused, Left and Right step and OK toggles", LiveTransportKeyRoute(pausedT, "left").kind = "step" and LiveTransportKeyRoute(pausedT, "left").direction = "back" and LiveTransportKeyRoute(pausedT, "right").direction = "ahead" and LiveTransportKeyRoute(pausedT, "OK").kind = "toggle")
    check("route: live, the media keys are the transport's but Left, Right and OK are not", LiveTransportKeyRoute(liveT, "rewind").kind = "step" and LiveTransportKeyRoute(liveT, "play").kind = "toggle" and LiveTransportKeyRoute(liveT, "left") = invalid and LiveTransportKeyRoute(liveT, "right") = invalid and LiveTransportKeyRoute(liveT, "OK") = invalid)
    check("route: playing behind live, Left, Right and OK are not the transport's", LiveTransportKeyRoute(behindT, "left") = invalid and LiveTransportKeyRoute(behindT, "right") = invalid and LiveTransportKeyRoute(behindT, "OK") = invalid and LiveTransportKeyRoute(behindT, "rewind").kind = "step")
    check("route: no transport, or another key, has no route", LiveTransportKeyRoute(invalid, "play") = invalid and LiveTransportKeyRoute(pausedT, "up") = invalid and LiveTransportKeyRoute(pausedT, "") = invalid and LiveTransportKeyRoute({}, "left") = invalid)
    check("step keys: the five keys whose release settles the steps, whatever the state now", LiveTransportKeyIsStep("left") and LiveTransportKeyIsStep("right") and LiveTransportKeyIsStep("rewind") and LiveTransportKeyIsStep("replay") and LiveTransportKeyIsStep("fastforward") and not LiveTransportKeyIsStep("play") and not LiveTransportKeyIsStep("OK") and not LiveTransportKeyIsStep("up"))

    ' ---- the player coming back to playing while the transport is paused (device finding: a step's seek made the paused picture run on)
    check("repause: paused transport, player playing: pause it again", LiveTransportRepause(pausedT, "playing", true))
    check("repause: not for the other player states", not LiveTransportRepause(pausedT, "paused", true) and not LiveTransportRepause(pausedT, "buffering", true) and not LiveTransportRepause(pausedT, "finished", true) and not LiveTransportRepause(pausedT, "error", true) and not LiveTransportRepause(pausedT, invalid, true))
    check("repause: a live or behind transport that is playing is left playing", not LiveTransportRepause(liveT, "playing", true) and not LiveTransportRepause(behindT, "playing", true))
    check("repause: no transport, or one that is not a transport, repauses nothing", not LiveTransportRepause(invalid, "playing", true) and not LiveTransportRepause({}, "playing", true) and not LiveTransportRepause("x", "playing", true))
    pausedAgain = LiveTransportNew(block())
    LiveTransportToggle(pausedAgain, tN, minutes(20))
    check("repause: Play (the transport unpaused first) is never undone", LiveTransportToggle(pausedAgain, tN + 1000#, minutes(20)).count() > 0 and not LiveTransportRepause(pausedAgain, "playing", true))
    ' a step while paused leaves the transport paused (the step is a seek of the aim), so the player's playing that follows it is repaused
    stepped = LiveTransportNew(block())
    LiveTransportToggle(stepped, tN, minutes(20))
    LiveTransportStepKey(stepped, "back", tN + 500#, minutes(20))
    stepActions = LiveTransportStepReleased(stepped, tN + 1000#)
    check("repause: the step while paused settles into one seek (the very thing that makes the player play on)", kinds(stepActions) = "seek;")
    check("repause: after that seek the transport still says paused, so the playing that follows is repaused", stepped.paused and LiveTransportRepause(stepped, "playing", true))
    check("repause: with no stream a paused transport repauses nothing", not LiveTransportRepause(stepped, "playing", false) and not LiveTransportRepause(pausedT, "playing", false))

    ' ---- a play that failed while paused (#220): no stream, a step moves the place at once
    broke = LiveTransportNew(block())
    LiveTransportToggle(broke, tN, minutes(20))
    check("broken: a transport is not broken until the scene says so", not LiveTransportIsBroken(broke) and not LiveTransportIsBroken(invalid))
    broke.broken = true
    was = broke.mediaMs
    LiveTransportHeldStep(broke, "back", tN + 500#)
    check("broken: a step back moves the place 10 s, still paused, nothing pending", LiveTransportIsBroken(broke) and broke.paused and broke.mediaMs = was - 10000# and broke.settle.target = invalid)
    LiveTransportHeldStep(broke, "ahead", tN + 600#)
    check("broken: a step ahead moves the place 30 s and stays paused", broke.paused and broke.mediaMs = was + 20000#)
    broke.mediaMs = TransportLiveMs(broke.block, tN + 700#) - 1000#
    LiveTransportHeldStep(broke, "ahead", tN + 700#)
    check("broken: a step ahead is clamped at live", broke.paused and broke.mediaMs = TransportLiveMs(broke.block, tN + 700#))


    ' ---- a seek under way
    sought = { mode: "behind", paused: false, shownAtMs: 10000#, seekAtMs: 10000# }
    check("seeking: before the player has had time to buffer", LiveTransportSeeking(sought, "playing", 10100#))
    check("seeking: while it buffers", LiveTransportSeeking(sought, "buffering", 11000#))
    check("seeking: not past the strip's linger while playing", not LiveTransportSeeking(sought, "buffering", 14000#))
    sought.paused = true
    check("seeking: as long as it buffers while paused", LiveTransportSeeking(sought, "buffering", 40000#))
    check("seeking: over once the player is out of buffering", not LiveTransportSeeking(sought, "paused", 41000#))
    check("seeking: a later stall does not bring it back", not LiveTransportSeeking(sought, "buffering", 42000#))
    check("seeking: never while live or with no transport", not LiveTransportSeeking({ mode: "live", seekAtMs: 1# }, "buffering", 2#) and not LiveTransportSeeking(invalid, "buffering", 2#))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
