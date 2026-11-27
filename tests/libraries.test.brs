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

sub portLibrariesToReadHonoursTheChoice()
    listed = [library(10, "movies"), library(11, "homevideos"), library(12, "tvshows"), library(13, "mixed")]
    read = LibrariesToRead(invalid, listed)
    check("no choice reads the defaults, in listing order", read.count() = 3 and read[0].id = idOf(10) and read[1].id = idOf(12) and read[2].id = idOf(13))
    read = LibrariesToRead(ids([13, 11, 99, 13]), listed)
    check("a choice reads the listed ones in LISTING order, each once, unlisted dropped, home videos when chosen", read.count() = 2 and read[0].id = idOf(11) and read[1].id = idOf(13))
    check("nothing listed from the choice reads nothing", LibrariesToRead(ids([99]), listed).count() = 0)
    check("an empty choice reads nothing, never everything", LibrariesToRead([], listed).count() = 0)
    for each odd in [7, "x", {}, [7], ["nope"]]
        check("an unreadable choice reads nothing, never everything: " + FormatJson(odd), LibrariesToRead(odd, listed).count() = 0)
    end for
    for each odd in [invalid, 7, "x", {}]
        check("a listing that is not a list reads nothing", LibrariesToRead(invalid, odd).count() = 0)
    end for
    check("entries that are not libraries are never read", LibrariesToRead(ids([10]), [7, invalid, { id: "nope" }, library(10, "movies")]).count() = 1)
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
    begin(own, "port: the result words are pinned") : portTheResultWordsArePinned()

    for each group in [defaults, change, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
