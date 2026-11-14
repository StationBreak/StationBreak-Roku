' Headless test for the rules writer (issue #7, slice 5): RulesWriter.bs.
'
' Ported one to one, same names and same data, from the reference's RulesRoundTripTest.kt (11 tests) and SourceEntryTest.kt (2 tests)
' (and Vega's writer.test.ts, which ports the same tests). The reference's ExampleFiles (Kotlin copies of docs/rules-format/examples)
' are the published example files themselves here: scripts/gen-vectors.js (generateWriterExamples) reads every file outside the invalid
' directories from the reference checkout at test time and gives them to WriterExamples() as hex; nothing is copied or edited.
'
' THE KEY CHECK: every example reads (RulesReadBytes) and writes back (RulesWrite) to the SAME BYTES: the written text is turned into
' UTF-8 and compared with the file's bytes one by one. The set is 34 files: 21 of the reference's valid list, 6 of v2 and 7 of v3
' (the v3 round trip is not in the Kotlin RulesRoundTripTest, which writes its version 3 files back inside V3ReaderTest and
' V3CompatibilityTest; Vega added it and so is it here, as this port's own).
'
' The headless interpreter keeps strings as UTF-16 units, so name-100-code-points.json (100 supplementary-plane characters: 100 code
' points on a Roku, 200 units off one) is read as invalid there, as in tests/examples.test.brs, where a device reads it as any other valid
' example. The tests branch on wholeCodePoints(): off a device they check the interpreter's verdict and the 200 units, and a device run
' checks the example reads as ok and round-trips like the rest. device-checklist.md lists it for that device run.
'
' Each test is a `sub` named for it and is called from main() after begin(group, name), which counts it; scripts/test-runner.js asserts
' the number of tests of each group. The tests after those are this port's own (marked "port:"). Test data is synthetic.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' True on a Roku, where a supplementary-plane character is one unit; false in the headless interpreter (two UTF-16 units).
' Decoded from UTF-8 bytes (U+1F600), not made with Chr(): the interpreter's Chr() keeps only 16 bits, so it would say 1 too.
function wholeCodePoints() as boolean
    emoji = CreateObject("roByteArray")
    emoji.FromHexString("f09f9880")
    return len(emoji.ToAsciiString()) = 1
end function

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

sub eqInt(label as string, actual as dynamic, expected as integer)
    ok = false
    if (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger") or (type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger")
        ok = actual = expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqStr(label as string, actual as dynamic, expected as string)
    ok = false
    if (type(actual) = "String" or type(actual) = "roString") or (type(actual) = "String" or type(actual) = "roString")
        ok = RulesStrEq(actual, expected)
    end if
    if not ok
        print "     got:      " + Left(ToStrSafe(actual), 300)
        print "     expected: " + Left(expected, 300)
    end if
    check(m.name + ": " + label, ok)
end sub

function ToStrSafe(value as dynamic) as string
    if (type(value) = "String" or type(value) = "roString") or (type(value) = "String" or type(value) = "roString")
        return value
    end if
    return "<" + type(value) + ">"
end function

sub isNone(label as string, actual as dynamic)
    check(m.name + ": " + label, actual = invalid)
end sub

' --- the examples ------------------------------------------------------------------------------------------------------------

function exampleBytes(hex as string) as object
    bytes = CreateObject("roByteArray")
    bytes.FromHexString(hex)
    return bytes
end function

function exampleNamed(name as string) as object
    for each example in m.examples
        if RulesStrEq(example.name, name)
            return example
        end if
    end for
    check(m.name + ": the example " + name + " exists", false)
    return { name: name, hex: "", interpreter: invalid }
end function

' The names of the examples in one group: "valid" (the top directory), "v2" or "v3".
function namesOf(group as string) as object
    out = []
    for each example in m.examples
        inV2 = RulesStrEq(Left(example.name, 3), "v2/")
        inV3 = RulesStrEq(Left(example.name, 3), "v3/")
        wanted = false
        if RulesStrEq(group, "valid")
            wanted = not inV2 and not inV3
        else if RulesStrEq(group, "v2")
            wanted = inV2
        else
            wanted = inV3
        end if
        if wanted
            out.push(example.name)
        end if
    end for
    return out
end function

' The rules of a result that decoded in full: ok, or unsupported only because of a filler mode that is not scheduled (rulesOf of the
' reference's test support). invalid for anything else.
function rulesOf(result as object) as dynamic
    if RulesStrEq(result.kind, "ok") or RulesStrEq(result.kind, "unsupported")
        return result.rules
    end if
    return invalid
end function

' The rules of `text`, which must be Ok (readOk of the reference's test support); an empty shell when it is not (the check fails).
function readOk(label as string, text as string) as object
    result = RulesReadText(text)
    ok = RulesStrEq(result.kind, "ok")
    check(m.name + ": " + label + " reads as ok", ok)
    if not ok
        print "     reason: " + ToStrSafe(result.reason)
        return { formatVersion: 0 }
    end if
    return result.rules
end function

' What the reader makes of an example: read once, for every test that asks (a read is most of this file's time).
function resultOf(name as string) as object
    for each done in m.reads
        if RulesStrEq(done.name, name)
            return done.result
        end if
    end for
    result = RulesReadBytes(exampleBytes(exampleNamed(name).hex))
    m.reads.push({ name: name, result: result })
    return result
end function

function readExampleOk(name as string) as object
    result = resultOf(name)
    ok = RulesStrEq(result.kind, "ok")
    check(m.name + ": " + name + " reads as ok", ok)
    if not ok
        print "     verdict: " + result.kind
        return { formatVersion: 0 }
    end if
    return result.rules
end function

' The text RulesWrite gives `rules`; "" (and a failed check) when it refuses.
function written(label as string, rules as object) as string
    result = RulesWrite(rules)
    check(m.name + ": " + label + " is written", result.ok)
    if not result.ok
        print "     reason: " + result.reason
        return ""
    end if
    return result.value
end function

' `text` written as UTF-8 equals the file's bytes: the first difference is named.
sub sameBytes(label as string, text as string, expected as object)
    got = Utf8Bytes(text)
    shorter = got.count()
    if expected.count() < shorter
        shorter = expected.count()
    end if
    firstAt = -1
    for i = 0 to shorter - 1
        if firstAt < 0 and got[i] <> expected[i]
            firstAt = i
        end if
    end for
    same = got.count() = expected.count() and firstAt < 0
    if not same
        if firstAt < 0
            firstAt = shorter
        end if
        print "     " + label + ": " + got.count().toStr() + " bytes written, " + expected.count().toStr() + " in the file, first difference at byte " + firstAt.toStr()
    end if
    check(m.name + ": " + label, same)
end sub

' True when `needle` is in `text` (instr finds a candidate; RulesStrEq confirms it, so nothing rests on how instr compares case).
function holds(text as string, needle as string) as boolean
    at = 1
    while at <= len(text)
        found = instr(at, text, needle)
        if found = 0
            return false
        end if
        if RulesStrEq(mid(text, found, len(needle)), needle)
            return true
        end if
        at = found + 1
    end while
    return false
end function

' JSON text from one with apostrophes for its quotes, so no source line needs doubled quotes.
function jsonOf(text as string) as string
    return text.replace("'", Chr(34))
end function

function placeholderId() as string
    return "11111111111111111111111111111111"
end function

' The smallest valid rules file with a timing object given (as text), the reference's minimalRules().with("timing", ...).text().
function minimalWithTiming(timing as string) as string
    return jsonOf("{'formatVersion':1,'seed':'1','sources':[{'type':'library','id':'" + placeholderId() + "'}],'timing':" + timing + "}")
end function

' --- RulesRoundTripTest ------------------------------------------------------------------------------------------------------

' Filler modes other than "none" are not scheduled by a version 1 reader, but the file is still read and kept.
function notScheduled() as object
    return ["filler-pad-to-grid.json", "filler-between-every-n.json", "filler-tag-source.json", "full.json"]
end function

' Reads then writes each file of `names` and compares the bytes; off a device an interpreter override is checked and skipped, and a
' device reads the example as any other and round-trips it.
sub roundTripEach(names as object, mustBeVersion as integer)
    for each name in names
        example = exampleNamed(name)
        bytes = exampleBytes(example.hex)
        result = resultOf(name)
        if example.interpreter <> invalid and not wholeCodePoints()
            ' The headless interpreter's verdict, not the reference's (tests/exampleInterpreterOverrides.js); a device reads the example
            ' as any other of its folder (wholeCodePoints).
            isTrue(name + " reads in the interpreter as it says", RulesStrEq(result.kind + "|" + ToStrSafe(result.reason), example.interpreter))
            m.skipped = m.skipped + 1
        else
            rules = rulesOf(result)
            if rules = invalid
                check(m.name + ": " + name + " reads: " + result.kind + " " + ToStrSafe(result.reason), false)
            else
                if mustBeVersion > 0
                    eqInt(name + " format version", rules.formatVersion, mustBeVersion)
                end if
                sameBytes(name, written(name, rules), bytes)
                m.roundTripped = m.roundTripped + 1
            end if
        end if
    end for
end sub

sub everyValidExampleReadsThenWritesIdenticalText()
    names = namesOf("valid")
    isTrue("there are valid examples", names.count() > 0)
    roundTripEach(names, 0)
end sub

sub everyV2ExampleWritesBackIdentically()
    names = namesOf("v2")
    isTrue("there are v2 examples", names.count() > 0)
    roundTripEach(names, 2)
end sub

sub everyValidExampleReadsAsOkExceptTheUnscheduledFillerModes()
    for each name in namesOf("valid")
        example = exampleNamed(name)
        if example.interpreter = invalid or wholeCodePoints()
            result = resultOf(name)
            expected = "ok"
            if RulesNameIn(name, notScheduled())
                expected = "unsupported"
            end if
            eqStr(name, result.kind, expected)
        end if
    end for
end sub

sub aHighBitSeedIsWrittenBackExactly()
    rules = readExampleOk("genre-with-max-rating.json")
    isTrue("the seed is 13835058055282163712", U64Equals(rules.seed, ParseSeed("13835058055282163712")))
    isTrue("the seed is written back", holds(written("genre-with-max-rating.json", rules), Chr(34) + "seed" + Chr(34) + ": " + Chr(34) + "13835058055282163712" + Chr(34)))
    largest = readExampleOk("tag.json")
    isTrue("the largest seed is 2^64 - 1", U64Equals(largest.seed, U64FromHex("ffffffffffffffff")))
    isTrue("the largest seed is written back", holds(written("tag.json", largest), Chr(34) + "seed" + Chr(34) + ": " + Chr(34) + "18446744073709551615" + Chr(34)))
end sub

sub theTypedFieldsCarryWhatTheFileSays()
    rules = readExampleOk("exclusion.json")
    eqInt("format version", rules.formatVersion, 1)
    eqStr("name", rules.name, "Comedy, Minus One")
    eqInt("sources", rules.sources.count(), 2)
    eqInt("exclusions", rules.exclusions.count(), 6)
    eqStr("the first source is a genre", rules.sources[0].kind, "genre")
    year = rules.exclusions[4]
    eqStr("the fifth exclusion is a year range", year.kind, "yearRange")
    eqInt("from", year.from, 1900)
    eqInt("to", year.to, 1969)
    eqInt("no extras", year.extras.count(), 0)
    eqStr("the ordering mode", RulesOrderingMode(rules), "shuffle")
    eqInt("block length", RulesEffectiveBlockLength(rules.timing), 1)
    isTrue("align to grid", RulesEffectiveAlignToGrid(rules.timing))
    eqInt("epoch hours", RulesEffectiveEpochHours(rules.timing), 24)
    eqStr("start", RulesEffectiveStart(rules.timing.broadcastDay), "06:00")
    eqInt("grace hours", RulesEffectiveGraceHours(rules.timing), 6)
    eqInt("grid minutes", RulesEffectiveGridMinutes(rules.timing), 30)
end sub

sub graceAndGridDefaultWhenAbsentAndAreNotInventedOnWrite()
    rules = readExampleOk("library-only.json")
    isNone("grace hours", rules.timing.graceHours)
    isNone("grid minutes", rules.timing.gridMinutes)
    eqInt("effective grace hours", RulesEffectiveGraceHours(rules.timing), 6)
    eqInt("effective grid minutes", RulesEffectiveGridMinutes(rules.timing), 30)
    isNone("min runtime seconds", rules.timing.minRuntimeSeconds)
    eqInt("effective min runtime seconds", RulesEffectiveMinRuntimeSeconds(rules.timing), 60)
    text = written("library-only.json", rules)
    isFalse("no graceHours on write", holds(text, "graceHours"))
    isFalse("no gridMinutes on write", holds(text, "gridMinutes"))
    isFalse("no minRuntimeSeconds on write", holds(text, "minRuntimeSeconds"))
end sub

sub graceAndGridTravelInTheRulesAndComeBackOut()
    name = "timing-grid-and-grace.json"
    rules = readExampleOk(name)
    eqInt("grace hours", rules.timing.graceHours, 12)
    eqInt("grid minutes", rules.timing.gridMinutes, 60)
    eqInt("min runtime seconds", rules.timing.minRuntimeSeconds, 90)
    eqInt("effective grace hours", RulesEffectiveGraceHours(rules.timing), 12)
    eqInt("effective grid minutes", RulesEffectiveGridMinutes(rules.timing), 60)
    eqInt("no timing extras", rules.timing.extras.count(), 0)
    sameBytes("the text comes back", written(name, rules), exampleBytes(exampleNamed(name).hex))
end sub

sub aGraceOfZeroIsKeptAndWrittenBack()
    timing = "{'graceHours':0,'broadcastDay':{'utcOffsetMinutes':0}}"
    rules = readOk("the rules", minimalWithTiming(timing))
    eqInt("grace hours", rules.timing.graceHours, 0)
    eqInt("effective grace hours", RulesEffectiveGraceHours(rules.timing), 0)
    isTrue("graceHours is written", holds(written("the rules", rules), Chr(34) + "graceHours" + Chr(34) + ": 0"))
end sub

sub theDefaultsApplyWhenAFieldIsAbsentAndTheFieldIsNotInventedOnWrite()
    rules = readExampleOk("library-only.json")
    isNone("ordering", rules.ordering)
    isNone("filler", rules.filler)
    eqStr("filler mode", RulesFillerMode(rules), "none")
    isFalse("no ordering on write", holds(written("library-only.json", rules), "ordering"))
end sub

sub theFullExampleKeepsEverySection()
    rules = rulesOf(resultOf("full.json"))
    isTrue("full.json decodes", rules <> invalid)
    if rules = invalid
        return
    end if
    eqStr("ordering mode", RulesOrderingMode(rules), "randomInOrder")
    eqStr("max rating", rules.maxRating, "TV-Y7")
    eqInt("offset", rules.timing.broadcastDay.utcOffsetMinutes, -300)
    eqStr("filler mode", RulesFillerMode(rules), "betweenEveryN")
    eqInt("every", rules.filler.every, 3)
    eqStr("filler source kind", rules.filler.source.kind, "tag")
    eqStr("filler source name", rules.filler.source.name, "Station IDs")
    eqInt("filler source extras", rules.filler.source.extras.count(), 0)
end sub

' 100 emoji: 100 code points on a Roku, 200 UTF-16 units in the headless interpreter, which therefore refuses the 200-unit name. The
' name is read from the strict reader's tree either way: 100 code points on a device, 200 units off one.
sub aHundredEmojiNameCountsAsOneHundredCodePoints()
    name = "name-100-code-points.json"
    example = exampleNamed(name)
    parsed = StrictJsonParseBytes(exampleBytes(example.hex))
    isTrue("the file parses", parsed.ok)
    if not parsed.ok
        return
    end if
    if wholeCodePoints()
        ' The interpreter-only verdict (tests/exampleInterpreterOverrides.js) is not a device's: the 100-code-point name is within the
        ' limit there.
        eqInt("the name is 100 code points long", len(StrictJsonGet(parsed.value, "name")), 100)
    else
        isTrue("the interpreter's verdict is the known one", example.interpreter <> invalid)
        eqInt("the name is 200 units long", len(StrictJsonGet(parsed.value, "name")), 200)
    end if
end sub

' --- SourceEntryTest ---------------------------------------------------------------------------------------------------------

function entrySources() as object
    id = placeholderId()
    return [
        { kind: "genre", name: "Comedy", extras: [] },
        { kind: "collection", id: id, extras: [] },
        { kind: "studio", name: "Studio " + Chr(34) + "A" + Chr(34) + " " + Chr(92) + " " + Chr(233), extras: [] },
        { kind: "tag", name: "tag", extras: [{ name: "x-note", value: "kept" }] },
        { kind: "yearRange", from: 1980, to: 1989, extras: [] },
        { kind: "series", id: id, extras: [] },
        { kind: "item", id: id, extras: [] },
        { kind: "library", id: id, extras: [] }
    ]
end function

' The rules of the reference's SourceEntryTest.rulesOf: format 3, name "Entries", seed 7, timing with alignToGrid false and a 06:00
' day at offset 0.
function entryRulesOf(sources as object) as object
    return {
        formatVersion: 3,
        name: "Entries",
        seed: ParseSeed("7"),
        seedText: "7",
        sources: sources,
        exclusions: invalid,
        maxRating: invalid,
        ordering: invalid,
        timing: {
            blockLength: invalid,
            alignToGrid: false,
            epochHours: invalid,
            graceHours: invalid,
            gridMinutes: invalid,
            minRuntimeSeconds: invalid,
            broadcastDay: { utcOffsetMinutes: 0, start: "06:00", extras: [] },
            extras: []
        },
        filler: invalid,
        filters: invalid,
        extras: []
    }
end function

function entryOf(source as object) as string
    result = RulesSourceEntry(source)
    check(m.name + ": the entry of a " + source.kind + " is written", result.ok)
    if not result.ok
        return ""
    end if
    return result.value
end function

function firstOf(list as object, count as integer) as object
    out = []
    for i = 0 to count - 1
        out.push(list[i])
    end for
    return out
end function

sub theEntriesJoinedAreTheWrittenSourcesList()
    sources = entrySources()
    text = written("the rules", entryRulesOf(sources))
    pieces = []
    for each source in sources
        pieces.push(entryOf(source))
    end for
    joined = ""
    for i = 0 to pieces.count() - 1
        if i > 0
            joined = joined + RulesSourceSeparator()
        end if
        joined = joined + pieces[i]
    end for
    needle = Chr(34) + "sources" + Chr(34) + ": [" + Chr(10) + joined + Chr(10) + "  ]"
    isTrue("the entries joined are the sources list", holds(text, needle))
end sub

sub eachSourceAddsItsSeparatorAndEntry()
    sources = entrySources()
    size = len(written("one source", entryRulesOf(firstOf(sources, 1))))
    for count = 2 to sources.count()
        size = size + len(RulesSourceSeparator()) + len(entryOf(sources[count - 1]))
        eqInt("with " + count.toStr() + " sources", len(written("the rules", entryRulesOf(firstOf(sources, count)))), size)
    end for
end sub

' --- this port's own ---------------------------------------------------------------------------------------------------------

sub portEveryV3ExampleWritesBackIdentically()
    names = namesOf("v3")
    isTrue("there are v3 examples", names.count() > 0)
    roundTripEach(names, 3)
end sub

sub portTheWholeSetOfExamplesRoundTripsExceptTheInterpretersOne()
    eqInt("the examples", m.examples.count(), 34)
    if wholeCodePoints()
        eqInt("the interpreter has none of its own on a device", m.skipped, 0)
    else
        eqInt("one is the interpreter's own", m.skipped, 1)
    end if
    eqInt("the rest round-tripped", m.roundTripped, 34 - m.skipped)
end sub

' A string is quoted as kotlinx does: " and \ escaped, the C0 controls as \b \t \n \f \r or lower-case \u00xx, nothing else.
sub portAStringIsQuotedAsKotlinxQuotesIt()
    q = Chr(34)
    b = Chr(92)
    eqStr("plain", RulesWriteQuote("abc"), q + "abc" + q)
    eqStr("quote and backslash", RulesWriteQuote(q + b), q + b + q + b + b + q)
    eqStr("the named controls", RulesWriteQuote(Chr(8) + Chr(9) + Chr(10) + Chr(12) + Chr(13)), q + b + "b" + b + "t" + b + "n" + b + "f" + b + "r" + q)
    eqStr("the other controls are lower-case", RulesWriteQuote(Chr(1) + Chr(2) + Chr(11) + Chr(26) + Chr(31)), q + b + "u0001" + b + "u0002" + b + "u000b" + b + "u001a" + b + "u001f" + q)
    eqStr("a space and DEL are not escaped", RulesWriteQuote(" " + Chr(127)), q + " " + Chr(127) + q)
    eqStr("characters above 0x7F are not escaped", RulesWriteQuote(Chr(233) + Chr(8232) + Chr(65533)), q + Chr(233) + Chr(8232) + Chr(65533) + q)
    eqStr("the empty string", RulesWriteQuote(""), q + q)
    ' A string longer than a piece, with escapes on both sides of the cut.
    lengthy = String(RulesWritePiece() - 1, "a") + q + String(RulesWritePiece() + 3, "b") + Chr(10)
    expected = String(RulesWritePiece() - 1, "a") + b + q + String(RulesWritePiece() + 3, "b") + b + "n"
    eqStr("a long string", RulesWriteQuote(lengthy), q + expected + q)
end sub

' The extras come after the known members, in the order given; one that reuses a name already written is dropped; one that reuses the
' name of a known member that is absent is written (Kotlin's `obj`).
sub portExtrasComeAfterTheKnownFieldsAndNeverReuseOne()
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [{ name: "type", value: "x" }, { name: "note", value: "kept" }] }])
    rules.name = invalid
    rules.extras = [{ name: "name", value: "late" }, { name: "formatVersion", value: "dropped" }, { name: "zzz", value: true }]
    text = written("the rules", rules)
    n = Chr(10)
    q = Chr(34)
    expected = "{" + n + "  " + q + "formatVersion" + q + ": 3," + n + "  " + q + "seed" + q + ": " + q + "7" + q + "," + n
    expected = expected + "  " + q + "sources" + q + ": [" + n + "    {" + n + "      " + q + "type" + q + ": " + q + "genre" + q + "," + n
    expected = expected + "      " + q + "name" + q + ": " + q + "Comedy" + q + "," + n + "      " + q + "note" + q + ": " + q + "kept" + q + n + "    }" + n + "  ]," + n
    expected = expected + "  " + q + "timing" + q + ": {" + n + "    " + q + "alignToGrid" + q + ": false," + n + "    " + q + "broadcastDay" + q + ": {" + n
    expected = expected + "      " + q + "utcOffsetMinutes" + q + ": 0," + n + "      " + q + "start" + q + ": " + q + "06:00" + q + n + "    }" + n + "  }," + n
    expected = expected + "  " + q + "name" + q + ": " + q + "late" + q + "," + n + "  " + q + "zzz" + q + ": true" + n + "}" + n
    eqStr("the text", text, expected)
end sub

' An extra can be any JSON: null, booleans, a number as it was spelled, text, arrays and objects (empty ones as [] and {}), with the
' members of an object in the order the file wrote them.
sub portAnExtraOfAnyKindIsWrittenAsItWasRead()
    tail = "'extra':{'z':null,'a':[],'m':{},'n':[1.50,-0,1e3,true,false,'t\u0041\n'],'k':{'b':1,'a':{'deep':[[]]}}}"
    text = jsonOf("{'formatVersion':1,'seed':'1','sources':[{'type':'library','id':'" + placeholderId() + "'}],'timing':{'broadcastDay':{'utcOffsetMinutes':0}}," + tail + "}")
    rules = readOk("the rules", text)
    out = written("the rules", rules)
    n = Chr(10)
    q = Chr(34)
    extra = "  " + q + "extra" + q + ": {" + n
    extra = extra + "    " + q + "z" + q + ": null," + n + "    " + q + "a" + q + ": []," + n + "    " + q + "m" + q + ": {}," + n
    extra = extra + "    " + q + "n" + q + ": [" + n + "      1.50," + n + "      -0," + n + "      1e3," + n + "      true," + n + "      false," + n
    extra = extra + "      " + q + "tA" + Chr(92) + "n" + q + n + "    ]," + n
    extra = extra + "    " + q + "k" + q + ": {" + n + "      " + q + "b" + q + ": 1," + n + "      " + q + "a" + q + ": {" + n + "        " + q + "deep" + q + ": [" + n + "          []" + n + "        ]" + n + "      }" + n + "    }" + n + "  }" + n + "}" + n
    isTrue("the extra is written in order, numbers as spelled", holds(out, extra))
    ' And written again from what was read, the text does not change.
    again = readOk("the written rules", out)
    eqStr("a second round trip", written("the rules again", again), out)
end sub

' The writer never writes half a file: a source of a kind it does not know, or a mode that is not text, is refused.
sub portTheWriterRefusesWhatItCannotWriteWhole()
    rules = entryRulesOf([{ kind: "playlist", extras: [] }])
    isFalse("an unknown source kind", RulesWrite(rules).ok)
    isFalse("an unknown source kind has no entry", RulesSourceEntry({ kind: "playlist", extras: [] }).ok)
    isFalse("a source with no kind", RulesSourceEntry({ extras: [] }).ok)
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    rules.exclusions = [{ kind: "playlist", extras: [] }]
    isFalse("an unknown exclusion kind", RulesWrite(rules).ok)
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    rules.ordering = { mode: 7, caps: invalid, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [] }
    isFalse("an ordering mode that is not text", RulesWrite(rules).ok)
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    rules.filler = { mode: invalid, every: invalid, source: invalid, extras: [] }
    isFalse("a filler mode that is not text", RulesWrite(rules).ok)
    isFalse("a source with no id", RulesSourceEntry({ kind: "series", extras: [] }).ok)
    isFalse("a source with no name", RulesWrite(entryRulesOf([{ kind: "tag", extras: [] }])).ok)
    isFalse("a year range with no years", RulesWrite(entryRulesOf([{ kind: "yearRange", extras: [] }])).ok)
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    result = RulesWrite(rules)
    isTrue("the same rules with nothing wrong are written", result.ok)
end sub

' The seed is the decimal text of its 64 bits: zero, a power of two and the high bit.
sub portTheSeedIsWrittenFromItsSixtyFourBits()
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    q = Chr(34)
    for each text in ["0", "1", "4294967296", "9223372036854775808", "18446744073709551615"]
        rules.seed = ParseSeed(text)
        isTrue("seed " + text, holds(written("the rules", rules), q + "seed" + q + ": " + q + text + q))
    end for
end sub

' A name of supplementary-plane characters is written as the characters (the headless interpreter holds them as UTF-16 pairs), 4 UTF-8
' bytes each: what name-100-code-points.json holds, proved here without the reader's length check.
sub portANameBeyondTheBasicPlaneIsWrittenAsItIs()
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    face = Chr(55357) + Chr(56832)
    name = ""
    for i = 1 to 100
        name = name + face
    end for
    rules.name = name
    out = written("the rules", rules)
    bytes = Utf8Bytes(out)
    leads = 0
    for each b in bytes
        if b >= 240
            leads = leads + 1
        end if
    end for
    eqInt("100 four-byte characters", leads, 100)
    isTrue("the name is in the text as it is", holds(out, Chr(34) + name + Chr(34)))
end sub

' Rules with every part the writer knows, written in the order of docs/rules-format.md.
sub portEveryPartIsWrittenInTheFormatsOrder()
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    rules.exclusions = [{ kind: "tag", name: "x", extras: [] }]
    rules.maxRating = "PG"
    rules.ordering = { mode: "rotation", caps: { series: 2, film: 1, extras: [{ name: "note", value: "c" }] }, repeatGapMinutes: 30, pairUpToMinutes: 90, extras: [] }
    rules.filters = {
        genres: ["A"],
        notGenres: ["B"],
        tags: ["C"],
        studios: ["D"],
        yearFrom: 1990,
        yearTo: 1999,
        minRuntimeMinutes: 10,
        maxRuntimeMinutes: 90,
        kind: "movie",
        extras: [],
        yearsExtras: [{ name: "y", value: true }],
        runtimeExtras: [],
        episodeMinRuntimeMinutes: 5,
        episodeMaxRuntimeMinutes: invalid,
        movieMinRuntimeMinutes: invalid,
        movieMaxRuntimeMinutes: 200,
        episodeRuntimeExtras: [{ name: "e", value: false }],
        movieRuntimeExtras: []
    }
    rules.filler = { mode: "betweenEveryN", every: 3, source: { kind: "item", id: placeholderId(), extras: [] }, extras: [] }
    rules.timing.blockLength = 2
    rules.timing.epochHours = 24
    rules.timing.graceHours = 0
    rules.timing.gridMinutes = 15
    rules.timing.minRuntimeSeconds = 30
    out = written("the rules", rules)
    names = ["formatVersion", "name", "seed", "sources", "exclusions", "maxRating", "ordering", "caps", "series", "film", "note", "repeatGapMinutes", "pairUpToMinutes", "filters", "genres", "notGenres", "tags", "studios", "years", "from", "to", "y", "runtime", "minMinutes", "maxMinutes", "episode", "e", "movie", "kind", "timing", "blockLength", "alignToGrid", "epochHours", "graceHours", "gridMinutes", "minRuntimeSeconds", "broadcastDay", "utcOffsetMinutes", "start", "filler", "mode", "every", "source"]
    at = 1
    inOrder = true
    for each name in names
        found = instr(at, out, Chr(34) + name + Chr(34) + ":")
        if found = 0
            inOrder = false
            print "     not found, or out of order: " + name
        else
            at = found + 1
        end if
    end for
    isTrue("every member is in the order of the format", inOrder)
    ' The window of one kind is written only when it has a bound, and a bound not set is left out.
    isTrue("the episode window has its min only", holds(out, Chr(34) + "episode" + Chr(34) + ": {" + Chr(10) + "        " + Chr(34) + "minMinutes" + Chr(34) + ": 5," + Chr(10) + "        " + Chr(34) + "e" + Chr(34) + ": false" + Chr(10) + "      }"))
    isTrue("the movie window has its max only", holds(out, Chr(34) + "movie" + Chr(34) + ": {" + Chr(10) + "        " + Chr(34) + "maxMinutes" + Chr(34) + ": 200" + Chr(10) + "      }"))
end sub

' Years are written only when both ends are set; a runtime object only when some bound is.
sub portYearsAndRuntimeNeedTheirBounds()
    rules = entryRulesOf([{ kind: "genre", name: "Comedy", extras: [] }])
    rules.filters = {
        genres: invalid,
        notGenres: invalid,
        tags: invalid,
        studios: invalid,
        yearFrom: 1990,
        yearTo: invalid,
        minRuntimeMinutes: invalid,
        maxRuntimeMinutes: invalid,
        kind: invalid,
        extras: [],
        yearsExtras: [],
        runtimeExtras: [{ name: "r", value: 1 }],
        episodeMinRuntimeMinutes: invalid,
        episodeMaxRuntimeMinutes: invalid,
        movieMinRuntimeMinutes: invalid,
        movieMaxRuntimeMinutes: invalid,
        episodeRuntimeExtras: [],
        movieRuntimeExtras: []
    }
    out = written("the rules", rules)
    isFalse("a lone year bound is not written", holds(out, "years"))
    isFalse("an unused runtime is not written", holds(out, "runtime"))
    isTrue("an empty filters object is written", holds(out, Chr(34) + "filters" + Chr(34) + ": {}"))
end sub

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}
    m.skipped = 0
    m.roundTripped = 0
    m.examples = WriterExamples()
    m.reads = []

    roundTrip = "RulesRoundTripTest"
    entry = "SourceEntryTest"
    own = "Port"
    for each group in [roundTrip, entry, own]
        m.tests[group] = 0
    end for

    clock = CreateObject("roTimespan")
    clock.mark()
    begin(roundTrip, "everyValidExampleReadsThenWritesIdenticalText") : everyValidExampleReadsThenWritesIdenticalText()
    begin(roundTrip, "everyV2ExampleWritesBackIdentically") : everyV2ExampleWritesBackIdentically()
    begin(roundTrip, "everyValidExampleReadsAsOkExceptTheUnscheduledFillerModes") : everyValidExampleReadsAsOkExceptTheUnscheduledFillerModes()
    begin(roundTrip, "aHighBitSeedIsWrittenBackExactly") : aHighBitSeedIsWrittenBackExactly()
    begin(roundTrip, "theTypedFieldsCarryWhatTheFileSays") : theTypedFieldsCarryWhatTheFileSays()
    begin(roundTrip, "graceAndGridDefaultWhenAbsentAndAreNotInventedOnWrite") : graceAndGridDefaultWhenAbsentAndAreNotInventedOnWrite()
    begin(roundTrip, "graceAndGridTravelInTheRulesAndComeBackOut") : graceAndGridTravelInTheRulesAndComeBackOut()
    begin(roundTrip, "aGraceOfZeroIsKeptAndWrittenBack") : aGraceOfZeroIsKeptAndWrittenBack()
    begin(roundTrip, "theDefaultsApplyWhenAFieldIsAbsentAndTheFieldIsNotInventedOnWrite") : theDefaultsApplyWhenAFieldIsAbsentAndTheFieldIsNotInventedOnWrite()
    begin(roundTrip, "theFullExampleKeepsEverySection") : theFullExampleKeepsEverySection()
    begin(roundTrip, "aHundredEmojiNameCountsAsOneHundredCodePoints (as far as the interpreter goes)") : aHundredEmojiNameCountsAsOneHundredCodePoints()

    begin(entry, "theEntriesJoinedAreTheWrittenSourcesList") : theEntriesJoinedAreTheWrittenSourcesList()
    begin(entry, "eachSourceAddsItsSeparatorAndEntry") : eachSourceAddsItsSeparatorAndEntry()

    begin(own, "port: every v3 example writes back identically") : portEveryV3ExampleWritesBackIdentically()
    begin(own, "port: the whole set of examples round-trips") : portTheWholeSetOfExamplesRoundTripsExceptTheInterpretersOne()
    begin(own, "port: a string is quoted as kotlinx quotes it") : portAStringIsQuotedAsKotlinxQuotesIt()
    begin(own, "port: extras come after the known fields and never reuse one") : portExtrasComeAfterTheKnownFieldsAndNeverReuseOne()
    begin(own, "port: an extra of any kind is written as it was read") : portAnExtraOfAnyKindIsWrittenAsItWasRead()
    begin(own, "port: the writer refuses what it cannot write whole") : portTheWriterRefusesWhatItCannotWriteWhole()
    begin(own, "port: the seed is written from its 64 bits") : portTheSeedIsWrittenFromItsSixtyFourBits()
    begin(own, "port: a name beyond the basic plane is written as it is") : portANameBeyondTheBasicPlaneIsWrittenAsItIs()
    begin(own, "port: every part is written in the format's order") : portEveryPartIsWrittenInTheFormatsOrder()
    begin(own, "port: years and runtime need their bounds") : portYearsAndRuntimeNeedTheirBounds()
    print "TIMING writer tests " + clock.totalMilliseconds().toStr() + " ms, " + m.roundTripped.toStr() + " examples written back byte for byte, " + m.skipped.toStr() + " left to a device"

    for each group in [roundTrip, entry, own]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "ROUNDTRIP " + m.roundTripped.toStr() + " " + m.skipped.toStr()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
