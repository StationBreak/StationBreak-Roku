' Device probe (synthetic values only): prints how the device sees the building blocks the Jellyfin parsers rely on, one line each.
' Run on a Roku with scripts/device-test.js deviceprobe.test.brs jellyfin/JfAddress jellyfin/JfAuth jellyfin/JfErrors. Not part of the
' headless suite.

function probeResp(status as integer, body as dynamic) as object
    return { status: status, headers: {}, body: body }
end function

sub say(label as string, value as dynamic)
    t = type(value)
    shown = "?"
    if t = "Boolean" or t = "roBoolean"
        if value
            shown = "true"
        else
            shown = "false"
        end if
    else if t = "Integer" or t = "roInt" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger" or t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble"
        shown = value.toStr()
    else if t = "String" or t = "roString"
        shown = chr(34) + value + chr(34)
    else if t = "roInvalid" or t = "Invalid"
        shown = "invalid"
    end if
    print "PROBE " + label + " type=" + t + " value=" + shown
end sub

sub main()
    r = probeResp(204, "")
    say("aa int", r.status)
    say("aa string", r.body)
    say("JfIsWhole(aa int)", JfIsWhole(r.status))
    say("JfIsText(aa string)", JfIsText(r.body))
    say("JfIsText(literal)", JfIsText("x"))
    say("JfSame(a,a)", JfSame("abc", "abc"))
    say("JfSame(a,A)", JfSame("abc", "aBc"))
    kinds = JfErrorKinds()
    say("kinds count", kinds.count())
    say("kinds[0]", kinds[0])
    f = JfFail("ServerError")
    say("JfFail(ServerError).reason", f.reason)
    say("JfFail.ok", f.ok)
    b = JfBodyOf(r, false, 100)
    say("JfBodyOf(204).ok", b.ok)
    say("JfBodyOf(204).reason", b.reason)
    b2 = JfBodyOf(probeResp(200, "{}"), false, 100)
    say("JfBodyOf(200).ok", b2.ok)
    say("JfBodyOf(200).reason", b2.reason)
    say("JfBodyOf(200).value", b2.value)
    say("resp.tooLarge", r.tooLarge)
    say("resp.bodyBytes", r.bodyBytes)
    say("JfWholeIn(5,0,9)", JfWholeIn(5, 0, 9))
    p = JfParsePort("18096")
    say("JfParsePort(18096)", p)
    s = JfSplitHostAndPort("192.168.1.20:18096")
    say("split type", s)
    if type(s) = "roAssociativeArray"
        say("split.host", s.host)
        say("split.port", s.port)
    end if
    a = JfParseAddress("http://192.168.1.20:18096")
    say("JfParseAddress(port).ok", a.ok)
    say("JfParseAddress(port).reason", a.reason)
    a2 = JfParseAddress("192.168.1.20")
    say("JfParseAddress(bare).ok", a2.ok)
    vals = { f: 1.5, d: 2.5#, li: 3000000000&, b: true, s: "x", n: invalid, arr: [7, 1.5, true, "y"] }
    say("aa float", vals.f)
    say("aa double", vals.d)
    say("aa longinteger", vals.li)
    say("aa boolean", vals.b)
    say("aa string", vals.s)
    say("aa invalid", vals.n)
    say("aa missing", vals.nothere)
    say("array int", vals.arr[0])
    say("array float", vals.arr[1])
    say("array boolean", vals.arr[2])
    say("array string", vals.arr[3])
    say("literal float", 1.5)
    say("literal longinteger", 3000000000&)
    say("val()", val("18096"))
    say("val(,10)", val("18096", 10))
    say("int(val())", int(val("18096")))
    parsed = ParseJson("{""a"":1,""b"":1.5,""c"":3000000000,""d"":true,""e"":""s""}")
    say("json int", parsed.a)
    say("json float", parsed.b)
    say("json big int", parsed.c)
    say("json boolean", parsed.d)
    say("json string", parsed.e)
    print "DONE probe"
end sub
