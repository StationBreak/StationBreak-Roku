' Headless test for src/source/core/RulesTiming.bs. Values are made with the strict JSON reader; a backtick stands for
' a double quote. The messages are the TypeScript's (decode.ts and types.ts), compared case-exactly.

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

function ParseTiming(text as string) as object
    r = StrictJsonParse(jq(text))
    check("the reader accepts " + text, r.ok)
    return RulesTimingOf(r.value)
end function

function bad(text as string, reason as string) as boolean
    r = ParseTiming(text)
    return r.ok = false and same(r.reason, reason)
end function

function isMissing(x as dynamic) as boolean
    return type(x) = "Invalid"
end function

sub main()
    m.total = 0
    m.failed = 0
    day = "`broadcastDay`:{`utcOffsetMinutes`:60}"

    ' ---- the minimum file and its defaults ----
    r = ParseTiming("{" + day + "}")
    check("minimum timing is ok", r.ok)
    t = r.value
    check("absent fields are invalid", isMissing(t.blockLength) and isMissing(t.alignToGrid) and isMissing(t.epochHours) and isMissing(t.graceHours) and isMissing(t.gridMinutes) and isMissing(t.minRuntimeSeconds))
    check("the day has its offset", t.broadcastDay.utcOffsetMinutes = 60 and isMissing(t.broadcastDay.start))
    check("no extras", t.extras.count() = 0 and t.broadcastDay.extras.count() = 0)
    check("default start", same(RulesEffectiveStart(t.broadcastDay), "06:00"))
    check("default block length", RulesEffectiveBlockLength(t) = 1)
    check("default align", RulesEffectiveAlignToGrid(t) = true)
    check("default epoch hours", RulesEffectiveEpochHours(t) = 24)
    check("default grace hours", RulesEffectiveGraceHours(t) = 6)
    check("default min runtime", RulesEffectiveMinRuntimeSeconds(t) = 60)
    check("default grid minutes", RulesEffectiveGridMinutes(t) = 30)

    ' ---- everything set ----
    r = ParseTiming("{`blockLength`:3,`alignToGrid`:false,`epochHours`:12,`graceHours`:0,`gridMinutes`:15,`minRuntimeSeconds`:120,`broadcastDay`:{`utcOffsetMinutes`:-300,`start`:`04:30`}}")
    check("full timing is ok", r.ok)
    t = r.value
    check("full values", t.blockLength = 3 and t.alignToGrid = false and t.epochHours = 12 and t.graceHours = 0 and t.gridMinutes = 15 and t.minRuntimeSeconds = 120)
    check("full day", t.broadcastDay.utcOffsetMinutes = -300 and same(t.broadcastDay.start, "04:30"))
    check("explicit values override defaults", RulesEffectiveBlockLength(t) = 3 and RulesEffectiveAlignToGrid(t) = false and RulesEffectiveEpochHours(t) = 12 and RulesEffectiveGraceHours(t) = 0 and RulesEffectiveMinRuntimeSeconds(t) = 120 and RulesEffectiveGridMinutes(t) = 15 and same(RulesEffectiveStart(t.broadcastDay), "04:30"))

    ' ---- edges that are accepted ----
    for each ok in [
        "{`blockLength`:1," + day + "}", "{`blockLength`:100," + day + "}",
        "{`graceHours`:48," + day + "}", "{`minRuntimeSeconds`:1," + day + "}", "{`minRuntimeSeconds`:3600," + day + "}",
        "{`epochHours`:1," + day + "}", "{`epochHours`:2," + day + "}", "{`epochHours`:3," + day + "}", "{`epochHours`:4," + day + "}", "{`epochHours`:6," + day + "}", "{`epochHours`:8," + day + "}", "{`epochHours`:24," + day + "}",
        "{`gridMinutes`:60,`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`00:00`}}", "{`gridMinutes`:60,`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`23:00`}}",
        "{`broadcastDay`:{`utcOffsetMinutes`:-720}}", "{`broadcastDay`:{`utcOffsetMinutes`:840}}", "{`broadcastDay`:{`utcOffsetMinutes`:0}}", "{`broadcastDay`:{`utcOffsetMinutes`:-15}}", "{`broadcastDay`:{`utcOffsetMinutes`:345}}"
    ]
        check("accepts " + ok, ParseTiming(ok).ok)
    end for

    ' ---- the messages, one by one ----
    check("timing not an object", bad("[]", "timing must be an object") and bad("5", "timing must be an object"))
    check("missing broadcastDay", bad("{}", "timing.broadcastDay is missing"))
    check("broadcastDay not an object", bad("{`broadcastDay`:3}", "timing.broadcastDay must be an object"))
    check("broadcastDay null", bad("{`broadcastDay`:null}", "timing.broadcastDay must be an object"))
    check("missing offset", bad("{`broadcastDay`:{}}", "timing.broadcastDay.utcOffsetMinutes is missing"))
    check("offset not a number", bad("{`broadcastDay`:{`utcOffsetMinutes`:`1`}}", "timing.broadcastDay.utcOffsetMinutes must be a whole number"))
    check("offset fraction", bad("{`broadcastDay`:{`utcOffsetMinutes`:1.5}}", "timing.broadcastDay.utcOffsetMinutes must be a whole number"))
    check("offset below", bad("{`broadcastDay`:{`utcOffsetMinutes`:-721}}", "timing.broadcastDay.utcOffsetMinutes must be from -720 to 840"))
    check("offset above", bad("{`broadcastDay`:{`utcOffsetMinutes`:841}}", "timing.broadcastDay.utcOffsetMinutes must be from -720 to 840"))
    check("offset not a multiple of 15", bad("{`broadcastDay`:{`utcOffsetMinutes`:10}}", "timing.broadcastDay.utcOffsetMinutes must be a multiple of 15"))
    check("negative offset not a multiple of 15", bad("{`broadcastDay`:{`utcOffsetMinutes`:-1}}", "timing.broadcastDay.utcOffsetMinutes must be a multiple of 15"))
    check("start not a string", bad("{`broadcastDay`:{`utcOffsetMinutes`:0,`start`:6}}", "timing.broadcastDay.start must be a string"))
    check("start null", bad("{`broadcastDay`:{`utcOffsetMinutes`:0,`start`:null}}", "timing.broadcastDay.start must be a string"))
    for each s in ["6:00", "06:15", "24:00", "06:00 ", "", "0600", "06:0", "ab:cd", "06:30:00"]
        check("start refused " + s, bad("{`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`" + s + "`}}", "timing.broadcastDay.start must be HH:MM on a half hour"))
    end for
    check("epochHours not a number", bad("{`epochHours`:`6`," + day + "}", "timing.epochHours must be a whole number"))
    check("epochHours off the list", bad("{`epochHours`:5," + day + "}", "timing.epochHours must be on the list") and bad("{`epochHours`:0," + day + "}", "timing.epochHours must be on the list") and bad("{`epochHours`:48," + day + "}", "timing.epochHours must be on the list"))
    check("gridMinutes not a number", bad("{`gridMinutes`:true," + day + "}", "timing.gridMinutes must be a whole number"))
    check("gridMinutes off the list", bad("{`gridMinutes`:20," + day + "}", "timing.gridMinutes must be 15, 30 or 60") and bad("{`gridMinutes`:0," + day + "}", "timing.gridMinutes must be 15, 30 or 60"))
    check("hourly grid needs an hour start", bad("{`gridMinutes`:60,`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`06:30`}}", "timing.broadcastDay.start must be on the hour when timing.gridMinutes is 60"))
    check("hourly grid with the default start is fine", ParseTiming("{`gridMinutes`:60," + day + "}").ok)
    check("a half-hour start is fine on a half-hour grid", ParseTiming("{`gridMinutes`:30,`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`06:30`}}").ok)
    check("blockLength below", bad("{`blockLength`:0," + day + "}", "timing.blockLength must be from 1 to 100"))
    check("blockLength above", bad("{`blockLength`:101," + day + "}", "timing.blockLength must be from 1 to 100"))
    check("blockLength not a number", bad("{`blockLength`:`3`," + day + "}", "timing.blockLength must be a whole number"))
    ' ---- a JSON null is a present value and fails the type check (it is not "absent") ----
    for each field in ["epochHours", "gridMinutes", "blockLength", "graceHours", "minRuntimeSeconds"]
        check("null " + field, bad("{`" + field + "`:null," + day + "}", "timing." + field + " must be a whole number"))
    end for
    check("null offset", bad("{`broadcastDay`:{`utcOffsetMinutes`:null}}", "timing.broadcastDay.utcOffsetMinutes must be a whole number"))
    check("offset overflow", bad("{`broadcastDay`:{`utcOffsetMinutes`:4294967296}}", "timing.broadcastDay.utcOffsetMinutes must be a whole number"))
    check("offset minus zero", bad("{`broadcastDay`:{`utcOffsetMinutes`:-0}}", "timing.broadcastDay.utcOffsetMinutes must be a whole number"))
    check("blockLength minus zero", bad("{`blockLength`:-0," + day + "}", "timing.blockLength must be a whole number"))

    check("alignToGrid not a boolean", bad("{`alignToGrid`:1," + day + "}", "timing.alignToGrid must be true or false") and bad("{`alignToGrid`:null," + day + "}", "timing.alignToGrid must be true or false"))
    check("graceHours below", bad("{`graceHours`:-1," + day + "}", "timing.graceHours must be from 0 to 48"))
    check("graceHours above", bad("{`graceHours`:49," + day + "}", "timing.graceHours must be from 0 to 48"))
    check("minRuntimeSeconds below", bad("{`minRuntimeSeconds`:0," + day + "}", "timing.minRuntimeSeconds must be from 1 to 3600"))
    check("minRuntimeSeconds above", bad("{`minRuntimeSeconds`:3601," + day + "}", "timing.minRuntimeSeconds must be from 1 to 3600"))

    ' ---- the first problem is the one reported (the TypeScript's order) ----
    check("order: epochHours before gridMinutes before broadcastDay", bad("{`blockLength`:0,`graceHours`:99,`epochHours`:5,`gridMinutes`:20}", "timing.epochHours must be on the list"))
    check("order: gridMinutes before broadcastDay", bad("{`gridMinutes`:20}", "timing.gridMinutes must be 15, 30 or 60"))
    check("order: broadcastDay before blockLength", bad("{`blockLength`:0,`broadcastDay`:{}}", "timing.broadcastDay.utcOffsetMinutes is missing"))
    check("order: the hourly start before blockLength", bad("{`gridMinutes`:60,`blockLength`:0,`broadcastDay`:{`utcOffsetMinutes`:0,`start`:`06:30`}}", "timing.broadcastDay.start must be on the hour when timing.gridMinutes is 60"))
    check("order: blockLength before alignToGrid", bad("{`blockLength`:0,`alignToGrid`:1," + day + "}", "timing.blockLength must be from 1 to 100"))
    check("order: alignToGrid before graceHours", bad("{`alignToGrid`:1,`graceHours`:99," + day + "}", "timing.alignToGrid must be true or false"))
    check("order: graceHours before minRuntimeSeconds", bad("{`graceHours`:99,`minRuntimeSeconds`:0," + day + "}", "timing.graceHours must be from 0 to 48"))
    check("order: a bad offset before a bad start", bad("{`broadcastDay`:{`utcOffsetMinutes`:7,`start`:`x`}}", "timing.broadcastDay.utcOffsetMinutes must be a multiple of 15"))

    ' ---- extras ----
    r = ParseTiming("{`note`:`x`,`Seed`:1," + day + ",`zzz`:[1]}")
    check("extras are kept in order", r.ok and r.value.extras.count() = 3 and same(r.value.extras[0].name, "note") and same(r.value.extras[1].name, "Seed") and same(r.value.extras[2].name, "zzz"))
    check("a case-different known name is an extra, not the field", r.ok and isMissing(r.value.blockLength))
    r = ParseTiming("{`BlockLength`:5," + day + "}")
    check("BlockLength (wrong case) is an extra and does not set blockLength", r.ok and isMissing(r.value.blockLength) and r.value.extras.count() = 1 and same(r.value.extras[0].name, "BlockLength"))
    r = ParseTiming("{" + "`broadcastDay`:{`utcOffsetMinutes`:0,`label`:`x`,`Start`:`07:00`}}")
    check("broadcastDay extras kept and Start is not start", r.ok and r.value.broadcastDay.extras.count() = 2 and isMissing(r.value.broadcastDay.start))

    ' ---- the check functions directly (the messages a parsed file cannot reach) ----
    d = { utcOffsetMinutes: 0, start: invalid, extras: [] }
    check("checkBroadcastDay ok", same(RulesCheckBroadcastDay(d), ""))
    d.utcOffsetMinutes = 841
    check("checkBroadcastDay offset high", same(RulesCheckBroadcastDay(d), "The offset is out of range"))
    d.utcOffsetMinutes = -721
    check("checkBroadcastDay offset low", same(RulesCheckBroadcastDay(d), "The offset is out of range"))
    d.utcOffsetMinutes = 7
    check("checkBroadcastDay step", same(RulesCheckBroadcastDay(d), "The offset is a multiple of 15 minutes"))
    d.utcOffsetMinutes = 0
    d.start = "6:00"
    check("checkBroadcastDay start", same(RulesCheckBroadcastDay(d), "The start is HH:MM on a half hour"))
    d.start = "06:00"
    d.extras = [{ name: "start", value: 1 }]
    check("checkBroadcastDay extras reuse", same(RulesCheckBroadcastDay(d), "An unknown field cannot reuse the known field name 'start'"))
    d.extras = [{ name: "Start", value: 1 }]
    check("checkBroadcastDay extras reuse is case-exact", same(RulesCheckBroadcastDay(d), ""))
    base = { blockLength: invalid, alignToGrid: invalid, epochHours: invalid, graceHours: invalid, gridMinutes: invalid, minRuntimeSeconds: invalid, broadcastDay: { utcOffsetMinutes: 0, start: invalid, extras: [] }, extras: [] }
    check("checkTiming ok", same(RulesCheckTiming(base), ""))
    base.blockLength = 0
    check("checkTiming block", same(RulesCheckTiming(base), "A block is 1 to 100 items"))
    base.blockLength = 101
    check("checkTiming block high", same(RulesCheckTiming(base), "A block is 1 to 100 items"))
    base.blockLength = invalid
    base.epochHours = 5
    check("checkTiming epoch", same(RulesCheckTiming(base), "An epoch length must divide 24"))
    base.epochHours = invalid
    base.graceHours = 49
    check("checkTiming grace", same(RulesCheckTiming(base), "Grace is 0 to 48 hours"))
    base.graceHours = -1
    check("checkTiming grace low", same(RulesCheckTiming(base), "Grace is 0 to 48 hours"))
    base.graceHours = invalid
    base.minRuntimeSeconds = 0
    check("checkTiming runtime", same(RulesCheckTiming(base), "The minimum runtime is 1 to 3600 seconds"))
    base.minRuntimeSeconds = 3601
    check("checkTiming runtime high", same(RulesCheckTiming(base), "The minimum runtime is 1 to 3600 seconds"))
    base.minRuntimeSeconds = invalid
    base.gridMinutes = 20
    check("checkTiming grid", same(RulesCheckTiming(base), "The grid is 15, 30 or 60 minutes"))
    base.gridMinutes = 60
    base.broadcastDay.start = "06:30"
    check("checkTiming hourly start", same(RulesCheckTiming(base), "With an hourly grid the day starts on the hour"))
    base.broadcastDay.start = "07:00"
    check("checkTiming hourly start fine", same(RulesCheckTiming(base), ""))
    base.gridMinutes = invalid
    base.extras = [{ name: "gridMinutes", value: 1 }]
    check("checkTiming extras reuse", same(RulesCheckTiming(base), "An unknown field cannot reuse the known field name 'gridMinutes'"))
    ' ---- the order of the checks inside checkTiming, with two faults at once ----
    two = { blockLength: invalid, alignToGrid: invalid, epochHours: invalid, graceHours: invalid, gridMinutes: invalid, minRuntimeSeconds: invalid, broadcastDay: { utcOffsetMinutes: 0, start: invalid, extras: [] }, extras: [] }
    two.blockLength = 0
    two.epochHours = 5
    check("order: block before epoch", same(RulesCheckTiming(two), "A block is 1 to 100 items"))
    two.blockLength = invalid
    two.graceHours = 49
    check("order: epoch before grace", same(RulesCheckTiming(two), "An epoch length must divide 24"))
    two.epochHours = invalid
    two.minRuntimeSeconds = 0
    check("order: grace before runtime", same(RulesCheckTiming(two), "Grace is 0 to 48 hours"))
    two.graceHours = invalid
    two.gridMinutes = 20
    check("order: runtime before grid", same(RulesCheckTiming(two), "The minimum runtime is 1 to 3600 seconds"))
    two.minRuntimeSeconds = invalid
    two.gridMinutes = 20
    two.broadcastDay.start = "06:30"
    check("order: grid before the hourly start", same(RulesCheckTiming(two), "The grid is 15, 30 or 60 minutes"))
    two.gridMinutes = 60
    two.extras = [{ name: "blockLength", value: 1 }]
    check("order: the hourly start before extras", same(RulesCheckTiming(two), "With an hourly grid the day starts on the hour"))
    two.broadcastDay.extras = [{ name: "start", value: 1 }]
    two.broadcastDay.start = "06:30"
    check("order: the day's own check comes first", same(RulesCheckTiming(two), "An unknown field cannot reuse the known field name 'start'"))
    check("number in list", RulesNumberIn(5, [1, 5]) and not RulesNumberIn(2, [1, 5]) and not RulesNumberIn(1, []))

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
