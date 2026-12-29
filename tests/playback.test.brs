' Headless test for src/source/playback/: the Jellyfin HLS playback content (PlaybackUrl.bs) and the "what to play now" decisions
' (PlaybackOnAir.bs, on top of GuideWhatsOn). Synthetic IDs and documentation addresses (RFC 5737) only.
' Prints one FAIL line per failed check and a DONE line.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The scene's field changes for a stream start: hasStream true, no play yet.
function sceneStart(scene as object) as object
    scene.hasStream = true
    scene.playStartMs = invalid
    return scene
end function

' One player state `sinceStartMs` after the stream began: the reducer's answer, then the scene's own field changes for it (playing sets playStartMs; an error stops the stream and, when a session
' exists, stopStream clears playStartMs; the rest card for an error with no session does not).
function sceneEvent(scene as object, state as string, sinceStartMs as dynamic, hasSession as boolean, hasAir as boolean) as string
    answer = PlaybackVideoStep(state, scene.hasStream, scene.playStartMs, sinceStartMs, hasSession, hasAir)
    if state = "playing"
        if scene.playStartMs = invalid
            scene.playStartMs = 1#
        end if
    else if state = "error"
        scene.hasStream = false
        if hasSession
            scene.playStartMs = invalid
        end if
    else if answer = "hold"
        scene.hasStream = false
        scene.playStartMs = invalid
    end if
    return answer
end function

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

function inputOf() as object
    return {
        baseUrl: "http://192.168.1.10:8096",
        itemId: hid(7),
        mediaSourceId: hid(8),
        playSessionId: "synthetic-session-01",
        deviceId: "synthetic-device-01",
        token: "synthetic-token-0001"
    }
end function

function refused(input as object, offsetMs as double) as boolean
    result = PlaybackContent(input, offsetMs)
    return result.ok = false and (type(result.reason) = "String" or type(result.reason) = "roString") and result.value = invalid
end function

' A refusal never repeats what it was given.
function reasonLeaksNothing(input as object, offsetMs as double) as boolean
    result = PlaybackContent(input, offsetMs)
    reason = result.reason
    for each key in input
        value = input[key]
        if (type(value) = "String" or type(value) = "roString") and len(value) > 3
            if instr(1, reason, value) > 0
                return false
            end if
        end if
    end for
    return true
end function

function blockOf(startMs as double, endMs as double, itemNumber as dynamic) as object
    itemId = invalid
    if itemNumber <> invalid
        itemId = hid(itemNumber)
    end if
    return { startMs: startMs, endMs: endMs, itemId: itemId, mediaStartOffsetMs: 0# }
end function

' A channel of one or two days from [startMin, endMin, item or invalid] triples, minutes from base.
function channelOf(base as double, days as object) as object
    built = []
    index = 0
    for each triples in days
        blocks = []
        for each triple in triples
            blocks.push(blockOf(base + minutes(triple[0]), base + minutes(triple[1]), triple[2]))
        end for
        built.push({ n: 1# + index, startMs: base + minutes(index * 1440), endMs: base + minutes((index + 1) * 1440), blocks: blocks })
        index = index + 1
    end for
    return { id: "synthetic-channel-1", number: 1, name: "Synthetic One", hidden: invalid, days: built }
end function

sub main()
    m.total = 0
    m.failed = 0
    expected = "http://192.168.1.10:8096/Videos/" + hid(7) + "/master.m3u8?MediaSourceId=" + hid(8) + "&PlaySessionId=synthetic-session-01"
    expected = expected + "&VideoCodec=h264&AudioCodec=aac&MaxAudioChannels=2&TranscodingMaxAudioChannels=2&MaxWidth=1920&MaxHeight=1080"
    expected = expected + "&h264-level=41&h264-profile=high,main,baseline,constrainedbaseline&h264-videobitdepth=8"
    expected = expected + "&MaxStreamingBitrate=12000000&VideoBitrate=11808000&AudioBitrate=192000&SegmentContainer=ts"
    expected = expected + "&BreakOnNonKeyFrames=True&AllowVideoStreamCopy=true&AllowAudioStreamCopy=true"

    ' ---------------------------------------------------------------- when a player error asks the server about the session
    check("session check: none yet asks", PlaybackSessionCheckDue(invalid, 5000#) = true)
    check("session check: just after one waits", PlaybackSessionCheckDue(1000#, 1000#) = false)
    check("session check: 59999 ms after waits", PlaybackSessionCheckDue(1000#, 60999#) = false)
    check("session check: 60000 ms after asks", PlaybackSessionCheckDue(1000#, 61000#) = true)
    check("session check: long after asks", PlaybackSessionCheckDue(1000#, 9000000#) = true)
    check("session check: a clock that went back asks", PlaybackSessionCheckDue(61000#, 1000#) = true)
    check("session check: the gap is a minute", PlaybackSessionCheckGapMs() = 60000#)

    ' ---------------------------------------------------------------- the content
    good = PlaybackContent(inputOf(), 754321#)
    check("content: ok", good.ok = true and good.reason = invalid)
    check("content: the exact URL", good.value.url = expected)
    check("content: hls", good.value.streamFormat = "hls")
    check("content: client seek, whole seconds rounded down", good.value.playStart = 754)
    check("content: no StartTimeTicks in the URL (the server rejects it on segments)", instr(1, good.value.url, "StartTimeTicks") = 0)
    check("content: the header value", good.value.authorization = "MediaBrowser Client=" + chr(34) + "StationBreak" + chr(34) + ", Device=" + chr(34) + "Roku" + chr(34) + ", DeviceId=" + chr(34) + "synthetic-device-01" + chr(34) + ", Version=" + chr(34) + "0.1.0" + chr(34) + ", Token=" + chr(34) + "synthetic-token-0001" + chr(34))
    check("content: the header list is name and value", good.value.httpHeaders.count() = 1 and good.value.httpHeaders[0] = "Authorization: " + good.value.authorization)
    check("content: the token is not in the URL", instr(1, good.value.url, "synthetic-token") = 0 and instr(1, LCase(good.value.url), "api_key") = 0 and instr(1, LCase(good.value.url), "token") = 0)
    check("content: no userinfo in the URL", instr(1, good.value.url, "@") = 0)
    check("content: the device ID is not in the URL (the header carries it)", instr(1, good.value.url, "synthetic-device") = 0)

    check("offset: zero", PlaybackContent(inputOf(), 0#).value.playStart = 0)
    check("offset: under a second is zero", PlaybackContent(inputOf(), 999#).value.playStart = 0)
    check("offset: exactly a second", PlaybackContent(inputOf(), 1000#).value.playStart = 1)
    check("offset: a 3 hour film in", PlaybackContent(inputOf(), 10800000#).value.playStart = 10800)
    check("offset: refuses negative", refused(inputOf(), -1#))
    check("offset: refuses past the 32-bit seconds", refused(inputOf(), 2147483648000#))
    check("offset: the largest allowed", PlaybackContent(inputOf(), 2147483647000#).value.playStart = 2147483647)

    noOptional = inputOf()
    noOptional.delete("mediaSourceId")
    noOptional.delete("playSessionId")
    bare = PlaybackContent(noOptional, 0#)
    check("optional: absent IDs are left out", bare.ok = true and instr(1, bare.value.url, "MediaSourceId") = 0 and instr(1, bare.value.url, "PlaySessionId") = 0)
    check("optional: the rest is unchanged", instr(1, bare.value.url, "master.m3u8?VideoCodec=h264&") > 0)
    withInvalid = inputOf()
    withInvalid.mediaSourceId = invalid
    withInvalid.playSessionId = invalid
    check("optional: invalid means absent", PlaybackContent(withInvalid, 0#).value.url = bare.value.url)

    ' ---------------------------------------------------------------- the base URL
    sub1 = inputOf()
    sub1.baseUrl = "https://media.example.test/jellyfin/"
    check("base: https, a sub path and a trailing slash", PlaybackContent(sub1, 0#).value.url = "https://media.example.test/jellyfin/Videos/" + hid(7) + "/master.m3u8?" + Mid(expected, instr(1, expected, "?") + 1))
    sub1.baseUrl = "HTTP://192.168.1.10"
    check("base: scheme in capitals, no port", Left(PlaybackContent(sub1, 0#).value.url, 40) = "http://192.168.1.10/Videos/" + Left(hid(7), 13))
    sub1.baseUrl = "https://[2001:db8::10]:8096"
    check("base: a bracketed IPv6 address", Left(PlaybackContent(sub1, 0#).value.url, 29) = "https://[2001:db8::10]:8096/V")
    sub1.baseUrl = "https://192.0.2.10:8096"
    check("base: https to any host", PlaybackContent(sub1, 0#).ok = true)
    sub1.baseUrl = "https://example.com"
    check("base: https to a public name", PlaybackContent(sub1, 0#).ok = true)

    ' Plain http only for hosts on the local network (a token travels in the header).
    for each good in ["http://127.0.0.1:8096", "http://127.255.255.254", "http://10.0.0.5", "http://10.255.255.255", "http://172.16.0.1", "http://172.31.255.254", "http://192.168.0.1", "http://169.254.10.20", "http://100.64.0.1", "http://100.127.255.254", "http://localhost:8096", "http://jellyfin", "http://nas.local", "http://NAS.LOCAL:8096", "http://[::1]:8096", "http://[fd00::10]", "http://[fc00::1]", "http://[fe80::1]", "http://[febf::1]"]
        sub1.baseUrl = good
        check("http local: allows " + good, PlaybackContent(sub1, 0#).ok = true)
    end for
    for each bad in ["http://example.com", "http://example.com:8096", "http://192.0.2.10", "http://8.8.8.8", "http://172.15.0.1", "http://172.32.0.1", "http://192.169.0.1", "http://169.253.0.1", "http://100.63.255.255", "http://100.128.0.1", "http://11.0.0.1", "http://128.0.0.1", "http://media.example.com.local.example.com", "http://nas.local.example.com", "http://[2001:db8::10]", "http://[fec0::1]", "http://[fe7f::1]", "http://[fb00::1]", "http://[::ffff:192.168.1.1]", "http://[::]", "http://[::2]"]
        sub1.baseUrl = bad
        check("http public: refuses " + bad, refused(sub1, 0#))
    end for
    ' Short, octal, hex and decimal spellings of an address are not a dotted quad: refused over http (some resolvers read them as another host).
    for each bad in ["http://127.1", "http://0x7f.0.0.1", "http://0x7f000001", "http://2130706433", "http://017700000001", "http://010.0.0.1", "http://192.168.1", "http://192.168.001.010", "http://192.168.1.10.5", "http://192.168.1.256", "http://1", "http://0x7f", "http://1.2.3.4x", "http://10.0.0.1.example.com"]
        sub1.baseUrl = bad
        check("http numeric forms: refuses " + bad, refused(sub1, 0#))
    end for
    sub1.baseUrl = "http://example.com"
    check("http public: a fixed reason that names the host nowhere", reasonLeaksNothing(sub1, 0#) and PlaybackContent(sub1, 0#).reason = "Plain http is only allowed to a server on the local network; use https")
    for each bad in ["", "   ", "192.0.2.10:8096", "ftp://192.0.2.10", "file:///etc/passwd", "javascript:alert(1)", "http://", "http:///x", "https://", "http://user:pw@192.0.2.10", "http://user@192.0.2.10", "http://192.168.1.10:8096?x=1", "http://192.168.1.10:8096#frag", "http://192.168.1.10:8096/a?b", "http://192.0.2.10:0", "http://192.0.2.10:65536", "http://192.0.2.10:80a", "http://192.0.2.10:", "http://192.0.2.10/../x", "http://192.0.2.10/a/./b", "http://192.0.2.10/a b", "http://192.0.2.10\x", "http://exa mple.test", "http://ex" + chr(10) + "ample.test", "http://[::1", "http://a_b.test", "http://.test", "http:/192.0.2.10", "http://192.0.2.10//x"]
        sub1.baseUrl = bad
        check("base: refuses " + str(len(bad)) + " chars: " + bad, refused(sub1, 0#))
    end for
    sub1.baseUrl = invalid
    check("base: refuses invalid", refused(sub1, 0#))
    sub1.delete("baseUrl")
    check("base: refuses missing", refused(sub1, 0#))
    sub1.baseUrl = 5
    check("base: refuses a non-string", refused(sub1, 0#))
    check("base: a refusal does not echo the input", reasonLeaksNothing({ baseUrl: "http://user:hunter2pw@192.0.2.10", itemId: hid(7), deviceId: "synthetic-device-01", token: "synthetic-token-0001" }, 0#))

    ' ---------------------------------------------------------------- the IDs
    ids = inputOf()
    for each bad in ["", hid(7) + "0", Left(hid(7), 31), UCase(Left("abcdefabcdefabcdefabcdefabcdefab", 32)), "{" + hid(7) + "}", "0000000000000000000000000000000g", "00000000-0000-0000-0000-000000000007", "../" + Left(hid(7), 29), hid(7) + "/..", " " + Left(hid(7), 31)]
        ids.itemId = bad
        check("item: refuses " + bad, refused(ids, 0#))
    end for
    ids.itemId = invalid
    check("item: refuses invalid", refused(ids, 0#))
    ids = inputOf()
    ids.itemId = "abcdefabcdefabcdefabcdefabcdef01"
    check("item: lower-case hex is canonical", PlaybackContent(ids, 0#).ok = true)
    ids = inputOf()
    for each bad in ["", "a/b", "a b", "a&b=c", "a?b", "..", ".", "a%20b", "a" + chr(10), String(65, "a")]
        ids.mediaSourceId = bad
        check("media source: refuses " + bad, refused(ids, 0#))
    end for
    ids = inputOf()
    ids.mediaSourceId = "mediasource_" + hid(9)
    check("media source: a prefixed ID is accepted", PlaybackContent(ids, 0#).ok = true)
    for each bad in ["", "a/b", "a&b=c", "a b", String(65, "a")]
        ids = inputOf()
        ids.playSessionId = bad
        check("play session: refuses " + bad, refused(ids, 0#))
    end for

    ' ---------------------------------------------------------------- device and token (they go into the header)
    cred = inputOf()
    for each bad in ["", "a" + chr(34) + "b", "a,b", "a b", "a" + chr(13) + chr(10) + "X: y", "a\b", String(129, "a")]
        cred = inputOf()
        cred.deviceId = bad
        check("device: refuses " + str(len(bad)) + " chars", refused(cred, 0#))
        if len(bad) < 129
            cred = inputOf()
            cred.token = bad
            check("token: refuses " + str(len(bad)) + " chars", refused(cred, 0#))
        end if
    end for
    cred = inputOf()
    cred.token = String(256, "a")
    check("token: 256 characters pass", PlaybackContent(cred, 0#).ok = true)
    cred.token = String(257, "a")
    check("token: 257 characters are refused", refused(cred, 0#))
    cred = inputOf()
    cred.token = invalid
    check("token: refuses invalid", refused(cred, 0#))
    cred.delete("token")
    check("token: refuses missing (no unauthenticated request)", refused(cred, 0#))
    cred = inputOf()
    cred.deviceId = invalid
    check("device: refuses invalid", refused(cred, 0#))
    cred = inputOf()
    cred.token = "abcDEF012-_.~+/="
    check("token: the usual characters pass", PlaybackContent(cred, 0#).ok = true)
    check("token: a refusal does not echo the token", reasonLeaksNothing({ baseUrl: "http://192.168.1.10:8096", itemId: hid(7), deviceId: "synthetic-device-01", token: "synthetic token 0001" }, 0#))
    check("not an object: refused", PlaybackContent(invalid, 0#).ok = false)

    ' ---------------------------------------------------------------- what to play now
    base = 1760000000000#
    day1 = [[0, 30, 1], [30, 60, invalid], [60, 120, 2], [120, 1440, 3]]
    day2 = [[1440, 1500, 3], [1500, 2880, invalid]]
    channel = channelOf(base, [day1, day2])
    gap = channelOf(base, [[[0, 60, 1]]])
    gap.days.push({ n: 3#, startMs: base + minutes(3000), endMs: base + minutes(4440), blocks: [blockOf(base + minutes(3000), base + minutes(4440), 5)] })

    first = PlaybackWhatNow(channel, base + minutes(10) + 5000#, invalid)
    check("tune: plays the block on air", first.action = "play" and first.itemId = hid(1) and first.blockStartMs = base and first.blockEndMs = base + minutes(30))
    check("tune: the offset into the item", first.offsetMs = minutes(10) + 5000#)
    check("tune: the next change is the end of the block", first.nextChangeMs = base + minutes(30))
    check("tune: an edge belongs to the later block", PlaybackWhatNow(channel, base + minutes(30), invalid).action = "slate")
    check("tune: a millisecond before the edge is still the item", PlaybackWhatNow(channel, base + minutes(30) - 1#, invalid).action = "play")

    slate = PlaybackWhatNow(channel, base + minutes(45), invalid)
    check("slate: no video, the card", slate.action = "slate" and slate.itemId = invalid and slate.offsetMs = invalid)
    check("slate: the next change is when it ends", slate.nextChangeMs = base + minutes(60))
    check("slate: carries the block", slate.blockStartMs = base + minutes(30) and slate.blockEndMs = base + minutes(60))
    ' A station break (rules format version 5): no video, the card that says when the next programme is up.
    breaking = channelOf(base, [[[0, 30, 1], [30, 32, invalid], [32, 60, 2]]])
    breaking.days[0].blocks[1].isBreak = true
    pause = PlaybackWhatNow(breaking, base + minutes(31), invalid)
    check("break: no video, the break card", pause.action = "break" and pause.itemId = invalid and pause.offsetMs = invalid)
    check("break: the next change is when it ends", pause.nextChangeMs = base + minutes(32) and pause.blockEndMs = base + minutes(32))

    nothing = PlaybackWhatNow(channel, base + minutes(5000), invalid)
    check("nothing built: the card and no next change", nothing.action = "none" and nothing.nextChangeMs = invalid and nothing.itemId = invalid)
    before = PlaybackWhatNow(gap, base - minutes(10), invalid)
    check("before the first day: none, the next change is the first day's start", before.action = "none" and before.nextChangeMs = base)
    inGap = PlaybackWhatNow(gap, base + minutes(2000), invalid)
    check("in a gap between days: none, the next change is the next day's start", inGap.action = "none" and inGap.nextChangeMs = base + minutes(3000))
    check("after the gap: plays", PlaybackWhatNow(gap, base + minutes(3000), invalid).action = "play")

    ' The day edge: one item over two blocks, the second block's own offset is the engine's (mediaStartOffsetMs).
    across = channelOf(base, [day1, day2])
    across.days[1].blocks[0].mediaStartOffsetMs = minutes(1320)
    edge = PlaybackWhatNow(across, base + minutes(1440) + minutes(7), invalid)
    check("day edge: plays the second block", edge.action = "play" and edge.itemId = hid(3) and edge.blockStartMs = base + minutes(1440))
    check("day edge: offset adds the block's own start", edge.offsetMs = minutes(1320) + minutes(7))

    ' The same item twice in a row: a different block, so a different play.
    twice = channelOf(base, [[[0, 30, 1], [30, 60, 1], [60, 1440, invalid]]])
    check("repeat: the second block of one item is a new play", PlaybackWhatNow(twice, base + minutes(31), { blockStartMs: base, itemId: hid(1) }).action = "play")

    ' End of the item.
    playing = { blockStartMs: base + minutes(60), itemId: hid(2) }
    early = PlaybackWhatNow(channel, base + minutes(90), playing)
    check("ended early: hold, never replay the item", early.action = "hold" and early.itemId = invalid)
    check("ended early: wait for the block's end", early.nextChangeMs = base + minutes(120) and early.blockEndMs = base + minutes(120))
    check("ended early by one millisecond: still hold", PlaybackWhatNow(channel, base + minutes(120) - 1#, playing).action = "hold")
    onTime = PlaybackWhatNow(channel, base + minutes(120), playing)
    check("ended on time: the next block from its start", onTime.action = "play" and onTime.itemId = hid(3) and onTime.offsetMs = 0#)
    late = PlaybackWhatNow(channel, base + minutes(125), playing)
    check("ended late: the next block, joined where the clock says", late.action = "play" and late.itemId = hid(3) and late.offsetMs = minutes(5))
    veryLate = PlaybackWhatNow(channel, base + minutes(1445), playing)
    check("ended a day late: whatever is on now", veryLate.action = "play" and veryLate.blockStartMs = base + minutes(1440))
    toSlate = PlaybackWhatNow(channel, base + minutes(125), { blockStartMs: base + minutes(30), itemId: hid(1) })
    check("ended in a later block: that block", toSlate.action = "play" and toSlate.blockStartMs = base + minutes(120))
    check("ended exactly at the next block's start: plays it", PlaybackWhatNow(channel, base + minutes(60), { blockStartMs: base, itemId: hid(1) }).action = "play")
    check("ended into a slate: the card", PlaybackWhatNow(channel, base + minutes(31), { blockStartMs: base, itemId: hid(1) }).action = "slate")
    check("ended with nothing on the clock", PlaybackWhatNow(channel, base + minutes(5000), playing).action = "none")
    check("a hold on a slate-time event: the slate block is not a hold", PlaybackWhatNow(channel, base + minutes(45), { blockStartMs: base + minutes(30), itemId: invalid }).action = "slate")

    check("empty channel: none", PlaybackWhatNow({ id: "x", number: 1, name: "x", hidden: invalid, days: [] }, base, invalid).action = "none")
    check("invalid channel: none", PlaybackWhatNow(invalid, base, invalid).action = "none")

    ' ---------------------------------------------------------------- the wait for the timer
    check("wait: whole seconds up, at least one", PlaybackWaitSeconds(base, base + 1500#) = 2 and PlaybackWaitSeconds(base, base + 1#) = 1 and PlaybackWaitSeconds(base, base - 5#) = 1)
    check("wait: a long block", PlaybackWaitSeconds(base, base + minutes(90)) = 5400)
    check("wait: nothing to wait for", PlaybackWaitSeconds(base, invalid) = 0)
    check("wait: a day at most", PlaybackWaitSeconds(base, base + minutes(5000)) = 86400)

    ' ---------------------------------------------------------------- the start throttle (a degenerate schedule cannot start a stream a second)
    check("gap: the minimum is 5 seconds", PlaybackMinStartGapMs() = 5000#)
    check("throttle: nothing started yet", PlaybackStartDelayMs(invalid, base) = 0#)
    check("throttle: a start 1 s ago waits 4 s", PlaybackStartDelayMs(base, base + 1000#) = 4000#)
    check("throttle: a start 4999 ms ago waits 1 ms", PlaybackStartDelayMs(base, base + 4999#) = 1#)
    check("throttle: a start 5 s ago may start", PlaybackStartDelayMs(base, base + 5000#) = 0#)
    check("throttle: a start long ago may start", PlaybackStartDelayMs(base, base + minutes(60)) = 0#)
    check("throttle: a clock that went back waits the whole gap, not more", PlaybackStartDelayMs(base, base - minutes(60)) = 5000#)
    ' Walk a schedule of one-second blocks, asking once a second as the scene would: starts are at least 5 s apart.
    tinyChannel = channelOf(base, [[[0, 1, 1]]])
    tinyChannel.days[0].blocks = []
    for index = 0 to 599
        tinyChannel.days[0].blocks.push(blockOf(base + (0# + index) * 1000#, base + (0# + index + 1) * 1000#, 1 + (index mod 2)))
    end for
    lastStart = invalid
    starts = 0
    playingNow = invalid
    for second = 0 to 599
        nowMs = base + (0# + second) * 1000#
        wanted = PlaybackWhatNow(tinyChannel, nowMs, playingNow)
        if wanted.action = "play"
            if PlaybackStartDelayMs(lastStart, nowMs) = 0#
                lastStart = nowMs
                starts = starts + 1
                playingNow = { blockStartMs: wanted.blockStartMs, itemId: wanted.itemId }
            end if
        end if
    end for
    check("throttle: 600 one-second blocks start at most 120 streams in 10 minutes", starts <= 120 and starts >= 100)

    ' A dead program (spec 14 goal 6; Fire DeadItems.kt deadItem): the slate holds 3 s, then the channel moves on when 30 minutes or less remain
    ' in the block (the sitting runs ahead of the clock by the rest of the block), else the card holds until the block ends.
    check("dead: slate hold is 3 s", PlaybackSlateHoldMs() = 3000#)
    check("dead: move-on threshold is 30 min", PlaybackMoveOnThresholdMs() = minutes(30))
    blockEnd = 5000000000#
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(10), 0#, 1)
    check("dead: 10 min left moves on", plan.action = "moveOn")
    check("dead: move-on drift is the rest of the block", plan.driftMs = minutes(10))
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(30), 0#, 1)
    check("dead: exactly 30 min left moves on", plan.action = "moveOn" and plan.driftMs = minutes(30))
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(30) - 1#, 0#, 1)
    check("dead: over 30 min left holds the card", plan.action = "card" and plan.driftMs = 0#)
    plan = PlaybackDeadPlan(blockEnd, blockEnd, 0#, 1)
    check("dead: block already over asks the schedule again", plan.action = "ask")
    plan = PlaybackDeadPlan(blockEnd, blockEnd + 1000#, 0#, 1)
    check("dead: past the block asks the schedule again", plan.action = "ask" and plan.driftMs = 0#)
    ' `nowMs` is the sitting's own time (clock + drift), so moving on adds the rest of the block to the drift: the next show starts at its start.
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(5), minutes(20), 1)
    check("dead: a sitting already ahead adds the rest of the block", plan.action = "moveOn" and plan.driftMs = minutes(25))
    ' A run of dead programs is capped: the third still moves on, the fourth gives up (the card holds to the real block end, the drift goes back to 0).
    check("dead: three moves on in a run", PlaybackMoveOnMax() = 3)
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(5), minutes(20), 3)
    check("dead: the third in a run still moves on", plan.action = "moveOn")
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(5), minutes(20), 4)
    check("dead: the fourth in a run gives up and drops the drift", plan.action = "giveUp" and plan.driftMs = 0#)
    plan = PlaybackDeadPlan(blockEnd, blockEnd + 1000#, minutes(20), 4)
    check("dead: giving up wins over an ended block", plan.action = "giveUp" and plan.driftMs = 0#)
    ' An all-dead channel of ten-minute items: the sitting moves on three times, then stops moving on (never an unbounded drift).
    drift = 0#
    streak = 0
    moves = 0
    endK = blockEnd
    sittingMs = blockEnd - minutes(10)
    for tries = 1 to 20
        streak = streak + 1
        plan = PlaybackDeadPlan(endK, sittingMs, drift, streak)
        if plan.action <> "moveOn"
            exit for
        end if
        drift = plan.driftMs
        sittingMs = endK
        endK = endK + minutes(10)
        moves = moves + 1
    end for
    check("dead: an all-dead channel moves on exactly three times", moves = 3 and plan.action = "giveUp" and plan.driftMs = 0#)
    ' The drift never passes two hours: the move-on that would take it past gives up, whatever the run.
    check("dead: the drift cap is two hours", PlaybackDriftMaxMs() = minutes(120))
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(10), minutes(110), 1)
    check("dead: a drift reaching exactly two hours still moves on", plan.action = "moveOn" and plan.driftMs = minutes(120))
    plan = PlaybackDeadPlan(blockEnd, blockEnd - minutes(10) - 1#, minutes(110), 1)
    check("dead: a drift past two hours gives up", plan.action = "giveUp" and plan.driftMs = 0#)
    ' A short play does not reset the run (a transcode that plays a segment, then errors, is still dead); a real play does.
    check("dead: a real play is 30 s", PlaybackRealPlayMs() = 30000#)
    check("dead: no play start is no real play", not PlaybackRealPlay(invalid, blockEnd))
    check("dead: 10 s of picture is not a real play", not PlaybackRealPlay(blockEnd - 10000#, blockEnd))
    check("dead: 30 s of picture is a real play", PlaybackRealPlay(blockEnd - 30000#, blockEnd))
    check("dead: a clock that went backwards is not a real play", not PlaybackRealPlay(blockEnd + 1000#, blockEnd))
    ' A dead program belongs to the channel on the screen: an error from another channel's stream (a flip's settle) only shows the card.
    check("dead: the air of the channel on the screen is owned", PlaybackDeadOwnsAir({ channelId: "synthetic-channel-1" }, "synthetic-channel-1"))
    check("dead: the air of another channel is not owned", not PlaybackDeadOwnsAir({ channelId: "synthetic-channel-1" }, "synthetic-channel-2"))
    check("dead: no air is not owned", not PlaybackDeadOwnsAir(invalid, "synthetic-channel-1"))
    check("dead: an air whose channel is invalid is not owned, even by an invalid channel", not PlaybackDeadOwnsAir({ channelId: invalid }, invalid))
    check("dead: an air without a channel is not owned", not PlaybackDeadOwnsAir({ itemId: "x" }, "synthetic-channel-1"))
    ' The simulated outage: each start plays 10 s and errors; the run never resets, so the sitting stops after three moves on.
    drift = 0#
    streak = 0
    moves = 0
    endK = blockEnd
    sittingMs = blockEnd - minutes(10)
    for tries = 1 to 20
        if PlaybackRealPlay(0#, 10000#)
            streak = 0
        end if
        streak = streak + 1
        plan = PlaybackDeadPlan(endK, sittingMs, drift, streak)
        if plan.action <> "moveOn"
            exit for
        end if
        drift = plan.driftMs
        sittingMs = endK
        endK = endK + minutes(10)
        moves = moves + 1
    end for
    check("dead: start, play 10 s, error stops moving on after three", moves = 3 and plan.action = "giveUp")

    ' The 3 s hold belongs to the channel it began on: a flip or a deep link that changed the channel makes it stale.
    held = PlaybackDeadPlan(blockEnd, blockEnd - minutes(5), 0#, 1)
    held.channelId = "synthetic-channel-1"
    check("dead: the hold fires for the channel it began on", PlaybackDeadHoldDue(held, "synthetic-channel-1"))
    check("dead: the hold is stale on another channel", not PlaybackDeadHoldDue(held, "synthetic-channel-2"))
    check("dead: no hold is never due", not PlaybackDeadHoldDue(invalid, "synthetic-channel-1"))
    check("held play: asked again at the block's end when that is past the stall limit", PlaybackHeldChangeMs(1000#, 60000#) = 60000#)
    check("held play: else after the stall limit", PlaybackHeldChangeMs(1000#, 5000#) = 1000# + PlaybackStallLimitMs())
    check("held play: past the item's cut asks the schedule, short of it the stream is dead", PlaybackHeldThen(500#, 500#) = "itemEnd" and PlaybackHeldThen(501#, 500#) = "itemEnd" and PlaybackHeldThen(499#, 500#) = "dead")
    ' A program the library no longer has (Fire GoneItems.kt, Sitting.playProgram: `program.info == null`): the lineup's item map has no entry for it.
    lineup = { items: { "synthetic-item-1": { title: "A" } } }
    check("gone: an item in the lineup's map is not gone", not PlaybackItemGone(lineup, "synthetic-item-1"))
    check("gone: an item missing from the map is gone", PlaybackItemGone(lineup, "synthetic-item-2"))
    check("gone: an empty map has every item gone", PlaybackItemGone({ items: {} }, "synthetic-item-1"))
    check("gone: no map at all is not gone (the lineup is unknown, play it)", not PlaybackItemGone({}, "synthetic-item-1"))
    check("gone: no lineup at all is not gone", not PlaybackItemGone(invalid, "synthetic-item-1"))
    check("gone: a map of the wrong type is not gone", not PlaybackItemGone({ items: "x" }, "synthetic-item-1"))
    check("gone: no item id is not gone", not PlaybackItemGone(lineup, invalid))
    check("gone: the words are Fire's", PlaybackGoneLine("Off the air") = "Off the air · Back with the next programme")

    ' The gone conversion on a real channel (the one above: items 1, 2, 3 and slates), as airNow and the captions' wanted item both ask it.
    all3 = { items: { }, }
    all3.items[hid(1)] = { title: "A" }
    all3.items[hid(2)] = { title: "B" }
    all3.items[hid(3)] = { title: "C" }
    whole = PlaybackWhatNowIn(channel, base + minutes(10), invalid, all3)
    check("gone: with every item in the map the block plays", whole.action = "play" and whole.itemId = hid(1))
    partial = { items: { } }
    partial.items[hid(2)] = { title: "B" }
    partial.items[hid(3)] = { title: "C" }
    lost = PlaybackWhatNowIn(channel, base + minutes(10), invalid, partial)
    check("gone: a missing item turns the play into gone", lost.action = "gone")
    check("gone: the card holds to the block's end", lost.nextChangeMs = base + minutes(30) and lost.blockEndMs = base + minutes(30) and lost.blockStartMs = base)
    check("gone: only the missing ids read as gone (item 2 still plays)", PlaybackWhatNowIn(channel, base + minutes(70), invalid, partial).action = "play")
    check("gone: only the missing ids read as gone (item 3 still plays)", PlaybackWhatNowIn(channel, base + minutes(200), invalid, partial).action = "play")
    check("gone: a slate stays a slate", PlaybackWhatNowIn(channel, base + minutes(45), invalid, partial).action = "slate")
    check("gone: the next block after a gone one plays at its edge", PlaybackWhatNowIn(channel, base + minutes(30) - 1#, invalid, partial).action = "gone" and PlaybackWhatNowIn(channel, base + minutes(60), invalid, partial).action = "play")
    check("gone: no lineup plays the block as before", PlaybackWhatNowIn(channel, base + minutes(10), invalid, invalid).action = "play")
    check("gone: an item id that is not a string is not gone", not PlaybackItemGone(partial, 7))
    check("gone: a held block stays a hold, not gone", PlaybackWhatNowIn(channel, base + minutes(10), { blockStartMs: base, itemId: hid(1) }, partial).action = "hold")

    ' The player's states, as the scene reacts to them (item 6a device fix, #216). An error is followed by a `finished` a moment later (device job R: 55 ms, 66 ms); that finished belongs to
    ' the stream that died. Only a stream that reached "playing" can finish: a stale finished must neither replace the slate nor undo the "ask" plan's new stream. The harness below drives the
    ' reducer with the scene's own field changes: `playing` sets playStartMs; an error stops the stream (hasStream false, playStartMs invalid); a start sets hasStream true, playStartMs invalid.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: a fresh stream has not played", sceneState.hasStream and sceneState.playStartMs = invalid)
    check("video: playing alone does nothing", sceneEvent(sceneState, "playing", 500#, true, true) = "none" and sceneState.playStartMs <> invalid)
    check("video: playing, then finished asks the schedule", sceneEvent(sceneState, "finished", 90000#, true, true) = "airNow")
    check("video: buffering does nothing", sceneEvent(sceneState, "buffering", 900#, true, true) = "none")
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: error is a dead program", sceneEvent(sceneState, "error", 300#, true, true) = "dead" and not sceneState.hasStream and sceneState.playStartMs = invalid)
    check("video: error, then finished at once, is ignored", sceneEvent(sceneState, "finished", 360#, true, true) = "none")
    ' The "ask" plan: the error at or after the block end starts the next block inside the error handler, then the stale finished arrives ~60 ms after the error, a moment after the new stream began.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    sceneEvent(sceneState, "error", 300#, true, true)
    sceneState = sceneStart(sceneState)
    check("video: error, ask (new stream), stale finished 60 ms in: rechecked, not held", sceneEvent(sceneState, "finished", 60#, true, true) = "recheck")
    check("video: a finished just inside the stale window is rechecked", sceneEvent(sceneState, "finished", PlaybackStaleFinishMs() - 1#, true, true) = "recheck")
    check("video: the new stream plays and then finishes as usual", sceneEvent(sceneState, "playing", 800#, true, true) = "none" and sceneEvent(sceneState, "finished", 90000#, true, true) = "airNow")
    ' Finished before error (documented): the finished of a played stream asks the schedule, which may start a stream; an error that then arrives is a dead program of whatever stream is current.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    sceneEvent(sceneState, "playing", 500#, true, true)
    check("video: finished then error: the finished asks the schedule", sceneEvent(sceneState, "finished", 90000#, true, true) = "airNow")
    sceneState = sceneStart(sceneState)
    check("video: finished then error: the late error is a dead program of the new stream (device checklist: watch)", sceneEvent(sceneState, "error", 40#, true, true) = "dead")
    ' A stream that finishes without ever playing and without an error: past the stale window it holds the card (the picture area would be black), earlier it is the stale finished.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: finished never played, past the window: hold", sceneEvent(sceneState, "finished", PlaybackStaleFinishMs(), true, true) = "hold" and not sceneState.hasStream)
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: finished never played, with no start time: ignored", sceneEvent(sceneState, "finished", invalid, true, true) = "none")
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: after a hold the channel stays asked by the block timer, and a second finished is ignored", sceneEvent(sceneState, "finished", 9000#, true, true) = "hold" and sceneEvent(sceneState, "finished", 9100#, true, true) = "none")
    check("video: no session, no air: finished is ignored", sceneEvent({ hasStream: true, playStartMs: 1# }, "finished", 9000#, false, true) = "none" and sceneEvent({ hasStream: true, playStartMs: invalid }, "finished", 9000#, true, false) = "none")
    ' A finished inside the stale window is rechecked when the window ends (item 6a follow-up): a real never-played finish (a runtime longer than the file) is still "finished" then and holds; a stale
    ' finished after an error is followed by the new stream's buffering or playing, so a healthy stream is never stopped.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: a finish at 1.5 s of a never-played stream is rechecked, not held yet", sceneEvent(sceneState, "finished", 1500#, true, true) = "recheck")
    check("video: the recheck waits for the rest of the window", PlaybackRecheckMs(1500#) = 500#)
    check("video: at the window's end the still-finished never-played stream holds", PlaybackFinishHoldDue("finished", true, invalid))
    check("video: at the window's end a buffering stream is left alone", not PlaybackFinishHoldDue("buffering", true, invalid))
    check("video: at the window's end a playing stream is left alone", not PlaybackFinishHoldDue("playing", true, 1#))
    check("video: at the window's end a stream that played is left alone even if finished", not PlaybackFinishHoldDue("finished", true, 1#))
    ' ---- The stall watchdog (Fire's 20 s PLAYING_TIMEOUT): the limit, what the timer does when it fires, and a simulated run of the scene's arm/disarm wiring over the player's states and the scene's own moves ----
    check("stall: the limit is Fire's 20 s", PlaybackStallLimitMs() = 20000#)
    ' Fire's COLD_PLAYING_TIMEOUT (v1.0.0, #1215): the first play of a cold process waits 45 s to START; every later play, a stall after the picture, a resume and a seek wait 20 s.
    check("cold: the cold limit is Fire's 45 s", PlaybackColdStallLimitMs() = 45000#)
    ' The claim (Fire's coldPlay.getAndSet(false)): the first stream STARTED, once; the launch's stopped state, before any stream, claims nothing.
    launchClaim = PlaybackColdClaim(false, invalid, invalid)
    check("claim: before any stream starts nothing is claimed (the stick's first state is stopped)", not launchClaim.claimed and launchClaim.at = invalid)
    firstClaim = PlaybackColdClaim(launchClaim.claimed, launchClaim.at, 1000#)
    check("claim: the first stream started is the cold one", firstClaim.claimed and firstClaim.at = 1000# and PlaybackIsColdStream(firstClaim.at, 1000#))
    laterClaim = PlaybackColdClaim(firstClaim.claimed, firstClaim.at, 5000#)
    check("claim: claimed once, a later stream is not cold", laterClaim.at = 1000# and not PlaybackIsColdStream(laterClaim.at, 5000#))
    check("claim: no cold stream and no stream started is never cold", not PlaybackIsColdStream(invalid, 1000#) and not PlaybackIsColdStream(1000#, invalid))
    check("cold: the first stream before it plays gets 45 s", PlaybackStallLimitFor(true, false) = 45000#)
    check("cold: the first stream after it played (a stall) gets 20 s", PlaybackStallLimitFor(true, true) = 20000#)
    check("cold: any later stream gets 20 s, played or not", PlaybackStallLimitFor(false, false) = 20000# and PlaybackStallLimitFor(false, true) = 20000#)
    ' The stick's order (stallSimCold adds it): the player's "stopped" state arrives first with no stream, then the stream starts, then it buffers. #280 claimed at that first state and never got 45 s.
    coldBuf = { atMs: 0#, state: "buffering" }
    check("cold sim: the first stream buffering from t=0 is dead at 45 s", stallSimCold([coldBuf], 300000#) = 45000#)
    check("cold sim: the first stream that plays at 30 s (the 8 to 12 s parse, under load) is not killed", stallSimCold([coldBuf, { atMs: 30000#, state: "playing" }], 300000#) = -1#)
    check("cold sim: the first stream, once playing, then stalls at 50 s: dead at 70 s (20 s)", stallSimCold([coldBuf, { atMs: 30000#, state: "playing" }, { atMs: 50000#, state: "buffering" }], 300000#) = 70000#)
    check("cold sim: the retry (a new stream) after a cold timeout waits 20 s", stallSimCold([coldBuf, { atMs: 45000#, op: "stopStream" }, { atMs: 45100#, op: "newStream" }, { atMs: 45200#, state: "buffering" }], 300000#) = 65200#)
    check("cold sim: the first stream's first buffering is the only cold wait: a seek on it before it played restarts at 20 s", stallSimCold([coldBuf, { atMs: 10000#, op: "seek" }], 300000#) = 30000#)
    check("stall: still buffering the same held stream is dead", PlaybackStallStep("buffering", true, false, true) = "dead")
    check("stall: a paused transport is waited on", PlaybackStallStep("buffering", true, true, true) = "wait")
    check("stall: the player moved on, no stream is held or it is another stream: nothing", PlaybackStallStep("playing", true, false, true) = "none" and PlaybackStallStep("error", true, false, true) = "none" and PlaybackStallStep("buffering", false, false, true) = "none" and PlaybackStallStep("none", true, false, true) = "none" and PlaybackStallStep("buffering", true, false, false) = "none")
    buf = { atMs: 0#, state: "buffering" }
    check("stall sim: buffering from t=0 with no further state is dead at 20 s (a failing segment gives no error)", stallSim([buf], 300000#) = 20000#)
    check("stall sim: buffering that reaches playing at 19.9 s is never dead", stallSim([buf, { atMs: 19900#, state: "playing" }], 300000#) = -1#)
    check("stall sim: playing, then a stall at 5 s is dead at 25 s", stallSim([buf, { atMs: 1000#, state: "playing" }, { atMs: 5000#, state: "buffering" }], 300000#) = 25000#)
    check("stall sim: a stall that ends and starts again is timed from its own start", stallSim([buf, { atMs: 15000#, state: "playing" }, { atMs: 30000#, state: "buffering" }], 300000#) = 50000#)
    check("stall sim: an error before the limit is the error, the timer never fires", stallSim([buf, { atMs: 3000#, state: "error" }], 300000#) = -1#)
    check("stall sim: a second buffering state while armed does not push the limit out", stallSim([buf, { atMs: 5000#, state: "buffering" }], 300000#) = 20000#)
    ' A seek and a resume give the wait its own fresh 20 s (Fire's Seeking and Resumed timers); a paused stall is not timed.
    check("stall sim: a seek while buffering restarts the wait: dead 20 s after the seek", stallSim([buf, { atMs: 15000#, op: "seek" }], 300000#) = 35000#)
    check("stall sim: a seek while playing, then buffering at 6 s, is dead at 26 s", stallSim([buf, { atMs: 1000#, state: "playing" }, { atMs: 5000#, op: "seek" }, { atMs: 6000#, state: "buffering" }], 300000#) = 26000#)
    check("stall sim: a paused transport is never killed", stallSimPaused([buf], 0#, 100000#, true) = -1#)
    check("stall sim: paused until 30 s then resumed (a fresh 20 s from the resume) is dead at 50 s", stallSimPaused([buf, { atMs: 30000#, op: "resume" }], 30000#, 300000#, false) = 50000#)
    ' Nothing leaves the timer running when the stream is gone, and a fire for another stream does nothing: stopStream (a block change, a retry, a hold, sign-out, the guide's exit all go through it), a flip during the wait, a new stream that plays, and a disarm that was missed.
    check("stall sim: stopStream during the wait: never dead", stallSim([buf, { atMs: 10000#, op: "stopStream" }], 300000#) = -1#)
    check("stall sim: a channel flip during the wait: the old channel is never moved on", stallSim([buf, { atMs: 10000#, op: "flip" }], 300000#) = -1#)
    check("stall sim: a block change (stopStream, then the next block's stream playing): never dead", stallSim([buf, { atMs: 10000#, op: "stopStream" }, { atMs: 10100#, op: "newStream" }, { atMs: 10200#, state: "buffering" }, { atMs: 12000#, state: "playing" }], 300000#) = -1#)
    check("stall sim: the new stream that buffers gets its own full 20 s", stallSim([buf, { atMs: 10000#, op: "stopStream" }, { atMs: 10100#, op: "newStream" }, { atMs: 10200#, state: "buffering" }], 300000#) = 30200#)
    check("stall sim: a fire for another stream than the armed one does nothing even if the disarm was missed", stallSim([buf, { atMs: 10000#, op: "swap" }], 300000#) = -1#)
    check("video: at the window's end a stopped stream is left alone", not PlaybackFinishHoldDue("finished", false, invalid))
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: finished at 60 ms is rechecked", sceneEvent(sceneState, "finished", 60#, true, true) = "recheck")
    check("video: then buffering does nothing and the stream carries on", sceneEvent(sceneState, "buffering", 120#, true, true) = "none" and PlaybackFinishHoldDue("buffering", sceneState.hasStream, sceneState.playStartMs) = false)
    ' A clock step makes the elapsed time unknown: negative is unknown, never a finish held or ignored by accident.
    sceneState = sceneStart({ hasStream: false, playStartMs: invalid })
    check("video: a negative time since the start is unknown (ignored)", sceneEvent(sceneState, "finished", -5000#, true, true) = "none")
    check("video: the window itself is 2 s", PlaybackStaleFinishMs() = 2000#)
    ' The error with no session shows the rest card and does not stop the stream by itself: the model keeps playStartMs, and the stream is gone either way.
    sceneState = { hasStream: true, playStartMs: 1# }
    check("video: error with no session: dead, stream gone, finished ignored", sceneEvent(sceneState, "error", 2000#, false, false) = "dead" and not sceneState.hasStream and sceneEvent(sceneState, "finished", 2060#, false, false) = "none")
    ' The block timer while behind live (item 6a): a stream that has not played has nothing to catch up on, so the timer asks the schedule; one that has played leaves the catch-up to the transport.
    check("block timer: behind live and played holds back", PlaybackBlockTimerHeld(true, 1#))
    check("block timer: behind live and never played asks the schedule", not PlaybackBlockTimerHeld(true, invalid))
    check("block timer: live asks the schedule", not PlaybackBlockTimerHeld(false, 1#) and not PlaybackBlockTimerHeld(false, invalid))

    ' The retry at the place (item 6d; Fire BehindPlay.kt tuneAgain, Sitting.kt retries): one retry per block, live or behind; a paused play is not retried here; a place at the cut is the item's end.
    check("retry: a live play with the retry free retries", PlaybackRetryPlan(false, false, false, 0#, minutes(20)).action = "retry")
    check("retry: a behind play with the retry free retries", PlaybackRetryPlan(false, false, true, minutes(5), minutes(20)).action = "retry")
    check("retry: the retry taken goes dead", PlaybackRetryPlan(true, false, false, 0#, minutes(20)).action = "dead")
    check("retry: the retry taken behind goes dead", PlaybackRetryPlan(true, false, true, minutes(5), minutes(20)).action = "dead")
    check("retry: a paused play is held, not retried", PlaybackRetryPlan(false, true, true, minutes(5), minutes(20)).action = "hold")
    check("retry: a paused play at the cut starts nothing by itself", PlaybackRetryPlan(false, true, true, minutes(20), minutes(20)).action = "hold")
    check("retry: a paused play past the cut with the retry taken is held too", PlaybackRetryPlan(true, true, true, minutes(21), minutes(20)).action = "hold")
    check("retry: a place at the cut is the item's end", PlaybackRetryPlan(false, false, true, minutes(20), minutes(20)).action = "end")
    check("retry: a place past the cut is the item's end, even with the retry taken", PlaybackRetryPlan(true, false, true, minutes(21), minutes(20)).action = "end")
    check("retry: one millisecond before the cut retries", PlaybackRetryPlan(false, false, true, minutes(20) - 1#, minutes(20)).action = "retry")
    check("retry: a live play is not an end by place", PlaybackRetryPlan(false, false, false, minutes(30), minutes(20)).action = "retry")
    check("retry: the key names the channel and the block", PlaybackRetryKey("synthetic-channel-1", 5000000000#) = PlaybackRetryKey("synthetic-channel-1", 5000000000#))
    ' Real epoch milliseconds: the key keeps every digit, so two blocks a millisecond apart (or a day apart) never share a retry.
    check("retry: epoch-ms block starts a millisecond apart have other keys", PlaybackRetryKey("c", 1760000000123#) <> PlaybackRetryKey("c", 1760000000124#))
    check("retry: the same epoch-ms block start has the same key", PlaybackRetryKey("c", 1760000000123#) = PlaybackRetryKey("c", 1760000000123#))
    check("retry: epoch-ms starts a whole second apart have other keys", PlaybackRetryKey("c", 1760000000000#) <> PlaybackRetryKey("c", 1760000001000#))
    check("retry: an epoch-ms start keeps its milliseconds in the key", PlaybackRetryKey("c", 1760000000007#) = "c@1760000000.007")
    check("retry: another block has another key", PlaybackRetryKey("synthetic-channel-1", 5000000000#) <> PlaybackRetryKey("synthetic-channel-1", 5001800000#))
    check("retry: another channel has another key", PlaybackRetryKey("synthetic-channel-1", 5000000000#) <> PlaybackRetryKey("synthetic-channel-2", 5000000000#))
    check("retry: the place is the player's position when it says", PlaybackRetryPlace(90000#, minutes(5), 0#) = 90000#)
    check("retry: the place is the estimate when the player cannot say", PlaybackRetryPlace(invalid, minutes(5), 0#) = minutes(5))
    check("retry: a player position of 0 (after an error) is not trusted", PlaybackRetryPlace(0#, minutes(5), 0#) = minutes(5))
    check("retry: the place is never before the in-point", PlaybackRetryPlace(1000#, minutes(5), minutes(2)) = minutes(2) and PlaybackRetryPlace(invalid, 1000#, minutes(2)) = minutes(2))
    check("retry: a paused play's place is the transport's, not the player's stale position", PlaybackRetryPlace(90000#, minutes(5), 0#, true) = minutes(5))
    ' The sequence: error, retry (taken), error again: dead; a new block has its retry again.
    taken = ""
    key = PlaybackRetryKey("synthetic-channel-1", 5000000000#)
    check("retry: sequence: the first error retries", PlaybackRetryPlan(taken = key, false, false, 0#, minutes(20)).action = "retry")
    taken = key
    check("retry: sequence: the second error in the block is dead", PlaybackRetryPlan(taken = key, false, false, 0#, minutes(20)).action = "dead")
    key = PlaybackRetryKey("synthetic-channel-1", 5001800000#)
    check("retry: sequence: the next block has its retry", PlaybackRetryPlan(taken = key, false, false, 0#, minutes(20)).action = "retry")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' The scene's wiring, as a model: the timer is armed when the player enters buffering (and not re-armed while armed), stopped on any other state, on stopStream, on a flip, and restarted by a seek or a resume; when it fires
' PlaybackStallStep decides: "dead" ends the run, "wait" arms it again. `events` are { atMs, state } or { atMs, op } with op "seek", "resume", "stopStream", "flip", "newStream" (a new stream is held) or "swap" (the stream changes with
' no disarm). Returns the time the play was taken for dead, or -1 if never within `endMs`.
function stallSim(events as object, endMs as double) as double
    return stallSimRun(events, 0#, endMs, false, false)
end function

' The same where the first stream is the launch's cold one (Fire's coldPlay): its wait for the first picture is PlaybackColdStallLimitMs.
function stallSimCold(events as object, endMs as double) as double
    launch = [{ atMs: 0#, state: "stopped" }, { atMs: 0#, op: "newStream" }]
    for each event in events
        launch.push(event)
    end for
    return stallSimRun(launch, 0#, endMs, false, true)
end function

' The same with the transport paused until `pausedUntilMs` (or the whole run when `always`).
function stallSimPaused(events as object, pausedUntilMs as double, endMs as double, always as boolean) as double
    return stallSimRun(events, pausedUntilMs, endMs, always, false)
end function

function stallSimRun(events as object, pausedUntilMs as double, endMs as double, always as boolean, coldFirst as boolean) as double
    limitMs = PlaybackStallLimitMs()
    played = false
    armed = false
    armedAt = 0#
    armedStream = 1
    stream = 1
    hasStream = true
    state = "none"
    ' As the scene does (LiveScene claimCold): the cold stream is the first one STARTED. A cold run begins with no stream (the launch's "stopped" state comes first, as on the stick) and an event op "newStream" starts it; any other run begins with its first stream already started and claimed.
    claimed = not coldFirst
    coldAt = invalid
    startedAt = stream
    if coldFirst
        hasStream = false
        startedAt = invalid
    end if
    index = 0
    now = 0#
    while now <= endMs
        while index < events.count() and events[index].atMs <= now
            event = events[index]
            index = index + 1
            op = event.lookup("op")
            if op = invalid
                state = event.state
                if state = "playing"
                    played = true
                end if
                if state = "buffering"
                    if not armed
                        armed = true
                        armedAt = event.atMs
                        armedStream = stream
                        limitMs = PlaybackStallLimitFor(PlaybackIsColdStream(coldAt, startedAt), played)
                    end if
                else
                    armed = false
                end if
            else if op = "stopStream"
                armed = false
                hasStream = false
                state = "none"
            else if op = "newStream"
                stream = stream + 1
                startedAt = stream
                claim = PlaybackColdClaim(claimed, coldAt, startedAt)
                claimed = claim.claimed
                coldAt = claim.at
                hasStream = true
                played = false
                state = "none"
            else if op = "flip"
                armed = false
            else if op = "swap"
                stream = stream + 1
            else if op = "seek" or op = "resume"
                armed = false
                if state = "buffering" and hasStream
                    armed = true
                    armedAt = event.atMs
                    armedStream = stream
                    limitMs = PlaybackStallLimitMs()
                end if
            end if
        end while
        if armed and now - armedAt >= limitMs
            isPaused = always or now < pausedUntilMs
            act = PlaybackStallStep(state, hasStream, isPaused, armedStream = stream)
            armed = false
            if act = "dead"
                return now
            else if act = "wait"
                armed = true
                armedAt = now
                armedStream = stream
            end if
        end if
        now = now + 100#
    end while
    return -1#
end function
