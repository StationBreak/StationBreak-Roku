' Headless test for src/source/jellyfin/JfQuickConnectFlow.bs: the whole Quick Connect state machine driven by the caller. All
' values are made up (the code "123456", the secret "synthetic-secret").

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if ok
        print "PASS " + name
    else
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function synthSecret() as string
    return "synthetic-secret"
end function

function synthCode() as string
    return "123456"
end function

function synthAuth() as object
    return { accessToken: "tok-secret-0001", userId: "aaaaaaaabbbbbbbbccccccccdddddddd", serverId: "11111111222222223333333344444444" }
end function

' Whether `needle` is anywhere inside `item` (a test-local copy of the flow's own check).
function holdsText(item as dynamic, needle as string, depth as integer) as boolean
    if depth > 32
        return false
    end if
    t = type(item)
    if t = "String" or t = "roString"
        return instr(1, item, needle) > 0
    end if
    if t = "roAssociativeArray"
        ks = item.keys()
        for i = 0 to ks.count() - 1
            if holdsText(item[ks[i]], needle, depth + 1)
                return true
            end if
        end for
        return false
    end if
    if t = "roArray"
        for i = 0 to item.count() - 1
            if holdsText(item[i], needle, depth + 1)
                return true
            end if
        end for
        return false
    end if
    return false
end function

' Drive the flow up to the point where a poll has just been sent.
function atPoll(t0 as dynamic) as object
    st = JfQcStart(JfQcLimits(), t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    st = JfQcOnShown(st.flow, t0)
    st = JfQcOnTick(st.flow, t0 + 5000)
    return st
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- Limits ----
    lim = JfQcLimits()
    check("limits are a 5 s poll over 300 s", lim.intervalMs = 5000 and lim.totalMs = 300000)
    check("bad limits fall back to the defaults", JfQcStart(invalid, 0).flow.limits.intervalMs = 5000 and JfQcStart(invalid, 0).flow.limits.totalMs = 300000)
    check("a zero interval falls back", JfQcStart({ intervalMs: 0, totalMs: 300000 }, 0).flow.limits.intervalMs = 5000)
    check("a total under the interval falls back", JfQcStart({ intervalMs: 5000, totalMs: 1000 }, 0).flow.limits.totalMs = 300000)
    check("a non-integer limit falls back", JfQcStart({ intervalMs: "x", totalMs: 300000 }, 0).flow.limits.intervalMs = 5000)
    check("a limit that is not a map falls back", JfQcStart(5, 0).flow.limits.totalMs = 300000)
    capped = JfQcStart({ intervalMs: 1000, totalMs: 999999 }, 0).flow.limits
    check("a total over the cap is capped at 600 s", capped.totalMs = 600000 and capped.intervalMs = 1000)
    check("the cap is inclusive", JfQcStart({ intervalMs: 1000, totalMs: 600000 }, 0).flow.limits.totalMs = 600000)

    ' ---- The start step ----
    s = JfQcStart(invalid, 1000000)
    check("start sends enabled", JfSame(s.action.kind, "send") and JfSame(s.action.call, "enabled"))
    check("the enabled request is a built JfOk", type(s.action.request) = "roAssociativeArray" and s.action.request.ok)
    check("the start step is secret free", JfQcSecretFree(s))
    check("the start flow holds no secret", s.flow.secret = "")
    check("the chosen limits are kept", s.flow.limits.intervalMs = 5000 and s.flow.limits.totalMs = 300000)

    ' ---- The happy path ----
    t0 = 1000000
    st = JfQcStart(JfQcLimits(), t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    check("enabled true sends the initiate", JfSame(st.action.kind, "send") and JfSame(st.action.call, "initiate"))
    check("the initiate step is secret free", JfQcSecretFree(st))
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    check("a good initiate shows CodeIssued with the code", JfSame(st.action.kind, "show") and JfSame(st.action.state, "CodeIssued") and JfSame(st.action.code, "123456"))
    check("the code action never carries the secret", not holdsText(st.action, synthSecret(), 0))
    check("the code step is secret free", JfQcSecretFree(st))
    st = JfQcOnShown(st.flow, t0)
    check("after the code we wait one interval", JfSame(st.action.kind, "wait") and st.action.ms = 5000)
    check("showing the code set the deadline", st.flow.deadline = t0 + 300000)
    check("and set the poll count", st.flow.pollsLeft = 60)
    st = JfQcOnTick(st.flow, t0 + 5000)
    check("the first tick sends a poll", JfSame(st.action.kind, "send") and JfSame(st.action.call, "poll"))
    check("the poll step is declared secret free", JfQcSecretFree(st))
    st = JfQcOnAnswer(st.flow, JfOk(false), t0 + 5000)
    check("a not-yet poll shows Waiting", JfSame(st.action.kind, "show") and JfSame(st.action.state, "Waiting"))
    check("the Waiting action never carries the secret", not holdsText(st.action, synthSecret(), 0))
    check("the Waiting step is secret free", JfQcSecretFree(st))
    st = JfQcOnShown(st.flow, t0 + 5000)
    check("after Waiting we wait again", JfSame(st.action.kind, "wait") and st.action.ms = 5000)
    st = JfQcOnTick(st.flow, t0 + 10000)
    check("the next tick polls again", JfSame(st.action.call, "poll"))
    st = JfQcOnAnswer(st.flow, JfOk(true), t0 + 10000)
    check("an approved poll sends auth", JfSame(st.action.kind, "send") and JfSame(st.action.call, "auth"))
    st = JfQcOnAnswer(st.flow, JfOk(synthAuth()), t0 + 10000)
    check("auth signs in", JfSame(st.action.kind, "done") and JfSame(st.action.state, "SignedIn"))
    check("the signed-in auth is carried", JfSame(st.action.auth.accessToken, "tok-secret-0001"))
    check("the secret is dropped on done", st.flow.secret = "")
    check("the signed-in step is secret free", JfQcSecretFree(st))
    check("no secret anywhere in the signed-in step", not holdsText(st, synthSecret(), 0))

    ' ---- enabled false and enabled failures ----
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, JfOk(false), t0)
    check("enabled false fails QuickConnectDisabled", JfSame(st.action.kind, "done") and JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "QuickConnectDisabled"))
    check("the disabled step is secret free", JfQcSecretFree(st))
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, JfFail("ServerError"), t0)
    check("an enabled failure carries its reason", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "ServerError"))

    ' ---- initiate refused or malformed ----
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfFail("HttpUnauthorized"), t0)
    check("an initiate refusal is QuickConnectDisabled", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "QuickConnectDisabled"))
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfFail("HttpForbidden"), t0)
    check("an initiate 403 is QuickConnectDisabled too", JfSame(st.action.reason, "QuickConnectDisabled"))
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: "", code: "123456" }), t0)
    check("an initiate with no secret fails", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Unknown"))

    ' ---- Poll outcomes ----
    st = JfQcOnAnswer(atPoll(t0).flow, JfFail("NotFound"), t0 + 5000)
    check("an expired poll is Expired", JfSame(st.action.kind, "done") and JfSame(st.action.state, "Expired"))
    st = JfQcOnAnswer(atPoll(t0).flow, JfFail("HttpForbidden"), t0 + 5000)
    check("a forbidden poll is Denied", JfSame(st.action.state, "Denied"))
    st = JfQcOnAnswer(atPoll(t0).flow, JfFail("HttpUnauthorized"), t0 + 5000)
    check("a 401 poll is Denied", JfSame(st.action.state, "Denied"))
    st = JfQcOnAnswer(atPoll(t0).flow, JfFail("Timeout"), t0 + 5000)
    check("another poll failure is Failed with its reason", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Timeout"))
    check("the failed poll step is secret free", JfQcSecretFree(st))

    ' ---- The deadline ----
    st = atPoll(t0)
    st = JfQcOnAnswer(st.flow, JfOk(false), t0 + 5000)
    st = JfQcOnShown(st.flow, t0 + 5000)
    st = JfQcOnTick(st.flow, t0 + 300000)
    check("a tick at the deadline expires", JfSame(st.action.state, "Expired"))
    check("the expired step is secret free", JfQcSecretFree(st))
    st = atPoll(t0)
    st = JfQcOnAnswer(st.flow, JfOk(false), t0 + 5000)
    st = JfQcOnShown(st.flow, t0 + 5000)
    st = JfQcOnTick(st.flow, t0 + 400000)
    check("a tick past the deadline expires", JfSame(st.action.state, "Expired"))

    ' ---- The poll count ----
    st = JfQcStart({ intervalMs: 5000, totalMs: 10000 }, t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    st = JfQcOnShown(st.flow, t0)
    check("10000 ms over 5000 ms is two polls", st.flow.pollsLeft = 2)
    st = JfQcOnTick(st.flow, t0 + 1000)
    check("the first of the two polls is sent", JfSame(st.action.call, "poll"))
    st = JfQcOnAnswer(st.flow, JfOk(false), t0 + 1000)
    check("the first not-yet poll shows Waiting", JfSame(st.action.kind, "show"))
    st = JfQcOnShown(st.flow, t0 + 1000)
    st = JfQcOnTick(st.flow, t0 + 2000)
    check("the second of the two polls is sent", JfSame(st.action.call, "poll"))
    st = JfQcOnAnswer(st.flow, JfOk(false), t0 + 2000)
    check("the second not-yet poll only waits", JfSame(st.action.kind, "wait"))
    st = JfQcOnTick(st.flow, t0 + 3000)
    check("with no polls left the flow expires", JfSame(st.action.state, "Expired"))

    ' ---- Waiting is shown once only ----
    st = JfQcStart(JfQcLimits(), t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    st = JfQcOnShown(st.flow, t0)
    shows = 0
    waits = 0
    for i = 1 to 5
        tickAt = t0 + i * 5000
        st = JfQcOnTick(st.flow, tickAt)
        st = JfQcOnAnswer(st.flow, JfOk(false), tickAt)
        check("each not-yet poll step is secret free", JfQcSecretFree(st))
        if JfSame(st.action.kind, "show")
            shows = shows + 1
            st = JfQcOnShown(st.flow, tickAt)
        else
            waits = waits + 1
        end if
    end for
    check("Waiting is shown once over five polls", shows = 1 and waits = 4)

    ' ---- Cancel ----
    st = JfQcStart(JfQcLimits(), t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    st = JfQcCancel(st.flow)
    check("cancel fails with Unknown", JfSame(st.action.kind, "done") and JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Unknown"))
    check("cancel drops the secret from the flow", st.flow.secret = "")
    check("the cancel step is secret free", JfQcSecretFree(st))
    check("no secret anywhere in the cancel step", not holdsText(st, synthSecret(), 0))
    check("cancel works on any flow", JfSame(JfQcCancel(invalid).action.state, "Failed") and JfSame(JfQcCancel(invalid).action.reason, "Unknown"))

    ' ---- An answer in the wrong phase ----
    st = JfQcStart(JfQcLimits(), t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    st = JfQcOnShown(st.flow, t0)
    st = JfQcOnAnswer(st.flow, JfOk(true), t0)
    check("an answer while waiting fails", JfSame(st.action.kind, "done") and JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Unknown"))
    st = JfQcOnTick(JfQcStart(JfQcLimits(), t0).flow, t0)
    check("a tick before any code fails", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Unknown"))
    st = JfQcOnShown(JfQcStart(JfQcLimits(), t0).flow, t0)
    check("showing before any code fails", JfSame(st.action.state, "Failed"))

    ' ---- An answer that is not a result ----
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, 5, t0)
    check("an answer that is not a map fails", JfSame(st.action.state, "Failed") and JfSame(st.action.reason, "Unknown"))
    st = JfQcOnAnswer(JfQcStart(JfQcLimits(), t0).flow, { value: true }, t0)
    check("an answer with no ok flag fails", JfSame(st.action.state, "Failed"))
    st = JfQcOnAnswer(invalid, JfOk(true), t0)
    check("answering a flow that is not a flow fails", JfSame(st.action.state, "Failed"))

    ' ---- The flow handed in is not mutated ----
    f0 = JfQcStart(JfQcLimits(), t0).flow
    count0 = f0.keys().count()
    phase0 = f0.phase
    st = JfQcOnAnswer(f0, JfOk(true), t0)
    check("the flow handed in keeps its phase", JfSame(f0.phase, phase0))
    check("the flow handed in keeps its keys", f0.keys().count() = count0)
    check("the returned flow moved on", JfSame(st.flow.phase, "initiate"))
    f1 = st.flow
    st = JfQcOnAnswer(f1, JfOk({ secret: synthSecret(), code: synthCode() }), t0)
    check("the flow handed in keeps no secret", f1.secret = "")
    check("the coded flow holds the secret", JfSame(st.flow.secret, synthSecret()))
    f2 = st.flow
    st = JfQcOnShown(f2, t0)
    check("OnShown does not mutate its input", f2.deadline = 0 and st.flow.deadline = t0 + 300000)

    ' ---- A redirect on an early call ends the flow before the secret is ever sent (the owner's premise, #70) ----
    st = JfQcStart(JfQcLimits(), 0)
    st = JfQcOnAnswer(st.flow, JfFail("Redirected"), 0)
    check("a redirect on Enabled ends the flow", st.action.kind = "done" and st.action.state = "Failed" and st.action.reason = "Redirected")
    st = JfQcStart(JfQcLimits(), 0)
    st = JfQcOnAnswer(st.flow, JfOk(true), 0)
    st = JfQcOnAnswer(st.flow, JfFail("Redirected"), 0)
    check("a redirect on Initiate ends the flow", st.action.kind = "done" and st.action.reason = "Redirected")
    st = atPoll(0)
    st = JfQcOnAnswer(st.flow, JfFail("Redirected"), 5000)
    check("a redirect on a poll ends the flow, with no auth sent", st.action.kind = "done" and st.action.reason = "Redirected")

    ' ---- The code is re-checked as 4 to 10 digits ----
    for each bad in ["", "12a456", "123", "12345678901", "1234" + chr(10)]
        st = JfQcStart(JfQcLimits(), 0)
        st = JfQcOnAnswer(st.flow, JfOk(true), 0)
        st = JfQcOnAnswer(st.flow, JfOk({ secret: synthSecret(), code: bad }), 0)
        check("a code that is not 4 to 10 digits is refused (" + len(bad).toStr() + " chars)", st.action.kind = "done" and st.action.state = "Failed")
    end for
    check("4 to 10 digits are a code", JfQcCodeOk("1234") and JfQcCodeOk("1234567890"))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
