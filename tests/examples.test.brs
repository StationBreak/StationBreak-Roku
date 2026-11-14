' Every published example rules file, read by RulesReader.bs from its bytes, must get exactly the verdict the reference
' reader gives it (tests/exampleResults.js). The cases are generated at test time into out/tests (RunExamples).
'
' A few examples are read differently by the headless interpreter, and the generated case carries that verdict
' (tests/exampleInterpreterOverrides.js). interpreterOnlyVerdicts names them with the verdict a device gives them; on a device
' (wholeCodePoints) each is checked as the example of its folder, since a device counts code points where the interpreter counts
' UTF-16 units.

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

' The examples the headless interpreter reads differently from a device, with the verdict a device gives each. name-100-code-points.json
' holds 100 emoji, one unit each on a Roku but two off one, so the interpreter refuses the 200-unit name
' (tests/exampleInterpreterOverrides.js) while a device reads it as every other example of the valid set: ok.
function interpreterOnlyVerdicts() as object
    return [
        { name: "name-100-code-points.json", onDevice: "ok" }
    ]
end function

' The verdict a device gives the example, or "" when a device reads it as the interpreter does.
function deviceVerdict(name as string) as string
    for each known in interpreterOnlyVerdicts()
        if RulesStrEq(known.name, name)
            return known.onDevice
        end if
    end for
    return ""
end function

' The result in the table's own form.
function ExampleVerdict(result as object) as string
    kindName = result.kind
    if RulesStrEq(kindName, "ok")
        return "ok"
    end if
    if RulesStrEq(kindName, "invalid")
        return "invalid|" + result.reason
    end if
    if RulesStrEq(kindName, "updateRequired")
        return "update|" + result.version
    end if
    attached = "norules"
    if result.rules <> invalid
        attached = "rules"
    end if
    return "unsupported|" + result.reason + "|" + attached
end function

sub checkExample(name as string, hex as string, expected as string)
    bytes = CreateObject("roByteArray")
    bytes.FromHexString(hex)
    got = ExampleVerdict(RulesReadBytes(bytes))
    want = expected
    if wholeCodePoints()
        verdict = deviceVerdict(name)
        if not RulesStrEq(verdict, "")
            ' The generated case carries the interpreter's verdict; a device reads the example as the reference does.
            want = verdict
        end if
    end if
    if not RulesStrEq(got, want)
        print "  " + name + " got: " + got
    end if
    check(name, RulesStrEq(got, want))
end sub

sub main()
    m.total = 0
    m.failed = 0
    RunExamples()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
