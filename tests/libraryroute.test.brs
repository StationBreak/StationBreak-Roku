' Headless test for src/source/app/LibraryRoute.bs: where a signed-in session goes with respect to the library choice (every case of the table), where a failed fetch goes, what
' a choice saved mid-load does. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function idOf(n as integer) as string
    digits = "0123456789abcdef"
    text = ""
    rest = n
    while rest > 0
        text = mid(digits, (rest mod 16) + 1, 1) + text
        rest = rest \ 16
    end while
    return string(32 - len(text), "0") + text
end function

function library(n as integer, kind as string) as object
    return { id: idOf(n), name: "Name " + n.toStr(), kind: kind }
end function

function ids(numbers as object) as object
    out = []
    for each n in numbers
        out.push(idOf(n))
    end for
    return out
end function

function listing() as object
    return [library(10, "movies"), library(11, "homevideos"), library(12, "tvshows")]
end function

function absentChoice() as object
    return { state: "absent", ids: [] }
end function

function chosenChoice(list as object) as object
    return { state: "chosen", ids: list }
end function

function is(plan as object, route as string, why as string) as boolean
    return plan.route = route and plan.why = why
end function

' The event with the mode the production code must pass explicitly: the tests default it to the first pick.
function evt(plan as dynamic, value as dynamic, mode = "first" as dynamic) as dynamic
    return LibraryRouteEvent(plan, value, mode)
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- the table: every case ----
    check("a listing with no video library is noLibraries, whatever the choice", is(LibraryRoute(chosenChoice(ids([10])), []), "noLibraries", "noVideoLibraries") and is(LibraryRoute(absentChoice(), []), "noLibraries", "noVideoLibraries") and is(LibraryRoute({ state: "unreadable", ids: [] }, [library(10, "podcasts")]), "noLibraries", "noVideoLibraries"))
    for each odd in [invalid, 7, "x", {}]
        check("a listing that is not a list is an error, not noLibraries: " + FormatJson(odd), is(LibraryRoute(chosenChoice(ids([10])), odd), "error", "") and is(LibraryRoute(absentChoice(), odd), "error", ""))
    end for
    check("nothing stored is the picker (the first pick)", is(LibraryRoute(absentChoice(), listing()), "picker", "noChoice"))
    check("an unreadable stored choice is the picker, why choiceUnreadable (the picker overwrites it)", is(LibraryRoute({ state: "unreadable", ids: [] }, listing()), "picker", "choiceUnreadable"))
    for each odd in [invalid, 7, "x", {}, chosenChoice([]), chosenChoice([7]), chosenChoice(["nope"]), { state: "weird", ids: ids([10]) }, { state: 7, ids: [] }, { ids: ids([10]) }]
        check("a choice that is not a choice is the picker, never a fetch: " + FormatJson(odd), is(LibraryRoute(odd, listing()), "picker", "choiceUnreadable"))
    end for
    check("a stored choice none of which is listed is the picker, why chosenGone", is(LibraryRoute(chosenChoice(ids([99, 98])), listing()), "picker", "chosenGone"))
    check("a stored choice with one listed library is a fetch", is(LibraryRoute(chosenChoice(ids([99, 12])), listing()), "fetch", ""))
    check("a stored choice that is only home videos is a fetch (it was chosen)", is(LibraryRoute(chosenChoice(ids([11])), listing()), "fetch", ""))
    check("only home videos listed and nothing stored is the picker", is(LibraryRoute(absentChoice(), [library(11, "homevideos")]), "picker", "noChoice"))
    check("the route words are pinned", LibraryRouteFetch() = "fetch" and LibraryRoutePicker() = "picker" and LibraryRouteNoLibraries() = "noLibraries" and LibraryRouteError() = "error" and LibraryRouteWhyNoChoice() = "noChoice")

    ' ---- where a failed fetch goes ----
    for each why in ["chosenGone", "choiceUnreadable", "onlyHomeVideos"]
        check("a NoLibraries failure why " + why + " goes to the picker", is(LibraryRouteAfterFetchFailure({ ok: false, reason: "NoLibraries", causes: [], why: why }), "picker", why))
    end for
    check("a NoLibraries failure why noVideoLibraries goes to the panel", is(LibraryRouteAfterFetchFailure({ ok: false, reason: "NoLibraries", causes: [], why: "noVideoLibraries" }), "noLibraries", "noVideoLibraries"))
    check("a made-up why is an error", is(LibraryRouteAfterFetchFailure({ ok: false, reason: "NoLibraries", causes: [], why: "made up" }), "error", ""))
    check("any other failure is an error", is(LibraryRouteAfterFetchFailure({ ok: false, reason: "Timeout", causes: [], why: "chosenGone" }), "error", "") and is(LibraryRouteAfterFetchFailure({ ok: false, reason: "SessionExpired", causes: [] }), "error", ""))
    for each odd in [invalid, 7, "x", {}, { reason: 7, why: "chosenGone" }, { reason: "NoLibraries" }]
        check("a value that is not a failure is an error: " + FormatJson(odd), is(LibraryRouteAfterFetchFailure(odd), "error", ""))
    end for

    ' ---- after a failed fetch: the router's listing is stale, so run it again once, then the card ----
    for each route in ["picker", "noLibraries"]
        plan = { route: route, why: "chosenGone" }
        check("a " + route + " plan after a failed fetch restarts the router once", LibraryAfterFetchAction(plan, false) = "restart")
        check("and the card the second time (no loop)", LibraryAfterFetchAction(plan, true) = "card")
    end for
    check("an error plan after a failed fetch is the card, restarted or not", LibraryAfterFetchAction({ route: "error", why: "" }, false) = "card" and LibraryAfterFetchAction({ route: "error", why: "" }, true) = "card")
    check("a fetch plan is never acted on after a failed fetch", LibraryAfterFetchAction({ route: "fetch", why: "" }, false) = "card")
    for each odd in [invalid, 7, "x", {}, { route: 7 }]
        check("a plan that is not a plan is the card: " + FormatJson(odd), LibraryAfterFetchAction(odd, false) = "card")
    end for

    ' ---- the why of a plan is always one of the five fixed words (or ""), whatever the input or a failure contains ----
    whys = LibraryRouteWhyWords()
    check("the five why words are fixed", whys.count() = 5 and whys[0] = "noChoice" and whys[1] = "choiceUnreadable" and whys[2] = "chosenGone" and whys[3] = "noVideoLibraries" and whys[4] = "onlyHomeVideos")
    choices = [invalid, 7, "x", {}, absentChoice(), { state: "unreadable", ids: [] }, chosenChoice([]), chosenChoice(ids([10])), chosenChoice(ids([99])), chosenChoice(["nope"])]
    listings = [invalid, 7, [], listing(), [library(11, "homevideos")], [library(10, "podcasts")]]
    badWhy = 0
    for each c in choices
        for each l in listings
            w = LibraryRoute(c, l).why
            if w <> "" and LibraryRouteWhyOf(w) <> w
                badWhy = badWhy + 1
            end if
        end for
    end for
    check("LibraryRoute's why is a fixed word or empty over every choice and listing", badWhy = 0)
    failures = [invalid, 7, "x", {}, { ok: false, reason: "NoLibraries", why: "http://leak.example/x" }, { ok: false, reason: "NoLibraries", why: "chosenGone" }, { ok: false, reason: "NoLibraries", why: 7 }, { ok: false, reason: "Timeout", why: "chosenGone" }, { ok: false, reason: "NoLibraries", why: "onlyHomeVideos" }]
    badFailWhy = 0
    for each f in failures
        w = LibraryRouteAfterFetchFailure(f).why
        if w <> "" and LibraryRouteWhyOf(w) <> w
            badFailWhy = badFailWhy + 1
        end if
    end for
    check("a failed fetch's why is a fixed word or empty, whatever the failure contained", badFailWhy = 0)
    check("the why filter keeps a fixed word and drops anything else", LibraryRouteWhyOf("chosenGone") = "chosenGone" and LibraryRouteWhyOf("made up") = "" and LibraryRouteWhyOf(7) = "" and LibraryRouteWhyOf(invalid) = "")

    ' ---- the libraryRoute event: a fixed payload, only for a picker or panel plan ----
    value = { serverId: idOf(1), userId: idOf(2), serverName: "Home", choice: absentChoice(), listed: listing() }
    event = evt({ route: "picker", why: "noChoice", afterFetch: true }, value)
    check("the event has exactly the eight fields of the contract (afterFetch is not one), the mode defaulting to the first pick", event.count() = 8 and event.mode = "first" and event.userId = idOf(2) and event.route = "picker" and event.why = "noChoice" and event.serverId = idOf(1) and event.serverName = "Home" and event.choice.state = "absent" and event.listed.count() = 3)
    check("a made-up why in a plan is dropped from the event", evt({ route: "noLibraries", why: "made up" }, value).why = "")
    check("the panel's plan is published too", evt({ route: "noLibraries", why: "noVideoLibraries" }, value).route = "noLibraries")
    for each route in ["fetch", "error", "weird", 7, invalid]
        check("a plan that is not shown (" + FormatJson(route) + ") publishes nothing", evt({ route: route, why: "" }, value) = invalid)
    end for
    check("a plan or a value that is not one publishes nothing", evt(invalid, value) = invalid and evt({ route: "picker", why: "" }, invalid) = invalid and evt(7, 7) = invalid)

    ' ---- the event is a COPY: hostile or extra input never reaches the host ----
    check("the event carries the canonical route constant", LibraryRoutePicker() = "picker" and LibraryRouteNoLibraries() = "noLibraries" and evt({ route: "picker", why: "" }, value).route = LibraryRoutePicker() and evt({ route: "PICKER", why: "" }, value) = invalid)
    hostile = chr(7) + "Ho" + chr(10) + "me" + chr(127) + string(300, "x")
    ev = evt({ route: "picker", why: "noChoice" }, { serverId: idOf(1), userId: idOf(2), serverName: hostile, choice: absentChoice(), listed: [{ id: idOf(10), name: hostile, kind: "movies", extra: "leak", token: "secret" }], token: "secret", address: "http://leak.example" })
    check("a hostile server name is cleaned: no control characters, capped at 128", ev.serverName = left(ev.serverName, 128) and len(ev.serverName) = 128 and instr(1, ev.serverName, chr(7)) = 0 and instr(1, ev.serverName, chr(10)) = 0 and instr(1, ev.serverName, chr(127)) = 0 and left(ev.serverName, 4) = "Home")
    check("a library's name is cleaned the same way and an entry carries exactly id, name and kind", ev.listed.count() = 1 and ev.listed[0].count() = 3 and len(ev.listed[0].name) = 128 and ev.listed[0].id = idOf(10) and ev.listed[0].kind = "movies")
    check("an extra field of the router's value, or of a library, never reaches the event", ev.count() = 8 and not ev.doesExist("token") and not ev.doesExist("address") and not ev.listed[0].doesExist("extra") and not ev.listed[0].doesExist("token"))
    check("the userId is copied from the router's snapshot when canonical", evt({ route: "picker", why: "" }, value).userId = idOf(2))
    for each badId in [invalid, 7, "nope", "", ucase(idOf(171))]
        check("a value whose userId is not canonical publishes nothing: " + FormatJson(badId), evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: badId, serverName: "n", choice: absentChoice(), listed: listing() }) = invalid)
        check("a value whose serverId is not canonical publishes nothing: " + FormatJson(badId), evt({ route: "picker", why: "" }, { serverId: badId, userId: idOf(2), serverName: "n", choice: absentChoice(), listed: listing() }) = invalid)
    end for
    check("a value with no ids at all publishes nothing", evt({ route: "picker", why: "" }, { serverName: "n", choice: absentChoice(), listed: listing() }) = invalid)
    bidi = "A" + chr(8238) + "B" + chr(8234) + chr(8294) + chr(8297) + chr(8232) + chr(8233) + "C"
    check("bidi overrides and isolates and the line and paragraph separators are dropped from a name", LibraryRouteCleanName(bidi) = "ABC")
    for each odd in [invalid, 7, {}, [], ["a"]]
        check("a name that is not text is empty: " + FormatJson(odd), evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: odd, choice: absentChoice(), listed: listing() }).serverName = "")
    end for
    check("the listing keeps the video libraries only, and an id that is not canonical is dropped", evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: absentChoice(), listed: [library(10, "movies"), library(11, "podcasts"), { id: "bad", name: "n", kind: "movies" }, 7] }).listed.count() = 1)
    check("the choice is a copy of { state, ids }: a chosen one keeps its ids, anything else is absent or unreadable", evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: chosenChoice(ids([10, 11])), listed: listing() }).choice.ids.count() = 2 and evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: { state: "chosen", ids: ids([10]), extra: 1 }, listed: listing() }).choice.count() = 2 and evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: 7, listed: listing() }).choice.state = "unreadable" and evt({ route: "picker", why: "" }, { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: { state: "weird", ids: [] }, listed: listing() }).choice.state = "unreadable")

    ' ---- the full cycles, pure (the scene follows these steps) ----
    gonePlan = LibraryRouteAfterFetchFailure({ ok: false, reason: "NoLibraries", causes: [], why: "chosenGone" })
    restarted = false
    check("cycle 1, step 1: a fetch fails NoLibraries chosenGone, so the router restarts", LibraryAfterFetchAction(gonePlan, restarted) = "restart")
    restarted = true
    check("cycle 1, step 2: the router predicts a fetch again (a chosen library is listed)", LibraryRoute(chosenChoice(ids([10])), listing()).route = "fetch")
    check("cycle 1, step 3: the fetch fails again, so the generic card (no loop)", LibraryAfterFetchAction(gonePlan, restarted) = "card")
    restarted = false
    check("cycle 2, step 1: a fetch fails, the router restarts", LibraryAfterFetchAction(gonePlan, restarted) = "restart")
    second = LibraryRoute(absentChoice(), listing())
    check("cycle 2, step 2: the fresh listing routes to the picker (afterFetch is false), which is shown with a fixed event", second.route = "picker" and evt(second, value).why = "noChoice")

    check("the mode words are the picker model's", LibraryModeFirst() = LibraryPickerModeFirst() and LibraryModeChange() = LibraryPickerModeChange())
    check("a change mode is carried, anything else is the first pick", evt({ route: "picker", why: "" }, value, "change").mode = "change" and evt({ route: "picker", why: "" }, value, "first").mode = "first" and evt({ route: "picker", why: "" }, value, "CHANGE").mode = "first" and evt({ route: "picker", why: "" }, value, 7).mode = "first" and evt({ route: "picker", why: "" }, value, invalid).mode = "first")
    check("the mode does not change the other fields or the why filtering", evt({ route: "picker", why: "made up" }, value, "change").why = "" and evt({ route: "picker", why: "chosenGone" }, value, "change").why = "chosenGone" and evt({ route: "picker", why: "" }, value, "change").count() = 8)
    ' ---- the host's decisions (LibraryHost.bs): the mode, what each way out does, whether a route is still the signed-in user's ----
    check("a mode is change only for the exact word", LibraryModeOf("change") = "change" and LibraryModeOf("first") = "first" and LibraryModeOf("CHANGE") = "first" and LibraryModeOf("") = "first" and LibraryModeOf(7) = "first" and LibraryModeOf(invalid) = "first" and LibraryModeOf({}) = "first")
    check("the first pick: Back asks the Sign out question, a saved choice and Retry reload", LibraryExitAction("first", "back") = "signOut" and LibraryExitAction("first", "finished") = "reload" and LibraryExitAction("first", "retry") = "reload")
    check("the Libraries screen: Back dismisses without a reload, a saved choice and Retry reload", LibraryExitAction("change", "back") = "dismiss" and LibraryExitAction("change", "finished") = "reload" and LibraryExitAction("change", "retry") = "reload")
    check("a made-up mode is the first pick, and a kind that is not one dismisses", LibraryExitAction("weird", "back") = "signOut" and LibraryExitAction(invalid, "back") = "signOut" and LibraryExitAction("first", "weird") = "dismiss" and LibraryExitAction("change", 7) = "dismiss" and LibraryExitAction("first", invalid) = "dismiss")
    session = { baseUrl: "https://x", token: "secret", userId: idOf(2) }
    check("a route is current for the signed-in user only", LibraryRouteIsCurrent({ userId: idOf(2) }, session) and not LibraryRouteIsCurrent({ userId: idOf(3) }, session))
    for each odd in [invalid, 7, "x", {}, { userId: 7 }, { userId: "" }]
        check("a route that is not a route of this user is stale: " + FormatJson(odd), not LibraryRouteIsCurrent(odd, session))
    end for
    for each odd in [invalid, 7, "x", {}, { userId: "" }, { userId: 7 }]
        check("a session that is not a session of a user makes a route stale: " + FormatJson(odd), not LibraryRouteIsCurrent({ userId: idOf(2) }, odd))
    end for

    ' ---- the Libraries screen when the server could not be asked ----
    check("the unavailable word is the picker model's", LibraryRouteUnavailable() = LibraryPickerRouteUnavailable() and LibraryRouteUnavailable() = "unavailable")
    check("the loading word is the picker model's", LibraryRouteLoading() = LibraryPickerRouteLoading() and LibraryRouteLoading() = "loading" and LibraryRouteLoading() <> LibraryRouteUnavailable())
    loading = LibraryLoadingEvent(idOf(2))
    check("the loading event is the change mode for the signed-in user and is current for them only", loading <> invalid and loading.route = "loading" and loading.mode = LibraryModeChange() and loading.userId = idOf(2) and loading.count() = 3 and LibraryRouteIsCurrent(loading, { userId: idOf(2) }) and not LibraryRouteIsCurrent(loading, { userId: idOf(3) }))
    check("a loading event without a canonical user id is nothing", LibraryLoadingEvent("nope") = invalid and LibraryLoadingEvent(invalid) = invalid)
    check("the peek's wait is bounded below the probe's 20 s and is a wait the transport takes", LibraryPeekWaitMs() < 20000 and LibraryPeekWaitMs() >= 1000)
    check("a Libraries screen may replace only its own loading line, and never the Sign out question", LibraryScreenMayShow(false, false, false) and LibraryScreenMayShow(true, true, false) and not LibraryScreenMayShow(true, false, false) and not LibraryScreenMayShow(false, false, true) and not LibraryScreenMayShow(true, true, true))
    ' The exact sequence of the review: peek #1 is opened and dismissed (Back), peek #2 is opened; #1's late answer arrives while #2's loading line is up.
    check("an older peek's late answer is ignored whatever the gate says and touches no screen", LibraryPeekResultStep(false, false, false, "none") = "ignore" and LibraryPeekResultStep(false, true, false, "screen") = "ignore" and LibraryPeekResultStep(false, true, true, "expired") = "ignore")
    check("the current peek's gated screen replaces the loading line", LibraryPeekResultStep(true, true, false, "screen") = "show")
    check("the current peek's answer that shows nothing clears its own loading line", LibraryPeekResultStep(true, false, false, "screen") = "clear" and LibraryPeekResultStep(true, true, true, "screen") = "clear" and LibraryPeekResultStep(true, true, false, "expired") = "clear" and LibraryPeekResultStep(true, true, false, "error") = "clear" and LibraryPeekResultStep(true, true, false, "none") = "clear")
    check("the peek starts on air and from the empty guide after a refusal, with a session, once, and not over Channels", LibraryPeekMayStart("session", "ready", true, false, false) and LibraryPeekMayStart("session", "refused", true, false, false) and not LibraryPeekMayStart("session", "failed", true, false, false) and not LibraryPeekMayStart("session", "loading", true, false, false) and not LibraryPeekMayStart("session", "refused", false, false, false) and not LibraryPeekMayStart("session", "ready", true, true, false) and not LibraryPeekMayStart("session", "ready", true, false, true) and not LibraryPeekMayStart("synthetic", "ready", true, false, false) and not LibraryPeekMayStart(invalid, invalid, true, false, false))
    unavailable = LibraryUnavailableEvent(idOf(2))
    check("the unavailable event is exactly { route, mode, userId }, in change mode", unavailable.count() = 3 and unavailable.route = "unavailable" and unavailable.mode = "change" and unavailable.userId = idOf(2))
    for each badId in [invalid, 7, "nope", "", ucase(idOf(171))]
        check("an unavailable event without a canonical user id publishes nothing: " + FormatJson(badId), LibraryUnavailableEvent(badId) = invalid)
    end for
    check("the unavailable event is for the signed-in user only (the host's check)", LibraryRouteIsCurrent(unavailable, { userId: idOf(2) }) and not LibraryRouteIsCurrent(unavailable, { userId: idOf(3) }))
    check("the unavailable route is not a picker or panel route (the first pick never publishes it)", evt({ route: "unavailable", why: "" }, value) = invalid)

    ' ---- what a finished peek comes to: every case is visible or defined ----
    peekValue = { serverId: idOf(1), userId: idOf(2), serverName: "Home", choice: chosenChoice(ids([10])), listed: listing() }
    shown = LibraryPeekOutcome({ ok: true, value: peekValue }, idOf(2))
    check("a good answer opens the Libraries screen in change mode", shown.kind = "screen" and shown.event.mode = "change" and shown.event.route = "picker" and shown.event.choice.state = "chosen" and shown.event.listed.count() = 3)
    empty = LibraryPeekOutcome({ ok: true, value: { serverId: idOf(1), userId: idOf(2), serverName: "n", choice: absentChoice(), listed: [] } }, idOf(2))
    check("a listing with no video library is a screen too (the picker's no-libraries panel)", empty.kind = "screen" and empty.event.listed.count() = 0 and LibraryPickerListed(LibraryPickerNew(), 1, empty.event.listed, empty.event.choice).state.phase = "noLibraries")
    check("an expired session is its own outcome", LibraryPeekOutcome({ ok: false, reason: "SessionExpired", causes: [] }, idOf(2)).kind = "expired")
    for each reason in ["Timeout", "ServerMismatch", "NotJellyfin", "made up"]
        check("a failed peek (" + reason + ") opens the unavailable screen for the signed-in user", LibraryPeekOutcome({ ok: false, reason: reason, causes: [] }, idOf(2)).kind = "screen" and LibraryPeekOutcome({ ok: false, reason: reason, causes: [] }, idOf(2)).event.route = "unavailable" and LibraryPeekOutcome({ ok: false, reason: reason, causes: [] }, idOf(2)).event.userId = idOf(2))
    end for
    check("a good answer whose ids are not canonical is the unavailable screen, never a silent nothing", LibraryPeekOutcome({ ok: true, value: { serverId: "nope", userId: idOf(2), serverName: "n", choice: absentChoice(), listed: listing() } }, idOf(2)).event.route = "unavailable" and LibraryPeekOutcome({ ok: true, value: 7 }, idOf(2)).event.route = "unavailable")
    check("with no user id to say unavailable for, it is the generic card (error), still visible", LibraryPeekOutcome({ ok: false, reason: "Timeout", causes: [] }, "").kind = "error" and LibraryPeekOutcome({ ok: true, value: { serverId: "nope" } }, invalid).kind = "error" and LibraryPeekOutcome({ ok: false, reason: "Timeout" }, "nope").kind = "error")
    for each odd in [invalid, 7, "x", {}, { ok: "yes" }, { reason: "Timeout" }]
        check("a result that is not a result is ignored: " + FormatJson(odd), LibraryPeekOutcome(odd, idOf(2)).kind = "none")
    end for

    ' ---- the dialog beacon pair over the screens asking (the sign-in, the picker): balanced across every path ----
    askers = {}
    sent = []
    steps = [["signin", true], ["signin", false], ["picker", true], ["picker", false], ["signin", true], ["signin", false]]
    for each stepArgs in steps
        beacon = DialogBeaconStep(askers, stepArgs[0], stepArgs[1])
        askers = beacon.askers
        if beacon.signal <> ""
            sent.push(beacon.signal)
        end if
    end for
    check("sign-in, picker, sign-in again: one pair each, in order", sent.count() = 6 and sent[0] = "initiate" and sent[1] = "complete" and sent[2] = "initiate" and sent[3] = "complete" and sent[4] = "initiate" and sent[5] = "complete")
    askers = {}
    sent = []
    overlap = [["picker", true], ["signin", true], ["picker", false], ["signin", false]]
    for each stepArgs in overlap
        beacon = DialogBeaconStep(askers, stepArgs[0], stepArgs[1])
        askers = beacon.askers
        if beacon.signal <> ""
            sent.push(beacon.signal)
        end if
    end for
    check("two askers at once share ONE pair: the Complete waits for the last", sent.count() = 2 and sent[0] = "initiate" and sent[1] = "complete")
    askers = {}
    sent = []
    pickerPath = [["picker", true], ["picker", true], ["picker", false], ["picker", false], ["signin", true], ["signin", false]]
    for each stepArgs in pickerPath
        beacon = DialogBeaconStep(askers, stepArgs[0], stepArgs[1])
        askers = beacon.askers
        if beacon.signal <> ""
            sent.push(beacon.signal)
        end if
    end for
    check("the picker's Back and Cancel keep it asking (no beacon), a repeat or a stop without a start sends nothing, and Sign out then sign-in is a fresh pair each", sent.count() = 4 and sent[0] = "initiate" and sent[1] = "complete" and sent[2] = "initiate" and sent[3] = "complete")
    before = { picker: true }
    beacon = DialogBeaconStep(before, "signin", true)
    check("the set it was given is never changed", before.count() = 1 and beacon.askers.count() = 2 and beacon.signal = "")

    ' ---- a cancelled task is its own reason, owned by JfErrors and agreed with the gate ----
    check("the cancelled result is typed and agrees with the gate's word", JfCancelledReason() = "Cancelled" and ResultGateCancelledReason() = JfCancelledReason() and not JfCancelled().ok and JfCancelled().reason = "Cancelled" and JfCancelled().causes.count() = 0 and JfCancelled().count() = 3)
    kinds = JfErrorKinds()
    inKinds = false
    for each kind in kinds
        if kind = "Cancelled"
            inKinds = true
        end if
    end for
    check("Cancelled is not one of the server's error kinds (no message is written for it)", not inKinds)

    ' ---- cancel and refetch: a choice saved mid-load restarts the load ----
    for each state in ["loading", "choosing", "ready", "failed", "refused"]
        check("a choice saved while the session scene is " + state + " restarts the load", LibraryLoadOnChoiceChanged("session", state) = "restart")
    end for
    check("a choice saved after the session expired is ignored (the scene is signing out)", LibraryLoadOnChoiceChanged("session", "expired") = "ignore")
    states = LiveLoadStates()
    actions = LoadStateActions()
    check("the load states come from the one table, seven of them, each with an explicit action", states.count() = 7 and actions.count() = 7)
    for each state in states
        check("the table classifies " + state + " as restart or ignore", actions[state] = "restart" or actions[state] = "ignore")
    end for
    check("OK retries after a failure or a refusal", LoadStateRestKey("session", "failed", "OK") = "retry" and LoadStateRestKey("session", "refused", "OK") = "retry")
    check("Back and the options key open the menu only after a refusal", LoadStateRestKey("session", "refused", "back") = "menu" and LoadStateRestKey("session", "refused", "options") = "menu" and LoadStateRestKey("session", "failed", "back") = "" and LoadStateRestKey("session", "ready", "back") = "" and LoadStateRestKey("session", "loading", "OK") = "")
    check("Back is held while a load runs", LoadStateRestKey("session", "loading", "back") = "hold" and LoadStateRestKey("session", "choosing", "back") = "hold" and LoadStateRestKey("synthetic", "loading", "back") = "")
    check("the rest keys are for the session mode only, and other keys are not taken", LoadStateRestKey("synthetic", "refused", "OK") = "" and LoadStateRestKey("", "refused", "back") = "" and LoadStateRestKey("session", "refused", "up") = "" and LoadStateRestKey(invalid, invalid, invalid) = "")
    check("picking is a state of the table and restarts", LoadStateChoiceAction("picking") = "restart" and LibraryLoadOnChoiceChanged("session", "picking") = "restart")
    check("a choice saved after the scene was torn down (mode reset) is ignored, whatever state is left", LibraryLoadOnChoiceChanged("", "picking") = "ignore" and LibraryLoadOnChoiceChanged("", "ready") = "ignore")
    check("a word that is not in the table is ignored", LoadStateChoiceAction("weird") = "ignore" and LoadStateChoiceAction("") = "ignore" and LoadStateChoiceAction(7) = "ignore")
    for each state in states
        wanted = "restart"
        if state = "expired"
            wanted = "ignore"
        end if
        check("the list's " + state + " is " + wanted, LibraryLoadOnChoiceChanged("session", state) = wanted)
    end for
    check("a choice saved with no load to restart is ignored", LibraryLoadOnChoiceChanged("session", "") = "ignore" and LibraryLoadOnChoiceChanged("synthetic", "loading") = "ignore" and LibraryLoadOnChoiceChanged("standin", "ready") = "ignore" and LibraryLoadOnChoiceChanged("", "") = "ignore")
    for each odd in [invalid, 7, {}]
        check("a state that is not text is ignored: " + FormatJson(odd), LibraryLoadOnChoiceChanged(odd, "loading") = "ignore" and LibraryLoadOnChoiceChanged("session", odd) = "ignore")
    end for

    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
