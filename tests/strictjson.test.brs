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

' text repeated count times, built by doubling so it is cheap to make.
function repeatText(piece as string, count as integer) as string
    result = ""
    chunk = piece
    c = count
    while c > 0
        if c mod 2 = 1
            result = result + chunk
        end if
        chunk = chunk + chunk
        c = c \ 2
    end while
    return result
end function

' True on a Roku: a supplementary-plane character decoded from UTF-8 is one unit there, two in the headless interpreter.
function onDevice() as boolean
    emoji = CreateObject("roByteArray")
    emoji.FromHexString("f09f9880")
    return len(emoji.ToAsciiString()) = 1
end function

sub timed(name as string, text as string, maxMs as integer, expectOk as boolean)
    t = CreateObject("roTimespan")
    result = StrictJsonParse(text)
    ms = t.TotalMilliseconds()
    check(name + " (" + stri(ms) + " ms)", result.ok = expectOk and ms < maxMs)
end sub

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
    nines = string(19, "9")
    check("whole at 20 characters", StrictJsonIsWholeNumber({ kind: "number", text: "-" + nines }) and StrictJsonIsWholeNumber({ kind: "number", text: nines + "9" }))
    check("not whole at 21 characters", not StrictJsonIsWholeNumber({ kind: "number", text: nines + "99" }) and not StrictJsonIsWholeNumber({ kind: "number", text: "-" + nines + "9" }))
    hugeNumber = { kind: "number", text: string(200000, "9") }
    t0 = CreateObject("roTimespan")
    hugeWhole = StrictJsonIsWholeNumber(hugeNumber)
    hugeMs = t0.TotalMilliseconds()
    print "INFO huge-whole-number: len=200000 ms=" + hugeMs.toStr()
    check("a 200,000-digit integer is refused on length, not scanned", not hugeWhole and hugeMs < 40000)
    check("a 200,000-digit negative integer is refused on length", not StrictJsonIsWholeNumber({ kind: "number", text: "-" + string(200000, "9") }))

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

    ' Accessors never crash on a value of another kind (strings and booleans are stored bare).
    r = StrictJsonParse(jq("{`s`:`text`,`b`:true,`a`:[1],`z`:null,`n`:5}"))
    check("get on a string is invalid", StrictJsonGet(StrictJsonGet(r.value, "s"), "x") = invalid)
    check("get on a boolean is invalid", StrictJsonGet(StrictJsonGet(r.value, "b"), "x") = invalid)
    check("get on an array is invalid", StrictJsonGet(StrictJsonGet(r.value, "a"), "x") = invalid)
    check("get on null is invalid", StrictJsonGet(StrictJsonGet(r.value, "z"), "x") = invalid)
    check("get on invalid is invalid", StrictJsonGet(invalid, "x") = invalid)
    check("whole on a string is false", not StrictJsonIsWholeNumber(StrictJsonGet(r.value, "s")))
    check("whole on a boolean is false", not StrictJsonIsWholeNumber(StrictJsonGet(r.value, "b")))
    check("whole on an array is false", not StrictJsonIsWholeNumber(StrictJsonGet(r.value, "a")))
    check("whole on null is false", not StrictJsonIsWholeNumber(StrictJsonGet(r.value, "z")))
    check("whole on invalid is false", not StrictJsonIsWholeNumber(invalid))
    check("kind of each value", StrictJsonKind(StrictJsonGet(r.value, "s")) = "string" and StrictJsonKind(StrictJsonGet(r.value, "b")) = "boolean" and StrictJsonKind(StrictJsonGet(r.value, "a")) = "array" and StrictJsonKind(StrictJsonGet(r.value, "z")) = "null" and StrictJsonKind(StrictJsonGet(r.value, "n")) = "number" and StrictJsonKind(r.value) = "object" and StrictJsonKind(invalid) = "unknown")

    ' Escapes and surrogates are refused for the right reason.
    check("lone high surrogate escape", rejectsWith("`\ud800`", "A string holds an unpaired surrogate"))
    check("lone low surrogate escape", rejectsWith("`\udc00`", "A string holds an unpaired surrogate"))
    check("high surrogate then a plain escape", rejectsWith("`\ud800\u0041`", "A string holds an unpaired surrogate"))
    check("high surrogate then a letter", rejectsWith("`\ud800A`", "A string holds an unpaired surrogate"))
    check("high surrogate then a high surrogate", rejectsWith("`\ud800\ud800`", "A string holds an unpaired surrogate"))
    check("a pair then a lone low", rejectsWith("`\ud83d\ude00\ude00`", "A string holds an unpaired surrogate"))
    check("a pair is one valid string", accepts("`\ud83d\ude00`") and accepts("`a\ud83d\ude00b`"))
    check("short unicode escape", rejectsWith("`\u12`", "A string has a bad " + Chr(92) + "u escape"))
    check("bad escape letter", rejectsWith("`\x`", "A string has a bad escape"))
    check("unicode zero escape", rejectsWith("`\u0000`", "A string holds a control character"))
    check("raw tab reason", rejectsWith(Chr(34) + Chr(9) + Chr(34), "A string holds a control character"))
    check("unclosed string reason", rejectsWith("`abc", "A string is not closed"))
    check("escape at the end", rejectsWith("`abc\", "A string has a bad escape") or rejectsWith("`abc\", "A string is not closed"))

    ' Size limits.
    edge = Chr(34) + repeatText("a", StrictJsonMaxBytes() - 2) + Chr(34)
    check("exactly the size limit is accepted", len(edge) = StrictJsonMaxBytes() and StrictJsonParse(edge).ok)
    check("one over the size limit is refused", rejectsWith(edge + " ", "The file is over 256 KiB"))
    check("sized parse refuses by byte count", StrictJsonParseSized("{}", StrictJsonMaxBytes() + 1).ok = false)
    check("sized parse accepts within the byte count", StrictJsonParseSized("{}", 2).ok)
    check("sized parse refuses a negative byte count", StrictJsonParseSized("{}", -1).ok = false)
    check("sized parse refuses a byte count below the character count", StrictJsonParseSized("{}", 1).ok = false)
    check("a string of nothing but escapes past the piece cap is refused", rejectsWith(Chr(34) + repeatText(Chr(92) + "n", StrictJsonMaxStringPieces() + 5) + Chr(34), "A string has too many escapes"))
    check("kind of a malformed value is unknown", StrictJsonKind({ kind: 5 }) = "unknown" and StrictJsonKind({ kind: invalid }) = "unknown" and StrictJsonKind({ ok: true, value: {} }) = "unknown")
    check("get and whole tolerate a malformed value", StrictJsonGet({ kind: 5 }, "x") = invalid and not StrictJsonIsWholeNumber({ kind: "number", text: 5 }))

    ' The value budget.
    ok20000 = "[" + repeatText("0,", StrictJsonMaxValues() - 2) + "0]"
    check("exactly the value cap is accepted", StrictJsonParse(ok20000).ok)
    over = "[" + repeatText("0,", StrictJsonMaxValues() - 1) + "0]"
    check("one over the value cap is refused", rejectsWith(over, "The file has too many values"))

    ' Worst cases within the size limit finish in a sane time. The interpreter is slow and a CI runner is shared, so the
    ' limits are generous (a super-linear blow-up takes minutes, not seconds): they only catch that.
    if onDevice()
        print "INFO skipped on a device: the four large text-parser timings (mid() is O(i) there; a device reads rules from bytes)"
    else
        timed("a 200,000 character string without escapes", Chr(34) + repeatText("a", 200000) + Chr(34), 40000, true)
        timed("a 20,000 escape string", Chr(34) + repeatText(Chr(92) + "n", 20000) + Chr(34), 40000, true)
        timed("a 100,000 character member name is refused quickly", "{" + Chr(34) + repeatText("a", 100000) + Chr(34) + ":1}", 40000, false)
    end if
    check("a member name of exactly the cap is accepted", accepts("{" + Chr(34) + repeatText("a", StrictJsonMaxNameChars()) + Chr(34) + ":1}"))
    check("a member name one over the cap is refused", rejectsWith("{" + Chr(34) + repeatText("a", StrictJsonMaxNameChars() + 1) + Chr(34) + ":1}", "A member name is too long"))
    if not onDevice()
        timed("a long member name made of escapes is refused quickly", "{" + Chr(34) + repeatText(Chr(92) + "u0041", 15000) + Chr(34) + ":1}", 40000, false)
    end if

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
