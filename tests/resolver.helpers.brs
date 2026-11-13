' Test-only helpers shared by tests/recipeResolver.test.brs and tests/recipeResolverTheme.test.brs (issue #7, slice 5): the check
' counters, deep equality, the reference's test support (Snapshots.kt: idOf, movie, episode, series; TestCatalog.kt: SERVER, NO_NAMES,
' NO_LIBRARY) and the byte count of the Kotlin tests' fileBytes. Each test program sets `m.total`, `m.failed`, `m.name` and `m.tests` in its
' main(). A function here must not be named as one of the port's own (BrightScript names are global and ignore case).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' One test begins: the group's count goes up and the checks that follow are labelled with its name. A test that took more than 5 s says so
' (the TIMING lines of the runner), so a slow case is found without a profiler.
sub begin(group as string, name as string)
    if m.lookup("testClock") = invalid
        m.testClock = CreateObject("roTimespan")
    end if
    if m.testClock.totalMilliseconds() > 5000 and len(m.name) > 0
        print "TIMING slow test " + m.name + ": " + m.testClock.totalMilliseconds().toStr() + " ms"
    end if
    m.testClock.mark()
    m.name = name
    m.tests[group] = m.tests[group] + 1
end sub

sub isTrue(label as string, value as boolean)
    check(m.name + ": " + label, value)
end sub

sub isFalse(label as string, value as boolean)
    check(m.name + ": " + label, not value)
end sub

sub eqInt(label as string, actual as dynamic, expected as integer)
    ok = false
    if (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger") or (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger")
        ok = actual = expected
    end if
    if not ok
        print "     got: " + ToStrSafe(actual) + " expected: " + expected.toStr()
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqStr(label as string, actual as dynamic, expected as string)
    ok = false
    if (type(actual) = "String" or type(actual) = "roString") or (type(actual) = "String" or type(actual) = "roString")
        ok = RulesStrEq(actual, expected)
    end if
    if not ok
        print "     got: " + ToStrSafe(actual) + " expected: " + expected
    end if
    check(m.name + ": " + label, ok)
end sub

function ToStrSafe(value as dynamic) as string
    if (type(value) = "String" or type(value) = "roString") or (type(value) = "String" or type(value) = "roString")
        return value
    end if
    if (type(value) = "Integer" or type(value) = "roInt" or type(value) = "roInteger") or (type(value) = "Integer" or type(value) = "roInt" or type(value) = "roInteger")
        return value.toStr()
    end if
    return "<" + type(value) + ">"
end function

sub isNone(label as string, actual as dynamic)
    check(m.name + ": " + label, type(actual) = "Invalid")
end sub

sub eqList(label as string, actual as dynamic, expected as object)
    ok = false
    if type(actual) = "roArray"
        if actual.count() = expected.count()
            ok = true
            for i = 0 to expected.count() - 1
                if not RulesStrEq(actual[i], expected[i])
                    ok = false
                end if
            end for
        end if
    end if
    if not ok
        print "     list differs: " + JoinText(actual) + " | expected " + JoinText(expected)
    end if
    check(m.name + ": " + label, ok)
end sub

function JoinText(list as dynamic) as string
    if type(list) <> "roArray"
        return "<" + type(list) + ">"
    end if
    out = ""
    for each item in list
        out = out + ToStrSafe(item) + ","
    end for
    return out
end function

' Two values equal all the way down: text by code point, lists in order, objects by key (a Kotlin data class's `equals`).
function sameValue(a as dynamic, b as dynamic) as boolean
    ta = type(a)
    tb = type(b)
    if ta = "Invalid" or tb = "Invalid"
        return ta = tb
    end if
    if ta = "String" or ta = "roString"
        if tb <> "String" and tb <> "roString"
            return false
        end if
        return RulesStrEq(a, b)
    end if
    if ta = "roArray"
        if tb <> "roArray"
            return false
        end if
        if a.count() <> b.count()
            return false
        end if
        for i = 0 to a.count() - 1
            if not sameValue(a[i], b[i])
                return false
            end if
        end for
        return true
    end if
    if ta = "roAssociativeArray"
        if tb <> "roAssociativeArray"
            return false
        end if
        if a.count() <> b.count()
            return false
        end if
        for each key in a
            if not b.doesExist(key)
                return false
            end if
            if not sameValue(a[key], b[key])
                return false
            end if
        end for
        return true
    end if
    if ta = "Boolean" or ta = "roBoolean"
        if tb <> "Boolean" and tb <> "roBoolean"
            return false
        end if
        return a = b
    end if
    if tb = "roArray" or tb = "roAssociativeArray" or tb = "String" or tb = "roString" or tb = "Boolean" or tb = "roBoolean"
        return false
    end if
    return a = b
end function

sub isSame(label as string, actual as dynamic, expected as dynamic)
    check(m.name + ": " + label, sameValue(actual, expected))
end sub

function built(label as string, result as object) as object
    check(m.name + ": " + label + " builds", result.ok)
    if not result.ok
        print "     reason: " + result.reason
        return {}
    end if
    return result.value
end function

' --- the reference's test support ----------------------------------------------------------------------------------------------------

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

function server() as string
    return idOf(&h5E)
end function

function srcGenre(name as string) as object
    return { kind: "genre", name: name, extras: [] }
end function

function srcTag(name as string) as object
    return { kind: "tag", name: name, extras: [] }
end function

function srcStudio(name as string) as object
    return { kind: "studio", name: name, extras: [] }
end function

function srcYears(first as integer, last as integer) as object
    return { kind: "yearRange", from: first, to: last, extras: [] }
end function

function srcCollection(n as integer) as object
    return { kind: "collection", id: idOf(n), extras: [] }
end function

function srcSeries(n as integer) as object
    return { kind: "series", id: idOf(n), extras: [] }
end function

' The sources as "kind:text" (the id, the name, or the years), to say what a list is without an equals on whole objects.
function keyOfSource(source as object) as string
    if RulesNameIn(source.kind, ["genre", "tag", "studio"])
        return source.kind + ":" + source.name
    end if
    if RulesStrEq(source.kind, "yearRange")
        return "years:" + source.from.toStr() + "-" + source.to.toStr()
    end if
    return source.kind + ":" + source.id
end function

function keysOfSources(sources as object) as object
    out = []
    for each source in sources
        out.push(keyOfSource(source))
    end for
    return out
end function

function plusSources(first as object, second as object) as object
    out = []
    for each entry in first
        out.push(entry)
    end for
    for each entry in second
        out.push(entry)
    end for
    return out
end function

function noNames() as object
    return built("no collection names", CollectionNamesNew([]))
end function

function noLibrary() as object
    return LibraryNamesNew(TestSnapshotOf([], [], []), noNames())
end function

' The names of the collections `pairs` ([n, name, n, name, ...]).
function namesOf(pairs as object) as object
    entries = []
    for i = 0 to pairs.count() - 1 step 2
        entries.push({ id: idOf(pairs[i]), name: pairs[i + 1] })
    end for
    return built("the collection names", CollectionNamesNew(entries))
end function

' A raw movie of the reference's movie(): library 0xA0 and empty lists unless `o` says otherwise.
function movie(n as integer, o as object) as object
    item = { id: idOf(n), kind: "movie", libraryId: idOf(&hA0), genres: [], tags: [], studios: [] }
    item.append(o)
    return item
end function

function episode(n as integer, seriesN as integer, o as object) as object
    item = { id: idOf(n), kind: "episode", libraryId: idOf(&hA0), seriesId: idOf(seriesN), genres: [], tags: [], studios: [] }
    item.append(o)
    return item
end function

function seriesRaw(n as integer, o as object) as object
    entry = { id: idOf(n), genres: [], tags: [], studios: [] }
    entry.append(o)
    return entry
end function

function matcherFrom(result as object) as object
    return built("a matcher", result)
end function

function anchorFrom(kind as string, match as object) as object
    return built("an anchor", AnchorNew(kind, match))
end function

function themeFrom(anchors as object, themeStudios as object, format as dynamic) as object
    return built("a theme", ThemeNew(anchors, themeStudios, format, false))
end function

' The Filters(genres = ..., tags = ...) of the Kotlin tests, in the shape RulesFilters.bs builds.
function filtersOf(genres as dynamic, tags as dynamic) as object
    return {
        genres: genres,
        yearFrom: invalid,
        yearTo: invalid,
        minRuntimeMinutes: invalid,
        maxRuntimeMinutes: invalid,
        kind: invalid,
        extras: [],
        yearsExtras: [],
        runtimeExtras: [],
        tags: tags,
        studios: invalid,
        notGenres: invalid,
        episodeMinRuntimeMinutes: invalid,
        episodeMaxRuntimeMinutes: invalid,
        movieMinRuntimeMinutes: invalid,
        movieMaxRuntimeMinutes: invalid,
        episodeRuntimeExtras: [],
        movieRuntimeExtras: []
    }
end function

' What the rules take in the lineup file: the rules text as a JSON string, UTF-8 (the Kotlin tests' fileBytes). Not the resolver's own
' measure (RecipeResolverEscapedBytes): the writer's quote, then a count of the UTF-8 bytes.
function fileBytes(rules as object) as integer
    text = RulesWrite(rules)
    if not text.ok
        check(m.name + ": the rules are written: " + text.reason, false)
        return 0
    end if
    return Utf8Bytes(RulesWriteQuote(text.value)).count()
end function

function budget() as integer
    return RecipeResolverStarterRulesBudgetBytes()
end function

