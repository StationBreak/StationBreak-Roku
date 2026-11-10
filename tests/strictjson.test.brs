' Headless test for src/source/core/StrictJson.bs. A backtick in a case stands for a double quote.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Turns backticks into double quotes so JSON can be written readably.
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

function accepts(text as string) as boolean
    return StrictJsonParse(jq(text)).ok
end function

function rejects(text as string) as boolean
    result = StrictJsonParse(jq(text))
    return result.ok = false and len(result.reason) > 0
end function

function rejectsWith(text as string, reason as string) as boolean
    result = StrictJsonParse(jq(text))
    return result.ok = false and result.reason = reason
end function

sub main()
    m.total = 0
    m.failed = 0

    ' Accepted values.
    for each t in ["{}", "[]", "0", "-1.25E-3", "123456789012345678901234567890", "1e2", "1.5", "true", "false", "null", "  [ 1 , 2 ]  ", "{`a`:{`b`:1}}"]
        check("accepts " + t, accepts(t))
    end for

    ' Numbers keep their exact spelling.
    r = StrictJsonParse("123456789012345678901234567890")
    check("big number text", r.ok and r.value.kind = "number" and r.value.text = "123456789012345678901234567890")
    r = StrictJsonParse("-1.25E-3")
    check("exponent text", r.ok and r.value.text = "-1.25E-3")

    ' Rejected numbers.
    for each t in ["01", "00", "+5", "1.", ".5", "0x1", "NaN", "Infinity", "-Infinity", "-", "1e", "1e+"]
        check("rejects number " + t, rejects(t))
    end for

    ' Rejected malformed text.
    for each t in ["", "{", "[1,]", "{`a`:1,}", "{'a':1}", "nul", "tru", "{`a`:1}x", "[1 2]", "{`a` 1}", "{1:2}", "[", "]", "{`a`:}"]
        check("rejects malformed " + t, rejects(t))
    end for

    ' A byte-order mark, a raw tab in a string, and a bad whitespace character.
    check("rejects a BOM", rejects(Chr(65279) + "{}"))
    check("rejects a raw tab in a string", rejects(Chr(34) + Chr(9) + Chr(34)))
    check("rejects a raw newline in a string", rejects(Chr(34) + Chr(10) + Chr(34)))
    check("accepts tab and newline between tokens", accepts("[" + Chr(9) + "1," + Chr(10) + "2" + Chr(13) + "]"))
    check("rejects a form feed between tokens", rejects("[" + Chr(12) + "1]"))
    check("rejects a no-break space between tokens", rejects("[" + Chr(160) + "1]"))

    ' Escapes.
    for each t in ["`\x`", "`\u12`", "`\u12g4`", "`\ud800`", "`\udc00`", "`\ud800A`", "`\"]
        check("rejects escape " + t, rejects(t))
    end for
    check("accepts simple escapes", accepts("`\`\\\/\b\f\n\r\t`"))
    check("accepts a unicode escape", accepts("`A`"))
    check("decodes a unicode escape", StrictJsonParse(jq("`A`")).value = "A")
    check("accepts a surrogate pair", accepts("`😀`"))

    ' Whole numbers.
    check("whole 0", StrictJsonIsWholeNumber({ kind: "number", text: "0" }))
    check("whole -300", StrictJsonIsWholeNumber({ kind: "number", text: "-300" }))
    check("whole 42", StrictJsonIsWholeNumber({ kind: "number", text: "42" }))
    for each t in ["1.0", "1e2", "-0", "0.0", "1E2"]
        check("not whole " + t, not StrictJsonIsWholeNumber({ kind: "number", text: t }))
    end for

    ' Duplicate names, at any level, after escapes are decoded.
    for each t in ["{`a`:1,`a`:2}", "{`a`:{`b`:1,`b`:2}}", "[{`a`:1,`a`:1}]", "{`note`:1,`note`:2}", "{`a\/b`:1,`a/b`:2}", "{`a\\`:1,`a\\`:2}"]
        check("rejects duplicate " + t, rejectsWith(t, "The file repeats a member name"))
    end for
    check("same name in different objects", accepts("{`a`:{`x`:1},`b`:{`x`:2},`c`:[{`x`:1},{`x`:1}]}"))
    check("distinct escaped names", accepts("{`a\\`:1,`a\``:2,`a`:3}"))
    ' Names that differ only by case are different names.
    check("names differing by case are distinct", accepts("{`A`:1,`a`:2}"))
    r = StrictJsonParse(jq("{`A`:1,`a`:2}"))
    check("case-differing names both kept", r.ok and r.value.keys.count() = 2 and StrictJsonGet(r.value, "A").text = "1" and StrictJsonGet(r.value, "a").text = "2")
    check("a member named __proto__ is ordinary", accepts("{`__proto__`:1}"))

    ' The depth limit: 16 nested arrays are accepted, 17 are not.
    deep = "[]"
    for i = 1 to StrictJsonMaxDepth() - 1
        deep = "[" + deep + "]"
    end for
    check("depth 16 accepted", accepts(deep))
    deep = "[" + deep + "]"
    check("depth 17 rejected", rejectsWith(deep, "The file is nested too deeply"))

    ' Object lookup.
    r = StrictJsonParse(jq("{`name`:`x`,`n`:7}"))
    check("lookup string", r.ok and StrictJsonGet(r.value, "name") = "x")
    check("lookup number", r.ok and StrictJsonGet(r.value, "n").text = "7")
    check("lookup missing", r.ok and StrictJsonGet(r.value, "absent") = invalid)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
