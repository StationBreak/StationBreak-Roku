' Headless test for src/source/jellyfin/JfTransportPlan.bs and JfTransportParse.bs: what the Roku transport is told to send, the checks
' made before anything is sent, the failure names read from a response code, the answer handed to a parser, and which parser reads it.
' No network here: roUrlTransfer is in JellyfinTask, which is not tested headless. All addresses, ids and secrets are made up
' (10.0.0.x stands for a private host).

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

function sec() as object
    return JfServerAddress("https", "media.example.com", 8920, "/jf", false).value
end function

function lan() as object
    return JfServerAddress("http", "10.0.0.5", 8096, "", false).value
end function

function wan() as object
    return JfServerAddress("http", "media.example.com", 8096, "", false).value
end function

function identity() as object
    return { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" }
end function

function tokenText() as string
    return "tok-secret-0001"
end function

function session(address as object) as object
    return { address: address, acknowledgement: invalid, bound: true, token: tokenText(), deviceId: "0123456789abcdef0123456789abcdef", identity: identity() }
end function

function strict() as object
    return { refusesRedirects: true }
end function

function resp(status as integer, body as dynamic) as object
    return { status: status, headers: {}, body: body }
end function

sub main()
    m.total = 0
    m.failed = 0
    q = chr(34)

    ' ---- The profile: nothing has shown that roUrlTransfer can refuse a redirect ----
    check("the Roku transport is not yet shown to refuse redirects", JfTransportProfile().refusesRedirects = false)

    ' ---- A plan for a plain read ----
    users = JfReqUsersMe().value
    p = JfPrepareCall(users, session(sec()), JfTransportProfile())
    check("a token-bearing read plans", p.ok)
    if p.ok
        plan = p.value
        check("method", JfSame(plan.method, "GET"))
        check("url is the address, subpath and path", JfSame(plan.url, "https://media.example.com:8920/jf/Users/Me"))
        check("authorization carries the token", instr(1, plan.headers["Authorization"], "Token=" + q + tokenText() + q) > 0)
        check("accept is kept", JfSame(plan.headers["Accept"], "application/json"))
        check("no body on a read", plan.body = invalid)
        check("cap from the description", plan.maxBodyBytes = users.maxBodyBytes)
        check("a timeout", plan.timeoutMs > 0 and plan.timeoutMs <= 60000)
        check("https is flagged", plan.https = true)
        check("token-bearing is carried", plan.tokenBearing = true)
    end if
    plain = JfPrepareCall(users, session(lan()), JfTransportProfile())
    check("a private cleartext address needs no acknowledgement", plain.ok)
    if plain.ok
        check("http is flagged", plain.value.https = false)
        check("default port is explicit in the url", JfSame(plain.value.url, "http://10.0.0.5:8096/Users/Me"))
    end if

    ' ---- The probe carries no identity, token or credentials ----
    probe = JfPrepareCall(JfReqPublicInfo().value, session(wan()), JfTransportProfile())
    check("the probe may go to a public cleartext address unacknowledged (nothing secret in it)", probe.ok)
    if probe.ok
        check("the probe sends no Authorization", not probe.value.headers.doesExist("Authorization"))
        check("the probe has a shorter body cap", probe.value.maxBodyBytes = JfProbeMaxBodyBytes())
    end if

    ' ---- Cleartext rules (ADR-0014) ----
    reason("an identity-bearing call to a public cleartext address is refused", JfPrepareCall(users, session(wan()), JfTransportProfile()), "CleartextNotConfirmed")
    acked = session(wan())
    acked.acknowledgement = wan()
    check("the same call with that address acknowledged goes", JfPrepareCall(users, acked, JfTransportProfile()).ok)
    other = session(wan())
    other.acknowledgement = JfServerAddress("http", "media.example.com", 8097, "", false).value
    reason("an acknowledgement for another port does not count", JfPrepareCall(users, other, JfTransportProfile()), "CleartextNotConfirmed")
    fb = JfServerAddress("http", "10.0.0.5", 8096, "", true).value
    reason("a private host reached by fallback still needs the acknowledgement", JfPrepareCall(users, session(fb), JfTransportProfile()), "CleartextNotConfirmed")

    ' ---- A password or Quick Connect secret in a body: only over a transport shown to refuse redirects ----
    pw = JfReqPasswordSignIn("alice", "pa" + q + "ss").value
    reason("a password sign-in is refused on a transport not shown to refuse redirects", JfPrepareCall(pw, session(sec()), JfTransportProfile()), "TransportUnsafe")
    reason("the same on an explicit false", JfPrepareCall(pw, session(sec()), { refusesRedirects: false }), "TransportUnsafe")
    reason("a profile that is not a Boolean true is not trusted", JfPrepareCall(pw, session(sec()), { refusesRedirects: 1 }), "TransportUnsafe")
    reason("no profile at all", JfPrepareCall(pw, session(sec()), invalid), "TransportUnsafe")
    qc = JfReqQuickConnectAuth("abcdef0123").value
    qcPlan = JfPrepareCall(qc, session(sec()), JfTransportProfile())
    check("the Quick Connect sign-in goes on the default profile (owner decision 2026-11-14, JfQuickConnectSignInAllowed)", qcPlan.ok)
    if qcPlan.ok
        check("the Quick Connect sign-in is a POST", JfSame(qcPlan.value.method, "POST"))
        check("the Quick Connect sign-in sends no token", instr(1, qcPlan.value.headers["Authorization"], "Token=") = 0)
    end if
    qcElsewhere = JfReqQuickConnectAuth("abcdef0123").value
    qcElsewhere.path = "Users/AuthenticateByName"
    reason("the allowance is for its own path only", JfPrepareCall(qcElsewhere, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcAsPassword = JfReqQuickConnectAuth("abcdef0123").value
    qcAsPassword.signIn = "password"
    reason("a body secret marked as a password sign-in is still refused", JfPrepareCall(qcAsPassword, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcPw = JfReqQuickConnectAuth("abcdef0123").value
    qcPw.body = JfReqPasswordSignIn("alice", "secret").value.body
    reason("the allowance checks the body: a password body with the Quick Connect marking is refused", JfPrepareCall(qcPw, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcExtra = JfReqQuickConnectAuth("abcdef0123").value
    qcExtra.body = "{" + q + "Secret" + q + ":" + q + "abcdef0123" + q + "," + q + "Pw" + q + ":" + q + "x" + q + "}"
    reason("an extra key in the body is refused", JfPrepareCall(qcExtra, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcQuery = JfReqQuickConnectAuth("abcdef0123").value
    qcQuery.query = [["secret", "abcdef0123"]]
    reason("a query on the sign-in is refused", JfPrepareCall(qcQuery, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcToken = JfReqQuickConnectAuth("abcdef0123").value
    qcToken.tokenBearing = true
    reason("a token-bearing marking is refused", JfPrepareCall(qcToken, session(sec()), JfTransportProfile()), "TransportUnsafe")
    qcGet = JfReqQuickConnectAuth("abcdef0123").value
    qcGet.method = "GET"
    reason("a GET may not carry the secret at all (refused before the allowance)", JfPrepareCall(qcGet, session(sec()), JfTransportProfile()), "Unknown")
    pwPlan = JfPrepareCall(pw, session(sec()), strict())
    check("a password sign-in goes on a transport shown to refuse redirects", pwPlan.ok)
    if pwPlan.ok
        check("POST", JfSame(pwPlan.value.method, "POST"))
        check("the body is the description's", JfSame(pwPlan.value.body, pw.body))
        check("sign-in sends identity but no token", instr(1, pwPlan.value.headers["Authorization"], "Token=") = 0)
        check("a sign-in is not token-bearing", pwPlan.value.tokenBearing = false)
    end if
    reason("a password to a public cleartext address is still refused on a strict transport", JfPrepareCall(pw, session(wan()), strict()), "CleartextNotConfirmed")
    pwAcked = session(wan())
    pwAcked.acknowledgement = wan()
    check("and goes once acknowledged", JfPrepareCall(pw, pwAcked, strict()).ok)
    check("a secret in a query is not a body secret: the poll goes on the default profile", JfPrepareCall(JfReqQuickConnectPoll("abcdef0123").value, session(sec()), JfTransportProfile()).ok)

    ' ---- The debug-only allowance (decisions in tests/jfdebugsignin.test.brs; here only how the plan applies it) ----
    check("the default profile has no allowance", JfTransportProfile().debugPasswordToPrivateIp = false)
    check("a debug build refuses nothing it should allow: private IP, password", JfPrepareCall(pw, session(lan()), JfDebugSignInProfile()).ok)
    reason("a debug build still refuses a password to a public host", JfPrepareCall(pw, session(sec()), JfDebugSignInProfile()), "TransportUnsafe")
    reason("an allowance that is not a Boolean true is not trusted", JfPrepareCall(pw, session(lan()), { refusesRedirects: false, debugPasswordToPrivateIp: 1 }), "TransportUnsafe")
    reason("the default profile still refuses a password to a private IP", JfPrepareCall(pw, session(lan()), JfTransportProfile()), "TransportUnsafe")
    check("a debug build allows the Quick Connect sign-in as every build does", JfPrepareCall(qc, session(lan()), JfDebugSignInProfile()).ok)

    ' ---- A token goes only to a bound session ----
    unbound = session(sec())
    unbound.bound = false
    reason("an unbound session is refused for a token call", JfPrepareCall(users, unbound, JfTransportProfile()), "ServerMismatch")
    unbound.Delete("bound")
    reason("a session with no bound flag is refused for a token call", JfPrepareCall(users, unbound, JfTransportProfile()), "ServerMismatch")
    unbound.bound = 1
    reason("a bound that is not a Boolean true is refused", JfPrepareCall(users, unbound, JfTransportProfile()), "ServerMismatch")
    unbound.bound = false
    check("an unbound session may still sign in (no token is sent)", JfPrepareCall(JfReqQuickConnectInitiate().value, unbound, JfTransportProfile()).ok)
    check("and probe", JfPrepareCall(JfReqPublicInfo().value, unbound, JfTransportProfile()).ok)
    check("a plan holds the checked address", JfAddressesEqual(JfPrepareCall(users, session(sec()), JfTransportProfile()).value.address, sec()))

    ' ---- The final URL ----
    check("no final URL known is not a refusal (an open measurement)", JfCheckFinalUrl(sec(), invalid).ok)
    check("the same server", JfCheckFinalUrl(sec(), "https://media.example.com:8920/jf/Users/Me").ok)
    reason("another host", JfCheckFinalUrl(sec(), "https://other.example.com:8920/jf/Users/Me"), "Redirected")
    reason("another port", JfCheckFinalUrl(sec(), "https://media.example.com:443/jf/Users/Me"), "Redirected")
    reason("a downgrade to http", JfCheckFinalUrl(sec(), "http://media.example.com:8920/jf/Users/Me"), "Redirected")
    reason("outside the base path", JfCheckFinalUrl(sec(), "https://media.example.com:8920/other/Users/Me"), "Redirected")
    reason("a dot segment", JfCheckFinalUrl(sec(), "https://media.example.com:8920/jf/../x"), "Redirected")
    reason("text that is not a URL", JfCheckFinalUrl(sec(), "nonsense"), "Redirected")
    reason("a final URL and no address", JfCheckFinalUrl(invalid, "https://media.example.com:8920/jf/"), "Redirected")

    ' ---- A token-bearing call without a token ----
    noToken = session(sec())
    noToken.token = invalid
    reason("no token on a token-bearing call is an expired session", JfPrepareCall(users, noToken, JfTransportProfile()), "SessionExpired")
    emptyToken = session(sec())
    emptyToken.token = ""
    reason("an empty token too", JfPrepareCall(users, emptyToken, JfTransportProfile()), "SessionExpired")
    check("a sign-in needs no token", JfPrepareCall(JfReqQuickConnectInitiate().value, noToken, JfTransportProfile()).ok)

    ' ---- Bad input is refused whole ----
    reason("no request", JfPrepareCall(invalid, session(sec()), JfTransportProfile()), "Unknown")
    reason("no session", JfPrepareCall(users, invalid, JfTransportProfile()), "Unknown")
    reason("an address that is not an address", JfPrepareCall(users, { address: { scheme: "ftp", host: "x", port: 21, subpath: "", viaFallback: false }, acknowledgement: invalid, token: "t", deviceId: "d", identity: identity() }, JfTransportProfile()), "InvalidAddress")
    reason("a missing address", JfPrepareCall(users, { acknowledgement: invalid, token: "t", deviceId: "d", identity: identity() }, JfTransportProfile()), "InvalidAddress")
    badPath = JfReqUsersMe().value
    badPath.path = "../x"
    reason("a dot segment in a path", JfPrepareCall(badPath, session(sec()), JfTransportProfile()), "Unknown")
    badMethod = JfReqUsersMe().value
    badMethod.method = "PUT"
    reason("a method that is not GET, POST or DELETE", JfPrepareCall(badMethod, session(sec()), JfTransportProfile()), "Unknown")
    getBody = JfReqUsersMe().value
    getBody.body = "x"
    reason("a body on a GET", JfPrepareCall(getBody, session(sec()), JfTransportProfile()), "Unknown")
    postNoBody = JfReqLogout().value
    postNoBody.body = invalid
    reason("a POST with no body text", JfPrepareCall(postNoBody, session(sec()), JfTransportProfile()), "Unknown")
    noIdentity = session(sec())
    noIdentity.identity = invalid
    reason("no identity", JfPrepareCall(users, noIdentity, JfTransportProfile()), "Unknown")
    check("a logout POST has an empty body", JfSame(JfPrepareCall(JfReqLogout().value, session(sec()), JfTransportProfile()).value.body, ""))
    longUrl = JfReqLibraryItems(JfIdOf("0123456789abcdef0123456789abcdef"), 0, 50).value
    check("the plan never holds the Authorization in the static headers of the description", not JfReqUsersMe().value.headers.doesExist("Authorization"))
    check("the description is not changed by planning", not users.headers.doesExist("Authorization"))
    del = JfReqStopEncoding("0123456789abcdef0123456789abcdef", "play_1-a").value
    delPlan = JfPrepareCall(del, session(sec()), JfTransportProfile())
    check("a DELETE plans, with its query", delPlan.ok and JfSame(delPlan.value.method, "DELETE") and instr(1, delPlan.value.url, "?DeviceId=0123456789abcdef0123456789abcdef&PlaySessionId=play_1-a") > 0)

    ' ---- Timeouts ----
    check("the probe is given its own timeout", JfTimeoutMs(JfReqPublicInfo().value) = 20000)
    check("other calls are given 30 s", JfTimeoutMs(users) = 30000)
    check("a request that is not one gets the default", JfTimeoutMs(invalid) = 30000)

    ' ---- Failure names from a response code (libcurl codes, negated, as roUrlEvent reports them) ----
    check("-6 is a DNS failure", JfSame(JfTransportFailureOf(-6), "dns"))
    check("-7 is a refused connection", JfSame(JfTransportFailureOf(-7), "refused"))
    check("-28 is a timeout", JfSame(JfTransportFailureOf(-28), "timeout"))
    check("-60 is an untrusted certificate", JfSame(JfTransportFailureOf(-60), "tls-untrusted"))
    check("-35 is a handshake failure", JfSame(JfTransportFailureOf(-35), "tls-handshake"))
    ' Measured on a stick (#72): https to a plain-http port.
    check("-35 with OpenSSL's wrong version number is a plaintext answer", JfSame(JfTransportFailureOf(-35, "TLS connect error: error:0A00010B:lib(20)::reason(267)"), "not-tls"))
    check("so is the same in words", JfSame(JfTransportFailureOf(-35, "error:0A00010B:SSL routines::wrong version number"), "not-tls"))
    check("another handshake error stays one", JfSame(JfTransportFailureOf(-35, "TLS connect error: error:0A000410:lib(20)::reason(1040)"), "tls-handshake") and JfSame(JfTransportFailureOf(-35, ""), "tls-handshake"))
    check("the wording alone does not reclassify another code", JfSame(JfTransportFailureOf(-60, "wrong version number"), "tls-untrusted"))
    check("and it may fall back to http", JfAllowsHttpFallback(JfFromTransport(JfTransportFailureOf(-35, "error:0A00010B:")).reason))
    check("an unknown negative code is other", JfSame(JfTransportFailureOf(-99), "other"))
    check("zero is other", JfSame(JfTransportFailureOf(0), "other"))
    check("not a number is other", JfSame(JfTransportFailureOf("x"), "other"))
    check("every name it gives is one the errors module knows", JfFromTransport(JfTransportFailureOf(-6)).ok = false and JfFromTransport(JfTransportFailureOf(-28)).reason = "Timeout")
    check("a transport failure is a failure with the cause name", JfSame(JfTransportFailureOf(-28), "timeout") and JfFromTransport("timeout").causes[0] = "timeout")

    ' ---- The response handed to a parser ----
    r = JfAnswerOf(200, "{}", invalid, 1000)
    check("a small answer is passed as read", r.status = 200 and JfSame(r.body, "{}") and r.tooLarge = false)
    r = JfAnswerOf(200, "{}", "999999", 1000)
    check("a Content-Length over the cap is too large and the body is dropped", r.tooLarge = true and JfSame(r.body, ""))
    r = JfAnswerOf(200, "{}", "1000", 1000)
    check("a Content-Length at the cap is fine", r.tooLarge = false)
    r = JfAnswerOf(200, string(1001, "a"), invalid, 1000)
    check("a body over the cap with no Content-Length is too large", r.tooLarge = true and JfSame(r.body, ""))
    r = JfAnswerOf(200, "{}", "not a number", 1000)
    check("a Content-Length that is not a number is ignored (the length of the text still counts)", r.tooLarge = false)
    r = JfAnswerOf(401, "server text", invalid, 1000)
    check("a body that came with an error status is not passed on", JfSame(r.body, "") and r.status = 401)
    r = JfAnswerOf(200, invalid, invalid, 1000)
    check("no body text on a 2xx is an empty body", JfSame(r.body, ""))
    check("the answer holds no headers", r.headers.count() = 0)

    ' ---- Which parser reads it ----
    info = "{" + q + "ServerName" + q + ":" + q + "S" + q + "," + q + "Version" + q + ":" + q + "12.0.0" + q + "," + q + "Id" + q + ":" + q + "0123456789abcdef0123456789abcdef" + q + "," + q + "ProductName" + q + ":" + q + "Jellyfin Server" + q + "," + q + "StartupWizardCompleted" + q + ":true}"
    ids = JfParseAnswer("idsPage", resp(200, "{" + Chr(34) + "Items" + Chr(34) + ":[{" + Chr(34) + "Id" + Chr(34) + ":" + Chr(34) + "0123456789abcdef0123456789abcdef" + Chr(34) + "}]," + Chr(34) + "TotalRecordCount" + Chr(34) + ":1}"), { startIndex: 0, limit: 100 })
    check("idsPage is read by name, and needs its window", ids.ok and ids.value.ids.count() = 1 and not JfParseAnswer("idsPage", resp(200, "{" + Chr(34) + "Items" + Chr(34) + ":[]," + Chr(34) + "TotalRecordCount" + Chr(34) + ":0}"), {}).ok)
    check("publicInfo", JfParseAnswer("publicInfo", resp(200, info), {}).ok)
    reason("publicInfo on a 404 is not Jellyfin", JfParseAnswer("publicInfo", resp(404, ""), {}), "NotJellyfin")
    reason("authResult on a 401 is a wrong password", JfParseAnswer("authResult", resp(401, ""), {}), "HttpUnauthorized")
    reason("userMe on a 401 is an expired session", JfParseAnswer("userMe", resp(401, ""), {}), "SessionExpired")
    check("quickConnectEnabled", JfParseAnswer("quickConnectEnabled", resp(200, "true"), {}).value = true)
    reason("quickConnectInitiate on garbage", JfParseAnswer("quickConnectInitiate", resp(200, "x"), {}), "NotJellyfin")
    reason("quickConnectPoll on garbage", JfParseAnswer("quickConnectPoll", resp(200, "x"), {}), "NotJellyfin")
    reason("libraries on garbage", JfParseAnswer("libraries", resp(200, "x"), {}), "NotJellyfin")
    reason("an items page on garbage", JfParseAnswer("itemsPage", resp(200, "x"), { libraryId: "0123456789abcdef0123456789abcdef", startIndex: 0, limit: 50 }), "NotJellyfin")
    reason("an items page with bad arguments", JfParseAnswer("itemsPage", resp(200, "{}"), {}), "Unknown")
    reason("a series page on garbage", JfParseAnswer("seriesPage", resp(200, "x"), { startIndex: 0, limit: 50 }), "NotJellyfin")
    reason("a series on garbage", JfParseAnswer("series", resp(200, "x"), { asked: "0123456789abcdef0123456789abcdef" }), "NotJellyfin")
    reason("a collections page on garbage", JfParseAnswer("collectionsPage", resp(200, "x"), { startIndex: 0, limit: 50 }), "NotJellyfin")
    reason("collection members on garbage", JfParseAnswer("collectionMembersPage", resp(200, "x"), { startIndex: 0, limit: 50 }), "NotJellyfin")
    reason("item details on garbage", JfParseAnswer("itemDetails", resp(200, "x"), { asked: "0123456789abcdef0123456789abcdef" }), "NotJellyfin")
    reason("item details with no asked id", JfParseAnswer("itemDetails", resp(200, "{}"), {}), "Unknown")
    reason("item details on a 401 is an expired session", JfParseAnswer("itemDetails", resp(401, ""), { asked: "0123456789abcdef0123456789abcdef" }), "SessionExpired")
    reason("playbackInfo on garbage", JfParseAnswer("playbackInfo", resp(200, "x"), {}), "NotJellyfin")
    check("logout on a 204", JfParseAnswer("logout", resp(204, ""), {}).ok)
    reason("logout on a 401 is an expired session", JfParseAnswer("logout", resp(401, ""), {}), "SessionExpired")
    check("stopEncoding on a 204", JfParseAnswer("stopEncoding", resp(204, ""), {}).ok)
    check("stopEncoding on a 404 is success (already gone)", JfParseAnswer("stopEncoding", resp(404, ""), {}).ok)
    reason("stopEncoding on a 500", JfParseAnswer("stopEncoding", resp(500, ""), {}), "ServerError")
    reason("an unknown parser name", JfParseAnswer("nope", resp(200, "{}"), {}), "Unknown")
    reason("a parser name that is not text", JfParseAnswer(5, resp(200, "{}"), {}), "Unknown")
    reason("a redirect status that reaches a parser", JfParseAnswer("userMe", resp(302, ""), {}), "Redirected")
    reason("too large", JfParseAnswer("userMe", { status: 200, headers: {}, body: "", tooLarge: true }, {}), "ServerError")
    check("every parser name is listed", JfParserNames().count() = 19)
    for each name in JfParserNames()
        check("listed parser " + name + " answers something", type(JfParseAnswer(name, resp(200, "x"), { startIndex: 0, limit: 50, libraryId: "0123456789abcdef0123456789abcdef", asked: "0123456789abcdef0123456789abcdef" })) = "roAssociativeArray")
    end for

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
