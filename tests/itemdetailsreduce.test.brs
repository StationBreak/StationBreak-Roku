' Headless tests of source/playback/ItemDetailsReduce.bs: what the fetch task hands back for the info panel. A failure carries no server text; an answer is keyed by the item asked.
' Synthetic ids and text only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub Main()
    m.total = 0
    m.failed = 0
    id = "0123456789abcdef0123456789abcdef"
    good = JfOk({ overview: "Synthetic overview.", year: 1999, genres: ["Drama"], runtimeMinutes: 90 })
    got = ItemDetailsReduce(id, good)
    check("an ok answer is its details, keyed by the item asked", got.kind = "details" and got.itemId = id and got.details.overview = "Synthetic overview." and got.details.year = 1999 and got.details.runtimeMinutes = 90 and got.reason = "")
    check("not sent is its own kind (never a failure)", ItemDetailsReduce(id, { ok: false, reason: "NotSent", causes: [] }).kind = "notsent")
    expired = ItemDetailsReduce(id, JfFail("SessionExpired"))
    check("a refused session is failed with its reason", expired.kind = "failed" and expired.reason = "SessionExpired" and expired.details = invalid and expired.itemId = id)
    for each why in ["ServerError", "NotFound", "NotJellyfin", "Unknown", "Timeout"]
        r = ItemDetailsReduce(id, JfFail(why))
        check("any other failure (" + why + ") is just failed", r.kind = "failed" and r.reason = "Failed")
    end for
    leak = ItemDetailsReduce(id, { ok: false, reason: "ServerError", causes: ["SECRET server text", "http://media.example/x"] })
    text = FormatJson(leak)
    check("a failure keeps no cause, URL or server text", leak.kind = "failed" and instr(1, text, "SECRET") = 0 and instr(1, text, "media.example") = 0 and instr(1, text, "causes") = 0)
    check("nonsense in, failed out", ItemDetailsReduce(id, invalid).kind = "failed" and ItemDetailsReduce(id, "x").kind = "failed" and ItemDetailsReduce(id, { ok: true }).kind = "failed" and ItemDetailsReduce(id, { ok: true, value: 5 }).kind = "failed")
    check("an asked id that is not text is an empty id, still reduced", ItemDetailsReduce(invalid, good).itemId = "" and ItemDetailsReduce(5, good).kind = "details")
    check("the parser's own answer goes through whole", ItemDetailsReduce(id, JfParseItemDetails({ status: 200, headers: {}, body: FormatJson({ Id: id, Overview: "<b>Hi</b>", Genres: ["Drama"] }) }, id)).details.overview = "Hi")
    check("a parser failure goes through as failed", ItemDetailsReduce(id, JfParseItemDetails({ status: 401, headers: {}, body: "" }, id)).reason = "SessionExpired")
    ' The wait for the answer is Fire's 20 s call timeout (ClientFactory.kt), inside what the transport accepts (JfTimeoutMs: 1000 to 30000), and a timed-out call is a failed answer (no overview, nothing else).
    check("the details wait is the reference's 20 s call timeout", ItemDetailsTimeoutMs() = 20000 and ItemDetailsTimeoutMs() >= 1000 and ItemDetailsTimeoutMs() <= 30000)
    timedOut = ItemDetailsReduce(id, { ok: false, reason: "Timeout", causes: [] })
    check("a timed-out call is a failed answer that keeps nothing", timedOut.kind = "failed" and timedOut.details = invalid and timedOut.reason = "Failed")
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
