' Headless test for src/source/core/LibraryDefaults.bs: the library choice rules (defaults and the decisions of a change). Ported from the Fire TV app's
' LibraryDefaultsTest.kt and the decisions of LibrarySelection.change, then this port's own fail-closed cases. Synthetic ids only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub begin(group as string, name as string)
    m.name = name
    m.tests[group] = m.tests[group] + 1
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

function library(n as integer, kind as dynamic) as object
    return { id: idOf(n), name: "Name " + n.toStr(), kind: kind }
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

function ids(numbers as object) as object
    out = []
    for each n in numbers
        out.push(idOf(n))
    end for
    return out
end function

' --- LibraryDefaultsTest.kt (2) ---

sub ticksEveryLibraryExceptHomeVideos()
    libraries = [library(10, "movies"), library(11, "homevideos"), library(12, "tvshows"), library(13, "mixed"), library(14, "musicvideos")]
    check("every library but home videos", same(LibraryDefaultsTicked(libraries), ids([10, 12, 13, 14])))
end sub

sub ticksNothingWhenOnlyHomeVideosExist()
    check("only home videos", same(LibraryDefaultsTicked([library(11, "homevideos")]), []))
end sub

' --- LibrarySelection.change: the decisions (6) ---

sub aChangeThatKeepsAChosenLibraryIsSaved()
    r = LibraryChoicesChange(ids([10, 11]), ids([10, 12]), ids([10, 11, 12]))
    check("saved", r.result = "saved")
    check("the kept one first, then the added", same(r.chosen, ids([10, 12])))
end sub

sub aChangeThatLeavesNoChosenLibraryIsTheLastLibrary()
    r = LibraryChoicesChange(ids([10, 11]), ids([12]), ids([10, 11, 12]))
    check("last library", r.result = "lastLibrary" and same(r.chosen, ids([10, 11])))
    empty = LibraryChoicesChange(ids([10]), [], ids([10]))
    check("an empty tick list is the last library too", empty.result = "lastLibrary" and same(empty.chosen, ids([10])))
end sub

sub aLibraryToAddThatIsNotListedIsRefused()
    r = LibraryChoicesChange(ids([10]), ids([10, 12]), ids([10, 11]))
    check("not listed", r.result = "notListed" and same(r.chosen, ids([10])))
    none = LibraryChoicesChange(ids([10]), ids([10, 12]), [])
    check("no listing at all lists nothing", none.result = "notListed")
end sub

sub aChangeThatChangesNothingIsSaved()
    r = LibraryChoicesChange(ids([10, 11]), ids([11, 10]), ids([10, 11]))
    check("saved, as it was", r.result = "saved" and same(r.chosen, ids([10, 11])))
end sub

sub aLibraryAlreadyChosenNeedsNoListing()
    r = LibraryChoicesChange(ids([10, 11]), ids([10, 11]), [])
    check("saved with no listing", r.result = "saved" and same(r.chosen, ids([10, 11])))
end sub

sub aChosenLibraryTheServerNoLongerListsCanBeUnticked()
    r = LibraryChoicesChange(ids([10, 11]), ids([11]), ids([11]))
    check("the gone one leaves, the other stays", r.result = "saved" and same(r.chosen, ids([11])))
end sub

' --- this port's own cases ---

sub portTheDefaultsLeaveOutWhatIsNotALibrary()
    libraries = [library(10, "movies"), invalid, 7, "x", { id: "nope", name: "n", kind: "movies" }, { id: idOf(12), name: "n", kind: "podcasts" }, { id: idOf(13), name: "n" }, { id: 5, name: "n", kind: "movies" }, library(14, "Movies"), library(15, "tvshows")]
    check("only the readable ones", same(LibraryDefaultsTicked(libraries), ids([10, 15])))
    check("a kind is exact (Movies is not movies)", same(LibraryDefaultsTicked([library(14, "Movies")]), []))
    check("an upper-case id is not canonical", same(LibraryDefaultsTicked([{ id: ucase(idOf(171)), name: "n", kind: "movies" }]), []))
    for each odd in [invalid, 7, "x", {}]
        check("a listing that is not a list ticks nothing", same(LibraryDefaultsTicked(odd), []))
    end for
    check("a library listed twice is ticked once, in listing order", same(LibraryDefaultsTicked([library(12, "movies"), library(10, "movies"), library(12, "movies")]), ids([12, 10])))
    check("no listing, nothing ticked", same(LibraryDefaultsTicked([]), []))
end sub

sub portAChangeWithAnInputItCannotReadStoresNothing()
    good = ids([10, 11])
    for each odd in [invalid, 7, "x", {}, [7], ["nope"], [invalid], [ucase(idOf(171))]]
        check("chosen " + FormatJson(odd), LibraryChoicesChange(odd, good, good).result = "failed")
        check("ticked " + FormatJson(odd), LibraryChoicesChange(good, odd, good).result = "failed")
        check("listed " + FormatJson(odd), LibraryChoicesChange(good, good, odd).result = "failed")
    end for
    r = LibraryChoicesChange(good, [7], good)
    check("a failed change has no choice to store", r.result = "failed" and r.chosen = invalid)
    check("no choice yet (empty) is a failure, never everything", LibraryChoicesChange([], good, good).result = "failed")
    check("no choice yet (invalid) is a failure, with no choice", LibraryChoicesChange(invalid, good, good).chosen = invalid)
end sub

sub portTheFirstPickIsNotAChange()
    first = LibraryChoicesFirst(ids([12, 10, 12]))
    check("the first pick is saved, each once, in order", first.result = "saved" and same(first.chosen, ids([12, 10])))
    empty = LibraryChoicesFirst([])
    check("a readable empty first pick is the last library, like a change", empty.result = "lastLibrary" and empty.chosen = invalid)
    check("the same word as a change that leaves nothing", LibraryChoicesChange(ids([10]), [], ids([10])).result = empty.result)
    for each odd in [invalid, 7, "x", {}, [7], ["nope"], [ucase(idOf(171))]]
        r = LibraryChoicesFirst(odd)
        check("first pick " + FormatJson(odd) + " stores nothing", r.result = "failed" and r.chosen = invalid)
    end for
end sub

sub portNoChoiceRoutesToTheFirstPick()
    ' The slice-2 loader's one "no choice" state (absent, empty or unreadable stored value) is never a change: a change fails, the first pick recovers.
    ticks = ids([10, 12])
    for each noChoice in [invalid, [], 7, ["nope"]]
        check("a change from no choice " + FormatJson(noChoice) + " fails", LibraryChoicesChange(noChoice, ticks, ticks).result = "failed")
    end for
    r = LibraryChoicesFirst(ticks)
    check("the first pick from explicit ticks recovers it", r.result = "saved" and same(r.chosen, ticks))
end sub

sub portTickingOnlyNewLibrariesWhenEveryChosenOneIsGoneIsTheLastLibrary()
    r = LibraryChoicesChange(ids([10]), ids([12]), ids([12]))
    check("as in Fire", r.result = "lastLibrary" and same(r.chosen, ids([10])))
end sub

function absent() as object
    return { state: "absent", ids: [] }
end function

function chosen(list as object) as object
    return { state: "chosen", ids: list }
end function

sub portLibrariesToReadHonoursTheChoice()
    listed = [library(10, "movies"), library(11, "homevideos"), library(12, "tvshows"), library(13, "mixed")]
    plan = LibrariesToRead(absent(), listed)
    read = plan.libraries
    check("no choice reads the defaults, in listing order", read.count() = 3 and read[0].id = idOf(10) and read[1].id = idOf(12) and read[2].id = idOf(13) and plan.why = "")
    read = LibrariesToRead(chosen(ids([13, 11, 99, 13])), listed).libraries
    check("a choice reads the listed ones in LISTING order, each once, unlisted dropped, home videos when chosen", read.count() = 2 and read[0].id = idOf(11) and read[1].id = idOf(13))
    gone = LibrariesToRead(chosen(ids([99])), listed)
    check("nothing listed from the choice reads nothing, why chosenGone", gone.libraries.count() = 0 and gone.why = LibraryWhyChosenGone())
    check("an empty chosen list is unreadable, never everything", LibrariesToRead(chosen([]), listed).libraries.count() = 0 and LibrariesToRead(chosen([]), listed).why = LibraryWhyChoiceUnreadable())
    check("an unreadable state is unreadable", LibrariesToRead({ state: "unreadable", ids: [] }, listed).why = LibraryWhyChoiceUnreadable() and LibrariesToRead({ state: "unreadable", ids: [] }, listed).libraries.count() = 0)
    for each odd in [invalid, 7, "x", {}, chosen([7]), chosen(["nope"]), { state: "weird", ids: [] }, { state: 7, ids: [] }, { ids: ids([10]) }]
        odds = LibrariesToRead(odd, listed)
        check("a choice that is not a choice reads nothing, never everything: " + FormatJson(odd), odds.libraries.count() = 0 and odds.why = LibraryWhyChoiceUnreadable())
    end for
    for each odd in [invalid, 7, "x", {}, []]
        check("a listing that is not a list, or empty, reads nothing, why noVideoLibraries", LibrariesToRead(absent(), odd).libraries.count() = 0 and LibrariesToRead(absent(), odd).why = LibraryWhyNoVideoLibraries())
    end for
    check("only home videos listed and no choice: onlyHomeVideos", LibrariesToRead(absent(), [library(11, "homevideos")]).why = LibraryWhyOnlyHomeVideos())
    check("entries that are not libraries are never read", LibrariesToRead(chosen(ids([10])), [7, invalid, { id: "nope" }, library(10, "movies")]).libraries.count() = 1)
    check("an entry of no video kind is not read, even when chosen", LibrariesToRead(chosen(ids([10])), [{ id: idOf(10), name: "n", kind: "podcasts" }]).why = LibraryWhyNoVideoLibraries())
    check("the why words are fixed", LibraryWhyWords().count() = 4 and LibraryChoiceStateAbsent() = "absent" and LibraryChoiceStateChosen() = "chosen" and LibraryChoiceStateUnreadable() = "unreadable")
end sub

sub portTheRulesSurfaceThePickerUses()
    check("a usable stored choice is chosen with a non-empty list of ids", LibraryChoiceIsUsable(chosen(ids([10, 11]))) and not LibraryChoiceIsUsable(chosen([])) and not LibraryChoiceIsUsable(absent()) and not LibraryChoiceIsUsable({ state: "unreadable", ids: ids([10]) }))
    for each odd in [invalid, 7, "x", {}, chosen([7]), chosen(["nope"]), { state: 7, ids: ids([10]) }, { ids: ids([10]) }]
        check("a malformed stored choice is not usable: " + FormatJson(odd), not LibraryChoiceIsUsable(odd) and LibraryChoiceIdsOf(odd).count() = 0)
    end for
    check("the ids of a stored choice are distinct, in the order stored", same(LibraryChoiceIdsOf(chosen(ids([11, 10, 11]))), ids([11, 10])))
    check("an id is in a list by code point, and nothing else is an id", LibraryHasId(ids([10, 11]), idOf(11)) and not LibraryHasId(ids([10]), idOf(11)) and not LibraryHasId(ids([10]), 7) and not LibraryHasId(7, idOf(10)) and not LibraryHasId(ids([10]), ucase(idOf(171))))
    listed = LibraryVideoEntries([library(10, "movies"), library(11, "podcasts"), library(10, "movies")])
    check("the video entries are the libraries of a video kind, each once", listed.count() = 1 and listed[0].id = idOf(10))
    check("an id is listed when an entry has it", LibraryIsListed(listed, idOf(10)) and not LibraryIsListed(listed, idOf(11)) and not LibraryIsListed(listed, invalid) and not LibraryIsListed(7, idOf(10)))
end sub

sub portTheResultWordsArePinned()
    check("saved", LibraryResultSaved() = "saved")
    check("last library", LibraryResultLastLibrary() = "lastLibrary")
    check("not listed", LibraryResultNotListed() = "notListed")
    check("failed", LibraryResultFailed() = "failed")
    check("the kinds", same(LibraryKinds(), ["movies", "tvshows", "mixed", "homevideos", "musicvideos"]))
    check("a kind is ticked by default but home videos", LibraryKindTickedByDefault("musicvideos") and not LibraryKindTickedByDefault("homevideos") and not LibraryKindTickedByDefault("Movies") and not LibraryKindTickedByDefault(invalid))
end sub

sub portDuplicatesNeverCountTwice()
    r = LibraryChoicesChange(ids([10, 10, 11]), ids([12, 10, 12]), ids([10, 11, 12, 12]))
    check("saved", r.result = "saved")
    check("each id once", same(r.chosen, ids([10, 12])))
    check("the choice as it was is distinct too", same(LibraryChoicesChange(ids([10, 10]), [], ids([10])).chosen, ids([10])))
end sub

sub portTheDecisionsComeInTheReferencesOrder()
    ' The last library is decided before the listing is asked about (changeOnce): a change that is both reports lastLibrary.
    r = LibraryChoicesChange(ids([10]), ids([12]), [])
    check("lastLibrary before notListed", r.result = "lastLibrary")
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}
    defaults = "LibraryDefaultsTest"
    change = "LibrarySelectionChange"
    own = "Port"
    for each group in [defaults, change, own]
        m.tests[group] = 0
    end for

    begin(defaults, "ticksEveryLibraryExceptHomeVideos") : ticksEveryLibraryExceptHomeVideos()
    begin(defaults, "ticksNothingWhenOnlyHomeVideosExist") : ticksNothingWhenOnlyHomeVideosExist()
    begin(change, "aChangeThatKeepsAChosenLibraryIsSaved") : aChangeThatKeepsAChosenLibraryIsSaved()
    begin(change, "aChangeThatLeavesNoChosenLibraryIsTheLastLibrary") : aChangeThatLeavesNoChosenLibraryIsTheLastLibrary()
    begin(change, "aLibraryToAddThatIsNotListedIsRefused") : aLibraryToAddThatIsNotListedIsRefused()
    begin(change, "aChangeThatChangesNothingIsSaved") : aChangeThatChangesNothingIsSaved()
    begin(change, "aLibraryAlreadyChosenNeedsNoListing") : aLibraryAlreadyChosenNeedsNoListing()
    begin(change, "aChosenLibraryTheServerNoLongerListsCanBeUnticked") : aChosenLibraryTheServerNoLongerListsCanBeUnticked()
    begin(own, "port: the defaults leave out what is not a library") : portTheDefaultsLeaveOutWhatIsNotALibrary()
    begin(own, "port: a change with an input it cannot read stores nothing") : portAChangeWithAnInputItCannotReadStoresNothing()
    begin(own, "port: duplicates never count twice") : portDuplicatesNeverCountTwice()
    begin(own, "port: the decisions come in the reference's order") : portTheDecisionsComeInTheReferencesOrder()
    begin(own, "port: the first pick is not a change") : portTheFirstPickIsNotAChange()
    begin(own, "port: only new libraries ticked, every chosen one gone") : portTickingOnlyNewLibrariesWhenEveryChosenOneIsGoneIsTheLastLibrary()
    begin(own, "port: no choice routes to the first pick") : portNoChoiceRoutesToTheFirstPick()
    begin(own, "port: the libraries a fetch reads honour the choice") : portLibrariesToReadHonoursTheChoice()
    begin(own, "port: the rules surface the picker uses") : portTheRulesSurfaceThePickerUses()
    begin(own, "port: the result words are pinned") : portTheResultWordsArePinned()

    for each group in [defaults, change, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
