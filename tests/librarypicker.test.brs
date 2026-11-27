' Headless test for src/source/ui/LibraryPicker.bs: the library picker model (rows, ticks, Done and why not, the phases, the effects). Synthetic ids only.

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

function same(actual as dynamic, expected as object) as boolean
    if type(actual) <> "roArray" or actual.count() <> expected.count()
        return false
    end if
    for i = 0 to expected.count() - 1
        if actual[i] <> expected[i]
            return false
        end if
    end for
    return true
end function

function listing() as object
    return [library(10, "movies"), library(11, "homevideos"), library(12, "tvshows"), library(13, "mixed")]
end function

function absentChoice() as object
    return { state: "absent", ids: [] }
end function

function chosenChoice(list as object) as object
    return { state: "chosen", ids: list }
end function

function loaded(choice as dynamic) as object
    return LibraryPickerListed(LibraryPickerNew(), listing(), choice).state
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- a new picker is loading, with nothing to show or press ----
    fresh = LibraryPickerNew()
    check("a new picker is loading", fresh.phase = LibraryPickerPhaseLoading() and LibraryPickerRows(fresh).count() = 0)
    check("Done is not ready while loading", not LibraryPickerDoneState(fresh).enabled and LibraryPickerDoneState(fresh).reason = LibraryPickerReasonNotReady())
    check("a press or a Done while loading does nothing", LibraryPickerDone(fresh).effect = invalid and LibraryPickerToggle(fresh, idOf(10)).state.phase = "loading")

    ' ---- the first pick: the defaults are ticked, home videos are not ----
    first = LibraryPickerListed(LibraryPickerNew(), listing(), absentChoice())
    check("the checklist shows", first.state.phase = LibraryPickerPhaseChoosing() and first.effect = invalid)
    check("it is the first pick", first.state.mode = LibraryPickerModeFirst())
    check("every library but home videos is ticked, in listing order", same(first.state.ticked, ids([10, 12, 13])))
    rows = LibraryPickerRows(first.state)
    check("one row a library, in listing order, with name and kind", rows.count() = 4 and rows[0].id = idOf(10) and rows[1].kind = "homevideos" and rows[2].name = "Name 12")
    check("the ticked flag follows", rows[0].ticked and not rows[1].ticked and rows[2].ticked and rows[3].ticked)
    check("Done is available", LibraryPickerDoneState(first.state).enabled and LibraryPickerDoneState(first.state).reason = "")
    check("an unreadable stored choice is the first pick too (the picker overwrites it)", LibraryPickerListed(LibraryPickerNew(), listing(), { state: "unreadable", ids: [] }).state.mode = "first")
    for each odd in [invalid, 7, "x", {}, chosenChoice([]), chosenChoice(["nope"]), { state: "weird", ids: ids([10]) }]
        check("a stored choice that is not a choice is the first pick: " + FormatJson(odd), LibraryPickerListed(LibraryPickerNew(), listing(), odd).state.mode = "first" and same(LibraryPickerListed(LibraryPickerNew(), listing(), odd).state.ticked, ids([10, 12, 13])))
    end for

    ' ---- the listing may be empty or hold no video library ----
    for each empty in [[], invalid, 7, [library(11, "podcasts")], [{ id: "nope", name: "n", kind: "movies" }]]
        none = LibraryPickerListed(LibraryPickerNew(), empty, absentChoice())
        check("nothing usable listed is noLibraries: " + FormatJson(empty), none.state.phase = LibraryPickerPhaseNoLibraries() and LibraryPickerRows(none.state).count() = 0 and not LibraryPickerDoneState(none.state).enabled)
    end for
    onlyHome = LibraryPickerListed(LibraryPickerNew(), [library(11, "homevideos")], absentChoice()).state
    check("only home videos is a checklist with nothing ticked, Done off with its reason", onlyHome.phase = "choosing" and onlyHome.ticked.count() = 0 and LibraryPickerDoneState(onlyHome).reason = LibraryPickerReasonNothingTicked())
    check("a listing that repeats a library shows it once", LibraryPickerRows(LibraryPickerListed(LibraryPickerNew(), [library(10, "movies"), library(10, "movies")], absentChoice()).state).count() = 1)

    ' ---- a stored choice (the Libraries screen): shown ticked as far as it is listed ----
    change = LibraryPickerListed(LibraryPickerNew(), listing(), chosenChoice(ids([11, 99, 13])))
    check("a stored choice makes it a change", change.state.mode = LibraryPickerModeChange() and same(change.state.stored, ids([11, 99, 13])))
    check("the stored libraries the server lists are ticked, home videos too, an unlisted one is not shown", same(change.state.ticked, ids([11, 13])) and LibraryPickerRows(change.state).count() = 4)

    ' ---- ticking ----
    toggled = LibraryPickerToggle(first.state, idOf(11)).state
    check("a press ticks an unticked library", same(toggled.ticked, ids([10, 11, 12, 13])))
    toggled = LibraryPickerToggle(toggled, idOf(10)).state
    check("a press unticks a ticked one, order stays the listing's", same(toggled.ticked, ids([11, 12, 13])))
    check("an id the server did not list cannot be ticked", same(LibraryPickerToggle(first.state, idOf(99)).state.ticked, ids([10, 12, 13])))
    for each odd in [invalid, 7, "x", {}, "nope"]
        check("a press on something that is not an id does nothing: " + FormatJson(odd), same(LibraryPickerToggle(first.state, odd).state.ticked, ids([10, 12, 13])))
    end for
    check("a press clears an old notice", LibraryPickerToggle({ phase: "choosing", mode: "first", libraries: listing(), ticked: [], stored: [], notice: "lastLibrary", failure: "" }, idOf(10)).state.notice = "")

    ' ---- Done: nothing ticked is never saved ----
    noneTicked = first.state
    for each n in [10, 12, 13]
        noneTicked = LibraryPickerToggle(noneTicked, idOf(n)).state
    end for
    check("with nothing ticked Done is off, with its reason", not LibraryPickerDoneState(noneTicked).enabled and LibraryPickerDoneState(noneTicked).reason = "nothingTicked")
    pressed = LibraryPickerDone(noneTicked)
    check("a Done with nothing ticked stores nothing", pressed.effect = invalid and pressed.state.phase = "choosing")

    ' ---- Done: the first pick is saved with the ticked ids ----
    done = LibraryPickerDone(first.state)
    check("Done on the first pick is saving, with the save effect", done.state.phase = LibraryPickerPhaseSaving() and done.effect.kind = "save" and done.effect.mode = "first" and same(done.effect.ids, ids([10, 12, 13])))
    check("while saving nothing can be pressed", LibraryPickerDone(done.state).effect = invalid and same(LibraryPickerToggle(done.state, idOf(11)).state.ticked, ids([10, 12, 13])) and not LibraryPickerDoneState(done.state).enabled)
    check("Back is refused while saving", not LibraryPickerBack(done.state).leave and LibraryPickerBack(first.state).leave)
    finished = LibraryPickerSaved(done.state)
    check("saved finishes", finished.state.phase = LibraryPickerPhaseFinished() and finished.effect = invalid)
    check("a save answer when not saving is ignored", LibraryPickerSaved(first.state).state.phase = "choosing" and LibraryPickerSaveFailed(first.state, "failed").state.phase = "choosing")

    ' ---- a failed save keeps the ticks, and Done is the retry ----
    failed = LibraryPickerSaveFailed(done.state, "noRoom").state
    check("a failed save keeps the ticks and says why", failed.phase = LibraryPickerPhaseSaveFailed() and same(failed.ticked, ids([10, 12, 13])) and failed.failure = "noRoom")
    check("Done is available again, and a press saves again", LibraryPickerDoneState(failed).enabled and LibraryPickerDone(failed).effect.kind = "save")
    check("a press on a row after a failed save goes back to choosing", LibraryPickerToggle(failed, idOf(11)).state.phase = "choosing" and LibraryPickerToggle(failed, idOf(11)).state.failure = "")
    for each odd in [invalid, 7, "made up", {}]
        check("an unknown save failure reads as failed: " + FormatJson(odd), LibraryPickerSaveFailed(done.state, odd).state.failure = "failed")
    end for
    check("the save failure words are the store's", same(LibraryPickerSaveFailureWords(), ["noRoom", "failed", "invalid"]) and LibraryChoiceNoRoom() = "noRoom" and LibraryChoiceFailed() = "failed" and LibraryChoiceInvalid() = "invalid")

    ' ---- a change uses the slice-1 decisions ----
    keep = LibraryPickerDone(LibraryPickerToggle(change.state, idOf(12)).state)
    check("a change that keeps a chosen library saves kept first, then the added", keep.effect.kind = "save" and keep.effect.mode = "change" and same(keep.effect.ids, ids([11, 13, 12])))
    drop = change.state
    for each n in [11, 13]
        drop = LibraryPickerToggle(drop, idOf(n)).state
    end for
    check("a change that unticks everything chosen is off, with its reason", not LibraryPickerDoneState(drop).enabled and LibraryPickerDoneState(drop).reason = "nothingTicked")
    away = LibraryPickerToggle(LibraryPickerToggle(change.state, idOf(11)).state, idOf(13)).state
    away = LibraryPickerToggle(away, idOf(12)).state
    refused = LibraryPickerDone(away)
    check("ticking only new libraries when every chosen one is gone is the last library, refused with a notice", refused.effect = invalid and refused.state.notice = "lastLibrary" and refused.state.phase = "choosing")
    gone = LibraryPickerListed(LibraryPickerNew(), [library(12, "tvshows")], chosenChoice(ids([10])))
    check("a stored choice whose libraries are all gone starts with nothing ticked", gone.state.mode = "change" and gone.state.ticked.count() = 0 and not LibraryPickerDoneState(gone.state).enabled)
    ticked12 = LibraryPickerToggle(gone.state, idOf(12)).state
    check("and ticking only a new one is the last library", LibraryPickerDone(ticked12).state.notice = "lastLibrary" and LibraryPickerDone(ticked12).effect = invalid)
    check("the decision of a first pick and of a change are the slice-1 results", LibraryPickerDecision(first.state).result = "saved" and LibraryPickerDecision(away).result = "lastLibrary")

    ' ---- load failures and retry ----
    lf = LibraryPickerLoadFailed(LibraryPickerNew(), "Timeout")
    check("a failed listing keeps its reason word", lf.state.phase = LibraryPickerPhaseLoadFailed() and lf.state.failure = "Timeout" and lf.effect = invalid)
    for each odd in [invalid, 7, "", "has space", "http://leak.example/x", string(41, "a")]
        check("a failure reason that is not a short word reads as Unknown: " + FormatJson(odd), LibraryPickerLoadFailed(LibraryPickerNew(), odd).state.failure = "Unknown")
    end for
    check("Done is not ready after a failed listing", not LibraryPickerDoneState(lf.state).enabled)
    retried = LibraryPickerRetry(lf.state)
    check("Retry starts loading and asks again", retried.state.phase = "loading" and retried.effect.kind = "load")
    check("Retry works from noLibraries too", LibraryPickerRetry(LibraryPickerListed(LibraryPickerNew(), [], absentChoice()).state).effect.kind = "load")
    check("Retry is ignored in the checklist", LibraryPickerRetry(first.state).effect = invalid and LibraryPickerRetry(first.state).state.phase = "choosing")
    check("a listing or failure that arrives when not loading is ignored", LibraryPickerListed(first.state, [], absentChoice()).state.phase = "choosing" and LibraryPickerLoadFailed(first.state, "Timeout").state.phase = "choosing")
    check("Back leaves in every phase but saving", LibraryPickerBack(lf.state).leave and LibraryPickerBack(fresh).leave and LibraryPickerBack(failed).leave)

    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
