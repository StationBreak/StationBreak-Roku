' Headless test for src/source/jellyfin/JfReportWire.bs: the playback reporting requests and the user-data answer. Ported from the
' Vega OS port's reportWire tests and the reference's ReportingTest request shapes. All ids are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub reason(name as string, r as object, kind as string)
    check(name, not r.ok and JfSame(r.reason, kind))
end sub

function item() as string
    return "aaaaaaaabbbbbbbbccccccccdddddddd"
end function

function src() as string
    return "11111111222222223333333344444444"
end function

function sec() as object
    return JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
end function

function session(address as object) as object
    identity = { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" }
    return { address: address, acknowledgement: invalid, bound: true, token: "tok-secret-0001", deviceId: "0123456789abcdef0123456789abcdef", identity: identity }
end function

function report() as object
    return { itemId: item(), sourceId: src(), playSessionId: "ps1", positionMs: 90000#, isPaused: false, playMethod: "Transcode", canSeek: false }
end function

function resp(status as integer, body as dynamic) as object
    return { status: status, headers: {}, body: body }
end function

sub main()
    m.total = 0
    m.failed = 0
    q = Chr(34)
    full = "{" + q + "ItemId" + q + ":" + q + item() + q + "," + q + "MediaSourceId" + q + ":" + q + src() + q + "," + q + "PositionTicks" + q + ":900000000," + q + "PlaySessionId" + q + ":" + q + "ps1" + q

    ' ---- Bodies ----
    start = JfReportBody(report(), true, false)
    check("start body: members in the reference's order", start.ok and start.value = full + "," + q + "IsPaused" + q + ":false," + q + "PlayMethod" + q + ":" + q + "Transcode" + q + "," + q + "CanSeek" + q + ":false}")
    stopped = JfReportBody(report(), false, true)
    check("stopped body: no paused members, Failed true", stopped.ok and stopped.value = full + "," + q + "Failed" + q + ":true}")
    plain = JfReportBody(report(), false, false)
    check("stopped body without failure: no Failed member", plain.ok and plain.value = full + "}")
    noSession = report()
    noSession.playSessionId = invalid
    noMethod = report()
    noMethod.playMethod = invalid
    check("a missing play session is left out", Instr(1, JfReportBody(noSession, true, false).value, "PlaySessionId") = 0)
    check("a missing play method is left out", Instr(1, JfReportBody(noMethod, true, false).value, "PlayMethod") = 0)
    paused = report()
    paused.isPaused = true
    check("a paused report says so", Instr(1, JfReportBody(paused, true, false).value, q + "IsPaused" + q + ":true") > 0)
    zero = report()
    zero.positionMs = 0#
    check("position 0 is 0 ticks", Instr(1, JfReportBody(zero, true, false).value, q + "PositionTicks" + q + ":0,") > 0)
    badItem = report()
    badItem.itemId = "../x"
    reason("an item id that is not a segment is refused", JfReportBody(badItem, true, false), "Unknown")
    badMethod = report()
    badMethod.playMethod = "Teleport"
    reason("an unknown play method is refused", JfReportBody(badMethod, true, false), "Unknown")
    badPaused = report()
    badPaused.isPaused = "no"
    reason("a paused flag that is not a boolean is refused", JfReportBody(badPaused, true, false), "Unknown")
    reason("no report at all is refused", JfReportBody(invalid, true, false), "Unknown")

    ' ---- Requests ----
    r = JfReqReportStart(report())
    check("start: POST Sessions/Playing, token in the header", r.ok and r.value.method = "POST" and r.value.path = "Sessions/Playing" and r.value.tokenBearing and r.value.carriesSecret = "authHeader")
    r = JfReqReportProgress(report())
    check("progress: POST Sessions/Playing/Progress with the paused members", r.ok and r.value.path = "Sessions/Playing/Progress" and Instr(1, r.value.body, "IsPaused") > 0)
    r = JfReqReportStopped(report(), true)
    check("stopped: POST Sessions/Playing/Stopped, Failed, no paused members", r.ok and r.value.path = "Sessions/Playing/Stopped" and Instr(1, r.value.body, "Failed") > 0 and Instr(1, r.value.body, "IsPaused") = 0)
    r = JfReqUserData(item())
    check("user data: GET UserItems/{id}/UserData", r.ok and r.value.method = "GET" and r.value.path = "UserItems/" + item() + "/UserData" and r.value.body = invalid and r.value.tokenBearing)
    r = JfReqMarkPlayed(item())
    check("mark played: POST UserPlayedItems/{id} with an empty body", r.ok and r.value.method = "POST" and r.value.path = "UserPlayedItems/" + item() and JfSame(r.value.body, ""))
    check("every reporting call waits at most 5 s", JfReqReportStart(report()).value.timeoutMs = 5000 and JfReqReportStopped(report(), false).value.timeoutMs = 5000 and JfReqUserData(item()).value.timeoutMs = 5000 and JfReqMarkPlayed(item()).value.timeoutMs = 5000)
    check("the plan takes the request's shorter wait", JfTimeoutMs(JfReqMarkPlayed(item()).value) = 5000 and JfTimeoutMs(JfReqUsersMe().value) = 30000)
    check("the probe takes a shorter wait than its 20 s when the request asks (the Libraries peek: 8 s)", JfTimeoutMs({ timeoutMs: 8000, identityHeader: false }) = 8000 and JfTimeoutMs({ identityHeader: false }) = 20000)
    check("a wait outside 1 to 30 s is ignored", JfTimeoutMs({ timeoutMs: 10 }) = 30000 and JfTimeoutMs({ timeoutMs: 999999 }) = 30000)
    reason("user data: a bad id is refused", JfReqUserData(invalid), "Unknown")
    reason("mark played: a bad id is refused", JfReqMarkPlayed(123), "Unknown")
    check("no request puts the item in the query", JfReqMarkPlayed(item()).value.query.count() = 0 and JfReqReportStart(report()).value.query.count() = 0)

    ' ---- Every request passes the transport's one entry point ----
    built = [
        ["start", JfReqReportStart(report())]
        ["progress", JfReqReportProgress(report())]
        ["stopped", JfReqReportStopped(report(), false)]
        ["stopped after a failure", JfReqReportStopped(report(), true)]
        ["user data", JfReqUserData(item())]
        ["mark played", JfReqMarkPlayed(item())]
    ]
    for each entry in built
        check(entry[0] + ": the transport accepts it", JfPrepareCall(entry[1].value, session(sec()), JfTransportProfile()).ok)
    end for
    marked = JfPrepareCall(JfReqMarkPlayed(item()).value, session(sec()), JfTransportProfile())
    if marked.ok
        check("mark played: sent as a POST to UserPlayedItems/{id} with an empty body", JfSame(marked.value.method, "POST") and JfSame(marked.value.url, "https://media.example.com:8920/jf/UserPlayedItems/" + item()) and JfSame(marked.value.body, ""))
    end if

    ' ---- Answers ----
    check("reported: a 204 is success", JfParseAnswer("reported", resp(204, ""), {}).ok)
    reason("reported: a 401 is an expired session", JfParseAnswer("reported", resp(401, ""), {}), "SessionExpired")
    u = JfParseAnswer("userData", resp(200, "{" + q + "PlaybackPositionTicks" + q + ":1234567890," + q + "Played" + q + ":true}"), {})
    check("user data: ticks to ms (floored), played", u.ok and u.value.positionMs = 123456# and u.value.played = true)
    big = JfParseAnswer("userData", resp(200, "{" + q + "PlaybackPositionTicks" + q + ":72000000000000}"), {})
    check("user data: a position past 2^31 ticks", big.ok and big.value.positionMs = 7200000000# and big.value.played = false)
    empty = JfParseAnswer("userData", resp(200, "{}"), {})
    check("user data: absent fields are 0 and not played", empty.ok and empty.value.positionMs = 0# and empty.value.played = false)
    neg = JfParseAnswer("userData", resp(200, "{" + q + "PlaybackPositionTicks" + q + ":-5}"), {})
    check("user data: a negative position is the start", neg.ok and neg.value.positionMs = 0#)
    reason("user data: a null position fails", JfParseAnswer("userData", resp(200, "{" + q + "PlaybackPositionTicks" + q + ":null}"), {}), "NotJellyfin")
    reason("user data: a fractional position fails", JfParseAnswer("userData", resp(200, "{" + q + "PlaybackPositionTicks" + q + ":1.5}"), {}), "NotJellyfin")
    reason("user data: a text played flag fails", JfParseAnswer("userData", resp(200, "{" + q + "Played" + q + ":" + q + "yes" + q + "}"), {}), "NotJellyfin")
    reason("user data: not an object fails", JfParseAnswer("userData", resp(200, "[1]"), {}), "NotJellyfin")
    reason("user data: a 401 is an expired session", JfParseAnswer("userData", resp(401, ""), {}), "SessionExpired")

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
