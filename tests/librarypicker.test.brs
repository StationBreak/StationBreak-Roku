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
    return LibraryPickerListed(LibraryPickerNew(), 1, listing(), choice).state
end function

function fakeSaved(ids as object) as string
    m.savedIds = ids
    return "saved"
end function

function fakeNoRoom(ids as object) as string
    return "noRoom"
end function

function fakeOdd(ids as object) as string
    return "whatever"
end function

function fakeInvalid(ids as object) as string
    return "invalid"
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
    first = LibraryPickerListed(LibraryPickerNew(), 1, listing(), absentChoice())
    check("the checklist shows", first.state.phase = LibraryPickerPhaseChoosing() and first.effect = invalid)
    check("it is the first pick", first.state.mode = LibraryPickerModeFirst())
    check("every library but home videos is ticked, in listing order", same(first.state.ticked, ids([10, 12, 13])))
    rows = LibraryPickerRows(first.state)
    check("one row a library, in listing order, with name and kind", rows.count() = 4 and rows[0].id = idOf(10) and rows[1].kind = "homevideos" and rows[2].name = "Name 12")
    check("the ticked flag follows", rows[0].ticked and not rows[1].ticked and rows[2].ticked and rows[3].ticked)
    check("Done is available", LibraryPickerDoneState(first.state).enabled and LibraryPickerDoneState(first.state).reason = "")
    check("an unreadable stored choice is the first pick too (the picker overwrites it)", LibraryPickerListed(LibraryPickerNew(), 1, listing(), { state: "unreadable", ids: [] }).state.mode = "first")
    for each odd in [invalid, 7, "x", {}, chosenChoice([]), chosenChoice(["nope"]), { state: "weird", ids: ids([10]) }]
        check("a stored choice that is not a choice is the first pick: " + FormatJson(odd), LibraryPickerListed(LibraryPickerNew(), 1, listing(), odd).state.mode = "first" and same(LibraryPickerListed(LibraryPickerNew(), 1, listing(), odd).state.ticked, ids([10, 12, 13])))
    end for

    ' ---- the listing may be empty or hold no video library ----
    for each empty in [[], invalid, 7, [library(11, "podcasts")], [{ id: "nope", name: "n", kind: "movies" }]]
        none = LibraryPickerListed(LibraryPickerNew(), 1, empty, absentChoice())
        check("nothing usable listed is noLibraries: " + FormatJson(empty), none.state.phase = LibraryPickerPhaseNoLibraries() and LibraryPickerRows(none.state).count() = 0 and not LibraryPickerDoneState(none.state).enabled)
    end for
    onlyHome = LibraryPickerListed(LibraryPickerNew(), 1, [library(11, "homevideos")], absentChoice()).state
    check("only home videos is a checklist with nothing ticked, Done off with its reason", onlyHome.phase = "choosing" and onlyHome.ticked.count() = 0 and LibraryPickerDoneState(onlyHome).reason = LibraryPickerReasonNothingTicked())
    check("a listing that repeats a library shows it once", LibraryPickerRows(LibraryPickerListed(LibraryPickerNew(), 1, [library(10, "movies"), library(10, "movies")], absentChoice()).state).count() = 1)

    ' ---- a stored choice (the Libraries screen): shown ticked as far as it is listed ----
    change = LibraryPickerListed(LibraryPickerNew(), 1, listing(), chosenChoice(ids([11, 99, 13])))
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
    check("a press clears an old notice", LibraryPickerToggle({ phase: "choosing", mode: "first", attempt: 1, libraries: listing(), ticked: [], stored: [], pending: [], word: "lastLibrary" }, idOf(10)).state.word = "")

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
    check("Back is refused while saving", LibraryPickerBack(done.state).effect = invalid and LibraryPickerBack(first.state).effect.kind = "leave")
    finished = LibraryPickerSaved(done.state)
    check("saved finishes, and the effect names what was saved (nothing re-reads the store)", finished.state.phase = LibraryPickerPhaseFinished() and finished.effect.kind = "finished" and finished.effect.mode = "first" and same(finished.effect.ids, ids([10, 12, 13])))
    check("a save answer when not saving is ignored", LibraryPickerSaved(first.state).state.phase = "choosing" and LibraryPickerSaveFailed(first.state, "failed").state.phase = "choosing")

    ' ---- a failed save keeps the ticks, and Done is the retry ----
    failed = LibraryPickerSaveFailed(done.state, "noRoom").state
    check("a failed save keeps the ticks and says why", failed.phase = LibraryPickerPhaseSaveFailed() and same(failed.ticked, ids([10, 12, 13])) and failed.pending.count() = 0 and failed.word = "noRoom")
    check("Done is available again, and a press saves again", LibraryPickerDoneState(failed).enabled and LibraryPickerDone(failed).effect.kind = "save")
    check("a press on a row after a failed save goes back to choosing", LibraryPickerToggle(failed, idOf(11)).state.phase = "choosing" and LibraryPickerToggle(failed, idOf(11)).state.word = "")
    for each odd in [invalid, 7, "made up", {}]
        check("an unknown save failure reads as failed: " + FormatJson(odd), LibraryPickerSaveFailed(done.state, odd).state.word = "failed")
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
    check("ticking only new libraries when every chosen one is gone is the last library, refused with a notice", refused.effect = invalid and refused.state.word = "lastLibrary" and refused.state.phase = "choosing")
    gone = LibraryPickerListed(LibraryPickerNew(), 1, [library(12, "tvshows")], chosenChoice(ids([10])))
    check("a stored choice whose libraries are all gone starts with nothing ticked", gone.state.mode = "change" and gone.state.ticked.count() = 0 and not LibraryPickerDoneState(gone.state).enabled)
    ticked12 = LibraryPickerToggle(gone.state, idOf(12)).state
    check("and ticking only a new one is the last library", LibraryPickerDone(ticked12).state.word = "lastLibrary" and LibraryPickerDone(ticked12).effect = invalid)
    check("the decision of a first pick and of a change are the slice-1 results", LibraryPickerDecision(first.state).result = "saved" and LibraryPickerDecision(away).result = "lastLibrary")

    ' ---- load failures and retry ----
    lf = LibraryPickerLoadFailed(LibraryPickerNew(), 1, "Timeout")
    check("a failed listing keeps its reason word", lf.state.phase = LibraryPickerPhaseLoadFailed() and lf.state.word = "Timeout" and lf.effect = invalid)
    for each odd in [invalid, 7, "", "has space", "http://leak.example/x", string(41, "a")]
        check("a failure reason that is not a short word reads as Unknown: " + FormatJson(odd), LibraryPickerLoadFailed(LibraryPickerNew(), 1, odd).state.word = LibraryPickerUnknown())
    end for
    check("Done is not ready after a failed listing", not LibraryPickerDoneState(lf.state).enabled)
    retried = LibraryPickerRetry(lf.state)
    check("Retry starts loading and asks again", retried.state.phase = "loading" and retried.effect.kind = "load" and retried.effect.attempt = 2 and retried.state.attempt = 2)
    check("Retry works from noLibraries too", LibraryPickerRetry(LibraryPickerListed(LibraryPickerNew(), 1, [], absentChoice()).state).effect.kind = "load")
    check("Retry is ignored in the checklist", LibraryPickerRetry(first.state).effect = invalid and LibraryPickerRetry(first.state).state.phase = "choosing")
    check("a listing or failure that arrives when not loading is ignored", LibraryPickerListed(first.state, 1, [], absentChoice()).state.phase = "choosing" and LibraryPickerLoadFailed(first.state, 1, "Timeout").state.phase = "choosing")
    check("Back on the loading phase (the peek still asking) leaves, unlike a save in progress, which stays", LibraryPickerBack(LibraryPickerLoading(1)).effect.kind = "leave" and LibraryPickerBack(LibraryPickerLoading(1)).state.phase = LibraryPickerPhaseLoading() and LibraryPickerBack(done.state).effect = invalid)
    check("Back leaves in every phase but saving", LibraryPickerBack(lf.state).effect.kind = "leave" and LibraryPickerBack(fresh).effect.kind = "leave" and LibraryPickerBack(failed).effect.kind = "leave")

    ' ---- a stale answer is ignored: the attempt id ----
    stale = LibraryPickerRetry(lf.state).state
    check("an answer for an earlier attempt is ignored after Retry", LibraryPickerListed(stale, 1, listing(), absentChoice()).state.phase = "loading" and LibraryPickerLoadFailed(stale, 1, "Timeout").state.phase = "loading")
    check("an answer for the current attempt is taken", LibraryPickerListed(stale, 2, listing(), absentChoice()).state.phase = "choosing" and LibraryPickerLoadFailed(stale, 2, "Timeout").state.phase = "loadFailed")
    for each odd in [invalid, "2", 3, 0, 2.5]
        check("an answer whose attempt is not the current one is ignored: " + FormatJson(odd), LibraryPickerListed(stale, odd, listing(), absentChoice()).state.phase = "loading")
    end for
    check("the first load is attempt 1", LibraryPickerNew().attempt = 1)

    ' ---- one message at a time, by construction ----
    messages = [first.state, noneTicked, LibraryPickerDone(away).state, LibraryPickerDone(first.state).state, failed, lf.state, finished.state, LibraryPickerListed(LibraryPickerNew(), 1, [], absentChoice()).state]
    for each held in messages
        check("a state has the one word field and nothing parallel: " + held.phase, held.doesExist("word") and not held.doesExist("notice") and not held.doesExist("failure"))
    end for
    check("the word of each phase", first.state.word = "" and refused.state.word = "lastLibrary" and failed.word = "noRoom" and lf.state.word = "Timeout" and done.state.word = "")
    check("the state helper overrides only what it is given", LibraryPickerWith(first.state, { word: "x" }).word = "x" and LibraryPickerWith(first.state, { word: "x" }).phase = "choosing" and first.state.word = "")
    check("the unknown word is a contract word", LibraryPickerUnknown() = "Unknown")

    ' ---- the copy: every word the model gives has text, Fire's verbatim ----
    check("the first pick is step 3", LibraryPickerStepMarker() = "Step 3 of 3")
    check("headline, subtitle, loading, button, next", LibraryPickerHeadline() = "Choose your libraries" and LibraryPickerSubtitle() = "StationBreak will only use the libraries you choose." and LibraryPickerLoadingText() = "Loading your libraries…" and LibraryPickerButton() = "Continue" and LibraryPickerNextText() = "Next, StationBreak builds your channels. This can take a few minutes.")
    for each kind in LibraryKinds()
        check("a kind line for " + kind, len(LibraryPickerKindText(kind)) > 0)
    end for
    check("the kind lines are Fire's", LibraryPickerKindText("movies") = "Movies" and LibraryPickerKindText("tvshows") = "TV shows" and LibraryPickerKindText("mixed") = "Mixed content" and LibraryPickerKindText("homevideos") = "Home videos" and LibraryPickerKindText("musicvideos") = "Music videos" and LibraryPickerKindText("podcasts") = "")
    check("the reasons", LibraryPickerReasonText(LibraryPickerReasonNothingTicked()) = "Choose at least one library to continue." and LibraryPickerReasonText(LibraryPickerReasonNotReady()) = "" and LibraryPickerReasonText(invalid) = "")
    check("no libraries names the server", LibraryPickerNoLibrariesText("Home") = "This server has no libraries StationBreak can use. Add a movie or TV library in Home, then choose Retry.")
    check("a load failure has one generic line for every word, the unknown one too", len(LibraryPickerLoadFailedText()) > 0 and LibraryPickerLoadFailedText() = "Can’t connect to your server")
    for each word in LibraryPickerSaveFailureWords()
        check("a save failure line for " + word, len(LibraryPickerSaveFailedText(word)) > 0)
    end for
    check("an out-of-room save says so and the rest read as Fire's failed line", LibraryPickerSaveFailedText("noRoom") = "This device is out of room. Try again." and LibraryPickerSaveFailedText("failed") = "Couldn’t save your choice on this TV. Choose Continue to try again." and LibraryPickerSaveFailedText("invalid") = LibraryPickerSaveFailedText("failed"))
    check("the Libraries screen's title is Fire's", LibraryPickerLibrariesTitle() = "Libraries")
    check("the retry button is Fire's", LibraryPickerRetryText() = "Retry")
    check("the notices", LibraryPickerNoticeText("lastLibrary") = "Keep at least one library." and LibraryPickerNoticeText("notListed") = "The server isn't showing that library right now." and LibraryPickerNoticeText("failed") = "Couldn't change your libraries. Try again." and LibraryPickerNoticeText("") = "")

    ' ---- "Use my collections" (#263): one more row after the libraries, on by default, a press flips it and nothing else ----
    check("collections: a new picker has the flag on and a state without the field reads as on", LibraryPickerHouseholdOn(first.state) and LibraryPickerHouseholdOn({ phase: "choosing" }))
    listRows = LibraryPickerListRows(first.state)
    check("collections: the list has the libraries, then the collections row", listRows.count() = LibraryPickerRows(first.state).count() + 1 and listRows[listRows.count() - 1].id = LibraryPickerHouseholdId() and listRows[listRows.count() - 1].ticked and LibraryPickerRows(first.state).count() = 4)
    flipped = LibraryPickerPress(first.state, 4)
    check("collections: a press on that row flips the flag and leaves the ticks", not LibraryPickerHouseholdOn(flipped.state) and same(flipped.state.ticked, ids([10, 12, 13])) and flipped.effect = invalid and not LibraryPickerListRows(flipped.state)[4].ticked)
    check("collections: a second press flips it back", LibraryPickerHouseholdOn(LibraryPickerPress(flipped.state, 4).state))
    check("collections: a press on a library row still ticks it", same(LibraryPickerPress(first.state, 1).state.ticked, ids([10, 11, 12, 13])) and LibraryPickerHouseholdOn(LibraryPickerPress(first.state, 1).state))
    for each odd in [-1, 5, 99, invalid, "4", 1.5]
        check("collections: a press on an index that is no row does nothing: " + FormatJson(odd), same(LibraryPickerPress(first.state, odd).state.ticked, ids([10, 12, 13])) and LibraryPickerHouseholdOn(LibraryPickerPress(first.state, odd).state))
    end for
    check("collections: a changed switch on the Libraries screen says tomorrow", LibraryPickerTomorrow(LibraryPickerModeChange(), flipped.state, true) and LibraryPickerTomorrow(LibraryPickerModeChange(), first.state, false))
    check("collections: not when it is as it opened, nor on the first pick", not LibraryPickerTomorrow(LibraryPickerModeChange(), first.state, true) and not LibraryPickerTomorrow(LibraryPickerModeFirst(), flipped.state, true))
    check("collections: not while loading or saving", LibraryPickerHouseholdOn(LibraryPickerPress(LibraryPickerNew(), 0).state) and LibraryPickerHouseholdOn(LibraryPickerToggleHousehold(LibraryPickerLoading(1)).state) and LibraryPickerHouseholdOn(LibraryPickerToggleHousehold(LibraryPickerDone(first.state).state).state))
    check("collections: a press clears an old notice", LibraryPickerToggleHousehold({ phase: "choosing", mode: "first", attempt: 1, libraries: listing(), ticked: [], stored: [], pending: [], word: "lastLibrary" }).state.word = "")
    check("collections: the words are Fire's", LibraryPickerCollectionsLabel() = "Use my collections" and LibraryPickerCollectionsBody() = "Collections are groups of movies or shows you've made on your server. StationBreak can turn them into channels. Not sure? Leave this on.")
    check("collections: Done's decision does not depend on the flag", LibraryPickerDone(flipped.state).effect.kind = "save" and same(LibraryPickerDone(flipped.state).effect.ids, ids([10, 12, 13])))

    ' ---- the tick diff and the Done -> save -> answer sequence live in the model ----
    check("the saved word is the store's", LibraryPickerSavedWord() = LibraryChoiceSaved())
    ticksNow = [false, false, true, true]
    pressed = LibraryPickerApplyTicks(first.state, ticksNow)
    check("a tick that differs from the model's is a press on that row", same(pressed.state.ticked, ids([12, 13])) and pressed.effect = invalid)
    check("ticks that match change nothing, and what is not a list changes nothing", same(LibraryPickerApplyTicks(first.state, [true, false, true, true]).state.ticked, ids([10, 12, 13])) and same(LibraryPickerApplyTicks(first.state, invalid).state.ticked, ids([10, 12, 13])) and same(LibraryPickerApplyTicks(first.state, [true]).state.ticked, ids([10, 12, 13])))
    check("an unticked row is ticked by a press on it", same(LibraryPickerApplyTicks(first.state, [true, true, true, true]).state.ticked, ids([10, 11, 12, 13])))
    submitted = LibraryPickerSubmit(first.state, fakeSaved)
    check("Submit with a save that stores finishes with the saved ids and the mode", submitted.state.phase = "finished" and submitted.effect.kind = "finished" and submitted.effect.mode = "first" and same(submitted.effect.ids, ids([10, 12, 13])) and m.savedIds.count() = 3)
    failedSubmit = LibraryPickerSubmit(first.state, fakeNoRoom)
    check("Submit with a save out of room keeps the ticks, says noRoom and Done is the retry", failedSubmit.state.phase = "saveFailed" and failedSubmit.state.word = "noRoom" and same(failedSubmit.state.ticked, ids([10, 12, 13])) and failedSubmit.effect = invalid and LibraryPickerDoneState(failedSubmit.state).enabled)
    check("Submit with any other answer is a failed save", LibraryPickerSubmit(first.state, fakeOdd).state.word = "failed" and LibraryPickerSubmit(first.state, fakeInvalid).state.word = "invalid")
    m.savedIds = []
    nothing = LibraryPickerSubmit(noneTicked, fakeSaved)
    check("Submit with nothing ticked never calls the save", nothing.effect = invalid and m.savedIds.count() = 0)

    ' ---- the rows on the list: titles, and in place vs assigned again ----
    check("a row's kind line is the kind text", LibraryPickerRowKindLine({ name: "Films" }, "Movies") = "Movies")
    check("a kind line that repeats the name is hidden, whatever the case", LibraryPickerRowKindLine({ name: "Movies" }, "Movies") = "" and LibraryPickerRowKindLine({ name: "tv SHOWS" }, "TV shows") = "" and LibraryPickerRowKindLine({ name: "Movies 4K" }, "Movies") = "Movies")
    check("a list that came round from the last row to the first has wrapped", LibraryPickerWrapped(2, 0, 3) and LibraryPickerWrapped(1, 0, 2))
    check("any other move has not wrapped (down, up, up from the first, one row, no rows)", not LibraryPickerWrapped(0, 1, 3) and not LibraryPickerWrapped(1, 0, 3) and not LibraryPickerWrapped(0, 2, 3) and not LibraryPickerWrapped(0, 0, 1) and not LibraryPickerWrapped(2, 2, 3) and not LibraryPickerWrapped(0, 0, 0))
    planRows = [{ id: "a" }, { id: "b" }]
    check("the same ids are updated in place", LibraryPickerRowsPlan(planRows, ["a", "b"], true) = "retitle")
    check("the same ids with the fallback switch off are assigned again", LibraryPickerRowsPlan(planRows, ["a", "b"], false) = "reassign")
    check("changed ids, a changed count, or nothing shown yet rebuild", LibraryPickerRowsPlan(planRows, ["a", "c"], true) = "rebuild" and LibraryPickerRowsPlan(planRows, ["a"], true) = "rebuild" and LibraryPickerRowsPlan(planRows, [], true) = "rebuild" and LibraryPickerRowsPlan([], [], true) = "rebuild")

    print "DONE " + str(m.total).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
