' Headless test for src/source/core/RulesSources.bs. Values are made with the strict JSON reader; a backtick stands for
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

function J(text as string) as dynamic
    r = StrictJsonParse(jq(text))
    check("the reader accepts " + Left(text, 40), r.ok)
    return r.value
end function

function newAcc() as object
    return { reason: invalid }
end function

function one(text as string, version as integer, filler as boolean, acc as object) as object
    return RulesSourceOf(J(text), "sources[0]", version, acc, filler)
end function

function badOne(text as string, version as integer, reason as string) as boolean
    r = one(text, version, false, newAcc())
    return r.ok = false and same(r.reason, reason)
end function

function listOf(text as string, version as integer, acc as object) as object
    return RulesSourcesOf(J(text), version, acc, "sources", 1)
end function

function MakeId(c as string) as string
    return String(32, c)
end function

sub main()
    m.total = 0
    m.failed = 0
    id = "`id`:`" + MakeId("a") + "`"

    ' ---- id kinds ----
    for each kind in ["library", "collection", "series"]
        r = one("{`type`:`" + kind + "`," + id + "}", 1, false, newAcc())
        check(kind + " v1 ok", r.ok and same(r.value.kind, kind) and same(r.value.id, MakeId("a")) and r.value.extras.count() = 0)
    end for
    r = one("{`type`:`item`," + id + "}", 2, false, newAcc())
    check("item v2 ok", r.ok and same(r.value.kind, "item"))

    ' ---- name kinds ----
    for each kind in ["genre", "tag"]
        r = one("{`type`:`" + kind + "`,`name`:`Drama`}", 1, false, newAcc())
        check(kind + " v1 ok", r.ok and same(r.value.kind, kind) and same(r.value.name, "Drama"))
    end for
    r = one("{`type`:`studio`,`name`:`Acme`}", 3, false, newAcc())
    check("studio v3 ok", r.ok and same(r.value.kind, "studio") and same(r.value.name, "Acme"))

    ' ---- year ranges ----
    r = one("{`type`:`yearRange`,`from`:1990,`to`:1999}", 1, false, newAcc())
    check("yearRange ok", r.ok and same(r.value.kind, "yearRange") and r.value.from = 1990 and r.value.to = 1999)
    check("yearRange equal ends", one("{`type`:`yearRange`,`from`:2000,`to`:2000}", 1, false, newAcc()).ok)
    check("yearRange edges", one("{`type`:`yearRange`,`from`:1,`to`:9999}", 1, false, newAcc()).ok)

    ' ---- kinds by version: a kind from a later version is unknown, not fatal ----
    acc = newAcc()
    r = one("{`type`:`item`," + id + "}", 1, false, acc)
    check("item is unknown in v1", r.ok and type(r.value) = "Invalid" and same(acc.reason, "source kind 'item' is not known to this version"))
    acc = newAcc()
    r = one("{`type`:`studio`,`name`:`x`}", 2, false, acc)
    check("studio is unknown in v2", r.ok and type(r.value) = "Invalid" and same(acc.reason, "source kind 'studio' is not known to this version"))
    check("item is known in v3", one("{`type`:`item`," + id + "}", 3, false, newAcc()).ok)
    check("studio is known in v3", one("{`type`:`studio`,`name`:`x`}", 3, false, newAcc()).ok)

    ' ---- unknown kinds: recorded once (the first), shown only when plain, case-exact ----
    acc = newAcc()
    r = one("{`type`:`weird`}", 3, false, acc)
    check("unknown kind is skipped with a reason", r.ok and type(r.value) = "Invalid" and same(acc.reason, "source kind 'weird' is not known to this version"))
    RulesUnsupportedMark(acc, "source kind", "second")
    check("only the first unknown kind is kept", same(acc.reason, "source kind 'weird' is not known to this version"))
    acc = newAcc()
    one("{`type`:`Library`," + id + "}", 3, false, acc)
    check("kind names are case-exact: Library is unknown", same(acc.reason, "source kind 'Library' is not known to this version"))
    acc = newAcc()
    one("{`type`:`" + Chr(1044) + "x`}", 3, false, acc)
    check("an odd kind name is not echoed", same(acc.reason, "source kind '(odd name)' is not known to this version"))
    acc = newAcc()
    one("{`type`:`" + String(40, "a") + "`}", 3, false, acc)
    check("a long kind name is not echoed", same(acc.reason, "source kind '(odd name)' is not known to this version"))

    ' ---- the filler restriction ----
    for each kind in ["library", "collection"]
        check("filler " + kind + " ok", one("{`type`:`" + kind + "`," + id + "}", 3, true, newAcc()).ok)
    end for
    check("filler tag ok", one("{`type`:`tag`,`name`:`x`}", 3, true, newAcc()).ok)
    for each kind in ["genre", "series", "yearRange", "item", "studio"]
        r = one("{`type`:`" + kind + "`," + id + ",`name`:`x`,`from`:1,`to`:2}", 3, true, newAcc())
        check("filler " + kind + " refused", r.ok = false and same(r.reason, "sources[0].type must be library, collection or tag"))
    end for
    acc = newAcc()
    r = RulesSourceOf(J("{`type`:`weird`}"), "filler.source", 3, acc, true)
    check("an unknown kind as a filler is recorded, not refused", r.ok and not (acc.reason = invalid))
    check("a v1 file's filler of kind item is unknown, not refused", RulesSourceOf(J("{`type`:`item`," + id + "}"), "filler.source", 1, newAcc(), true).ok)

    ' ---- messages ----
    check("not an object", badOne("[]", 3, "sources[0] must be an object") and badOne("5", 3, "sources[0] must be an object") and badOne("null", 3, "sources[0] must be an object"))
    check("missing type", badOne("{}", 3, "sources[0].type is missing"))
    check("type not a string", badOne("{`type`:5}", 3, "sources[0].type must be a string") and badOne("{`type`:null}", 3, "sources[0].type must be a string"))
    check("missing id", badOne("{`type`:`library`}", 3, "sources[0].id is missing"))
    check("id not a string", badOne("{`type`:`library`,`id`:5}", 3, "sources[0].id must be a string") and badOne("{`type`:`library`,`id`:null}", 3, "sources[0].id must be a string"))
    for each badId in ["", "abc", MakeId("A"), MakeId("g"), String(31, "a"), String(33, "a"), "{" + String(30, "a") + "}", String(8, "a") + "-" + String(23, "a"), " " + String(31, "a"), String(32, "a") + " "]
        check("id refused " + Left(badId, 12), badOne("{`type`:`library`,`id`:`" + badId + "`}", 3, "sources[0].id must be 32 lower-case hexadecimal characters"))
    end for
    check("id of all digits ok", one("{`type`:`library`,`id`:`" + String(32, "0") + "`}", 3, false, newAcc()).ok)
    check("id of f and 9 ok", one("{`type`:`library`,`id`:`" + String(16, "f") + String(16, "9") + "`}", 3, false, newAcc()).ok)
    check("missing name", badOne("{`type`:`genre`}", 3, "sources[0].name is missing"))
    check("name not a string", badOne("{`type`:`genre`,`name`:1}", 3, "sources[0].name must be a string"))
    check("name empty", badOne("{`type`:`genre`,`name`:``}", 3, "sources[0].name must be 1 to 256 characters"))
    check("name at the limit", one("{`type`:`tag`,`name`:`" + String(256, "x") + "`}", 3, false, newAcc()).ok)
    check("name over the limit", badOne("{`type`:`tag`,`name`:`" + String(257, "x") + "`}", 3, "sources[0].name must be 1 to 256 characters"))
    check("missing from", badOne("{`type`:`yearRange`,`to`:5}", 3, "sources[0].from is missing"))
    check("missing to", badOne("{`type`:`yearRange`,`from`:5}", 3, "sources[0].to is missing"))
    check("from below", badOne("{`type`:`yearRange`,`from`:0,`to`:5}", 3, "sources[0].from must be from 1 to 9999"))
    check("from above", badOne("{`type`:`yearRange`,`from`:10000,`to`:10000}", 3, "sources[0].from must be from 1 to 9999"))
    check("to above", badOne("{`type`:`yearRange`,`from`:5,`to`:10000}", 3, "sources[0].to must be from 1 to 9999"))
    check("to below from", badOne("{`type`:`yearRange`,`from`:2000,`to`:1999}", 3, "sources[0].to must not be lower than sources[0].from"))
    check("from not a number", badOne("{`type`:`yearRange`,`from`:`x`,`to`:5}", 3, "sources[0].from must be a whole number"))
    check("from checked before to", badOne("{`type`:`yearRange`,`from`:0,`to`:0}", 3, "sources[0].from must be from 1 to 9999"))
    check("id is checked before extras and type before id", badOne("{`id`:5}", 3, "sources[0].type is missing"))

    ' ---- more refusals and skips ----
    check("an id of 31 hex digits and one non-ASCII character is refused", badOne("{`type`:`library`,`id`:`" + String(31, "a") + Chr(233) + "`}", 3, "sources[0].id must be 32 lower-case hexadecimal characters"))
    for each folded in ["Tag", "TAG", "LIBRARY", "Collection"]
        acc = newAcc()
        r = RulesSourceOf(J("{`type`:`" + folded + "`,`name`:`x`," + id + "}"), "filler.source", 3, acc, true)
        check("a case-folded kind in filler mode is unknown, not refused: " + folded, r.ok and type(r.value) = "Invalid" and not (acc.reason = invalid))
    end for
    acc = newAcc()
    r = one("{`type`:`weird`,`id`:5,`name`:7,`from`:`x`}", 3, false, acc)
    check("an unknown kind's other fields are not validated", r.ok and type(r.value) = "Invalid" and not (acc.reason = invalid))
    acc = newAcc()
    r = listOf("[{`type`:`first`},{`type`:`second`}]", 3, acc)
    check("two unknown kinds in one list: the first is kept", r.ok and r.value.count() = 0 and same(acc.reason, "source kind 'first' is not known to this version"))

    ' ---- extras ----
    r = one("{`type`:`library`," + id + ",`note`:`x`,`Id`:1}", 3, false, newAcc())
    check("extras kept in order, Id is not id", r.ok and r.value.extras.count() = 2 and same(r.value.extras[0].name, "note") and same(r.value.extras[1].name, "Id"))
    r = one("{`type`:`library`," + id + ",`name`:`x`,`from`:1}", 3, false, newAcc())
    check("a name or from on an id source is just an extra", r.ok and r.value.extras.count() = 2 and same(r.value.extras[0].name, "name") and same(r.value.extras[1].name, "from"))
    r = one("{`type`:`genre`,`name`:`x`,`id`:`not checked`}", 3, false, newAcc())
    check("an id on a name source is just an extra", r.ok and r.value.extras.count() = 1 and same(r.value.extras[0].name, "id"))
    r = one("{`type`:`yearRange`,`from`:1,`to`:2,`name`:`x`}", 3, false, newAcc())
    check("a name on a year source is an extra", r.ok and r.value.extras.count() = 1)

    ' ---- lists ----
    acc = newAcc()
    r = listOf("[{`type`:`library`," + id + "},{`type`:`weird`},{`type`:`tag`,`name`:`t`}]", 3, acc)
    check("a list skips unknown kinds", r.ok and r.value.count() = 2 and same(r.value[0].kind, "library") and same(r.value[1].kind, "tag"))
    check("the unknown kind of a list is recorded", same(acc.reason, "source kind 'weird' is not known to this version"))
    check("list not a list", RulesSourcesOf(J("{}"), 3, newAcc(), "sources", 1).ok = false and same(RulesSourcesOf(J("{}"), 3, newAcc(), "sources", 1).reason, "sources must be a list") and same(RulesSourcesOf(J("null"), 3, newAcc(), "exclusions", 0).reason, "exclusions must be a list"))
    check("an empty list needs one entry", same(RulesSourcesOf(J("[]"), 3, newAcc(), "sources", 1).reason, "sources must have at least 1 entry"))
    check("an empty exclusions list is fine", RulesSourcesOf(J("[]"), 3, newAcc(), "exclusions", 0).ok)
    entry = "{`type`:`library`," + id + "},"
    text256 = "["
    for i = 1 to 255
        text256 = text256 + entry
    end for
    text256 = text256 + "{`type`:`library`," + id + "}]"
    check("exactly 256 entries are fine", RulesSourcesOf(J(text256), 3, newAcc(), "sources", 1).ok)
    text257 = "[" + entry + Mid(text256, 2)
    check("257 entries are refused", same(RulesSourcesOf(J(text257), 3, newAcc(), "sources", 1).reason, "sources has more than 256 entries"))
    check("a bad entry is reported with its index", same(RulesSourcesOf(J("[{`type`:`library`," + id + "},{`type`:`library`}]"), 3, newAcc(), "sources", 1).reason, "sources[1].id is missing"))
    check("the first bad entry wins", same(RulesSourcesOf(J("[{`type`:`library`,`id`:5},{`type`:5}]"), 3, newAcc(), "sources", 1).reason, "sources[0].id must be a string"))
    check("exclusions use their own path", same(RulesSourcesOf(J("[{}]"), 3, newAcc(), "exclusions", 0).reason, "exclusions[0].type is missing"))

    ' ---- the check function directly ----
    check("check library extras reuse", same(RulesSourceCheck({ kind: "library", id: MakeId("a"), extras: [{ name: "id", value: 1 }] }), "An unknown field cannot reuse the known field name 'id'"))
    check("check library extras case", same(RulesSourceCheck({ kind: "library", id: MakeId("a"), extras: [{ name: "Id", value: 1 }] }), ""))
    check("check name text", same(RulesSourceCheck({ kind: "genre", name: "", extras: [] }), "A name must be 1 to 256 characters"))
    check("check name extras", same(RulesSourceCheck({ kind: "tag", name: "x", extras: [{ name: "name", value: 1 }] }), "An unknown field cannot reuse the known field name 'name'"))
    check("check year low", same(RulesSourceCheck({ kind: "yearRange", from: 0, to: 5, extras: [] }), "A year is from 1 to 9999"))
    check("check year high", same(RulesSourceCheck({ kind: "yearRange", from: 10000, to: 10000, extras: [] }), "A year is from 1 to 9999"))
    check("check year order", same(RulesSourceCheck({ kind: "yearRange", from: 5, to: 4, extras: [] }), "The last year must be from the first year to 9999"))
    check("check year last", same(RulesSourceCheck({ kind: "yearRange", from: 5, to: 10000, extras: [] }), "The last year must be from the first year to 9999"))
    check("check year extras", same(RulesSourceCheck({ kind: "yearRange", from: 5, to: 6, extras: [{ name: "to", value: 1 }] }), "An unknown field cannot reuse the known field name 'to'"))
    check("check a good year", same(RulesSourceCheck({ kind: "yearRange", from: 5, to: 6, extras: [] }), ""))
    check("check refuses a kind it does not know (fails closed)", same(RulesSourceCheck({ kind: "bogus", extras: [] }), "A source of an unknown kind"))
    check("kinds list by version", RulesSourceKinds(1).count() = 6 and RulesSourceKinds(2).count() = 7 and RulesSourceKinds(3).count() = 8 and RulesSourceKinds(0).count() = 6)
    check("filler kinds", RulesFillerSourceKinds().count() = 3)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
