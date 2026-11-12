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

function minutes(n as integer) as double
    return (0# + n) * 60000#
end function

function hid(n as integer) as string
    return Right(String(32, "0") + n.toStr(), 32)
end function

function inputOf() as object
    return {
        baseUrl: "http://192.0.2.10:8096",
        itemId: hid(7),
        mediaSourceId: hid(8),
        playSessionId: "synthetic-session-01",
        deviceId: "synthetic-device-01",
        token: "synthetic-token-0001"
    }
end function

function refused(input as object, offsetMs as double) as boolean
    result = PlaybackContent(input, offsetMs)
    return result.ok = false and type(result.reason) = "String" and result.value = invalid
end function

' A refusal never repeats what it was given.
function reasonLeaksNothing(input as object, offsetMs as double) as boolean
    result = PlaybackContent(input, offsetMs)
    reason = result.reason
    for each key in input
        value = input[key]
        if type(value) = "String" and len(value) > 3
            if instr(1, reason, value) > 0
                return false
            end if
        end if
    end for
    return true
end function

function blockOf(startMs as double, endMs as double, itemNumber as dynamic) as object
    itemId = invalid
    if type(itemNumber) <> "Invalid"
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
    expected = "http://192.0.2.10:8096/Videos/" + hid(7) + "/master.m3u8?MediaSourceId=" + hid(8) + "&PlaySessionId=synthetic-session-01"
    expected = expected + "&VideoCodec=h264&AudioCodec=aac&MaxAudioChannels=2&TranscodingMaxAudioChannels=2&MaxWidth=1920&MaxHeight=1080"
    expected = expected + "&h264-level=41&h264-profile=high,main,baseline,constrainedbaseline&h264-videobitdepth=8"
    expected = expected + "&MaxStreamingBitrate=12000000&VideoBitrate=11808000&AudioBitrate=192000&SegmentContainer=ts"
    expected = expected + "&BreakOnNonKeyFrames=True&AllowVideoStreamCopy=true&AllowAudioStreamCopy=true"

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
    sub1.baseUrl = "HTTP://192.0.2.10"
    check("base: scheme in capitals, no port", Left(PlaybackContent(sub1, 0#).value.url, 38) = "http://192.0.2.10/Videos/" + Left(hid(7), 13))
    sub1.baseUrl = "http://[2001:db8::10]:8096"
    check("base: a bracketed IPv6 address", Left(PlaybackContent(sub1, 0#).value.url, 28) = "http://[2001:db8::10]:8096/V")
    for each bad in ["", "   ", "192.0.2.10:8096", "ftp://192.0.2.10", "file:///etc/passwd", "javascript:alert(1)", "http://", "http:///x", "https://", "http://user:pw@192.0.2.10", "http://user@192.0.2.10", "http://192.0.2.10:8096?x=1", "http://192.0.2.10:8096#frag", "http://192.0.2.10:8096/a?b", "http://192.0.2.10:0", "http://192.0.2.10:65536", "http://192.0.2.10:80a", "http://192.0.2.10:", "http://192.0.2.10/../x", "http://192.0.2.10/a/./b", "http://192.0.2.10/a b", "http://192.0.2.10\x", "http://exa mple.test", "http://ex" + chr(10) + "ample.test", "http://[::1", "http://a_b.test", "http://.test", "http:/192.0.2.10", "http://192.0.2.10//x"]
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
    check("token: a refusal does not echo the token", reasonLeaksNothing({ baseUrl: "http://192.0.2.10:8096", itemId: hid(7), deviceId: "synthetic-device-01", token: "synthetic token 0001" }, 0#))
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

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
