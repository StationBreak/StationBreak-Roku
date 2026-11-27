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
    value = { serverId: idOf(1), serverName: "Home", choice: absentChoice(), listed: listing() }
    event = LibraryRouteEvent({ route: "picker", why: "noChoice", afterFetch: true }, value)
    check("the event has exactly the six fields of the contract (afterFetch is not one)", event.count() = 6 and event.route = "picker" and event.why = "noChoice" and event.serverId = idOf(1) and event.serverName = "Home" and event.choice.state = "absent" and event.listed.count() = 3)
    check("a made-up why in a plan is dropped from the event", LibraryRouteEvent({ route: "noLibraries", why: "made up" }, value).why = "")
    check("the panel's plan is published too", LibraryRouteEvent({ route: "noLibraries", why: "noVideoLibraries" }, value).route = "noLibraries")
    for each route in ["fetch", "error", "weird", 7, invalid]
        check("a plan that is not shown (" + FormatJson(route) + ") publishes nothing", LibraryRouteEvent({ route: route, why: "" }, value) = invalid)
    end for
    check("a plan or a value that is not one publishes nothing", LibraryRouteEvent(invalid, value) = invalid and LibraryRouteEvent({ route: "picker", why: "" }, invalid) = invalid and LibraryRouteEvent(7, 7) = invalid)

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
    check("cycle 2, step 2: the fresh listing routes to the picker (afterFetch is false), which is shown with a fixed event", second.route = "picker" and LibraryRouteEvent(second, value).why = "noChoice")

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
