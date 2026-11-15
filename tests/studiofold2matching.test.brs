' Headless test for studio matching by format version (ADR-0026, "Where each fold is used"): the ported StudioFold2MatchingTest.kt
' (6 tests), same names and same data. A file that says 3 matches `studio` sources, `studio` exclusions and the `studios` filter
' under studio fold 1, one that says 4 under studio fold 2, with the empty-key rule of the ADR for exclusions.
'
' The headless interpreter holds a character beyond U+FFFF as two surrogate halves, which fold 1 (NameCleanStudio) drops one by
' one where a Roku holds it whole and fold 1 keeps it. Only the look-alike that is written with such a character can therefore
' match under fold 1 here and not on a device: the fold 1 cases are checked with that one ID tolerated (fold 2, which the studio
' fold 2 section checks against the reference's vectors for every input, is checked exactly). Test data is synthetic only.
' A backtick in JSON text stands for a double quote.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' One test begins: the group's count goes up and the checks that follow are labelled with its name.
sub begin(group as string, name as string)
    m.name = name
    m.tests[group] = m.tests[group] + 1
end sub

sub isTrue(label as string, value as boolean)
    check(m.name + ": " + label, value)
end sub

sub isFalse(label as string, value as boolean)
    check(m.name + ": " + label, not value)
end sub

' Equality for a value that may not be a string (the kind the reader gives out).
function same(a as dynamic, b as string) as boolean
    if type(a) <> "String" and type(a) <> "roString"
        return false
    end if
    return RulesStrEq(a, b)
end function

function sameList(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if not RulesStrEq(a[i], b[i])
            return false
        end if
    end for
    return true
end function

function sortedIds(items as object) as object
    ids = []
    for each entry in items
        ids.push(entry.id)
    end for
    ids.sort()
    return ids
end function

function hasId(ids as object, id as dynamic) as boolean
    for each one in ids
        if RulesStrEq(one, id)
            return true
        end if
    end for
    return false
end function

' True when the two sorted lists of IDs differ by at most the IDs of `tolerated` (the interpreter's fold 1 on a character
' beyond U+FFFF; see the note at the top of this file).
function sameIdsTolerating(actual as object, expected as object, tolerated as object) as boolean
    for each id in actual
        if not hasId(expected, id) and not hasId(tolerated, id)
            return false
        end if
    end for
    for each id in expected
        if not hasId(actual, id) and not hasId(tolerated, id)
            return false
        end if
    end for
    return true
end function

' The canonical IDs of the item numbers `numbers`, sorted ascending.
function idsOfNumbers(numbers as object) as object
    ids = []
    for each n in numbers
        ids.push(idOf(n))
    end for
    ids.sort()
    return ids
end function

' A canonical ID made of n in hex, zero padded.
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

function chars(codes as object) as string
    text = ""
    for each code in codes
        text = text + chr(code)
    end for
    return text
end function

' The library the items are in.
function libId() as string
    return idOf(160)
end function

' --- the rules text -----------------------------------------------------------------------------------------------------

' `text` with every backtick turned into a double quote.
function jq(text as string) as string
    out = ""
    for i = 1 to len(text)
        c = mid(text, i, 1)
        if c = "`"
            out = out + Chr(34)
        else
            out = out + c
        end if
    end for
    return out
end function

function hex4(code as integer) as string
    digits = "0123456789abcdef"
    return mid(digits, ((code \ 4096) mod 16) + 1, 1) + mid(digits, ((code \ 256) mod 16) + 1, 1) + mid(digits, ((code \ 16) mod 16) + 1, 1) + mid(digits, (code mod 16) + 1, 1)
end function

' `text` as a JSON string, quotes included: printable ASCII as it is, anything else as a \u escape, so the text stays ASCII
' (the reference's own vectors are written this way; scripts/gen-vectors.js, asciiJson).
function jsonText(text as string) as string
    out = Chr(34)
    for i = 1 to len(text)
        code = asc(mid(text, i, 1))
        if code >= 32 and code <= 126 and code <> 34
            out = out + mid(text, i, 1)
        else
            out = out + "\u" + hex4(code)
        end if
    end for
    return out + Chr(34)
end function

function studioSourceJson(name as string) as string
    return "{`type`:`studio`,`name`:" + jsonText(name) + "}"
end function

function librarySourceJson() as string
    return "[{`type`:`library`,`id`:`" + libId() + "`}]"
end function

' The rules text at `version` with the sources and members given (each member ending in a comma).
function rulesTextOf(version as integer, sources as string, members as string) as string
    return jq("{`formatVersion`:" + version.toStr() + ",`seed`:`0`,`sources`:" + sources + "," + members + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}")
end function

' The rules read from `text`: fails the test and gives invalid when the reader refuses it.
function readOk(label as string, text as string) as dynamic
    result = RulesReadText(text)
    check(m.name + ": " + label, same(result.kind, "ok"))
    if not same(result.kind, "ok")
        return invalid
    end if
    return result.rules
end function

' --- the items ----------------------------------------------------------------------------------------------------------

function rawMovie(n as integer, studios as object) as object
    return { id: idOf(n), kind: "movie", libraryId: libId(), seriesId: invalid, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: studios }
end function

function rawEpisode(n as integer, series as dynamic) as object
    return { id: idOf(n), kind: "episode", libraryId: libId(), seriesId: series, seasonId: invalid, productionYear: invalid, officialRating: invalid, genres: [], tags: [], studios: [] }
end function

function rawSeries(id as string, studios as object) as object
    return { id: id, officialRating: invalid, genres: [], tags: [], studios: studios }
end function

' The look-alikes of "Walt Disney" that fold 1 does not join and fold 2 does.
function lookAlikeNames() as object
    names = []
    names.push("Walt" + chr(&hA0) + "Disney")
    names.push("Walt  Disney")
    names.push("Walt" + chr(&h3000) + "Disney")
    names.push("Walt" + chr(&h3164) + "Disney")
    names.push("Walt" + chr(&hB) + "Disney")
    names.push("WaltDisney")
    names.push("Walt Dis" + chr(&h200D) + "ney")
    names.push("Walt Dis" + chr(&hDB40) + chr(&hDC02) + "ney")
    return names
end function

' The eighth look-alike: the one written with a character beyond U+FFFF, which the interpreter holds as two halves.
function surrogateId() as string
    return idOf(8)
end function

' The eight look-alikes (1 to 8), the plain name (&h50) and Pixar (&h51).
function lookAlikeItems() as object
    items = []
    names = lookAlikeNames()
    for i = 1 to names.count()
        items.push(rawMovie(i, [names[i - 1]]))
    end for
    items.push(rawMovie(&h50, ["Walt Disney"]))
    items.push(rawMovie(&h51, ["Pixar"]))
    return items
end function

function lookAlikeSnapshot() as object
    return TestSnapshotOf(lookAlikeItems(), [], [])
end function

' The sorted IDs of the pool of `rules` over `snapshot`: fails the test and gives an empty list when the evaluation fails.
function poolIds(rules as object, snapshot as object) as object
    result = PoolEvaluate(rules, snapshot)
    check(m.name + ": the pool", result.ok)
    if not result.ok
        return []
    end if
    return sortedIds(result.value.items)
end function

' --- StudioFold2MatchingTest.kt (6) -------------------------------------------------------------------------------------

sub aFormat3StudioSourceMatchesUnderFold1()
    rules = readOk("the format 3 studio source", rulesTextOf(3, "[" + studioSourceJson("Walt Disney") + "]", ""))
    if rules = invalid
        return
    end if
    check(m.name + ": only the plain name matches", sameIdsTolerating(poolIds(rules, lookAlikeSnapshot()), idsOfNumbers([&h50]), [surrogateId()]))
end sub

sub aFormat4StudioSourceMatchesTheLookAlikes()
    rules = readOk("the format 4 studio source", rulesTextOf(4, "[" + studioSourceJson("Walt Disney") + "]", ""))
    if rules = invalid
        return
    end if
    check(m.name + ": the look-alikes and the plain name match", sameList(poolIds(rules, lookAlikeSnapshot()), idsOfNumbers([1, 2, 3, 4, 5, 6, 7, 8, &h50])))
end sub

sub aFormat4StudioExclusionRemovesTheLookAlikesAndAFormat3OneDoesNot()
    exclusion = "`exclusions`:[" + studioSourceJson("Walt Disney") + "],"
    four = readOk("the format 4 exclusion", rulesTextOf(4, librarySourceJson(), exclusion))
    three = readOk("the format 3 exclusion", rulesTextOf(3, librarySourceJson(), exclusion))
    if four = invalid or three = invalid
        return
    end if
    check(m.name + ": format 4 removes the look-alikes and the plain name", sameList(poolIds(four, lookAlikeSnapshot()), idsOfNumbers([&h51])))
    check(m.name + ": format 3 removes only the plain name", sameIdsTolerating(poolIds(three, lookAlikeSnapshot()), idsOfNumbers([1, 2, 3, 4, 5, 6, 7, 8, &h51]), [surrogateId()]))
end sub

sub aFormat4StudiosFilterMatchesTheLookAlikes()
    filter = "`filters`:{`studios`:[`walt disney`]},"
    four = readOk("the format 4 studios filter", rulesTextOf(4, librarySourceJson(), filter))
    three = readOk("the format 3 studios filter", rulesTextOf(3, librarySourceJson(), filter))
    if four = invalid or three = invalid
        return
    end if
    check(m.name + ": format 4 keeps the look-alikes and the plain name", sameList(poolIds(four, lookAlikeSnapshot()), idsOfNumbers([1, 2, 3, 4, 5, 6, 7, 8, &h50])))
    check(m.name + ": format 3 keeps only the plain name", sameIdsTolerating(poolIds(three, lookAlikeSnapshot()), idsOfNumbers([&h50]), [surrogateId()]))
end sub

' ADR-0026, The pass: under format 4 an exclusion whose key is empty excludes every item with a studio whose key is empty (its
' own or its series'); a source or a `studios` filter whose key is empty matches nothing. All of these names are in the BMP, so
' fold 1 is checked exactly as well.
sub theEmptyKeyRule()
    list = []
    list.push(rawMovie(1, [chars([&h2800, &h3164])]))
    list.push(rawMovie(2, ["Pixar", chars([&h3164])]))
    list.push(rawMovie(3, ["Pixar"]))
    list.push(rawMovie(4, []))
    show = idOf(&h30)
    blankShow = rawSeries(show, [chars([&h115F])])
    list.push(rawEpisode(5, show))
    list.push(rawEpisode(6, idOf(&h99)))
    snapshot = TestSnapshotOf(list, [blankShow], [])
    emptyName = "[" + studioSourceJson(chars([&h3164])) + "]"
    exclusion = "`exclusions`:" + emptyName + ","
    four = readOk("the format 4 exclusion", rulesTextOf(4, librarySourceJson(), exclusion))
    three = readOk("the format 3 exclusion", rulesTextOf(3, librarySourceJson(), exclusion))
    if four = invalid or three = invalid
        return
    end if
    check(m.name + ": an empty exclusion key removes the items with an empty studio key", sameList(poolIds(four, snapshot), idsOfNumbers([3, 4, 6])))
    ' Under fold 1 U+3164 is kept: it matches only a studio named U+3164 exactly.
    check(m.name + ": under fold 1 it matches only the item that has that studio", sameList(poolIds(three, snapshot), idsOfNumbers([1, 3, 4, 5, 6])))
    onlyStudios = readOk("the format 4 empty source", rulesTextOf(4, emptyName, ""))
    if onlyStudios <> invalid
        check(m.name + ": a source with an empty key matches nothing", sameList(poolIds(onlyStudios, snapshot), []))
    end if
    filterRules = readOk("the format 4 empty filter", rulesTextOf(4, librarySourceJson(), "`filters`:{`studios`:[" + jsonText(chars([&h3164])) + "]},"))
    if filterRules <> invalid
        check(m.name + ": a studios filter with an empty key matches nothing", sameList(poolIds(filterRules, snapshot), []))
    end if
end sub

' The reference checks per-source counts (its SourceMatcher.tally), which this port does not keep: the pool the same matcher
' builds is checked instead, the item once whatever the number of sources that match it.
sub aStudioIsTalliedOncePerItemUnderFold2()
    snapshot = TestSnapshotOf([rawMovie(1, ["Walt Disney", "WALT DISNEY"])], [], [])
    sources = "[" + studioSourceJson("Walt Disney") + "," + studioSourceJson("walt" + chars([&h3000]) + "disney") + "," + studioSourceJson("Pixar") + "]"
    rules = readOk("the tally sources", rulesTextOf(4, sources, ""))
    if rules = invalid
        return
    end if
    ids = poolIds(rules, snapshot)
    check(m.name + ": the item is in the pool once", ids.count() = 1 and sameList(ids, [idOf(1)]))
end sub

' --- the runner ---------------------------------------------------------------------------------------------------------

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    group = "StudioFold2MatchingTest"
    m.tests[group] = 0

    begin(group, "aFormat3StudioSourceMatchesUnderFold1") : aFormat3StudioSourceMatchesUnderFold1()
    begin(group, "aFormat4StudioSourceMatchesTheLookAlikes") : aFormat4StudioSourceMatchesTheLookAlikes()
    begin(group, "aFormat4StudioExclusionRemovesTheLookAlikesAndAFormat3OneDoesNot") : aFormat4StudioExclusionRemovesTheLookAlikesAndAFormat3OneDoesNot()
    begin(group, "aFormat4StudiosFilterMatchesTheLookAlikes") : aFormat4StudiosFilterMatchesTheLookAlikes()
    begin(group, "theEmptyKeyRule") : theEmptyKeyRule()
    begin(group, "aStudioIsTalliedOncePerItemUnderFold2") : aStudioIsTalliedOncePerItemUnderFold2()

    print "TESTS " + group + " " + m.tests[group].toStr()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
