' Headless test for the version gate and the classification of src/source/core/RulesReader.bs (the published examples are
' checked separately against the reference's verdicts). A backtick stands for a double quote.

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

function same(a as dynamic, b as string) as boolean
    if (type(a) <> "String" and type(a) <> "roString") and (type(a) <> "String" and type(a) <> "roString")
        return false
    end if
    return RulesStrEq(a, b)
end function

' Anything turned into short printable text for a diagnostic line: never file contents.
function infoText(v as dynamic) as string
    if v = invalid
        return "invalid"
    end if
    t = type(v)
    if t = "String" or t = "roString"
        if len(v) > 80
            return left(v, 80) + "..."
        end if
        return v
    end if
    if t = "Integer" or t = "roInt" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger"
        return v.toStr()
    end if
    return t
end function

' n copies of `unit`, built by doubling. Not String(n, unit): on a Roku String() returns "" for a large n.
function repeatText(n as integer, unit as string) as string
    out = ""
    piece = unit
    remaining = n
    while remaining > 0
        if remaining mod 2 = 1
            out = out + piece
        end if
        remaining = remaining \ 2
        if remaining > 0
            piece = piece + piece
        end if
    end while
    return out
end function

' True on a Roku: a supplementary-plane character decoded from UTF-8 is one unit there, two in the headless interpreter.
function onDevice() as boolean
    emoji = CreateObject("roByteArray")
    emoji.FromHexString("f09f9880")
    return len(emoji.ToAsciiString()) = 1
end function

' Reads `text` with the byte reader on a device (as the app does) and with the text reader in the interpreter.
function readAsDevice(text as string) as object
    if onDevice()
        bytes = CreateObject("roByteArray")
        bytes.FromAsciiString(text)
        return RulesReadBytes(bytes)
    end if
    return RulesReadText(text)
end function

function Body() as string
    return ",`seed`:`1`,`sources`:[{`type`:`library`,`id`:`" + String(32, "a") + "`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"
end function

' The same names in the same order.
function namesEqual(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if a[i] <> b[i]
            return false
        end if
    end for
    return true
end function

function ReadDoc(version as string) as object
    return RulesReadText(jq("{`formatVersion`:" + version + Body()))
end function

sub main()
    m.total = 0
    m.failed = 0
    notWhole = "formatVersion must be a whole number of 1 or more"
    belowOne = "formatVersion must be 1 or more"

    for each v in ["1", "2", "3", "4", "5"]
        check("version " + v + " is read", same(ReadDoc(v).kind, "ok"))
    end for
    ' Version 5 (the spread day end) is a behaviour version: it knows the fields of version 4 and nothing more, is held at 5,
    ' and only a file that says 5 spreads the day end (FormatVersionGateTest).
    five = ReadDoc("5")
    check("version 5 is held at 5", same(five.kind, "ok") and five.rules.formatVersion = 5)
    check("version 5 spreads the day end", same(five.kind, "ok") and RulesSpreadsDayEnd(five.rules))
    check("requiredVersion never reports 5", same(five.kind, "ok") and RulesRequiredVersion(five.rules) < 5)
    for each v in ["1", "2", "3", "4"]
        r = ReadDoc(v)
        check("version " + v + " gathers the day end", same(r.kind, "ok") and not RulesSpreadsDayEnd(r.rules))
    end for
    check("version 5 knows the top-level fields of version 4", namesEqual(RulesTopLevelNames(4), RulesTopLevelNames(5)))
    check("version 5 knows the ordering fields of version 4", namesEqual(RulesOrderingNames(4), RulesOrderingNames(5)))
    check("version 5 knows the filter fields of version 4", namesEqual(RulesFilterNames(4), RulesFilterNames(5)))
    check("version 5 knows the runtime filter fields of version 4", namesEqual(RulesFilterRuntimeNames(4), RulesFilterRuntimeNames(5)))
    for each v in ["6", "10", "99", "9223372036854775807"]
        r = ReadDoc(v)
        check("version " + v + " needs an update", same(r.kind, "updateRequired") and same(r.version, v))
    end for
    for each v in ["9223372036854775808", "99999999999999999999", "100000000000000000000000"]
        r = ReadDoc(v)
        check("version " + v + " too big for a Long is the largest Long", same(r.kind, "updateRequired") and same(r.version, "9223372036854775807"))
    end for
    for each v in ["0", "-0", "-1", "-3", "-9223372036854775808", "-9223372036854775809", "-99999999999999999999"]
        r = ReadDoc(v)
        check("version " + v + " is below one", same(r.kind, "invalid") and same(r.reason, belowOne))
    end for
    for each v in ["1.0", "2.5", "1e2", "1E0", "0.5", "`3`", "null", "true", "[3]", "{}"]
        r = ReadDoc(v)
        check("version " + v + " is not a whole number", same(r.kind, "invalid") and same(r.reason, notWhole))
    end for
    r = RulesReadText(jq("{`seed`:`1`}"))
    check("a missing version is not a whole number", same(r.reason, notWhole))
    check("a newer file is not read further", same(RulesReadText(jq("{`formatVersion`:6,`seed`:5}")).kind, "updateRequired"))
    check("an invalid body with a newer version still needs an update", same(RulesReadText(jq("{`formatVersion`:7}")).kind, "updateRequired"))

    ' The root.
    for each root in ["[]", "5", "`x`", "null", "true"]
        r = RulesReadText(jq(root))
        check("root " + root + " is not an object", same(r.kind, "invalid") and same(r.reason, "The file is not a JSON object"))
    end for
    check("bad JSON is invalid with the reader's reason", same(RulesReadText("{").kind, "invalid") and same(RulesReadText("{").reason, "The file is not valid JSON"))

    ' Bytes.
    b = CreateObject("roByteArray")
    b.FromAsciiString(jq("{`formatVersion`:1" + Body()))
    check("bytes are read", same(RulesReadBytes(b).kind, "ok"))
    big = CreateObject("roByteArray")
    big.FromAsciiString(repeatText(RulesLimits().maxBytes + 1, " "))
    print "INFO too-many-bytes: count=" + big.Count().toStr() + " max=" + RulesLimits().maxBytes.toStr()
    r = RulesReadBytes(big)
    print "INFO too-many-bytes: kind=" + r.kind + " reason=" + infoText(r.reason)
    check("too many bytes", same(r.kind, "invalid") and same(r.reason, "The file is larger than 256 KiB"))
    bom = CreateObject("roByteArray")
    bom.FromHexString("efbbbf7b7d")
    check("a byte-order mark", same(RulesReadBytes(bom).reason, "The file starts with a byte-order mark"))
    lone = CreateObject("roByteArray")
    lone.FromHexString("7b2261223a22eda080227d")
    check("a raw lone surrogate in the bytes is invalid", same(RulesReadBytes(lone).kind, "invalid"))
    huge = jq("{`formatVersion`:" + repeatText(200000, "9") + Body())
    t0 = CreateObject("roTimespan")
    r = readAsDevice(huge)
    print "INFO huge-version: len=" + len(huge).toStr() + " kind=" + r.kind + " version=" + infoText(r.version) + " reason=" + infoText(r.reason) + " ms=" + t0.TotalMilliseconds().toStr()
    check("a huge digit-string version is newer, read in linear time", same(r.kind, "updateRequired") and same(r.version, "9223372036854775807") and t0.TotalMilliseconds() < 40000)
    neg = readAsDevice(jq("{`formatVersion`:-" + repeatText(200000, "9") + Body()))
    print "INFO huge-negative: kind=" + neg.kind + " reason=" + infoText(neg.reason)
    check("a huge negative version is below one", same(neg.reason, "formatVersion must be 1 or more"))
    check("not a byte array",same(RulesReadBytes("{}").kind, "invalid") and same(RulesReadBytes("{}").reason, "The file could not be read"))

    ' Classification.
    r = RulesReadText(jq("{`formatVersion`:1" + Body()))
    check("ok carries the rules", not (r.rules = invalid) and r.rules.formatVersion = 1)
    r = RulesReadText(jq("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`playlist`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    check("all sources unknown: unsupported, not invalid (a CHECK failure with a kind recorded)", same(r.kind, "unsupported") and same(r.reason, "source kind 'playlist' is not known to this version") and r.rules = invalid)
    r = RulesReadText(jq("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`playlist`},{`type`:`library`,`id`:`" + String(32, "a") + "`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    check("an unknown kind among known ones: unsupported, no rules handed out", same(r.kind, "unsupported") and r.rules = invalid)
    r = RulesReadText(jq("{`formatVersion`:1,`seed`:`1`,`sources`:[{`type`:`playlist`},{`type`:`library`}],`timing`:{`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    check("a READ failure after an unknown kind is still invalid", same(r.kind, "invalid") and same(r.reason, "sources[1].id is missing"))
    r = RulesReadText(jq("{`formatVersion`:2,`seed`:`1`,`sources`:[{`type`:`library`,`id`:`" + String(32, "a") + "`}],`ordering`:{`mode`:`rotation`},`timing`:{`epochHours`:12,`broadcastDay`:{`utcOffsetMinutes`:0}}}"))
    check("a CHECK failure with nothing unknown is invalid", same(r.kind, "invalid") and same(r.reason, "Caps need a 24-hour epoch"))
    r = RulesReadText(jq("{`formatVersion`:1" + Mid(Body(), 1, len(Body()) - 1) + ",`filler`:{`mode`:`padToGrid`,`source`:{`type`:`tag`,`name`:`t`}}}"))
    check("a filler mode other than none: unsupported with its rules", same(r.kind, "unsupported") and same(r.reason, "filler mode 'padToGrid' is not scheduled here") and not (r.rules = invalid))
    check("digits compare by value", RulesDigitsGreater("10", "9") and not RulesDigitsGreater("9", "10") and not RulesDigitsGreater("7", "7") and RulesDigitsGreater("9223372036854775808", "9223372036854775807"))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
