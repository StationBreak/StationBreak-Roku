' Headless test for src/source/jellyfin/JfSession.bs, JfSignIn.bs and source/platform/SessionStore.bs: what a session is, what is kept in the
' per-channel registry (through a stand-in section object, because roRegistrySection does not exist headless), the device id made once,
' and the pure decisions of the sign-in screens (which addresses to try, which message to show, what makes a session). All values are
' made up.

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

function wan() as object
    return JfServerAddress("http", "media.example.com", 8096, "", false).value
end function

function devId() as string
    return "0123456789abcdef0123456789abcdef"
end function

function userId() as string
    return "fedcba9876543210fedcba9876543210"
end function

function good(address as object) as object
    return { address: address, acknowledgement: invalid, userId: userId(), token: "tok-secret-0001", deviceId: devId() }
end function

' A stand-in for roRegistrySection: the same five methods, over an associative array. `fail` makes Write and Flush report false.
function fakeSection() as object
    s = { data: {}, flushes: 0, fail: false }
    s.Read = function(key as string) as string
        if m.data.doesExist(key)
            return m.data[key]
        end if
        return ""
    end function
    s.Write = function(key as string, value as string) as boolean
        if m.fail
            return false
        end if
        m.data[key] = value
        return true
    end function
    s.Delete = function(key as string) as boolean
        m.data.delete(key)
        return true
    end function
    s.Flush = function() as boolean
        m.flushes = m.flushes + 1
        return not m.fail
    end function
    return s
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- The device id ----
    check("a uuid becomes 32 lower-case hex", JfSame(JfDeviceIdOf("01234567-89AB-CDEF-0123-456789ABCDEF"), "0123456789abcdef0123456789abcdef"))
    check("a uuid in braces too", JfSame(JfDeviceIdOf("{01234567-89ab-cdef-0123-456789abcdef}"), "0123456789abcdef0123456789abcdef"))
    check("empty is not an id", JfDeviceIdOf("") = invalid)
    check("text that is not an id", JfDeviceIdOf("not a uuid") = invalid)
    check("not text", JfDeviceIdOf(5) = invalid)

    ' ---- A session ----
    check("a good session", JfSessionCheck(good(sec())).ok)
    check("an acknowledged cleartext session", JfSessionCheck({ address: wan(), acknowledgement: wan(), userId: userId(), token: "t", deviceId: devId() }).ok)
    s = good(sec())
    s.token = ""
    reason("an empty token", JfSessionCheck(s), "Unknown")
    s = good(sec())
    s.token = string(JfMaxSecretChars() + 1, "a")
    reason("a token too long to put in a header", JfSessionCheck(s), "Unknown")
    s = good(sec())
    s.userId = "x"
    reason("a user id that is not an id", JfSessionCheck(s), "Unknown")
    s = good(sec())
    s.deviceId = "x"
    reason("a device id that is not an id", JfSessionCheck(s), "Unknown")
    s = good(sec())
    s.address = { scheme: "ftp", host: "x", port: 21, subpath: "", viaFallback: false }
    reason("an address that is not one", JfSessionCheck(s), "InvalidAddress")
    s = good(wan())
    s.acknowledgement = sec()
    reason("an acknowledgement for another address", JfSessionCheck(s), "Unknown")
    reason("not a session", JfSessionCheck(invalid), "Unknown")
    check("a check returns a copy that holds only the session's seven fields", JfSessionCheck(good(sec())).value.count() = 7)

    ' ---- Into and out of the store ----
    stored = JfSessionToStore(good(sec()))
    check("the stored form is all text", JfSame(stored.scheme, "https") and JfSame(stored.host, "media.example.com") and JfSame(stored.port, "8920") and JfSame(stored.subpath, "/jf") and JfSame(stored.userId, userId()) and JfSame(stored.token, "tok-secret-0001"))
    check("the device id is not part of the stored session (it outlives it)", not stored.doesExist("deviceId"))
    check("flags are 0 or 1", JfSame(stored.viaFallback, "0") and JfSame(stored.ack, "0"))
    back = JfSessionFromStore(stored, devId())
    check("a stored session reads back", back.ok and JfAddressesEqual(back.value.address, sec()) and JfSame(back.value.token, "tok-secret-0001") and JfSame(back.value.userId, userId()) and JfSame(back.value.deviceId, devId()) and back.value.acknowledgement = invalid)
    ackStored = JfSessionToStore({ address: wan(), acknowledgement: wan(), userId: userId(), token: "t", deviceId: devId() })
    check("an acknowledgement is kept as a flag", JfSame(ackStored.ack, "1"))
    ackBack = JfSessionFromStore(ackStored, devId())
    check("and read back as that address", ackBack.ok and JfAddressesEqual(ackBack.value.acknowledgement, wan()))
    fbStored = JfSessionToStore({ address: JfServerAddress("http", "10.0.0.5", 8096, "", true).value, acknowledgement: invalid, userId: userId(), token: "t", deviceId: devId() })
    check("a fallback address keeps its flag", JfSame(fbStored.viaFallback, "1") and JfSessionFromStore(fbStored, devId()).value.address.viaFallback = true)
    tampered = JfSessionToStore(good(sec()))
    tampered.port = "99999"
    reason("a stored port out of range is refused", JfSessionFromStore(tampered, devId()), "InvalidAddress")
    tampered = JfSessionToStore(good(sec()))
    tampered.token = ""
    reason("a stored session with no token is refused", JfSessionFromStore(tampered, devId()), "Unknown")
    tampered = JfSessionToStore(good(sec()))
    tampered.delete("host")
    reason("a stored session with a missing field is refused", JfSessionFromStore(tampered, devId()), "InvalidAddress")
    tampered = JfSessionToStore(good(sec()))
    tampered.ack = "1"
    check("an acknowledgement flag on an address that needs none is kept as is (it can only ever equal the address)", JfSessionFromStore(tampered, devId()).ok)
    tampered = JfSessionToStore(good(sec()))
    tampered.v = "2"
    reason("a stored format that is not this one is refused", JfSessionFromStore(tampered, devId()), "Unknown")
    check("keys are a closed list", JfSessionKeys().count() = 10)

    ' ---- The registry ----
    section = fakeSection()
    check("nothing stored reads as no session", type(SessionStoreRead(section, devId())) = "Invalid")
    check("a write succeeds", SessionStoreWrite(section, good(sec()), invalid))
    check("and flushes", section.flushes = 1)
    read = SessionStoreRead(section, devId())
    check("it reads back", type(read) = "roAssociativeArray" and JfSame(read.token, "tok-secret-0001") and JfAddressesEqual(read.address, sec()))
    check("a session that fails its check is not written", not SessionStoreWrite(section, { address: sec() }, invalid))
    bad = fakeSection()
    bad.fail = true
    check("a failed write is reported", not SessionStoreWrite(bad, good(sec()), invalid))
    check("a failed write leaves nothing readable", type(SessionStoreRead(bad, devId())) = "Invalid")
    halfSection = fakeSection()
    SessionStoreWrite(halfSection, good(sec()), invalid)
    halfSection.data.delete("token")
    check("a half-written session is no session", type(SessionStoreRead(halfSection, devId())) = "Invalid")
    check("a clear removes the session", SessionStoreClear(section) and type(SessionStoreRead(section, devId())) = "Invalid")
    check("a clear leaves no key of the session behind", section.data.count() = 0)
    check("a clear flushes", section.flushes = 2)
    check("a clear of an empty store is fine", SessionStoreClear(fakeSection()))

    ' ---- The device id is made once and kept ----
    fresh = fakeSection()
    first = SessionStoreDeviceId(fresh, "01234567-89ab-cdef-0123-456789abcdef")
    check("the first call makes one from the uuid", JfSame(first, "0123456789abcdef0123456789abcdef"))
    second = SessionStoreDeviceId(fresh, "ffffffff-ffff-ffff-ffff-ffffffffffff")
    check("the second call keeps the first", JfSame(second, first))
    SessionStoreWrite(fresh, good(sec()), invalid)
    SessionStoreClear(fresh)
    check("signing out keeps the device id", JfSame(SessionStoreDeviceId(fresh, "ffffffff-ffff-ffff-ffff-ffffffffffff"), first))
    check("no id can be made from text that is not a uuid", JfSame(SessionStoreDeviceId(fakeSection(), "not a uuid"), ""))
    corrupt = fakeSection()
    corrupt.data["deviceId"] = "junk"
    check("a corrupt stored id is replaced by a new one", JfSame(SessionStoreDeviceId(corrupt, "ffffffff-ffff-ffff-ffff-ffffffffffff"), "ffffffffffffffffffffffffffffffff"))
    unwritable = fakeSection()
    unwritable.fail = true
    check("an id that cannot be kept is not used (no id is better than one that changes)", JfSame(SessionStoreDeviceId(unwritable, "01234567-89ab-cdef-0123-456789abcdef"), ""))

    ' ---- Which addresses to try ----
    typedHttps = JfParseAddress("https://media.example.com:8920/jf").value
    one = JfAddressAttempts(typedHttps)
    check("a typed scheme is the only attempt", one.count() = 1 and JfSame(one[0].scheme, "https") and one[0].port = 8920 and JfSame(one[0].subpath, "/jf"))
    typedHttp = JfParseAddress("http://10.0.0.5:8096").value
    one = JfAddressAttempts(typedHttp)
    check("typed http is one attempt, not a fallback", one.count() = 1 and JfSame(one[0].scheme, "http") and one[0].viaFallback = false)
    bare = JfParseAddress("media.example.com").value
    two = JfAddressAttempts(bare)
    check("no scheme: https first on 443, then http on 80 as a fallback", two.count() = 2 and JfSame(two[0].scheme, "https") and two[0].port = 443 and JfSame(two[1].scheme, "http") and two[1].port = 80 and two[1].viaFallback = true and two[0].viaFallback = false)
    barePort = JfParseAddress("media.example.com:8096").value
    two = JfAddressAttempts(barePort)
    check("a typed port is kept on both", two.count() = 2 and two[0].port = 8096 and two[1].port = 8096)
    check("a candidate that is not one gives no attempt", JfAddressAttempts(invalid).count() = 0)
    reason("an unusable address is the same InvalidAddress", JfParseAddress("ftp://x"), "InvalidAddress")
    check("a fallback goes on after a refusal", JfNextAttempt(2, 0, JfFail("ConnectionRefused")) = 1)
    check("and after an unreachable network", JfNextAttempt(2, 0, JfFail("NetworkUnreachable")) = 1)
    check("and after a plaintext answer", JfNextAttempt(2, 0, JfFail("NotTls")) = 1)
    check("not after a certificate failure", JfNextAttempt(2, 0, JfFail("TlsUntrusted")) = -1)
    check("not after a timeout", JfNextAttempt(2, 0, JfFail("Timeout")) = -1)
    check("not after DNS", JfNextAttempt(2, 0, JfFail("DnsFailure")) = -1)
    check("not past the last attempt", JfNextAttempt(2, 1, JfFail("ConnectionRefused")) = -1)
    check("not with one attempt", JfNextAttempt(1, 0, JfFail("ConnectionRefused")) = -1)

    ' ---- Messages: plain, fixed, never the server's text ----
    for each kind in JfErrorKinds()
        text = JfSignInMessage(JfFail(kind))
        check("a message for " + kind, JfIsText(text) and len(text) > 8 and len(text) < 160)
    end for
    check("a wrong password reads as wrong user or password", instr(1, lcase(JfSignInMessage(JfFail("HttpUnauthorized"))), "password") > 0)
    check("an old server names the minimum", instr(1, JfSignInMessage(JfFail("UnsupportedVersion")), "12") > 0)
    check("quick connect off offers the password instead", instr(1, JfSignInMessage(JfFail("QuickConnectDisabled")), "password instead") > 0)
    check("an unsafe transport says so plainly", instr(1, lcase(JfSignInMessage(JfFail("TransportUnsafe"))), "redirect") > 0)
    hostile = JfFail("ServerError")
    hostile.message = "secret server text media.example.com"
    check("a message never contains what a failure might carry", instr(1, JfSignInMessage(hostile), "secret") = 0 and instr(1, JfSignInMessage(hostile), "example") = 0)
    check("an unknown kind has a message", len(JfSignInMessage({ ok: false, reason: "Nope", causes: [] })) > 8)
    check("not a failure has a message", len(JfSignInMessage(invalid)) > 8)

    ' ---- What makes a session after a sign-in ----
    info = { name: "S", id: "aaaaaaaabbbbbbbbccccccccdddddddd", version: { major: 12, minor: 0, patch: 0 } }
    auth = { accessToken: "tok-secret-0001", userId: userId(), serverId: "aaaaaaaabbbbbbbbccccccccdddddddd", isAdministrator: false }
    made = JfSessionFromAuth(sec(), invalid, devId(), info, auth)
    check("a session from a sign-in", made.ok and JfSame(made.value.token, "tok-secret-0001") and JfSame(made.value.userId, userId()) and JfSame(made.value.deviceId, devId()))
    otherInfo = { name: "S", id: "11111111222222223333333344444444", version: info.version }
    reason("a token from another server than the one probed is a mismatch", JfSessionFromAuth(sec(), invalid, devId(), otherInfo, auth), "ServerMismatch")
    check("an acknowledgement is carried", JfSessionFromAuth(wan(), wan(), devId(), info, auth).value.acknowledgement.host = "media.example.com")
    reason("an auth value with no token", JfSessionFromAuth(sec(), invalid, devId(), info, { accessToken: "", userId: userId(), serverId: info.id, isAdministrator: false }), "Unknown")
    reason("no info", JfSessionFromAuth(sec(), invalid, devId(), invalid, auth), "Unknown")
    reason("no auth", JfSessionFromAuth(sec(), invalid, devId(), info, invalid), "Unknown")
    check("the identity is the app's", JfSame(JfIdentityOf("0.1.0").clientName, "StationBreak") and JfSame(JfIdentityOf("0.1.0").appVersion, "0.1.0"))
    check("an identity that builds a header", type(JfAuthHeader(JfIdentityOf("0.1.0"), devId(), invalid)) = "String" or type(JfAuthHeader(JfIdentityOf("0.1.0"), devId(), invalid)) = "roString")
    check("a username must not be empty", not JfUsernameOk("") and not JfUsernameOk("   "))
    check("a username within the limit", JfUsernameOk("alice") and not JfUsernameOk(string(JfMaxCredentialChars() + 1, "a")))
    check("an empty password is allowed (Jellyfin allows one)", JfPasswordOk("") and not JfPasswordOk(string(JfMaxCredentialChars() + 1, "a")))

    ' ---- The bound flag is part of the session model ----
    check("a session from a sign-in is bound", made.value.bound = true)
    check("a session read back from the store is bound", back.value.bound = true)
    check("a check keeps a bound flag that is a Boolean true", JfSessionCheck({ address: sec(), acknowledgement: invalid, userId: userId(), token: "t", deviceId: devId(), bound: true }).value.bound = true)
    check("a check makes anything else unbound", JfSessionCheck(good(sec())).value.bound = false and JfSessionCheck({ address: sec(), acknowledgement: invalid, userId: userId(), token: "t", deviceId: devId(), bound: 1 }).value.bound = false)
    check("the bound flag is not stored", not JfSessionToStore(made.value).doesExist("bound"))

    ' ---- Sign-out: a stored session yields a prepared logout plan ----
    logout = JfReqLogout().value
    noIdentity = JfPrepareCall(logout, back.value, JfTransportProfile())
    reason("a session with no identity cannot prepare a call (the old logout failure)", noIdentity, "Unknown")
    forCalls = JfSessionForCalls(back.value, JfIdentityOf("0.1.0"))
    check("a stored session with the app identity", forCalls.ok and forCalls.value.bound = true)
    plan = JfPrepareCall(logout, forCalls.value, JfTransportProfile())
    check("prepares the logout plan", plan.ok and JfSame(plan.value.method, "POST") and plan.value.tokenBearing = true)
    reason("no identity given", JfSessionForCalls(back.value, invalid), "Unknown")
    reason("not a session", JfSessionForCalls(invalid, JfIdentityOf("0.1.0")), "Unknown")

    ' ---- A token issued by the wrong server is revoked, then dropped ----
    wrongInfo = { name: "S", id: "11111111222222223333333344444444", version: info.version }
    reason("a mismatched sign-in is refused", JfSessionFromAuth(sec(), invalid, devId(), wrongInfo, auth), "ServerMismatch")
    revoke = JfRevokeSession(sec(), invalid, devId(), auth, JfIdentityOf("0.1.0"))
    check("the issued token can be revoked", revoke.ok)
    if revoke.ok
        revokePlan = JfPrepareCall(logout, revoke.value, JfTransportProfile())
        check("a revoke plan is prepared for the address that answered", revokePlan.ok and instr(1, revokePlan.value.url, "media.example.com") > 0)
    end if
    reason("nothing to revoke without a token", JfRevokeSession(sec(), invalid, devId(), { accessToken: "", userId: userId(), serverId: info.id, isAdministrator: false }, JfIdentityOf("0.1.0")), "Unknown")
    reason("no auth value", JfRevokeSession(sec(), invalid, devId(), invalid, JfIdentityOf("0.1.0")), "Unknown")
    reason("no address", JfRevokeSession(invalid, invalid, devId(), auth, JfIdentityOf("0.1.0")), "Unknown")
    reason("no identity", JfRevokeSession(sec(), invalid, devId(), auth, invalid), "Unknown")
    cleartext = JfRevokeSession(wan(), invalid, devId(), auth, JfIdentityOf("0.1.0"))
    check("the revoke still honours the cleartext gate", cleartext.ok and not JfPrepareCall(logout, cleartext.value, JfTransportProfile()).ok)

    ' ---- A revoke is planned for every failure after a successful sign-in answer (#124) ----
    ident = JfIdentityOf("0.1.0")
    wrongMade = JfSessionFromAuth(sec(), invalid, devId(), wrongInfo, auth)
    noTokenAuth = { accessToken: "", userId: userId(), serverId: info.id, isAdministrator: false }
    failures = [wrongMade, JfFail("Unknown"), JfFail("NotJellyfin"), JfSessionFromAuth(sec(), invalid, devId(), info, noTokenAuth)]
    for each failed in failures
        check("a revoke is planned after the failure " + failed.reason, failed.ok = false and JfRevokeUnkept(failed, false, sec(), invalid, devId(), auth, ident).ok)
    end for
    check("a revoke is planned when the store refused the session", JfRevokeUnkept(made, false, sec(), invalid, devId(), auth, ident).ok)
    wanRevoke = JfRevokeUnkept(made, false, wan(), wan(), devId(), auth, ident)
    check("the revoke goes to the address that answered, and can be sent", wanRevoke.ok and JfPrepareCall(logout, wanRevoke.value, JfTransportProfile()).ok and instr(1, JfPrepareCall(logout, wanRevoke.value, JfTransportProfile()).value.url, "media.example.com") > 0)
    reason("no revoke for a sign-in that was kept", JfRevokeUnkept(made, true, sec(), invalid, devId(), auth, ident), "Kept")
    reason("nothing to revoke without a token", JfRevokeUnkept(JfFail("Unknown"), false, sec(), invalid, devId(), noTokenAuth, ident), "Unknown")

    ' ---- The server id is kept with the session (the fetch compares the probe's id with it) ----
    check("a sign-in keeps the server id, canonical", JfSame(made.value.serverId, "aaaaaaaabbbbbbbbccccccccdddddddd"))
    dashed = { name: "S", id: "AAAAAAAA-BBBB-BBBB-CCCC-CCCCDDDDDDDD", version: info.version }
    check("a dashed upper-case server id is kept as 32 lower-case hex", JfSame(JfSessionFromAuth(sec(), invalid, devId(), dashed, { accessToken: "tok-secret-0001", userId: userId(), serverId: dashed.id, isAdministrator: false }).value.serverId, "aaaaaaaabbbbbbbbccccccccdddddddd"))
    kept = JfSessionToStore(made.value)
    check("the server id is a stored key and is stored as text", JfInList(JfSessionKeys(), "serverId") and JfSame(kept.serverId, "aaaaaaaabbbbbbbbccccccccdddddddd"))
    again = JfSessionFromStore(kept, devId())
    check("it comes back", again.ok and JfSame(again.value.serverId, "aaaaaaaabbbbbbbbccccccccdddddddd"))
    noId = JfSessionToStore(good(sec()))
    noId.delete("serverId")
    check("a stored session without one is still a session, with no server id", JfSessionFromStore(noId, devId()).ok and type(JfSessionFromStore(noId, devId()).value.serverId) = "Invalid")
    kept.serverId = ""
    older = JfSessionFromStore(kept, devId())
    check("an empty stored server id reads as none", older.ok and older.value.serverId = invalid)
    kept.serverId = "not-an-id"
    check("a stored server id that is not an id is no session", not JfSessionFromStore(kept, devId()).ok)
    other = JfSessionCheck(made.value)
    other.value.serverId = "11111111222222223333333344444444"
    check("two sessions that differ only in server id are not the same", JfSessionSame(made.value, again.value) and not JfSessionSame(made.value, other.value))
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
