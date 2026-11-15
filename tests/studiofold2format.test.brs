' Headless test for format version 4, the write version and the upgrade behind the gate (ADR-0026, Versioning): the ported
' StudioFold2FormatTest.kt (11 tests) and UpgradeV4VectorsTest.kt (3 tests), same test names and same data.
'
' The cases of upgrade-v4.json are read from the reference at test time (scripts/gen-vectors.js, generateUpgradeV4) and never
' committed. The reference compares decoded objects (RulesWriter.write(x) read back as JSON); here the WRITTEN TEXT is compared,
' case by case, and an expected object is compared by reading it and writing it with the port's own writer, so both sides go
' through the one stable form. A backtick in JSON text stands for a double quote. Synthetic data only.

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

sub eqInt(label as string, actual as dynamic, expected as integer)
    ok = false
    if type(actual) = "Integer" or type(actual) = "roInt" or type(actual) = "roInteger"
        ok = actual = expected
    end if
    check(m.name + ": " + label, ok)
end sub

sub eqText(label as string, actual as dynamic, expected as dynamic)
    check(m.name + ": " + label, sameText(actual, expected))
end sub

' Text equality by code point: BrightScript's = ignores case, and the bytes the writer gives back are what is checked here.
function sameText(a as dynamic, b as dynamic) as boolean
    if (type(a) <> "String" and type(a) <> "roString") or (type(b) <> "String" and type(b) <> "roString")
        return false
    end if
    if len(a) <> len(b)
        return false
    end if
    for i = 1 to len(a)
        if asc(mid(a, i, 1)) <> asc(mid(b, i, 1))
            return false
        end if
    end for
    return true
end function

' Equality for a value that may not be a string (the kind the reader gives out).
function same(a as dynamic, b as string) as boolean
    if type(a) <> "String" and type(a) <> "roString"
        return false
    end if
    return RulesStrEq(a, b)
end function

' --- the files under test -----------------------------------------------------------------------------------------------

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

function librarySourceJson() as string
    return "[{`type`:`library`,`id`:`" + String(32, "a") + "`}]"
end function

' The one studio source of these files, as JSON text.
function studioSourceJson() as string
    return "{`type`:`studio`,`name`:`Studio A`}"
end function

' The rules text at `version` with the sources and members given (each member ending in a comma).
function rulesTextOf(version as integer, sources as string, members as string) as string
    return jq("{`formatVersion`:" + version.toStr() + ",`seed`:`0`,`sources`:" + sources + "," + members + "`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}")
end function

' The reference's minimalRules(): one library source, nothing else.
function minimalRules(version as integer) as string
    return rulesTextOf(version, librarySourceJson(), "")
end function

' The reference's at(version).with(...): the minimal rules plus the members `more`.
function withMembers(version as integer, more as string) as string
    return rulesTextOf(version, librarySourceJson(), more)
end function

' A file that says `version` and holds one studio source.
function studioFile(version as integer) as string
    return rulesTextOf(version, "[" + studioSourceJson() + "]", "")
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

function studioRules(version as integer) as dynamic
    return readOk("the studio file at version " + version.toStr(), studioFile(version))
end function

' The one stable written form of `rules`, or invalid.
function writtenOfRules(rules as dynamic) as dynamic
    if rules = invalid
        return invalid
    end if
    written = RulesWrite(rules)
    if not written.ok
        return invalid
    end if
    return written.value
end function

' The written form of the JSON text `text` (read, then written), or invalid.
function writtenOf(text as string) as dynamic
    rules = RulesReadText(text)
    if not same(rules.kind, "ok")
        return invalid
    end if
    return writtenOfRules(rules.rules)
end function

' The written form after `operation` ("read" or "save") at the given gate, or invalid.
function applyCase(operation as dynamic, input as dynamic, gate as dynamic) as dynamic
    if input = invalid
        return invalid
    end if
    rules = RulesReadText(input)
    if not same(rules.kind, "ok")
        return invalid
    end if
    result = invalid
    if same(operation, "read")
        result = RulesUpgradedToStudioFold2(rules.rules, gate)
    else
        result = RulesNormalised(rules.rules, gate)
    end if
    return writtenOfRules(result)
end function

' --- StudioFold2FormatTest.kt (11) ---------------------------------------------------------------------------------------

sub theGateHasPassedInThisRelease()
    gate = StudioFold2Gate()
    isTrue("writes format 4", gate.writesFormat4)
    eqInt("the format version", gate.formatVersion, 4)
    eqInt("the newest version the reader takes", RulesLimits().supportedFormatVersion, 5)
end sub

sub aFormat4FileReadsAndWritesByteForByte()
    rules = studioRules(4)
    if rules = invalid
        return
    end if
    written = RulesWrite(rules)
    isTrue("the file writes", written.ok)
    if not written.ok
        return
    end if
    text = written.value
    again = readOk("the written file", text)
    if again = invalid
        return
    end if
    eqInt("the version", again.formatVersion, 4)
    isTrue("studio fold 2", RulesMatchesStudiosByFold2(again))
    twice = RulesWrite(again)
    isTrue("written twice, the same bytes", twice.ok and sameText(twice.value, text))
end sub

sub aFormat6FileNeedsAnUpdate()
    result = RulesReadText(studioFile(6))
    isTrue("an update is needed", same(result.kind, "updateRequired"))
    isTrue("the version", same(result.version, "6"))
end sub

' Version 5 (the spread day end) keeps studio fold 2: fold 2 is "4 or more", not "exactly 4".
sub aV4StudioFileStillUsesFold2AtV5()
    four = studioRules(4)
    five = studioRules(5)
    if four = invalid or five = invalid
        return
    end if
    isTrue("a version 4 studio file matches by fold 2", RulesMatchesStudiosByFold2(four))
    isTrue("a version 5 studio file matches by fold 2", RulesMatchesStudiosByFold2(five))
    eqInt("requiredVersion never reports 5", RulesRequiredVersion(five), 3)
end sub

sub normalisingAV5FileKeepsV5()
    tagRules = readOk("the tags file", withMembers(5, "`filters`:{`tags`:[`Tag A`]},"))
    plain = readOk("the plain file", minimalRules(5))
    studio = studioRules(5)
    if tagRules = invalid or plain = invalid or studio = invalid
        return
    end if
    for each rules in [studio, tagRules, plain]
        for each gate in [false, true]
            normalised = RulesNormalised(rules, gate)
            eqInt("a v5 file is left at 5 with the gate " + gate.toStr(), normalised.formatVersion, 5)
            eqText("a v5 file is left as it is with the gate " + gate.toStr(), writtenOfRules(normalised), writtenOfRules(rules))
        end for
    end for
end sub

sub writeVersionNeverLowersAV5File()
    plain = readOk("the plain file", minimalRules(5))
    studio = studioRules(5)
    if plain = invalid or studio = invalid
        return
    end if
    for each gate in [false, true]
        label = " with the gate " + gate.toStr()
        eqInt("a v5 studio file from 5" + label, RulesWriteVersion(studio, 5, gate), 5)
        eqInt("a v5 plain file from 5" + label, RulesWriteVersion(plain, 5, gate), 5)
        ' Keyed on the stored file's version, not on the version the rules object was built at.
        eqInt("a plain file with no previous version" + label, RulesWriteVersion(plain, invalid, gate), 1)
        eqInt("a plain file from 4" + label, RulesWriteVersion(plain, 4, gate), 1)
    end for
    eqInt("a v5 studio file from 4, gate passed", RulesWriteVersion(studio, 4, true), 4)
    eqInt("a v5 studio file from nothing, gate passed", RulesWriteVersion(studio, invalid, true), 4)
    eqInt("a v5 studio file from nothing, gate off", RulesWriteVersion(studio, invalid, false), 3)
    eqInt("a v5 studio file from its own version", RulesWriteVersion(studio, studio.formatVersion, true), 5)
    eqInt("a v5 plain file from its own version", RulesWriteVersion(plain, plain.formatVersion, true), 5)
end sub

' ADR-0027: new rules (a new channel, a copy, a resolved starter) are written at the write version with a floor of 5, whatever
' they need, whatever the format 4 gate says and whatever the rules they were copied from said.
sub newRulesAreWrittenAt5()
    plain = readOk("the plain file", minimalRules(1))
    tagRules = readOk("the tags file", withMembers(3, "`filters`:{`tags`:[`Tag A`]},"))
    three = studioRules(3)
    four = studioRules(4)
    five = studioRules(5)
    if plain = invalid or tagRules = invalid or three = invalid or four = invalid or five = invalid
        return
    end if
    for each rules in [plain, tagRules, three, four, five]
        for each previous in [invalid, 1, 2, 3, 4, 5]
            for each gate in [false, true]
                written = RulesNewRulesWriteVersion(rules, previous, gate)
                eqInt("required " + RulesRequiredVersion(rules).toStr() + ", gate " + gate.toStr(), written, 5)
                floored = RulesWriteVersion(rules, previous, gate)
                if floored < 5
                    floored = 5
                end if
                eqInt("the floor over the write version", written, floored)
            end for
        end for
    end for
    eqInt("an edit keeps the lowest version", RulesWriteVersion(plain, invalid, true), 1)
end sub

' ADR-0026's one-time rewrite and its invariant touch only files that say 3.
sub adr0026RewriteLeavesAV5StudioFileAlone()
    five = studioRules(5)
    if five = invalid
        return
    end if
    for each gate in [false, true]
        kept = RulesUpgradedToStudioFold2(five, gate)
        eqInt("a v5 studio file stays at 5 with the gate " + gate.toStr(), kept.formatVersion, 5)
        eqText("a v5 studio file is unchanged with the gate " + gate.toStr(), writtenOfRules(kept), writtenOfRules(five))
    end for
end sub

sub version4KnowsTheVersion3FieldsAndNothingMore()
    ' The port keeps the version 3 ordering fields and the field it does not know: they are read and written back. The
    ' reference compares the decoded fields (orderingMode, ordering.repeatGapMinutes, extras); here the written text is read
    ' for them, since the written form is the one stable form this port pins.
    rules = readOk("the file", withMembers(4, "`ordering`:{`mode`:`curated`,`repeatGapMinutes`:60},`futureField`:`x`,"))
    if rules = invalid
        return
    end if
    eqInt("the version", rules.formatVersion, 4)
    written = RulesWrite(rules)
    isTrue("the file writes", written.ok)
    if written.ok
        isTrue("the curated mode is kept", Instr(1, written.value, "curated") > 0)
        isTrue("the repeat gap is kept", Instr(1, written.value, "repeatGapMinutes") > 0)
        isTrue("the unknown field is kept", Instr(1, written.value, "futureField") > 0)
    end if
end sub

sub aFormat3StudioFileStaysValidAndMatchesUnderFold1()
    rules = studioRules(3)
    if rules = invalid
        return
    end if
    eqInt("the required version stays 3 for studio features", RulesRequiredVersion(rules), 3)
    isFalse("matched under fold 2", RulesMatchesStudiosByFold2(rules))
    result = RulesReadText(studioFile(3))
    isTrue("a format 3 studio file is read", same(result.kind, "ok"))
end sub

sub everyStudioFeatureCounts()
    exclusion = readOk("the studio exclusion", withMembers(3, "`exclusions`:[" + studioSourceJson() + "],"))
    sourceFile = studioRules(3)
    filterRules = readOk("the studios filter", withMembers(3, "`filters`:{`studios`:[`Studio A`]},"))
    tagRules = readOk("the tags filter", withMembers(3, "`filters`:{`tags`:[`Tag A`]},"))
    if exclusion = invalid or sourceFile = invalid or filterRules = invalid or tagRules = invalid
        return
    end if
    isTrue("a studio source", RulesUsesStudios(sourceFile))
    isTrue("a studio exclusion", RulesUsesStudios(exclusion))
    isTrue("a studios filter", RulesUsesStudios(filterRules))
    isFalse("a tags filter, which is not a studio", RulesUsesStudios(tagRules))
end sub

sub withTheGateOffTheWriteVersionNeverLowersAStudioFile()
    three = studioRules(3)
    four = studioRules(4)
    if three = invalid or four = invalid
        return
    end if
    eqInt("a format 3 file at a previous 3", RulesWriteVersion(three, 3, false), 3)
    eqInt("a format 4 file at a previous 4", RulesWriteVersion(four, 4, false), 4)
    eqInt("a format 4 file normalised", RulesNormalised(four, false).formatVersion, 4)
    eqInt("a format 3 file normalised", RulesNormalised(three, false).formatVersion, 3)
    eqInt("a format 4 file with no previous version", RulesWriteVersion(four, invalid, false), 3)
    eqInt("a format 4 file at a previous 4 again", RulesWriteVersion(four, 4, false), 4)
    eqInt("a format 4 file at a previous 2", RulesWriteVersion(four, 2, false), 3)
end sub

sub withTheGateOnAStudioFileIsWrittenAt4()
    three = studioRules(3)
    four = studioRules(4)
    if three = invalid or four = invalid
        return
    end if
    eqInt("a format 3 file, the app's default", RulesWriteVersion(three, invalid, true), 4)
    eqInt("a format 4 file, the app's default", RulesWriteVersion(four, invalid, true), 4)
    eqInt("a format 3 file normalised", RulesNormalised(three, true).formatVersion, 4)
    eqInt("a format 3 file at a previous 3", RulesWriteVersion(three, 3, true), 4)
    eqInt("a format 3 file with no previous version", RulesWriteVersion(three, invalid, true), 4)
    eqInt("a format 3 file normalised again", RulesNormalised(three, true).formatVersion, 4)
    eqInt("a format 4 file normalised", RulesNormalised(four, true).formatVersion, 4)
end sub

sub rulesWithoutStudiosAreWrittenAtTheirRequiredVersionEitherWay()
    tagRules = readOk("the tags file", withMembers(4, "`filters`:{`tags`:[`Tag A`]},"))
    plain = readOk("the plain file", minimalRules(4))
    library = readOk("the library file", minimalRules(1))
    if tagRules = invalid or plain = invalid or library = invalid
        return
    end if
    for each gate in [false, true]
        eqInt("a tags file with the gate " + gate.toStr(), RulesWriteVersion(tagRules, 4, gate), 3)
        eqInt("a plain file with the gate " + gate.toStr(), RulesWriteVersion(plain, 4, gate), 1)
        eqInt("a plain file normalised with the gate " + gate.toStr(), RulesNormalised(plain, gate).formatVersion, 1)
    end for
    ' The plain file keeps the library's one source: the reference compares the two decoded sources, the two written forms are
    ' compared here (both are written at the version they require, 1).
    normalised = RulesNormalised(plain, true)
    plainWrite = RulesWrite(normalised)
    libraryWrite = RulesWrite(library)
    isTrue("both files write", plainWrite.ok and libraryWrite.ok)
    eqText("the plain file keeps the library source", plainWrite.value, libraryWrite.value)
end sub

sub theUpgradeIsHeldBehindTheGate()
    three = studioRules(3)
    four = studioRules(4)
    if three = invalid or four = invalid
        return
    end if
    held = RulesUpgradedToStudioFold2(three, false)
    if held = invalid
        return
    end if
    eqInt("with the gate off the version stays", held.formatVersion, 3)
    upgraded = RulesUpgradedToStudioFold2(three, true)
    if upgraded = invalid
        return
    end if
    eqInt("with the gate on it is 4", upgraded.formatVersion, 4)
    gate = StudioFold2Gate()
    byDefault = RulesUpgradedToStudioFold2(three, gate.writesFormat4)
    upWrite = writtenOfRules(upgraded)
    eqText("the app's default is the gate passed", writtenOfRules(byDefault), upWrite)
    eqText("only the version changes", upWrite, writtenOfRules(four))
    eqText("idempotent", writtenOfRules(RulesUpgradedToStudioFold2(upgraded, true)), upWrite)
end sub

sub theUpgradeLeavesOtherFilesAlone()
    ' The reference checks that the very object is handed back (assertSame); the version each file keeps is checked here.
    noStudios = readOk("the file with no studios", minimalRules(3))
    one = readOk("the version 1 file", minimalRules(1))
    two = readOk("the version 2 file", minimalRules(2))
    four = studioRules(4)
    if noStudios = invalid or one = invalid or two = invalid or four = invalid
        return
    end if
    eqInt("a file with no studios is left alone", RulesUpgradedToStudioFold2(noStudios, true).formatVersion, 3)
    eqInt("a version 1 file is left alone", RulesUpgradedToStudioFold2(one, true).formatVersion, 1)
    eqInt("a version 2 file is left alone", RulesUpgradedToStudioFold2(two, true).formatVersion, 2)
    eqInt("a version 4 file is left alone", RulesUpgradedToStudioFold2(four, true).formatVersion, 4)
end sub

' --- UpgradeV4VectorsTest.kt (3) -----------------------------------------------------------------------------------------

sub theFileHasTheCasesTheAdrAsks()
    cases = RefUpgradeV4Cases()
    isTrue("at least 10 cases", cases.count() >= 10)
    names = []
    unique = true
    hasSave = false
    for each c in cases
        for each seen in names
            if sameText(seen, c.name)
                unique = false
            end if
        end for
        names.push(c.name)
        if same(c.operation, "save")
            hasSave = true
        end if
    end for
    isTrue("the case names are unique", unique)
    isTrue("a case saves", hasSave)
end sub

sub everyCaseGivesItsOutputBeforeAndAfterTheGate()
    for each c in RefUpgradeV4Cases()
        for each side in [{ gate: false, label: "before the gate", wanted: c.beforeGate }, { gate: true, label: "after the gate", wanted: c.afterGate }]
            once = applyCase(c.operation, c.input, side.gate)
            expected = writtenOf(side.wanted)
            check(side.label + ": " + c.name, once <> invalid and expected <> invalid and sameText(once, expected))
            twice = applyCase(c.operation, once, side.gate)
            check(side.label + ", done twice: " + c.name, once <> invalid and sameText(twice, once))
        end for
    end for
end sub

sub theAppDefaultIsAfterTheGate()
    gate = StudioFold2Gate()
    for each c in RefUpgradeV4Cases()
        if same(c.operation, "read")
            rules = RulesReadText(c.input)
            check(c.name + ": the case reads", same(rules.kind, "ok"))
            if same(rules.kind, "ok")
                expected = writtenOf(c.afterGate)
                upgraded = RulesUpgradedToStudioFold2(rules.rules, gate.writesFormat4)
                check(c.name + ": the app's default is after the gate", expected <> invalid and sameText(writtenOfRules(upgraded), expected))
            end if
        end if
    end for
end sub

' --- the runner ---------------------------------------------------------------------------------------------------------

sub main()
    m.total = 0
    m.failed = 0
    m.name = ""
    m.tests = {}

    formatGroup = "StudioFold2FormatTest"
    upgradeGroup = "UpgradeV4VectorsTest"
    for each group in [formatGroup, upgradeGroup]
        m.tests[group] = 0
    end for

    begin(formatGroup, "theGateHasPassedInThisRelease") : theGateHasPassedInThisRelease()
    begin(formatGroup, "aFormat4FileReadsAndWritesByteForByte") : aFormat4FileReadsAndWritesByteForByte()
    begin(formatGroup, "aFormat6FileNeedsAnUpdate") : aFormat6FileNeedsAnUpdate()
    begin(formatGroup, "aV4StudioFileStillUsesFold2AtV5") : aV4StudioFileStillUsesFold2AtV5()
    begin(formatGroup, "normalisingAV5FileKeepsV5") : normalisingAV5FileKeepsV5()
    begin(formatGroup, "writeVersionNeverLowersAV5File") : writeVersionNeverLowersAV5File()
    begin(formatGroup, "newRulesAreWrittenAt5") : newRulesAreWrittenAt5()
    begin(formatGroup, "adr0026RewriteLeavesAV5StudioFileAlone") : adr0026RewriteLeavesAV5StudioFileAlone()
    begin(formatGroup, "version4KnowsTheVersion3FieldsAndNothingMore") : version4KnowsTheVersion3FieldsAndNothingMore()
    begin(formatGroup, "aFormat3StudioFileStaysValidAndMatchesUnderFold1") : aFormat3StudioFileStaysValidAndMatchesUnderFold1()
    begin(formatGroup, "everyStudioFeatureCounts") : everyStudioFeatureCounts()
    begin(formatGroup, "withTheGateOffTheWriteVersionNeverLowersAStudioFile") : withTheGateOffTheWriteVersionNeverLowersAStudioFile()
    begin(formatGroup, "withTheGateOnAStudioFileIsWrittenAt4") : withTheGateOnAStudioFileIsWrittenAt4()
    begin(formatGroup, "rulesWithoutStudiosAreWrittenAtTheirRequiredVersionEitherWay") : rulesWithoutStudiosAreWrittenAtTheirRequiredVersionEitherWay()
    begin(formatGroup, "theUpgradeIsHeldBehindTheGate") : theUpgradeIsHeldBehindTheGate()
    begin(formatGroup, "theUpgradeLeavesOtherFilesAlone") : theUpgradeLeavesOtherFilesAlone()

    begin(upgradeGroup, "theFileHasTheCasesTheAdrAsks") : theFileHasTheCasesTheAdrAsks()
    begin(upgradeGroup, "everyCaseGivesItsOutputBeforeAndAfterTheGate") : everyCaseGivesItsOutputBeforeAndAfterTheGate()
    begin(upgradeGroup, "theAppDefaultIsAfterTheGate") : theAppDefaultIsAfterTheGate()

    for each group in [formatGroup, upgradeGroup]
        print "TESTS " + group + " " + m.tests[group].toStr()
    end for
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
