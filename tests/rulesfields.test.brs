' Headless test for src/source/core/RulesFields.bs. Values are made with the strict JSON reader, so the tests also
' check that the helpers agree with the value representation it produces. A backtick stands for a double quote.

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

' The strict reader's value for the JSON text.
function V(text as string) as dynamic
    r = StrictJsonParse(jq(text))
    ' A test input that the reader refuses would make a "refuses" check below pass for the wrong reason.
    check("the reader accepts " + text, r.ok)
    return r.value
end function

function badWith(result as object, reason as string) as boolean
    return result.ok = false and same(result.reason, reason)
end function

sub main()
    m.total = 0
    m.failed = 0

    ' ---- shown ----
    check("shown plain", same(RulesShown("Abc_09-z"), "Abc_09-z"))
    check("shown empty", same(RulesShown(""), ""))
    check("shown at the limit", same(RulesShown(String(32, "a")), String(32, "a")))
    check("shown over the limit", same(RulesShown(String(33, "a")), "(odd name)"))
    for each odd in [" ", "a b", "a.b", "a/b", "@", "[", "`", "{", "~", "/", ":", Chr(233), Chr(1040), Chr(8238), "a" + Chr(0 + 127)]
        check("shown odd " + stri(asc(odd)), same(RulesShown(odd), "(odd name)"))
    end for
    check("shown boundaries of the letter ranges", same(RulesShown("AZaz09"), "AZaz09") and same(RulesShown("@"), "(odd name)") and same(RulesShown("{"), "(odd name)") and same(RulesShown("/"), "(odd name)") and same(RulesShown(":"), "(odd name)"))

    ' ---- asNumber / asObject ----
    check("asNumber of a number", RulesAsNumber(V("12")) <> invalid)
    check("asNumber of a string", RulesAsNumber(V("`x`")) = invalid)
    check("asNumber of an object", RulesAsNumber(V("{}")) = invalid)
    check("asNumber of an array", RulesAsNumber(V("[1]")) = invalid)
    check("asNumber of null", RulesAsNumber(V("null")) = invalid)
    check("asNumber of a boolean", RulesAsNumber(V("true")) = invalid)
    check("asNumber of invalid", RulesAsNumber(invalid) = invalid)
    check("asObject of an object", RulesAsObject(V("{}")) <> invalid)
    check("asObject of an array", RulesAsObject(V("[]")) = invalid)
    check("asObject of a number", RulesAsObject(V("1")) = invalid)
    check("asObject of a string", RulesAsObject(V("`x`")) = invalid)
    check("asObject of null", RulesAsObject(V("null")) = invalid)

    ' ---- required ----
    o = V("{`a`:1,`B`:2}")
    check("required present", RulesRequired(o, "a", "").ok)
    check("required value", StrictJsonGet(RulesRequired(o, "a", "").value, "x") = invalid)
    check("required is case-exact", badWith(RulesRequired(o, "b", ""), "b is missing"))
    check("required other case", RulesRequired(o, "B", "").ok)
    check("required missing top level", badWith(RulesRequired(o, "zz", ""), "zz is missing"))
    check("required missing with a path", badWith(RulesRequired(o, "zz", "timing"), "timing.zz is missing"))
    check("required null member is present", RulesRequired(V("{`a`:null}"), "a", "").ok)

    ' ---- string / boolean ----
    check("string ok", RulesString(V("`hi`"), "p").ok and same(RulesString(V("`hi`"), "p").value, "hi"))
    check("string empty is a string", RulesString(V("``"), "p").ok)
    check("string of a number", badWith(RulesString(V("1"), "p"), "p must be a string"))
    check("string of null", badWith(RulesString(V("null"), "p"), "p must be a string"))
    check("string of an array", badWith(RulesString(V("[]"), "x.y"), "x.y must be a string"))
    check("boolean true", RulesBoolean(V("true"), "p").ok and RulesBoolean(V("true"), "p").value = true)
    check("boolean false", RulesBoolean(V("false"), "p").ok and RulesBoolean(V("false"), "p").value = false)
    check("boolean of a string", badWith(RulesBoolean(V("`true`"), "p"), "p must be true or false"))
    check("boolean of a number", badWith(RulesBoolean(V("1"), "p"), "p must be true or false"))
    check("boolean of null", badWith(RulesBoolean(V("null"), "p"), "p must be true or false"))

    ' ---- int ----
    for each pair in [["0", 0], ["7", 7], ["-7", -7], ["2147483647", 2147483647], ["-2147483648", -2147483648], ["1000000000", 1000000000], ["-1", -1], ["10", 10]]
        r = RulesInt(V(pair[0]), "p")
        check("int " + pair[0], r.ok and r.value = pair[1])
    end for
    for each bad in ["2147483648", "-2147483649", "9999999999", "10000000000", "99999999999999999999", "-99999999999999999999", "1.5", "1.0", "1e2", "-0", "0.0", "1E2"]
        check("int refuses " + bad, badWith(RulesInt(V(bad), "p"), "p must be a whole number"))
    end for
    for each notNumber in ["`5`", "true", "null", "[]", "{}"]
        check("int refuses a non-number " + notNumber, badWith(RulesInt(V(notNumber), "q.r"), "q.r must be a whole number"))
    end for
    check("int result is an integer", type(RulesInt(V("12"), "p").value) = "roInt" or type(RulesInt(V("12"), "p").value) = "Integer")

    ' ---- ranged ----
    check("ranged inside", RulesRanged(V("5"), "p", 1, 10).ok and RulesRanged(V("5"), "p", 1, 10).value = 5)
    check("ranged low edge", RulesRanged(V("1"), "p", 1, 10).ok)
    check("ranged high edge", RulesRanged(V("10"), "p", 1, 10).ok)
    check("ranged below", badWith(RulesRanged(V("0"), "p", 1, 10), "p must be from 1 to 10"))
    check("ranged above", badWith(RulesRanged(V("11"), "p", 1, 10), "p must be from 1 to 10"))
    check("ranged negative bounds", RulesRanged(V("-720"), "p", -720, 840).ok and badWith(RulesRanged(V("-721"), "p", -720, 840), "p must be from -720 to 840"))
    check("ranged passes the int message on", badWith(RulesRanged(V("1.5"), "p", 1, 10), "p must be a whole number"))
    check("ranged of a string", badWith(RulesRanged(V("`5`"), "p", 1, 10), "p must be a whole number"))

    ' ---- name ----
    check("name ok", RulesName(V("`abc`"), "n", 5).ok and same(RulesName(V("`abc`"), "n", 5).value, "abc"))
    check("name at the limit", RulesName(V("`abcde`"), "n", 5).ok)
    check("name too long", badWith(RulesName(V("`abcdef`"), "n", 5), "n must be 1 to 5 characters"))
    check("name empty", badWith(RulesName(V("``"), "n", 5), "n must be 1 to 5 characters"))
    check("name of a number", badWith(RulesName(V("5"), "n", 5), "n must be a string"))
    check("name counts code points not bytes", RulesName(V("`" + Chr(233) + Chr(233) + Chr(233) + "`"), "n", 3).ok)

    ' ---- extras ----
    known = ["a", "b"]
    e = RulesExtras(V("{`a`:1,`x`:2,`B`:3,`y`:`t`}"), known)
    check("extras keeps unknown names in order", e.count() = 3 and same(e[0].name, "x") and same(e[1].name, "B") and same(e[2].name, "y"))
    check("extras keeps the values", StrictJsonKind(e[0].value) = "number" and same(e[2].value, "t"))
    check("extras is case-exact: B is not b", same(e[1].name, "B"))
    check("extras of nothing", RulesExtras(V("{}"), known).count() = 0)
    check("extras when all are known", RulesExtras(V("{`a`:1,`b`:2}"), known).count() = 0)
    check("extras of a value that is not an object is empty", RulesExtras(invalid, known).count() = 0 and RulesExtras("x", known).count() = 0 and RulesExtras([1], known).count() = 0)
    check("extras does not fail on a known-name reuse itself", RulesExtras(V("{`A`:1}"), known).count() = 1)

    ' ---- read failures are not check failures ----
    check("a read failure carries check = false", RulesInt(V("`x`"), "p").check = false and RulesRequired(V("{}"), "a", "").check = false and RulesString(V("1"), "p").check = false)
    check("RulesCheckBad marks a check failure", RulesCheckBad("m").ok = false and same(RulesCheckBad("m").reason, "m") and RulesCheckBad("m").check = true)
    check("RulesFieldBad marks a read failure", RulesFieldBad("m").ok = false and RulesFieldBad("m").check = false)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
