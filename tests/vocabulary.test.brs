' Headless test for src/source/core/RulesVocabulary.bs. The expected lists are written out here from vocabulary.ts, so a
' drift in either shows up as a failure.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' True when the roArray holds exactly these strings, in this order, compared by code point.
function sameList(actual as object, expected as object) as boolean
    if actual.count() <> expected.count()
        return false
    end if
    for i = 0 to expected.count() - 1
        if not RulesStrEq(actual[i], expected[i])
            return false
        end if
    end for
    return true
end function

function sameNumbers(actual as object, expected as object) as boolean
    if actual.count() <> expected.count()
        return false
    end if
    for i = 0 to expected.count() - 1
        if actual[i] <> expected[i]
            return false
        end if
    end for
    return true
end function

' Case-exact text equality: BrightScript `=` ignores case.
function same(a as string, b as string) as boolean
    return RulesStrEq(a, b)
end function

sub main()
    m.total = 0
    m.failed = 0
    base = ["formatVersion", "name", "seed", "sources", "exclusions", "maxRating", "ordering", "timing", "filler"]

    ' Name lists by version.
    check("top level v1", sameList(RulesTopLevelNames(1), base))
    withFilters = []
    for each n in base
        withFilters.push(n)
    end for
    withFilters.push("filters")
    check("top level v2", sameList(RulesTopLevelNames(2), withFilters))
    check("top level v3", sameList(RulesTopLevelNames(3), withFilters))
    check("top level v0 is v1", sameList(RulesTopLevelNames(0), base))
    check("top level v99 is v2 shape", sameList(RulesTopLevelNames(99), withFilters))
    check("ordering v1", sameList(RulesOrderingNames(1), ["mode"]))
    check("ordering v2", sameList(RulesOrderingNames(2), ["mode", "caps"]))
    check("ordering v3", sameList(RulesOrderingNames(3), ["mode", "caps", "repeatGapMinutes", "pairUpToMinutes"]))
    check("filters v2", sameList(RulesFilterNames(2), ["genres", "years", "runtime", "kind"]))
    check("filters v3", sameList(RulesFilterNames(3), ["genres", "years", "runtime", "kind", "tags", "studios", "notGenres"]))
    check("filter runtime v2", sameList(RulesFilterRuntimeNames(2), ["minMinutes", "maxMinutes"]))
    check("filter runtime v3", sameList(RulesFilterRuntimeNames(3), ["minMinutes", "maxMinutes", "episode", "movie"]))
    check("caps", sameList(RulesCapsNames(), ["series", "film"]))
    check("years", sameList(RulesFilterYearsNames(), ["from", "to"]))
    check("timing", sameList(RulesTimingNames(), ["blockLength", "alignToGrid", "epochHours", "graceHours", "gridMinutes", "minRuntimeSeconds", "broadcastDay"]))
    check("broadcast day", sameList(RulesBroadcastDayNames(), ["utcOffsetMinutes", "start"]))
    check("filler", sameList(RulesFillerNames(), ["mode", "every", "source"]))
    check("epoch hours", sameNumbers(RulesEpochHours(), [1, 2, 3, 4, 6, 8, 12, 24]))
    check("grid minutes", sameNumbers(RulesGridMinutes(), [15, 30, 60]))

    ' Limits and constants.
    l = RulesLimits()
    check("limits", l.supportedFormatVersion = 5 and l.maxBytes = 262144 and l.tooBig = "The file is larger than 256 KiB" and l.maxDepth = 16 and l.maxListEntries = 256 and l.maxNameCodePoints = 100 and l.maxTextCodePoints = 256)
    c = RulesConstants()
    check("constants a", c.version2 = 2 and c.version3 = 3 and c.maxBlockLength = 100 and c.minCap = 1 and c.maxCap = 10 and c.maxRuntimeMinutes = 1440 and c.maxRepeatGapMinutes = 1440)
    check("constants b", c.minPairUpMinutes = 1 and c.maxPairUpMinutes = 1440 and c.defaultRepeatGapMinutes = 180 and c.defaultPairUpMinutes = 35 and c.capsEpochHours = 24 and c.maxGraceHours = 48)
    check("constants c", c.maxMinRuntimeSeconds = 3600 and c.hourlyGrid = 60 and c.maxEvery = 1000 and c.minYear = 1 and c.maxYear = 9999 and c.minOffset = -720 and c.maxOffset = 840 and c.offsetStep = 15)

    ' Name matching never folds case.
    names = RulesTopLevelNames(3)
    check("exact name matches", RulesNameIn("maxRating", names))
    check("upper-case name does not match", not RulesNameIn("MAXRATING", names))
    check("lower-case name does not match", not RulesNameIn("maxrating", names))
    check("a prefix does not match", not RulesNameIn("max", names))
    check("an extension does not match", not RulesNameIn("maxRatings", names))
    check("empty does not match", not RulesNameIn("", names))
    check("a non-ASCII look-alike does not match", not RulesNameIn("seed" + Chr(305), names))
    check("Kelvin sign is not k", not RulesNameIn(Chr(8490) + "ind", RulesFilterNames(3)) and not RulesNameIn("Kind", RulesFilterNames(3)))
    check("name in an empty list", not RulesNameIn("a", []))

    ' Ordering modes.
    for each mode in ["shuffle", "chronological", "randomInOrder", "rotation", "inOrder", "curated"]
        got = RulesOrderingModeFromWireName(mode)
        check("mode " + mode, got <> invalid and RulesStrEq(got, mode))
    end for
    for each bad in ["Shuffle", "SHUFFLE", "random", "", "shuffle ", "inorder", "randomInorder"]
        check("not a mode: " + bad, RulesOrderingModeFromWireName(bad) = invalid)
    end for

    ' Code points and surrogates.
    check("code points of ASCII", RulesCodePoints("abc") = 3)
    check("code points of empty", RulesCodePoints("") = 0)
    check("code points of a BMP letter", RulesCodePoints("caf" + Chr(233)) = 4)
    check("no surrogate in plain text", not RulesHasUnpairedSurrogate("abc" + Chr(233)))
    check("a surrogate code is flagged", RulesHasUnpairedSurrogate("a" + Chr(55296)))
    check("a low surrogate code is flagged", RulesHasUnpairedSurrogate(Chr(57343)))
    check("just below the range is fine", not RulesHasUnpairedSurrogate(Chr(55295)))
    check("just above the range is fine", not RulesHasUnpairedSurrogate(Chr(57344)))
    hi = Chr(55296)
    lo = Chr(56320)
    check("a valid pair is not unpaired", not RulesHasUnpairedSurrogate("a" + hi + lo + "b"))
    check("adjacent pairs are not unpaired", not RulesHasUnpairedSurrogate(hi + lo + hi + lo))
    check("a lone high surrogate is unpaired", RulesHasUnpairedSurrogate("a" + hi + "b") and RulesHasUnpairedSurrogate(hi))
    check("a lone low surrogate is unpaired", RulesHasUnpairedSurrogate("a" + lo + "b") and RulesHasUnpairedSurrogate(lo))
    check("high, high, low is unpaired", RulesHasUnpairedSurrogate(hi + hi + lo))
    check("a reversed pair is unpaired", RulesHasUnpairedSurrogate(lo + hi))
    check("high, low, low is unpaired", RulesHasUnpairedSurrogate(hi + lo + lo))
    check("a valid text with a pair passes the text check", RulesCheckText("x" + hi + lo, 10, "n") = "" and RulesCheckText("x" + hi, 10, "n") <> "")

    ' Start times: ^([01][0-9]|2[0-3]):(00|30)$
    for each good in ["00:00", "00:30", "09:00", "19:30", "20:00", "23:30", "12:30", "01:00", "10:30"]
        check("start time " + good, RulesIsStartTime(good))
    end for
    for each bad in ["", "0:00", "24:00", "23:59", "23:15", "00:01", "00:3", "000:00", "12-30", "12.30", "12:300", " 12:30", "12:30 ", "ab:cd", "2a:00", "1:300", "30:00", "29:00", "12:60", "12:45", "7:30a", "0::00", "1::30", "0/:00", "/0:00", "::::0", "1a:30", "0a:30", "2::30"]
        check("not a start time: " + bad, not RulesIsStartTime(bad))
    end for
    check("start time with a trailing newline", not RulesIsStartTime("12:30" + Chr(10)))
    check("start time with a letter minute", not RulesIsStartTime("12:3o"))

    ' requireText.
    check("text fine", same(RulesCheckText("a", 5, "Name"), ""))
    check("text at the limit", same(RulesCheckText("abcde", 5, "Name"), ""))
    check("text empty", same(RulesCheckText("", 5, "Name"), "Name must be 1 to 5 characters"))
    check("text too long", same(RulesCheckText("abcdef", 5, "Name"), "Name must be 1 to 5 characters"))
    check("text with a surrogate", same(RulesCheckText("a" + Chr(55296), 5, "Name"), "Name has a character that is not valid text"))
    check("the label is used", same(RulesCheckText("", 100, "A filter genre"), "A filter genre must be 1 to 100 characters"))
    check("max is spelled without a space", Instr(1, RulesCheckText("", 256, "X"), "  ") = 0)

    ' requireFreeExtras.
    known = RulesTopLevelNames(3)
    check("no extras", same(RulesFreeExtrasProblem([], known), ""))
    check("unrelated extras", same(RulesFreeExtrasProblem(["x-note", "comment"], known), ""))
    check("an extra that reuses a known name", same(RulesFreeExtrasProblem(["comment", "seed"], known), "An unknown field cannot reuse the known field name 'seed'"))
    check("the first offender is named", same(RulesFreeExtrasProblem(["name", "seed"], known), "An unknown field cannot reuse the known field name 'name'"))
    check("a case-different extra is not a reuse (as in the reference)", same(RulesFreeExtrasProblem(["Seed"], known), ""))
    check("the echoed key keeps its case", same(RulesFreeExtrasProblem(["Seed", "seed"], known), "An unknown field cannot reuse the known field name 'seed'"))
    check("a wrong-case message does not match", not same(RulesFreeExtrasProblem(["seed"], known), "An unknown field cannot reuse the known field name 'Seed'"))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
