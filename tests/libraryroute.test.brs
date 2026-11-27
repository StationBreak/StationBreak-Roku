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
    check("the load states come from the one table, six of them, each with an explicit action", states.count() = 6 and actions.count() = 12 and LibraryLoadOnChoiceChanged("session", states[0]) = "restart")
    for i = 0 to actions.count() - 2 step 2
        check("the table classifies " + actions[i] + " as restart or ignore", actions[i + 1] = "restart" or actions[i + 1] = "ignore")
    end for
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
