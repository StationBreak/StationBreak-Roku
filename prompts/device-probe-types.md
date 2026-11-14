Edit ONLY tests/deviceprobe.test.brs. Use search/replace edits. Change nothing that is already there; only add lines.

Inside `sub main()`, just before the line `print "DONE probe"`, add probes of how the device names boxed values. Use the existing `say(label, value)` helper. Add exactly these lines:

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

Also in `sub say`, the `shown = value.toStr()` branch: extend its condition so that "roInteger" is included next to "roInt" (add ` or t = "roInteger"` right after `t = "roInt"`).
