' Every published example rules file, read by RulesReader.bs from its bytes, must get exactly the verdict the reference
' reader gives it (tests/exampleResults.js). The cases are generated at test time into out/tests (RunExamples).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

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
    if type(result.rules) <> "Invalid"
        attached = "rules"
    end if
    return "unsupported|" + result.reason + "|" + attached
end function

sub checkExample(name as string, hex as string, expected as string)
    bytes = CreateObject("roByteArray")
    bytes.FromHexString(hex)
    got = ExampleVerdict(RulesReadBytes(bytes))
    if not RulesStrEq(got, expected)
        print "  " + name + " got: " + got
    end if
    check(name, RulesStrEq(got, expected))
end sub

sub main()
    m.total = 0
    m.failed = 0
    RunExamples()
    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
