' Headless test for src/source/core/RulesDecode.bs. Documents are made with the strict JSON reader; a backtick stands for
' a double quote. Messages are the TypeScript's (decode.ts and types.ts), compared case-exactly.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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

function same(a as string, b as string) as boolean
    return RulesStrEq(a, b)
end function

function newAcc() as object
    return { reason: invalid }
end function

function absent(x as dynamic) as boolean
    return type(x) = "Invalid"
end function

function LIB() as string
    return "{`type`:`library`,`id`:`" + String(32, "a") + "`}"
end function

function TIMING() as string
    return "{`broadcastDay`:{`utcOffsetMinutes`:0}}"
end function

' The text of a document with the standard required members and `more` appended (a comma is added).
function Doc(version as integer, more as string) as string
    text = "{`formatVersion`:" + stri(version) + ",`seed`:`1`,`sources`:[" + LIB() + "],`timing`:" + TIMING()
    if len(more) > 0
        text = text + "," + more
    end if
    return text + "}"
end function

function Decode(text as string, version as integer, acc as object) as object
    parsed = StrictJsonParse(jq(text))
    check("the reader accepts " + Left(text, 50), parsed.ok)
    return RulesDecodeOf(parsed.value, version, acc)
end function

function Dec(text as string, version as integer) as object
    return Decode(text, version, newAcc())
end function

function badRead(text as string, version as integer, reason as string) as boolean
    result = Dec(text, version)
    return result.ok = false and same(result.reason, reason) and result.check = false
end function

function badCheck(text as string, version as integer, reason as string) as boolean
    result = Dec(text, version)
    return result.ok = false and same(result.reason, reason) and result.check = true
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- the minimum documents, one per version ----
    for each version in [1, 2, 3]
        result = Dec(Doc(version, ""), version)
        check("minimum v" + stri(version) + " is ok", result.ok)
    end for
    rules = Dec(Doc(1, ""), 1).value
    check("minimum fields", rules.formatVersion = 1 and absent(rules.name) and same(rules.seedText, "1") and rules.sources.count() = 1 and absent(rules.exclusions) and absent(rules.maxRating) and absent(rules.ordering) and absent(rules.filler) and absent(rules.filters) and rules.extras.count() = 0)
    check("the seed is decoded", not absent(rules.seed))
    check("effective defaults of the minimum", RulesEffectiveExclusions(rules).count() = 0 and same(RulesOrderingMode(rules), "shuffle") and same(RulesFillerMode(rules), "none") and absent(RulesEffectiveCaps(rules)) and RulesRequiredVersion(rules) = 1)

    ' ---- required members, in the TypeScript's order ----
    check("missing formatVersion", badRead("{}", 3, "formatVersion is missing"))
    check("formatVersion not a number", badRead("{`formatVersion`:`1`}", 3, "formatVersion must be a whole number") and badRead("{`formatVersion`:null}", 3, "formatVersion must be a whole number") and badRead("{`formatVersion`:1.5}", 3, "formatVersion must be a whole number"))
    check("missing seed", badRead("{`formatVersion`:1}", 3, "seed is missing"))
    check("missing sources", badRead("{`formatVersion`:1,`seed`:`1`}", 3, "sources is missing"))
    check("missing timing", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "]}", 3, "timing is missing"))
    check("name is read before the seed", badRead("{`formatVersion`:1,`name`:5,`seed`:5}", 3, "name must be a string"))
    check("the seed is read before the sources", badRead("{`formatVersion`:1,`seed`:5,`sources`:5}", 3, "seed must be a decimal string from 0 to 18446744073709551615, with no leading zeros"))
    check("sources are read before exclusions", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:5,`exclusions`:5}", 3, "sources must be a list"))
    check("exclusions are read before maxRating", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`exclusions`:5,`maxRating`:5}", 3, "exclusions must be a list"))
    check("maxRating is read before ordering", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`maxRating`:5,`ordering`:5}", 3, "maxRating must be a string"))
    check("ordering is read before timing", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:5}", 3, "ordering must be an object"))
    check("timing is read before filler", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`timing`:5,`filler`:5}", 3, "timing must be an object"))
    check("filler is read before filters", badRead(Doc(3, "`filler`:5,`filters`:5"), 3, "filler must be an object"))

    ' ---- name ----
    check("name ok", Dec(Doc(1, "`name`:`Movie Night`"), 1).ok and same(Dec(Doc(1, "`name`:`Movie Night`"), 1).value.name, "Movie Night"))
    check("name at the limit", Dec(Doc(1, "`name`:`" + String(100, "n") + "`"), 1).ok)
    check("name over the limit", badRead(Doc(1, "`name`:`" + String(101, "n") + "`"), 1, "name must be 1 to 100 characters"))
    check("name empty", badRead(Doc(1, "`name`:``"), 1, "name must be 1 to 100 characters"))

    ' ---- the seed ----
    for each good in ["0", "1", "9", "10", "18446744073709551615", "9223372036854775808"]
        check("seed " + good, Dec("{`formatVersion`:1,`seed`:`" + good + "`,`sources`:[" + LIB() + "],`timing`:" + TIMING() + "}", 1).ok)
    end for
    check("seed text is kept", same(Dec("{`formatVersion`:1,`seed`:`18446744073709551615`,`sources`:[" + LIB() + "],`timing`:" + TIMING() + "}", 1).value.seedText, "18446744073709551615"))
    for each badSeed in ["18446744073709551616", "99999999999999999999", "100000000000000000000", "01", "00", "-1", "+1", "", " 1", "1 ", "1.0", "0x10", "1e3", "١"]
        check("seed refused " + badSeed, badRead("{`formatVersion`:1,`seed`:`" + badSeed + "`,`sources`:[" + LIB() + "],`timing`:" + TIMING() + "}", 1, "seed must be a decimal string from 0 to 18446744073709551615, with no leading zeros"))
    end for
    check("seed as a number is refused", badRead("{`formatVersion`:1,`seed`:1,`sources`:[" + LIB() + "],`timing`:" + TIMING() + "}", 1, "seed must be a decimal string from 0 to 18446744073709551615, with no leading zeros"))
    check("seed null", badRead("{`formatVersion`:1,`seed`:null,`sources`:[" + LIB() + "],`timing`:" + TIMING() + "}", 1, "seed must be a decimal string from 0 to 18446744073709551615, with no leading zeros"))

    ' ---- sources and exclusions ----
    check("sources path", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`library`}],`timing`:" + TIMING() + "}", 1, "sources[0].id is missing"))
    check("empty sources", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[],`timing`:" + TIMING() + "}", 1, "sources must have at least 1 entry"))
    result = Dec(Doc(1, "`exclusions`:[{`type`:`tag`,`name`:`x`}]"), 1)
    check("exclusions ok", result.ok and result.value.exclusions.count() = 1 and RulesEffectiveExclusions(result.value).count() = 1)
    check("empty exclusions are fine", Dec(Doc(1, "`exclusions`:[]"), 1).ok)
    check("exclusions path", badRead(Doc(1, "`exclusions`:[{}]"), 1, "exclusions[0].type is missing"))
    acc = newAcc()
    result = Decode(Doc(1, "`exclusions`:[{`type`:`weird`}]"), 1, acc)
    check("an unknown exclusion kind is skipped and recorded", result.ok and result.value.exclusions.count() = 0 and not absent(acc.reason))
    acc = newAcc()
    result = Decode("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`weird`}],`timing`:" + TIMING() + "}", 1, acc)
    check("all sources unknown: a CHECK failure (so the reader can say unsupported)", result.ok = false and same(result.reason, "There are 1 to 256 sources") and result.check = true and not absent(acc.reason))
    acc = newAcc()
    result = Decode("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`weird`},{`type`:`library`,`id`:`" + String(32, "b") + "`}],`timing`:" + TIMING() + "}", 1, acc)
    check("one unknown source among known ones is skipped", result.ok and result.value.sources.count() = 1 and same(result.value.sources[0].id, String(32, "b")) and same(acc.reason, "source kind 'weird' is not known to this version"))

    ' ---- JSON null is a present value and fails its type check (it is not "absent") ----
    check("null name", badRead(Doc(1, "`name`:null"), 1, "name must be a string"))
    check("null exclusions", badRead(Doc(1, "`exclusions`:null"), 1, "exclusions must be a list"))
    check("null ordering", badRead(Doc(1, "`ordering`:null"), 1, "ordering must be an object"))
    check("null filler", badRead(Doc(1, "`filler`:null"), 1, "filler must be an object"))
    check("null filters in v2", badRead(Doc(2, "`filters`:null"), 2, "filters must be an object"))
    check("null filters in v1 is just an extra", Dec(Doc(1, "`filters`:null"), 1).ok)
    check("null sources", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:null,`timing`:" + TIMING() + "}", 1, "sources must be a list"))
    check("null timing", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`timing`:null}", 1, "timing must be an object"))

    ' ---- maxRating ----
    for each rating in ["TV-Y", "TV-G", "G", "Approved", "TV-Y7", "TV-Y7-FV", "TV-PG", "PG", "PG-13", "TV-14", "R", "TV-MA", "NC-17", "TV-X", "TV-AO"]
        check("rating " + rating, Dec(Doc(1, "`maxRating`:`" + rating + "`"), 1).ok and same(Dec(Doc(1, "`maxRating`:`" + rating + "`"), 1).value.maxRating, rating))
    end for
    for each rating in ["pg", "Pg", "tv-y", "APPROVED", "NR", "PG13", "TV-14 ", " R", "", "Unrated", "TV-MA1"]
        check("rating refused " + rating, badRead(Doc(1, "`maxRating`:`" + rating + "`"), 1, "maxRating is not a rating on the ladder"))
    end for
    check("rating not a string", badRead(Doc(1, "`maxRating`:5"), 1, "maxRating must be a string") and badRead(Doc(1, "`maxRating`:null"), 1, "maxRating must be a string"))
    check("IsRating is code-exact", RulesIsRating("R") and not RulesIsRating("r") and not RulesIsRating("") and not RulesIsRating("TV-MA ") and RulesIsRating("TV-Y7-FV"))

    ' ---- parts, through their decoders ----
    result = Dec(Doc(1, "`ordering`:{`mode`:`chronological`},`filler`:{`mode`:`none`}"), 1)
    check("ordering and filler are decoded", result.ok and same(result.value.ordering.mode, "chronological") and same(RulesOrderingMode(result.value), "chronological") and same(RulesFillerMode(result.value), "none"))
    check("a part's read failure is passed on as a read failure", badRead(Doc(1, "`ordering`:{}"), 1, "ordering.mode is missing"))
    check("timing failures are passed on", badRead("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`timing`:{}}", 1, "timing.broadcastDay is missing"))
    acc = newAcc()
    result = Decode(Doc(1, "`ordering`:{`mode`:`rotation`}"), 1, acc)
    check("an unknown ordering mode is recorded, the rest decoded, ordering absent", result.ok and absent(result.value.ordering) and not absent(acc.reason) and same(RulesOrderingMode(result.value), "shuffle"))
    acc = newAcc()
    result = Decode(Doc(1, "`filler`:{`mode`:`weird`}"), 1, acc)
    check("an unknown filler mode is recorded", result.ok and absent(result.value.filler) and not absent(acc.reason))
    acc = newAcc()
    result = Decode(Doc(2, "`filters`:{`kind`:`series`}"), 2, acc)
    check("an unknown filter kind is recorded and the filters absent", result.ok and absent(result.value.filters) and not absent(acc.reason))

    ' ---- filters are read from version 2 on ----
    result = Dec(Doc(2, "`filters`:{`genres`:[`a`]}"), 2)
    check("v2 filters ok", result.ok and result.value.filters.genres.count() = 1 and RulesRequiredVersion(result.value) = 2)
    result = Dec(Doc(1, "`filters`:{`genres`:[`a`]}"), 1)
    check("in a v1 file filters is an unknown top-level field", result.ok and absent(result.value.filters) and result.value.extras.count() = 1 and same(result.value.extras[0].name, "filters"))
    check("filters errors are passed on", badRead(Doc(2, "`filters`:5"), 2, "filters must be an object"))

    ' ---- version requirements ----
    result = Dec("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`item`,`id`:`" + String(32, "a") + "`}],`timing`:" + TIMING() + "}", 2)
    check("an item source in a file labelled v1 but decoded at v2: below the lowest version", result.ok = false and same(result.reason, "The file version is below the lowest that has these features") and result.check = true)
    result = Dec("{`formatVersion`:2,`seed`:`1`,`sources`:[{`type`:`studio`,`name`:`s`}],`timing`:" + TIMING() + "}", 3)
    check("a studio source in a file labelled v2 but decoded at v3", result.ok = false and same(result.reason, "The file version is below the lowest that has these features") and result.check = true)
    check("a studio source in a v3 file", Dec("{`formatVersion`:3,`seed`:`1`,`sources`:[{`type`:`studio`,`name`:`s`}],`timing`:" + TIMING() + "}", 3).ok)
    result = Dec(Doc(3, "`ordering`:{`mode`:`curated`}"), 3)
    check("curated requires v3", result.ok and RulesRequiredVersion(result.value) = 3)
    result = Dec(Doc(3, "`ordering`:{`mode`:`shuffle`,`repeatGapMinutes`:5}"), 3)
    check("a tunable requires v3", result.ok and RulesRequiredVersion(result.value) = 3)
    result = Dec(Doc(3, "`ordering`:{`mode`:`shuffle`,`pairUpToMinutes`:5}"), 3)
    check("the pair-up tunable alone requires v3", result.ok and RulesRequiredVersion(result.value) = 3)
    result = Dec(Doc(3, "`filters`:{`tags`:[`t`]}"), 3)
    check("a v3 filter list requires v3", result.ok and RulesRequiredVersion(result.value) = 3)
    result = Dec("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`rotation`},`timing`:" + TIMING() + "}", 2)
    check("rotation in a file labelled v1 is below the lowest version", result.ok = false and same(result.reason, "The file version is below the lowest that has these features") and result.check = true)
    result = Dec("{`formatVersion`:1,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`inOrder`},`timing`:" + TIMING() + "}", 2)
    check("inOrder in a file labelled v1 is below the lowest version", result.ok = false and result.check = true)
    result = Dec(Doc(2, "`ordering`:{`mode`:`inOrder`}"), 2)
    check("inOrder requires v2", result.ok and RulesRequiredVersion(result.value) = 2)
    result = Dec(Doc(2, "`ordering`:{`mode`:`shuffle`,`caps`:{`series`:2}}"), 2)
    check("caps require v2", result.ok and RulesRequiredVersion(result.value) = 2)
    result = Dec("{`formatVersion`:2,`seed`:`1`,`sources`:[{`type`:`item`,`id`:`" + String(32, "a") + "`}],`timing`:" + TIMING() + "}", 2)
    check("an item source requires v2", result.ok and RulesRequiredVersion(result.value) = 2)
    result = Dec(Doc(3, "`exclusions`:[{`type`:`studio`,`name`:`s`}]"), 3)
    check("a studio exclusion requires v3", result.ok and RulesRequiredVersion(result.value) = 3)
    result = Dec(Doc(2, "`exclusions`:[{`type`:`item`,`id`:`" + String(32, "c") + "`}]"), 2)
    check("an item exclusion requires v2", result.ok and RulesRequiredVersion(result.value) = 2)

    ' ---- format version bounds ----
    check("format version 0", badCheck(Doc(0, ""), 1, "Only format versions 1 to 3 can be held"))
    check("format version 4", badCheck(Doc(4, ""), 3, "Only format versions 1 to 3 can be held"))
    check("format version negative", badCheck(Doc(-1, ""), 1, "Only format versions 1 to 3 can be held"))

    ' ---- caps need a 24-hour epoch ----
    check("rotation has caps by default, so a 12-hour epoch is refused", badCheck("{`formatVersion`:2,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`rotation`},`timing`:{`epochHours`:12,`broadcastDay`:{`utcOffsetMinutes`:0}}}", 2, "Caps need a 24-hour epoch"))
    check("rotation with the default epoch is fine", Dec(Doc(2, "`ordering`:{`mode`:`rotation`}"), 2).ok)
    check("shuffle with caps and a 12-hour epoch is refused", badCheck("{`formatVersion`:2,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`shuffle`,`caps`:{`film`:2}},`timing`:{`epochHours`:12,`broadcastDay`:{`utcOffsetMinutes`:0}}}", 2, "Caps need a 24-hour epoch"))
    check("shuffle without caps and a 12-hour epoch is fine", Dec("{`formatVersion`:2,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`shuffle`},`timing`:{`epochHours`:12,`broadcastDay`:{`utcOffsetMinutes`:0}}}", 2).ok)
    check("chronological ignores caps", Dec("{`formatVersion`:2,`seed`:`1`,`sources`:[" + LIB() + "],`ordering`:{`mode`:`chronological`,`caps`:{`film`:2}},`timing`:{`epochHours`:12,`broadcastDay`:{`utcOffsetMinutes`:0}}}", 2).ok)

    ' ---- effective caps ----
    result = Dec(Doc(2, "`ordering`:{`mode`:`rotation`}"), 2)
    caps = RulesEffectiveCaps(result.value)
    check("rotation without caps gets empty caps", not absent(caps) and absent(caps.series) and absent(caps.film))
    result = Dec(Doc(2, "`ordering`:{`mode`:`rotation`,`caps`:{`series`:4}}"), 2)
    check("rotation with caps gets them", RulesEffectiveCaps(result.value).series = 4)
    result = Dec(Doc(2, "`ordering`:{`mode`:`shuffle`,`caps`:{`film`:3}}"), 2)
    check("shuffle with caps gets them", RulesEffectiveCaps(result.value).film = 3)
    result = Dec(Doc(2, "`ordering`:{`mode`:`shuffle`}"), 2)
    check("shuffle without caps has none", absent(RulesEffectiveCaps(result.value)))
    result = Dec(Doc(2, "`ordering`:{`mode`:`inOrder`,`caps`:{`film`:3}}"), 2)
    check("inOrder ignores caps", absent(RulesEffectiveCaps(result.value)))

    ' ---- extras ----
    result = Dec(Doc(1, "`note`:`x`,`Seed`:2,`Name`:3"), 1)
    check("top-level extras kept in order, case-exact", result.ok and result.value.extras.count() = 3 and same(result.value.extras[0].name, "note") and same(result.value.extras[1].name, "Seed") and same(result.value.extras[2].name, "Name") and absent(result.value.name))
    result = Dec(Doc(1, "`ordering`:{`mode`:`shuffle`,`caps`:{`film`:2}}"), 1)
    check("a v1 file's caps is an extra of the ordering", result.ok and result.value.ordering.extras.count() = 1 and absent(result.value.ordering.caps))

    ' ---- the check function directly ----
    base = Dec(Doc(1, ""), 1).value
    check("check ok", same(RulesCheckChannelRules(base), ""))
    base.maxRating = "NR"
    check("check rating", same(RulesCheckChannelRules(base), "The rating is not on the ladder"))
    base.maxRating = invalid
    base.name = ""
    check("check name", same(RulesCheckChannelRules(base), "The name must be 1 to 100 characters"))
    base.name = invalid
    base.sources = []
    check("check no sources", same(RulesCheckChannelRules(base), "There are 1 to 256 sources"))
    big = []
    for i = 1 to 257
        big.push({ kind: "library", id: String(32, "a"), extras: [] })
    end for
    base.sources = big
    check("check 257 sources", same(RulesCheckChannelRules(base), "There are 1 to 256 sources"))
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [] }]
    base.exclusions = big
    check("check 257 exclusions", same(RulesCheckChannelRules(base), "There are at most 256 exclusions"))
    base.exclusions = invalid
    base.extras = [{ name: "seed", value: 1 }]
    check("check top-level extras reuse", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'seed'"))
    base.extras = [{ name: "filters", value: 1 }]
    check("check filters as a v1 extra is fine", same(RulesCheckChannelRules(base), ""))
    base.formatVersion = 2
    check("check filters as a v2 extra is not", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'filters'"))
    base.extras = []
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [{ name: "id", value: 1 }] }]
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [] }]
    base.exclusions = [{ kind: "library", id: String(32, "a"), extras: [{ name: "id", value: 1 }] }]
    check("check an exclusion is checked", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'id'"))
    base.exclusions = invalid
    base.filler = { mode: "padToGrid", every: invalid, source: invalid, extras: [] }
    check("check the filler is checked", same(RulesCheckChannelRules(base), "A filler mode other than none needs a source"))
    base.filler = invalid
    base.ordering = { mode: "curated", caps: { series: invalid, film: invalid, extras: [] }, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [] }
    check("check the ordering is checked", same(RulesCheckChannelRules(base), "The curated order has no caps"))
    base.ordering = invalid
    timingBefore = base.timing
    base.timing = { blockLength: 0, alignToGrid: invalid, epochHours: invalid, graceHours: invalid, gridMinutes: invalid, minRuntimeSeconds: invalid, broadcastDay: { utcOffsetMinutes: 0, start: invalid, extras: [] }, extras: [] }
    check("check the timing is checked", same(RulesCheckChannelRules(base), "A block is 1 to 100 items"))
    base.timing = timingBefore
    base.filters = { genres: [], yearFrom: invalid, yearTo: invalid, minRuntimeMinutes: invalid, maxRuntimeMinutes: invalid, kind: invalid, extras: [], yearsExtras: [], runtimeExtras: [], tags: invalid, studios: invalid, notGenres: invalid, episodeMinRuntimeMinutes: invalid, episodeMaxRuntimeMinutes: invalid, movieMinRuntimeMinutes: invalid, movieMaxRuntimeMinutes: invalid, episodeRuntimeExtras: [], movieRuntimeExtras: [] }
    base.formatVersion = 2
    check("check the filters are checked", same(RulesCheckChannelRules(base), "There are 1 to 256 names in a filter list"))
    base.filters.genres = invalid
    base.filters.extras = [{ name: "genres", value: 1 }]
    check("check the filters' extras", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'genres'"))
    base.filters.extras = []
    base.filters.minRuntimeMinutes = 5
    base.filters.runtimeExtras = [{ name: "minMinutes", value: 1 }]
    check("check the filters' runtime extras", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'minMinutes'"))
    base.filters = invalid
    base.formatVersion = 1
    base.ordering = { mode: "shuffle", caps: invalid, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [{ name: "mode", value: 1 }] }
    check("check the ordering's extras", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'mode'"))
    base.ordering = invalid
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [{ name: "id", value: 1 }] }]
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [] }]
    base.ordering = { mode: "shuffle", caps: invalid, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [{ name: "caps", value: 1 }] }
    base.formatVersion = 1
    check("an ordering extra named caps is fine in a v1 file", same(RulesCheckChannelRules(base), ""))
    base.formatVersion = 2
    check("...and not in a v2 file (the version decides the known names)", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'caps'"))
    base.ordering = invalid
    emptyFilters = { genres: invalid, yearFrom: invalid, yearTo: invalid, minRuntimeMinutes: invalid, maxRuntimeMinutes: invalid, kind: invalid, extras: [{ name: "tags", value: 1 }], yearsExtras: [], runtimeExtras: [], tags: invalid, studios: invalid, notGenres: invalid, episodeMinRuntimeMinutes: invalid, episodeMaxRuntimeMinutes: invalid, movieMinRuntimeMinutes: invalid, movieMaxRuntimeMinutes: invalid, episodeRuntimeExtras: [], movieRuntimeExtras: [] }
    base.filters = emptyFilters
    base.formatVersion = 2
    check("a filters extra named tags is fine in a v2 file", same(RulesCheckChannelRules(base), ""))
    base.formatVersion = 3
    check("...and not in a v3 file", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'tags'"))
    base.filters.extras = []
    base.filters.minRuntimeMinutes = 5
    base.filters.runtimeExtras = [{ name: "episode", value: 1 }]
    base.formatVersion = 2
    check("a runtime extra named episode is fine in a v2 file", same(RulesCheckChannelRules(base), ""))
    base.formatVersion = 3
    check("...and not in a v3 file", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'episode'"))
    base.filters = invalid
    base.formatVersion = 1
    base.sources = [{ kind: "library", id: String(32, "a"), extras: [{ name: "id", value: 1 }] }]
    check("check a source is checked first", same(RulesCheckChannelRules(base), "An unknown field cannot reuse the known field name 'id'"))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
