' Headless tests of source/app/ResultGate.bs: which task results the live scene acts on (stale revision, wrong mode, wrong load state,
' a sign-out, a replaced sender). Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function viewOf(mode as string, loadState as string) as object
    return { mode: mode, loadState: loadState, revision: 7, sessionActive: mode = "session", senderCurrent: true, fingerprint: fingerprintOf(mode), attemptFingerprint: fingerprintOf(mode) }
end function

function fingerprintOf(mode as string) as string
    if mode = "session"
        return "https://a|dev|srv|1"
    end if
    return ""
end function

function lineupResult(source as string, revision as integer) as object
    return { source: source, revision: revision, lineup: invalid, model: invalid }
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- the lineup result ----
    check("session, choosing, a snapshot lineup of this revision is taken", ResultGateLineup(viewOf("session", "choosing"), lineupResult("snapshot", 7)))
    check("session, ready (the once-a-minute rebuild), taken", ResultGateLineup(viewOf("session", "ready"), lineupResult("snapshot", 7)))
    check("session, a refusal of this revision is taken", ResultGateLineup(viewOf("session", "choosing"), lineupResult("refused", 7)))
    check("a result of an earlier revision is dropped (user A's run delivered while user B loads)", not ResultGateLineup(viewOf("session", "choosing"), lineupResult("snapshot", 6)))
    check("a result of a later revision is dropped", not ResultGateLineup(viewOf("session", "choosing"), lineupResult("snapshot", 8)))
    check("session, still loading the library: dropped", not ResultGateLineup(viewOf("session", "loading"), lineupResult("snapshot", 7)))
    check("session, failed: dropped", not ResultGateLineup(viewOf("session", "failed"), lineupResult("snapshot", 7)))
    check("session, refused already: dropped", not ResultGateLineup(viewOf("session", "refused"), lineupResult("snapshot", 7)))
    check("session: a stand-in or synthetic lineup is never taken", not ResultGateLineup(viewOf("session", "choosing"), lineupResult("demo", 7)) and not ResultGateLineup(viewOf("session", "ready"), lineupResult("synthetic", 7)))
    signedOut = viewOf("session", "ready")
    signedOut.sessionActive = false
    check("session mode with no session (signing out): dropped", not ResultGateLineup(signedOut, lineupResult("snapshot", 7)))
    check("mode none (after a sign-out): everything dropped", not ResultGateLineup(viewOf("", ""), lineupResult("snapshot", 7)) and not ResultGateLineup(viewOf("", ""), lineupResult("demo", 7)))
    old = viewOf("session", "ready")
    old.senderCurrent = false
    check("a replaced node's result is dropped", not ResultGateLineup(old, lineupResult("snapshot", 7)))
    check("synthetic mode takes synthetic, and the stand-in fallback", ResultGateLineup(viewOf("synthetic", ""), lineupResult("synthetic", 7)) and ResultGateLineup(viewOf("synthetic", ""), lineupResult("demo", 7)))
    check("synthetic mode never takes a snapshot lineup", not ResultGateLineup(viewOf("synthetic", ""), lineupResult("snapshot", 7)))
    check("stand-in mode takes only the stand-in", ResultGateLineup(viewOf("standin", ""), lineupResult("demo", 7)) and not ResultGateLineup(viewOf("standin", ""), lineupResult("synthetic", 7)))
    live = viewOf("synthetic", "")
    live.sessionActive = true
    check("synthetic or stand-in mode with a session present: dropped", not ResultGateLineup(live, lineupResult("synthetic", 7)))
    check("a result with no revision, a text revision or no source is dropped", not ResultGateLineup(viewOf("session", "choosing"), { source: "snapshot" }) and not ResultGateLineup(viewOf("session", "choosing"), { source: "snapshot", revision: "7" }) and not ResultGateLineup(viewOf("session", "choosing"), { revision: 7 }))
    check("invalid and non-objects are dropped", not ResultGateLineup(viewOf("session", "choosing"), invalid) and not ResultGateLineup(viewOf("session", "choosing"), "snapshot") and not ResultGateLineup(invalid, lineupResult("snapshot", 7)))

    ' ---- the snapshot result ----
    check("a snapshot result while loading, from the current node, with a session, is taken", ResultGateSnapshot(viewOf("session", "loading"), { ok: true, value: {} }))
    check("a cancelled task's result is never acted on, whatever node sent it", not ResultGateSnapshot(viewOf("session", "loading"), { ok: false, reason: "Cancelled", causes: [] }) and ResultGateCancelledReason() = "Cancelled")
    check("a peek result is taken in the ready state, from the current node, for this sign-in", ResultGatePeek(viewOf("session", "ready"), { ok: true, value: {} }) and ResultGatePeek(viewOf("session", "ready"), { ok: false, reason: "Timeout" }))
    check("a peek result is also taken after a refusal (the empty guide's Libraries row), not after a failure", ResultGatePeek(viewOf("session", "refused"), { ok: true, value: {} }) and not ResultGatePeek(viewOf("session", "failed"), { ok: true }))
    check("a peek result is dropped in any other state, mode or sender, and when cancelled", not ResultGatePeek(viewOf("session", "loading"), { ok: true }) and not ResultGatePeek(viewOf("session", "picking"), { ok: true }) and not ResultGatePeek(viewOf("synthetic", "ready"), { ok: true }) and not ResultGatePeek(viewOf("session", "ready"), { ok: false, reason: "Cancelled" }) and not ResultGatePeek(viewOf("session", "ready"), invalid) and not ResultGatePeek(viewOf("session", "ready"), { ok: "yes" }))
    stalePeek = viewOf("session", "ready")
    stalePeek.senderCurrent = false
    check("a peek result of an old node is dropped", not ResultGatePeek(stalePeek, { ok: true }))
    otherUser = viewOf("session", "ready")
    otherUser.attemptFingerprint = "https://a|dev|srv|2"
    check("a peek result of another sign-in is dropped", not ResultGatePeek(otherUser, { ok: true }))
    check("a failure is taken the same way (SessionExpired included)", ResultGateSnapshot(viewOf("session", "loading"), { ok: false, reason: "SessionExpired" }))
    stale = viewOf("session", "loading")
    stale.senderCurrent = false
    check("an old task's queued SessionExpired cannot sign the new user out", not ResultGateSnapshot(stale, { ok: false, reason: "SessionExpired" }))
    check("not while choosing, ready, failed or refused", not ResultGateSnapshot(viewOf("session", "choosing"), { ok: true }) and not ResultGateSnapshot(viewOf("session", "ready"), { ok: true }) and not ResultGateSnapshot(viewOf("session", "failed"), { ok: true }))
    gone = viewOf("session", "loading")
    gone.sessionActive = false
    check("not after a sign-out", not ResultGateSnapshot(gone, { ok: true }))
    check("not outside session mode", not ResultGateSnapshot(viewOf("synthetic", "loading"), { ok: true }) and not ResultGateSnapshot(viewOf("", "loading"), { ok: true }))
    check("a result with no ok flag, or not an object, is dropped", not ResultGateSnapshot(viewOf("session", "loading"), { reason: "x" }) and not ResultGateSnapshot(viewOf("session", "loading"), invalid))

    ' ---- who is signed in (fingerprint) ----
    a = { baseUrl: "https://a", token: "TOKENCANARY", deviceId: "dev", serverId: "srv", serial: 1 }
    fa = ResultGateFingerprint(a)
    check("fingerprint is the address, device, server and serial", fa = "https://a|dev|srv|1")
    check("fingerprint never holds the token", instr(1, fa, "TOKENCANARY") = 0)
    b = { baseUrl: "https://a", token: "TOKENCANARY", deviceId: "dev", serverId: "srv", serial: 2 }
    check("a second sign-in (same server, device) has another fingerprint", ResultGateFingerprint(b) <> fa)
    c = { baseUrl: "https://b", token: "x", deviceId: "dev", serverId: "srv", serial: 1 }
    d = { baseUrl: "https://a", token: "x", deviceId: "dev", serverId: "other", serial: 1 }
    check("another address or another server id changes it", ResultGateFingerprint(c) <> fa and ResultGateFingerprint(d) <> fa)
    check("no session, an empty one, or no serial: empty fingerprint", ResultGateFingerprint(invalid) = "" and ResultGateFingerprint({}) = "" and ResultGateFingerprint({ baseUrl: "https://a", deviceId: "dev" }) = "")
    check("a stored session with no server id still has a fingerprint", ResultGateFingerprint({ baseUrl: "https://a", deviceId: "dev", serial: 1 }) <> "")
    other = viewOf("session", "choosing")
    other.fingerprint = "https://a|dev|srv|2"
    check("lineup of another sign-in than the attempt's is dropped", not ResultGateLineup(other, lineupResult("snapshot", 7)))
    otherLoad = viewOf("session", "loading")
    otherLoad.fingerprint = "https://a|dev|srv|2"
    check("snapshot (even SessionExpired) of another sign-in is dropped", not ResultGateSnapshot(otherLoad, { ok: false, reason: "SessionExpired" }) and not ResultGateSnapshot(otherLoad, { ok: true }))
    noPrint = viewOf("session", "loading")
    noPrint.fingerprint = ""
    noPrint.attemptFingerprint = ""
    check("empty fingerprints never match each other", not ResultGateSnapshot(noPrint, { ok: true }) and not ResultGateLineup(noPrint, lineupResult("snapshot", 7)))

    ' ---- boxed values (as read out of an array or an AA on a device) ----
    boxed = { v: 7, s: "snapshot" }
    check("values read back out of an AA are accepted", ResultGateLineup(viewOf("session", "choosing"), { source: boxed.s, revision: boxed.v }))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
