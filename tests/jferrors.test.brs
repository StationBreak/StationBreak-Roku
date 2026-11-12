' Headless test for src/source/jellyfin/JfErrors.bs: the mapping of statuses and transport failures to error kinds, the byte cap and
' the paging bounds. Cases are ported from ErrorMapperTest.kt and the Vega errorMapper and apiClient tests.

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

function resp(status as integer, body as dynamic) as object
    return { status: status, headers: {}, body: body }
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- Status ----
    reason("401 without a token is a wrong password", JfFromStatus(401, false), "HttpUnauthorized")
    reason("401 with a token is an expired session", JfFromStatus(401, true), "SessionExpired")
    reason("403", JfFromStatus(403, false), "HttpForbidden")
    reason("403 with a token", JfFromStatus(403, true), "HttpForbidden")
    reason("404", JfFromStatus(404, false), "NotFound")
    for each code in [500, 502, 503, 599]
        reason("server error " + stri(code), JfFromStatus(code, false), "ServerError")
    end for
    for each code in [400, 405, 418, 429, 600, 199, 0, -1, 100]
        reason("other status " + stri(code), JfFromStatus(code, false), "Unknown")
    end for
    reason("a status that is not a number", JfFromStatus("401", false), "Unknown")
    reason("a missing status", JfFromStatus(invalid, false), "Unknown")
    check("a status failure has no causes", JfFromStatus(500, false).causes.count() = 0)

    ' ---- Transport ----
    pairs = [
        ["dns", "DnsFailure"], ["refused", "ConnectionRefused"], ["unreachable", "NetworkUnreachable"], ["timeout", "Timeout"],
        ["tls-untrusted", "TlsUntrusted"], ["tls-hostname", "TlsHostnameMismatch"], ["tls-expired", "TlsCertificateExpired"],
        ["tls-not-yet-valid", "TlsCertificateNotYetValid"], ["tls-handshake", "TlsHandshakeFailed"], ["not-tls", "NotTls"], ["other", "Unknown"]
    ]
    for each pair in pairs
        r = JfFromTransport(pair[0])
        check("transport " + pair[0], not r.ok and JfSame(r.reason, pair[1]) and r.causes.count() = 1 and JfSame(r.causes[0], pair[0]))
    end for
    r = JfFromTransport("connect to https://media.example.com:8096 failed: token=SECRET123")
    check("an unknown failure is other and copies nothing", not r.ok and r.reason = "Unknown" and JfSame(r.causes[0], "other") and instr(1, FormatJson(r), "SECRET") = 0 and instr(1, FormatJson(r), "media") = 0)
    r = JfFromTransport(5)
    check("a failure that is not text is other", not r.ok and JfSame(r.causes[0], "other"))
    r = JfFromTransport(invalid)
    check("no failure is other", not r.ok and JfSame(r.causes[0], "other"))
    check("an upper-case name is not the table's", JfSame(JfFromTransport("DNS").causes[0], "other"))
    check("a kind outside the list becomes Unknown", JfSame(JfFail("SomethingElse").reason, "Unknown"))
    check("every kind in the list is kept", JfFail("NotJellyfin").reason = "NotJellyfin" and JfFail("TransportUnsafe").reason = "TransportUnsafe")

    ' ---- The fallback to http (ADR-0014, decision 1) ----
    check("refused falls back", JfAllowsHttpFallback("ConnectionRefused"))
    check("unreachable falls back", JfAllowsHttpFallback("NetworkUnreachable"))
    check("a plaintext answer falls back", JfAllowsHttpFallback("NotTls"))
    for each kind in ["TlsHandshakeFailed", "TlsUntrusted", "TlsHostnameMismatch", "TlsCertificateExpired", "Timeout", "DnsFailure", "Unknown", "ServerError"]
        check(kind + " never falls back", not JfAllowsHttpFallback(kind))
    end for

    ' ---- The response check ----
    r = JfBodyOf(resp(200, "{}"), false, 100)
    check("a 200 gives its body", r.ok and JfSame(r.value, "{}"))
    check("a 204 with an empty body is a body", JfBodyOf(resp(204, ""), false, 100).ok)
    reason("a 301 is a redirect", JfBodyOf(resp(301, "moved"), false, 100), "Redirected")
    reason("a 302 is a redirect", JfBodyOf(resp(302, ""), true, 100), "Redirected")
    reason("a 399 is a redirect", JfBodyOf(resp(399, ""), false, 100), "Redirected")
    reason("a 401 without a token", JfBodyOf(resp(401, ""), false, 100), "HttpUnauthorized")
    reason("a 401 with a token", JfBodyOf(resp(401, ""), true, 100), "SessionExpired")
    reason("a 404", JfBodyOf(resp(404, ""), false, 100), "NotFound")
    reason("a 500", JfBodyOf(resp(500, "boom"), false, 100), "ServerError")
    reason("a 199", JfBodyOf(resp(199, ""), false, 100), "Unknown")
    reason("a 300 is a redirect, not unknown", JfBodyOf(resp(300, ""), false, 100), "Redirected")
    reason("a body at the cap plus one", JfBodyOf(resp(200, string(101, "a")), false, 100), "ServerError")
    check("a body at the cap is read", JfBodyOf(resp(200, string(100, "a")), false, 100).ok)
    reason("the transport's tooLarge flag", JfBodyOf({ status: 200, headers: {}, body: "", tooLarge: true }, false, 100), "ServerError")
    reason("tooLarge on a 500 is still a server error", JfBodyOf({ status: 500, headers: {}, body: "", tooLarge: true }, false, 100), "ServerError")
    check("tooLarge false is read", JfBodyOf({ status: 200, headers: {}, body: "{}", tooLarge: false }, false, 100).ok)
    reason("a byte count over the cap", JfBodyOf({ status: 200, headers: {}, body: "{}", bodyBytes: 101 }, false, 100), "ServerError")
    check("a byte count at the cap", JfBodyOf({ status: 200, headers: {}, body: "{}", bodyBytes: 100 }, false, 100).ok)
    reason("a byte count that is not a number", JfBodyOf({ status: 200, headers: {}, body: "{}", bodyBytes: "1" }, false, 100), "ServerError")
    reason("a negative byte count", JfBodyOf({ status: 200, headers: {}, body: "{}", bodyBytes: -1 }, false, 100), "ServerError")
    reason("a body that is not text", JfBodyOf(resp(200, 5), false, 100), "Unknown")
    reason("no body", JfBodyOf({ status: 200, headers: {} }, false, 100), "Unknown")
    reason("a status that is not a number", JfBodyOf({ status: "200", headers: {}, body: "{}" }, false, 100), "Unknown")
    reason("a response that is not an object", JfBodyOf("200", false, 100), "Unknown")
    reason("no response", JfBodyOf(invalid, false, 100), "Unknown")
    check("the real caps", JfMaxBodyBytes() = 1048576 and JfProbeMaxBodyBytes() = 65536 and JfMaxPageSize() = 200)
    big = JfBodyOf({ status: 200, headers: {}, body: "{}", bodyBytes: JfMaxBodyBytes() + 1 }, false, JfMaxBodyBytes())
    reason("a body over 1 MiB is refused before decoding", big, "ServerError")
    check("a refused body is never in the failure", instr(1, FormatJson(JfBodyOf(resp(500, "token=SECRET"), false, 100)), "SECRET") = 0)

    ' ---- Paging ----
    r = JfNextPage(0, 0, invalid, 200)
    check("the first page is asked for", r.ok and r.value.startIndex = 0 and r.value.limit = 200)
    r = JfNextPage(0, 200, 450, 200)
    check("the second page follows", r.ok and r.value.startIndex = 200 and r.value.limit = 200)
    r = JfNextPage(200, 200, 450, 200)
    check("the third page follows", r.ok and r.value.startIndex = 400)
    r = JfNextPage(400, 50, 450, 200)
    check("the walk is complete at the total", r.ok and type(r.value) = "Invalid")
    r = JfNextPage(0, 0, 0, 200)
    check("an empty library is complete", r.ok and type(r.value) = "Invalid")
    r = JfNextPage(0, 0, invalid, 1)
    check("a limit of 1 is allowed", r.ok and r.value.limit = 1)
    reason("a limit of 0", JfNextPage(0, 0, invalid, 0), "Unknown")
    reason("a limit over the page size", JfNextPage(0, 0, invalid, 201), "Unknown")
    reason("a negative start", JfNextPage(-1, 0, invalid, 200), "Unknown")
    reason("a page with more items than asked for", JfNextPage(0, 201, 450, 200), "NotJellyfin")
    reason("a total over the cap", JfNextPage(0, 200, JfMaxTotalItems() + 1, 200), "ServerError")
    check("a total at the cap is accepted", JfNextPage(0, 200, JfMaxTotalItems(), 200).ok)
    reason("a walk past the total", JfNextPage(400, 100, 450, 200), "ServerError")
    reason("a total that is not a number", JfNextPage(0, 10, "450", 200), "ServerError")
    reason("a negative total", JfNextPage(0, 0, -1, 200), "ServerError")
    reason("no total after the first page", JfNextPage(200, 200, invalid, 200), "ServerError")
    reason("an empty page before the total is an error, not a quiet stop", JfNextPage(0, 0, 450, 200), "ServerError")
    walk = 0
    start = 0
    guard = 0
    total = 1234
    received = 0
    r = JfNextPage(0, 0, invalid, 200)
    while r.ok and type(r.value) <> "Invalid" and guard < 100
        start = r.value.startIndex
        received = total - start
        if received > 200
            received = 200
        end if
        walk = walk + received
        guard = guard + 1
        r = JfNextPage(start, received, total, 200)
    end while
    check("a walk reads exactly the total", walk = 1234 and guard = 7)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
