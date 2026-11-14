' Headless test for src/source/jellyfin/JfDebugSignIn.bs and its use by JfPrepareCall: the debug-only password sign-in allowance
' (docs/debug-signin.md). Off: refused everywhere. On: only the password sign-in, only to a private IP-literal host. All addresses and
' secrets are made up.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function addr(scheme as string, host as string, port as integer) as object
    return JfServerAddress(scheme, host, port, "", false).value
end function

function session(address as object) as object
    return { address: address, acknowledgement: address, bound: true, token: "tok-secret-0001", deviceId: "0123456789abcdef0123456789abcdef", identity: { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" } }
end function

function planOk(request as object, profile as dynamic, address as object) as boolean
    return JfPrepareCall(request, session(address), profile).ok
end function

function planReason(request as object, profile as dynamic, address as object) as string
    r = JfPrepareCall(request, session(address), profile)
    if r.ok
        return "ok"
    end if
    return r.reason
end function

sub main()
    m.total = 0
    m.failed = 0
    pw = JfReqPasswordSignIn("alice", "generated-throwaway").value
    qc = JfReqQuickConnectAuth("abcdef0123").value
    off = JfTransportProfile()
    on = JfDebugSignInProfile()

    check("the notice is the fixed line", JfDebugSignInNotice() = "Debug build: password sign-in to a local test server only.")
    check("the default profile has the allowance off", off.debugPasswordToPrivateIp = false and off.refusesRedirects = false)
    check("the debug profile has it on and still does not claim redirects are refused", on.debugPasswordToPrivateIp = true and on.refusesRedirects = false)

    ' ---- Off: refused everywhere, whatever the host ----
    hosts = [
        ["http", "10.0.0.5", 8096], ["https", "10.0.0.5", 8920], ["http", "192.168.1.20", 8096], ["http", "172.16.0.9", 8096],
        ["http", "127.0.0.1", 8096], ["http", "169.254.1.1", 8096], ["http", "nas", 8096], ["http", "box.local", 8096],
        ["https", "media.example.com", 8920], ["http", "203.0.113.7", 8096]
    ]
    for each h in hosts
        a = addr(h[0], h[1], h[2])
        check("off: a password to " + h[1] + " is refused", planReason(pw, off, a) = "TransportUnsafe")
    end for

    ' ---- On, private IP literals: allowed over http or https ----
    allowed = [
        ["http", "10.0.0.5", 8096], ["https", "10.0.0.5", 8920], ["http", "10.255.255.254", 8096], ["http", "172.16.0.9", 8096],
        ["http", "172.31.255.1", 8096], ["http", "192.168.1.20", 8096], ["https", "192.168.1.20", 8920], ["http", "127.0.0.1", 8096],
        ["http", "127.5.5.5", 8096], ["http", "169.254.1.1", 8096], ["http", "10.0.2.2", 8096]
    ]
    for each h in allowed
        a = addr(h[0], h[1], h[2])
        check("on: a password to " + h[0] + "://" + h[1] + " is allowed", planOk(pw, on, a))
        check("on: " + h[1] + " is a covered host", JfDebugHostAllowed(a))
    end for
    ipv6 = JfServerAddress("http", "::1", 8096, "", false)
    if ipv6.ok
        check("on: the IPv6 loopback literal is allowed", planOk(pw, on, ipv6.value))
    else
        check("an IPv6 loopback literal is a valid address", false)
    end if

    ' ---- On, anything else: refused ----
    refused = [
        ["http", "203.0.113.7", 8096], ["https", "203.0.113.7", 8920], ["http", "8.8.8.8", 8096], ["http", "172.32.0.1", 8096],
        ["http", "172.15.0.1", 8096], ["http", "11.0.0.1", 8096], ["http", "192.169.0.1", 8096], ["http", "169.253.0.1", 8096],
        ["https", "media.example.com", 8920], ["http", "media.example.com", 8096],
        ["http", "nas", 8096], ["https", "nas", 8920], ["http", "box.local", 8096], ["https", "box.local", 8920], ["http", "router.home.arpa", 8096]
    ]
    for each h in refused
        a = addr(h[0], h[1], h[2])
        check("on: a password to " + h[1] + " is refused", planReason(pw, on, a) = "TransportUnsafe")
        check("on: " + h[1] + " is not a covered host", not JfDebugHostAllowed(a))
    end for

    ' ---- On: only the password sign-in ----
    lan = addr("http", "10.0.0.5", 8096)
    ' The debug allowance covers the password only; the Quick Connect sign-in passes on its own allowance (JfQuickConnectSignInAllowed).
    check("on: the debug allowance does not cover a Quick Connect secret", not JfDebugPasswordAllowed(on, qc, lan))
    check("on: a token call is unchanged", planOk(JfReqUsersMe().value, on, lan))
    check("off: a token call is unchanged", planOk(JfReqUsersMe().value, off, lan))
    check("on: the probe is unchanged", planOk(JfReqPublicInfo().value, on, lan))
    fake = { method: "POST", path: "Users/AuthenticateByName", query: [], headers: {}, body: "{}", carriesSecret: "body", tokenBearing: false, signIn: invalid, identityHeader: true, maxBodyBytes: 1000 }
    check("on: a body-secret request that is not marked password is refused", planReason(fake, on, lan) = "TransportUnsafe")

    ' ---- On: the other checks still apply ----
    wanHttp = addr("http", "10.0.0.5", 8096)
    unacked = { address: wanHttp, acknowledgement: invalid, bound: false, token: invalid, deviceId: "0123456789abcdef0123456789abcdef", identity: { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" } }
    check("on: a private cleartext host needs no acknowledgement", JfPrepareCall(pw, unacked, on).ok)
    viaFallback = JfServerAddress("http", "10.0.0.5", 8096, "", true).value
    unackedFallback = { address: viaFallback, acknowledgement: invalid, bound: false, token: invalid, deviceId: "0123456789abcdef0123456789abcdef", identity: { clientName: "StationBreak", deviceName: "Roku", appVersion: "0.1.0" } }
    check("on: a fallback address still needs the user's confirmation", JfPrepareCall(pw, unackedFallback, on).reason = "CleartextNotConfirmed")
    for each junk in [invalid, 1, "true", {}, { debugPasswordToPrivateIp: "true" }, { debugPasswordToPrivateIp: 1 }]
        check("a profile that is not a Boolean true is not trusted", not JfDebugPasswordAllowed(junk, pw, lan))
    end for
    check("a non-address is not covered", not JfDebugHostAllowed(invalid) and not JfDebugHostAllowed({}) and not JfDebugHostAllowed({ host: 5 }))

    ' ---- A redirect that shows ----
    check("a 200 with no Location shows no redirect", not JfRedirectSeen(200, {}))
    check("a 200 with no headers shows no redirect", not JfRedirectSeen(200, invalid))
    for each c in [300, 301, 302, 303, 307, 308, 399]
        check("a " + c.toStr() + " is a redirect", JfRedirectSeen(c, {}))
    end for
    check("a 4xx is not a redirect", not JfRedirectSeen(401, {}) and not JfRedirectSeen(404, {}))
    check("a Location header is a redirect", JfRedirectSeen(200, { "location": "http://10.0.0.6/x" }))
    check("a Location header is found whatever its case", JfRedirectSeen(200, { "Location": "x" }))
    check("a code that is not a number is no redirect", not JfRedirectSeen("302", {}) and not JfRedirectSeen(invalid, invalid))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
