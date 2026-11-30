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

    ' ---- the trial lineup goes through the foreground lineup gate: it must accept a ready session's snapshot lineup (else no trial would ever commit) ----
    trialView = viewOf("session", "ready")
    check("trial: a snapshot lineup of this attempt in a ready session is taken", ResultGateLineup(trialView, { source: "snapshot", revision: 7, lineup: invalid, model: invalid }))
    check("trial: a refused lineup is taken by the gate too (the verdict discards it)", ResultGateLineup(trialView, { source: "refused", revision: 7, lineup: invalid, model: invalid }))
    olderTrial = viewOf("session", "ready")
    check("trial: a lineup of an older attempt is dropped", not ResultGateLineup(olderTrial, { source: "snapshot", revision: 6, lineup: invalid, model: invalid }))
    otherTrial = viewOf("session", "ready")
    otherTrial.fingerprint = "https://a|dev|srv|2"
    check("trial: a lineup for another sign-in is dropped", not ResultGateLineup(otherTrial, { source: "snapshot", revision: 7, lineup: invalid, model: invalid }))
    staleTrial = viewOf("session", "ready")
    staleTrial.senderCurrent = false
    check("trial: a lineup from an older trial node is dropped", not ResultGateLineup(staleTrial, { source: "snapshot", revision: 7, lineup: invalid, model: invalid }))
    check("trial: a lineup is dropped while the load is not ready or choosing", not ResultGateLineup(viewOf("session", "failed"), { source: "snapshot", revision: 7 }) and not ResultGateLineup(viewOf("session", "refused"), { source: "snapshot", revision: 7 }) and not ResultGateLineup(viewOf("session", "loading"), { source: "snapshot", revision: 7 }))

    ' ---- the background refresh's gate (ResultGateRefresh): the lineup ready, the current refresh node, the same sign-in and attempt ----
    refreshView = viewOf("session", "ready")
    refreshView.refreshRevision = 7
    okResult = { ok: true, value: { items: [] } }
    check("refresh: the current node's answer in a ready session on the same attempt is taken", ResultGateRefresh(refreshView, okResult))
    check("refresh: a refused session's answer is taken (it signs out)", ResultGateRefresh(refreshView, { ok: false, reason: "SessionExpired" }))
    check("refresh: a timeout's answer is taken (it is kept)", ResultGateRefresh(refreshView, { ok: false, reason: "Timeout" }))
    for each loadState in ["loading", "picking", "choosing", "failed", "refused", "expired", ""]
        stateView = viewOf("session", loadState)
        stateView.refreshRevision = 7
        check("refresh: dropped while the load state is " + loadState, not ResultGateRefresh(stateView, okResult))
    end for
    for each mode in ["synthetic", "standin", ""]
        modeView = viewOf(mode, "ready")
        modeView.refreshRevision = 7
        check("refresh: dropped in mode " + mode, not ResultGateRefresh(modeView, okResult))
    end for
    older = viewOf("session", "ready")
    older.refreshRevision = 7
    older.senderCurrent = false
    check("refresh: an older node's answer is dropped", not ResultGateRefresh(older, okResult))
    noSession = viewOf("session", "ready")
    noSession.refreshRevision = 7
    noSession.sessionActive = false
    check("refresh: dropped with no session", not ResultGateRefresh(noSession, okResult))
    otherSignIn = viewOf("session", "ready")
    otherSignIn.refreshRevision = 7
    otherSignIn.fingerprint = "https://a|dev|srv|2"
    check("refresh: another sign-in's answer is dropped, even from the current node", not ResultGateRefresh(otherSignIn, okResult))
    emptyPrint = viewOf("session", "ready")
    emptyPrint.refreshRevision = 7
    emptyPrint.fingerprint = ""
    emptyPrint.attemptFingerprint = ""
    check("refresh: an empty fingerprint is never the same sign-in", not ResultGateRefresh(emptyPrint, okResult))
    restarted = viewOf("session", "ready")
    restarted.refreshRevision = 6
    check("refresh: an answer from an earlier attempt (the revision moved on) is dropped", not ResultGateRefresh(restarted, okResult))
    unset = viewOf("session", "ready")
    check("refresh: a view with no refresh revision, or a bad one, is dropped", not ResultGateRefresh(unset, okResult))
    badRevision = viewOf("session", "ready")
    badRevision.refreshRevision = "7"
    check("refresh: a revision that is not a whole number is dropped", not ResultGateRefresh(badRevision, okResult))
    check("refresh: a cancelled answer is never acted on", not ResultGateRefresh(refreshView, { ok: false, reason: ResultGateCancelledReason() }))
    check("refresh: an answer that is not a record or has no ok is dropped", not ResultGateRefresh(refreshView, invalid) and not ResultGateRefresh(refreshView, "x") and not ResultGateRefresh(refreshView, { ok: "yes" }) and not ResultGateRefresh(refreshView, {}) and not ResultGateRefresh(invalid, okResult))
    check("refresh: the foreground gate still wants the loading state (a refresh never passes it)", not ResultGateSnapshot(refreshView, okResult))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
