' Headless test for src/source/core/RulesOrdering.bs. Values are made with the strict JSON reader; a backtick stands for
' a double quote. Messages are the TypeScript's (decode.ts and types.ts), compared case-exactly.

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

function newAcc() as object
    return { reason: invalid }
end function

function absent(x as dynamic) as boolean
    return type(x) = "Invalid"
end function

function ReadOrdering(text as string, version as integer, acc as object) as object
    parsed = StrictJsonParse(jq(text))
    check("the reader accepts " + Left(text, 40), parsed.ok)
    return RulesOrderingOf(parsed.value, version, acc)
end function

function ReadFiller(text as string, version as integer, acc as object) as object
    parsed = StrictJsonParse(jq(text))
    check("the reader accepts " + Left(text, 40), parsed.ok)
    return RulesFillerOf(parsed.value, version, acc)
end function

function badOrdering(text as string, version as integer, reason as string) as boolean
    result = ReadOrdering(text, version, newAcc())
    return result.ok = false and same(result.reason, reason)
end function

function badFiller(text as string, version as integer, reason as string) as boolean
    result = ReadFiller(text, version, newAcc())
    return result.ok = false and same(result.reason, reason)
end function

sub main()
    m.total = 0
    m.failed = 0
    id = "`id`:`" + String(32, "a") + "`"

    ' ---- ordering modes by version ----
    for each mode in ["shuffle", "chronological", "randomInOrder"]
        for each version in [1, 2, 3]
            result = ReadOrdering("{`mode`:`" + mode + "`}", version, newAcc())
            check(mode + " is known in v" + stri(version), result.ok and same(result.value.mode, mode))
        end for
    end for
    for each mode in ["rotation", "inOrder"]
        acc = newAcc()
        result = ReadOrdering("{`mode`:`" + mode + "`}", 1, acc)
        check(mode + " is unknown in v1", result.ok and absent(result.value) and same(acc.reason, "ordering mode '" + mode + "' is not known to this version"))
        check(mode + " is known in v2 and v3", ReadOrdering("{`mode`:`" + mode + "`}", 2, newAcc()).ok and not absent(ReadOrdering("{`mode`:`" + mode + "`}", 2, newAcc()).value) and not absent(ReadOrdering("{`mode`:`" + mode + "`}", 3, newAcc()).value))
    end for
    acc = newAcc()
    result = ReadOrdering("{`mode`:`curated`}", 2, acc)
    check("curated is unknown in v2", result.ok and absent(result.value) and same(acc.reason, "ordering mode 'curated' is not known to this version"))
    check("curated is known in v3", same(ReadOrdering("{`mode`:`curated`}", 3, newAcc()).value.mode, "curated"))
    acc = newAcc()
    result = ReadOrdering("{`mode`:`bogus`}", 3, acc)
    check("an unknown mode is recorded and skipped", result.ok and absent(result.value) and same(acc.reason, "ordering mode 'bogus' is not known to this version"))
    acc = newAcc()
    ReadOrdering("{`mode`:`Shuffle`}", 3, acc)
    check("mode names are case-exact", same(acc.reason, "ordering mode 'Shuffle' is not known to this version"))
    acc = newAcc()
    ReadOrdering("{`mode`:`" + Chr(1044) + "`}", 3, acc)
    check("an odd mode name is not echoed", same(acc.reason, "ordering mode '(odd name)' is not known to this version"))

    ' ---- messages ----
    check("ordering not an object", badOrdering("[]", 3, "ordering must be an object") and badOrdering("null", 3, "ordering must be an object"))
    check("ordering without a mode", badOrdering("{}", 3, "ordering.mode is missing"))
    check("mode not a string", badOrdering("{`mode`:5}", 3, "ordering.mode must be a string") and badOrdering("{`mode`:null}", 3, "ordering.mode must be a string"))

    ' ---- caps (version 2 and later) ----
    result = ReadOrdering("{`mode`:`rotation`,`caps`:{`series`:2,`film`:4}}", 2, newAcc())
    check("caps ok", result.ok and result.value.caps.series = 2 and result.value.caps.film = 4)
    check("caps edges", ReadOrdering("{`mode`:`shuffle`,`caps`:{`series`:1,`film`:10}}", 2, newAcc()).ok)
    check("caps may be empty", ReadOrdering("{`mode`:`shuffle`,`caps`:{}}", 2, newAcc()).ok)
    result = ReadOrdering("{`mode`:`shuffle`,`caps`:{}}", 2, newAcc())
    check("empty caps have no values", absent(result.value.caps.series) and absent(result.value.caps.film))
    result = ReadOrdering("{`mode`:`shuffle`,`caps`:{`series`:2}}", 1, newAcc())
    check("in v1 caps is an unknown field", result.ok and absent(result.value.caps) and result.value.extras.count() = 1 and same(result.value.extras[0].name, "caps"))
    check("caps not an object", badOrdering("{`mode`:`shuffle`,`caps`:5}", 2, "ordering.caps must be an object") and badOrdering("{`mode`:`shuffle`,`caps`:null}", 3, "ordering.caps must be an object"))
    check("series below", badOrdering("{`mode`:`shuffle`,`caps`:{`series`:0}}", 2, "ordering.caps.series must be from 1 to 10"))
    check("series above", badOrdering("{`mode`:`shuffle`,`caps`:{`series`:11}}", 2, "ordering.caps.series must be from 1 to 10"))
    check("film below", badOrdering("{`mode`:`shuffle`,`caps`:{`film`:0}}", 2, "ordering.caps.film must be from 1 to 10"))
    check("film above", badOrdering("{`mode`:`shuffle`,`caps`:{`film`:11}}", 2, "ordering.caps.film must be from 1 to 10"))
    check("series is read before film", badOrdering("{`mode`:`shuffle`,`caps`:{`film`:0,`series`:0}}", 2, "ordering.caps.series must be from 1 to 10"))
    check("series not a number", badOrdering("{`mode`:`shuffle`,`caps`:{`series`:`2`}}", 2, "ordering.caps.series must be a whole number"))
    result = RulesOrderingCapsOf(StrictJsonParse(jq("{`series`:1,`note`:`x`,`Film`:2}")).value)
    check("caps extras kept, case-exact", result.ok and result.value.extras.count() = 2 and same(result.value.extras[0].name, "note") and same(result.value.extras[1].name, "Film") and absent(result.value.film))
    check("caps are read even for an unknown mode", badOrdering("{`mode`:`bogus`,`caps`:5}", 2, "ordering.caps must be an object"))
    acc = newAcc()
    result = ReadOrdering("{`mode`:`bogus`,`caps`:5}", 2, acc)
    check("a bad caps is the failure, though the mode was recorded", result.ok = false and not absent(acc.reason))

    ' ---- the version 3 tunables ----
    result = ReadOrdering("{`mode`:`curated`,`repeatGapMinutes`:90,`pairUpToMinutes`:20}", 3, newAcc())
    check("tunables ok", result.ok and result.value.repeatGapMinutes = 90 and result.value.pairUpToMinutes = 20)
    check("tunable edges", ReadOrdering("{`mode`:`curated`,`repeatGapMinutes`:0,`pairUpToMinutes`:1}", 3, newAcc()).ok and ReadOrdering("{`mode`:`curated`,`repeatGapMinutes`:1440,`pairUpToMinutes`:1440}", 3, newAcc()).ok)
    result = ReadOrdering("{`mode`:`shuffle`,`repeatGapMinutes`:90,`pairUpToMinutes`:20}", 3, newAcc())
    check("the tunables are checked and kept with any mode", result.ok and result.value.repeatGapMinutes = 90 and result.value.pairUpToMinutes = 20)
    result = ReadOrdering("{`mode`:`shuffle`,`repeatGapMinutes`:90,`pairUpToMinutes`:20}", 2, newAcc())
    check("in v2 the tunables are unknown fields", result.ok and absent(result.value.repeatGapMinutes) and absent(result.value.pairUpToMinutes) and result.value.extras.count() = 2)
    check("gap below", badOrdering("{`mode`:`curated`,`repeatGapMinutes`:-1}", 3, "ordering.repeatGapMinutes must be from 0 to 1440"))
    check("gap above", badOrdering("{`mode`:`curated`,`repeatGapMinutes`:1441}", 3, "ordering.repeatGapMinutes must be from 0 to 1440"))
    check("pair-up below", badOrdering("{`mode`:`curated`,`pairUpToMinutes`:0}", 3, "ordering.pairUpToMinutes must be from 1 to 1440"))
    check("pair-up above", badOrdering("{`mode`:`curated`,`pairUpToMinutes`:1441}", 3, "ordering.pairUpToMinutes must be from 1 to 1440"))
    check("gap is read before pair-up", badOrdering("{`mode`:`curated`,`pairUpToMinutes`:0,`repeatGapMinutes`:-1}", 3, "ordering.repeatGapMinutes must be from 0 to 1440"))
    check("caps are read before the tunables", badOrdering("{`mode`:`shuffle`,`repeatGapMinutes`:-1,`caps`:5}", 3, "ordering.caps must be an object"))
    check("gap not a number", badOrdering("{`mode`:`curated`,`repeatGapMinutes`:null}", 3, "ordering.repeatGapMinutes must be a whole number"))
    check("the curated order has no caps", badOrdering("{`mode`:`curated`,`caps`:{`series`:1}}", 3, "The curated order has no caps"))
    check("curated with empty caps still has caps", badOrdering("{`mode`:`curated`,`caps`:{}}", 3, "The curated order has no caps"))
    check("a bad tunable on an unknown mode still fails", badOrdering("{`mode`:`bogus`,`repeatGapMinutes`:-1}", 3, "ordering.repeatGapMinutes must be from 0 to 1440"))
    result = ReadOrdering("{`mode`:`shuffle`,`note`:1,`Mode`:2}", 3, newAcc())
    check("ordering extras kept, case-exact", result.ok and result.value.extras.count() = 2 and same(result.value.extras[0].name, "note") and same(result.value.extras[1].name, "Mode"))

    ' ---- ordering check function directly ----
    base = { mode: "shuffle", caps: invalid, repeatGapMinutes: invalid, pairUpToMinutes: invalid, extras: [] }
    check("check ordering ok", same(RulesCheckOrdering(base), ""))
    base.caps = { series: 0, film: invalid, extras: [] }
    check("check ordering checks the caps first", same(RulesCheckOrdering(base), "A series cap is 1 to 10"))
    base.caps = { series: invalid, film: 11, extras: [] }
    check("check caps film", same(RulesCheckOrdering(base), "A film cap is 1 to 10"))
    base.caps = { series: invalid, film: invalid, extras: [{ name: "series", value: 1 }] }
    check("check caps extras reuse", same(RulesCheckOrdering(base), "An unknown field cannot reuse the known field name 'series'"))
    base.caps = { series: invalid, film: invalid, extras: [] }
    base.extras = [{ name: "mode", value: 1 }]
    check("check ordering extras reuse mode", same(RulesCheckOrdering(base), "An unknown field cannot reuse the known field name 'mode'"))
    base.extras = [{ name: "caps", value: 1 }]
    check("check an extra named caps next to caps", same(RulesCheckOrdering(base), "An unknown field cannot reuse the known field name 'caps'"))
    base.caps = invalid
    check("check an extra named caps without caps is fine", same(RulesCheckOrdering(base), ""))
    base.extras = []
    base.mode = "curated"
    base.caps = { series: invalid, film: invalid, extras: [] }
    check("check curated caps", same(RulesCheckOrdering(base), "The curated order has no caps"))
    base.caps = invalid
    base.repeatGapMinutes = 1441
    check("check gap", same(RulesCheckOrdering(base), "The repeat gap is 0 to 1440 minutes"))
    base.repeatGapMinutes = -1
    check("check gap low", same(RulesCheckOrdering(base), "The repeat gap is 0 to 1440 minutes"))
    base.repeatGapMinutes = invalid
    base.pairUpToMinutes = 0
    check("check pair-up", same(RulesCheckOrdering(base), "The pair-up length is 1 to 1440 minutes"))
    base.pairUpToMinutes = 1441
    check("check pair-up high", same(RulesCheckOrdering(base), "The pair-up length is 1 to 1440 minutes"))
    base.pairUpToMinutes = 5
    base.extras = [{ name: "pairUpToMinutes", value: 1 }]
    check("check an extra named pairUpToMinutes next to it", same(RulesCheckOrdering(base), "An unknown field cannot reuse the known field name 'pairUpToMinutes'"))
    base.pairUpToMinutes = invalid
    base.repeatGapMinutes = 5
    base.extras = [{ name: "repeatGapMinutes", value: 1 }]
    check("check an extra named repeatGapMinutes next to it", same(RulesCheckOrdering(base), "An unknown field cannot reuse the known field name 'repeatGapMinutes'"))
    base.repeatGapMinutes = invalid
    check("check an unused tunable name is a fine extra", same(RulesCheckOrdering(base), ""))
    two = { mode: "curated", caps: { series: invalid, film: invalid, extras: [] }, repeatGapMinutes: -5, pairUpToMinutes: invalid, extras: [] }
    check("order: curated-caps before the gap", same(RulesCheckOrdering(two), "The curated order has no caps"))

    ' ---- effective defaults ----
    check("default caps", RulesEffectiveSeries({ series: invalid, film: invalid, extras: [] }) = 3 and RulesEffectiveFilm({ series: invalid, film: invalid, extras: [] }) = 1)
    check("explicit caps", RulesEffectiveSeries({ series: 7, film: 9, extras: [] }) = 7 and RulesEffectiveFilm({ series: 7, film: 9, extras: [] }) = 9)
    check("default tunables", RulesEffectiveRepeatGapMinutes({ repeatGapMinutes: invalid, pairUpToMinutes: invalid }) = 180 and RulesEffectivePairUpToMinutes({ repeatGapMinutes: invalid, pairUpToMinutes: invalid }) = 35)
    check("explicit tunables", RulesEffectiveRepeatGapMinutes({ repeatGapMinutes: 0, pairUpToMinutes: 1 }) = 0 and RulesEffectivePairUpToMinutes({ repeatGapMinutes: 0, pairUpToMinutes: 1 }) = 1)

    ' ---- filler ----
    result = ReadFiller("{`mode`:`none`}", 3, newAcc())
    check("filler none needs nothing", result.ok and same(result.value.mode, "none") and absent(result.value.every) and absent(result.value.source))
    result = ReadFiller("{`mode`:`padToGrid`,`source`:{`type`:`library`," + id + "}}", 3, newAcc())
    check("filler padToGrid with a source", result.ok and same(result.value.mode, "padToGrid") and same(result.value.source.kind, "library"))
    result = ReadFiller("{`mode`:`betweenEveryN`,`every`:5,`source`:{`type`:`tag`,`name`:`t`}}", 3, newAcc())
    check("filler betweenEveryN", result.ok and result.value.every = 5 and same(result.value.source.kind, "tag"))
    check("filler none with a source and every", ReadFiller("{`mode`:`none`,`every`:3,`source`:{`type`:`collection`," + id + "}}", 3, newAcc()).ok)
    check("filler every edges", ReadFiller("{`mode`:`betweenEveryN`,`every`:1,`source`:{`type`:`tag`,`name`:`t`}}", 3, newAcc()).ok and ReadFiller("{`mode`:`betweenEveryN`,`every`:1000,`source`:{`type`:`tag`,`name`:`t`}}", 3, newAcc()).ok)
    check("filler not an object", badFiller("[]", 3, "filler must be an object") and badFiller("null", 3, "filler must be an object"))
    check("filler without a mode", badFiller("{}", 3, "filler.mode is missing"))
    check("filler mode not a string", badFiller("{`mode`:5}", 3, "filler.mode must be a string"))
    acc = newAcc()
    result = ReadFiller("{`mode`:`weird`,`every`:`x`}", 3, acc)
    check("an unknown filler mode is recorded and skipped before anything else is read", result.ok and absent(result.value) and same(acc.reason, "filler mode 'weird' is not known to this version"))
    acc = newAcc()
    ReadFiller("{`mode`:`PadToGrid`}", 3, acc)
    check("filler mode names are case-exact", same(acc.reason, "filler mode 'PadToGrid' is not known to this version"))
    check("every below", badFiller("{`mode`:`none`,`every`:0}", 3, "filler.every must be from 1 to 1000"))
    check("every above", badFiller("{`mode`:`none`,`every`:1001}", 3, "filler.every must be from 1 to 1000"))
    check("every not a number", badFiller("{`mode`:`none`,`every`:null}", 3, "filler.every must be a whole number"))
    check("betweenEveryN needs every", badFiller("{`mode`:`betweenEveryN`,`source`:{`type`:`tag`,`name`:`t`}}", 3, "filler.every is required for betweenEveryN"))
    check("padToGrid needs a source", badFiller("{`mode`:`padToGrid`}", 3, "filler.source is required for padToGrid"))
    check("betweenEveryN needs a source", badFiller("{`mode`:`betweenEveryN`,`every`:2}", 3, "filler.source is required for betweenEveryN"))
    check("every is checked before the source is required", badFiller("{`mode`:`betweenEveryN`}", 3, "filler.every is required for betweenEveryN"))
    check("source is read after every", badFiller("{`mode`:`none`,`every`:0,`source`:5}", 3, "filler.every must be from 1 to 1000"))
    check("a bad source", badFiller("{`mode`:`padToGrid`,`source`:5}", 3, "filler.source must be an object"))
    check("a source of a kind a filler may not be", badFiller("{`mode`:`padToGrid`,`source`:{`type`:`genre`,`name`:`g`}}", 3, "filler.source.type must be library, collection or tag"))
    check("a source with a bad id", badFiller("{`mode`:`padToGrid`,`source`:{`type`:`library`,`id`:`x`}}", 3, "filler.source.id must be 32 lower-case hexadecimal characters"))
    acc = newAcc()
    result = ReadFiller("{`mode`:`padToGrid`,`source`:{`type`:`weird`}}", 3, acc)
    check("a source of an unknown kind is recorded, and the 'required' message is skipped", not absent(acc.reason) and same(acc.reason, "source kind 'weird' is not known to this version") and result.ok = false and not same(result.reason, "filler.source is required for padToGrid"))
    check("...but checkFiller still refuses a missing source, as the TypeScript's does", same(result.reason, "A filler mode other than none needs a source"))
    acc = newAcc()
    result = ReadFiller("{`mode`:`none`,`source`:{`type`:`weird`}}", 3, acc)
    check("a none filler with a source of an unknown kind is built, the kind recorded", result.ok and not absent(acc.reason) and absent(result.value.source))
    acc = newAcc()
    RulesUnsupportedMark(acc, "ordering mode", "earlier")
    result = ReadFiller("{`mode`:`padToGrid`}", 3, acc)
    check("once anything unknown was recorded the 'required' message is skipped (checkFiller's own follows)", result.ok = false and same(result.reason, "A filler mode other than none needs a source") and same(acc.reason, "ordering mode 'earlier' is not known to this version"))
    result = ReadFiller("{`mode`:`none`,`note`:1,`Every`:2}", 3, newAcc())
    check("filler extras kept, case-exact", result.ok and result.value.extras.count() = 2 and same(result.value.extras[0].name, "note") and same(result.value.extras[1].name, "Every") and absent(result.value.every))
    result = ReadFiller("{`mode`:`none`,`source`:{`type`:`item`," + id + "}}", 1, newAcc())
    check("a v1 filler source of kind item is unknown (recorded) and the none filler is built with no source", result.ok)
    acc = newAcc()
    result = ReadFiller("{`mode`:`none`,`source`:{`type`:`item`," + id + "}}", 1, acc)
    check("...the kind is recorded and the source is absent", result.ok and absent(result.value.source) and same(acc.reason, "source kind 'item' is not known to this version"))

    ' ---- read failures and check failures are told apart (reader.ts: a check failure with an unknown kind recorded makes the file unsupported) ----
    check("a read failure is not a check failure", badFiller("{`mode`:`betweenEveryN`}", 3, "filler.every is required for betweenEveryN") and ReadFiller("{`mode`:`betweenEveryN`}", 3, newAcc()).check = false)
    check("a bad ordering field is a read failure", ReadOrdering("{`mode`:`shuffle`,`caps`:5}", 2, newAcc()).check = false and ReadOrdering("{}", 3, newAcc()).check = false)
    acc = newAcc()
    result = ReadFiller("{`mode`:`padToGrid`,`source`:{`type`:`weird`}}", 3, acc)
    check("a filler left without its source by an unknown kind fails a CHECK", result.ok = false and result.check = true and not absent(acc.reason))
    acc = newAcc()
    RulesUnsupportedMark(acc, "source kind", "earlier")
    result = ReadFiller("{`mode`:`padToGrid`}", 3, acc)
    check("...and so does a missing source when something unknown was already recorded", result.ok = false and result.check = true)
    result = ReadFiller("{`mode`:`padToGrid`}", 3, newAcc())
    check("a missing source with nothing unknown recorded is a read failure", result.ok = false and result.check = false)
    result = ReadOrdering("{`mode`:`curated`,`caps`:{`series`:1}}", 3, newAcc())
    check("curated with caps fails a CHECK", result.ok = false and same(result.reason, "The curated order has no caps") and result.check = true)
    check("a check failure from a decoder helper is marked", RulesCheckBad("x").check = true and RulesCheckBad("x").ok = false and RulesFieldBad("x").check = false)

    ' ---- filler check function directly ----
    filler = { mode: "none", every: invalid, source: invalid, extras: [] }
    check("check filler ok", same(RulesCheckFiller(filler), ""))
    filler.every = 0
    check("check every low", same(RulesCheckFiller(filler), "Every is 1 to 1000"))
    filler.every = 1001
    check("check every high", same(RulesCheckFiller(filler), "Every is 1 to 1000"))
    filler.every = invalid
    filler.mode = "betweenEveryN"
    check("check betweenEveryN needs every", same(RulesCheckFiller(filler), "betweenEveryN needs every"))
    filler.mode = "padToGrid"
    check("check a mode other than none needs a source", same(RulesCheckFiller(filler), "A filler mode other than none needs a source"))
    filler.source = { kind: "genre", name: "g", extras: [] }
    check("check a genre source is refused", same(RulesCheckFiller(filler), "Filler comes from a library, a collection or a tag"))
    filler.source = { kind: "yearRange", from: 1, to: 2, extras: [] }
    check("check a year source is refused", same(RulesCheckFiller(filler), "Filler comes from a library, a collection or a tag"))
    filler.source = { kind: "library", id: String(32, "a"), extras: [] }
    check("check a library source is fine", same(RulesCheckFiller(filler), ""))
    filler.source = { kind: "genre", name: "", extras: [] }
    check("check the source's own check comes first", same(RulesCheckFiller(filler), "A name must be 1 to 256 characters"))
    filler.source = invalid
    filler.mode = "none"
    filler.extras = [{ name: "mode", value: 1 }]
    check("check filler extras reuse", same(RulesCheckFiller(filler), "An unknown field cannot reuse the known field name 'mode'"))
    filler.extras = [{ name: "Mode", value: 1 }]
    check("check filler extras case", same(RulesCheckFiller(filler), ""))
    check("filler mode names", RulesFillerModeNames().count() = 3 and same(RulesFillerModeFromWireName("padToGrid"), "padToGrid") and absent(RulesFillerModeFromWireName("padtogrid")) and absent(RulesFillerModeFromWireName("")))
    check("known modes by version", RulesOrderingKnownModes(1).count() = 3 and RulesOrderingKnownModes(2).count() = 5 and RulesOrderingKnownModes(3).count() = 6)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
