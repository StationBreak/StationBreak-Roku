' Headless test for src/source/core/StudioFold2.bs (ADR-0026). The vectors come from the reference's
' studio-fold-2.json at test time (scripts/gen-vectors.js), and the reference's sets are compared with the port's
' tables, so a mistyped code point in either shows up as a failure.
' The interpreter reads UTF-16 units where a Roku reads whole code points, so a supplementary character reaches
' StudioKey2 as a surrogate pair (combined there); the lone-half and joiner cases below are the interpreter's.
' NameCleanStudio (fold 1, used in the fold-1 check) drops each surrogate half on its own there.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Case-exact text equality: BrightScript `=` ignores case.
function same(a as string, b as string) as boolean
    if len(a) <> len(b)
        return false
    end if
    for i = 1 to len(a)
        if asc(mid(a, i, 1)) <> asc(mid(b, i, 1))
            return false
        end if
    end for
    return true
end function

' Two flat integer lists, element for element.
function sameList(a as object, b as object) as boolean
    if a.count() <> b.count()
        return false
    end if
    for i = 0 to a.count() - 1
        if a[i] <> b[i]
            return false
        end if
    end for
    return true
end function

' n copies of `unit`, built by doubling. Not String(n, unit): on a Roku String() returns "" for a large n.
function repeatText(n as integer, unit as string) as string
    out = ""
    piece = unit
    remaining = n
    while remaining > 0
        if remaining mod 2 = 1
            out = out + piece
        end if
        remaining = remaining \ 2
        if remaining > 0
            piece = piece + piece
        end if
    end while
    return out
end function

' Whether `text` holds a surrogate half (the interpreter's form of a character beyond U+FFFF).
function hasSurrogate(text as string) as boolean
    for i = 1 to len(text)
        code = asc(mid(text, i, 1))
        if code >= 55296 and code <= 57343
            return true
        end if
    end for
    return false
end function

sub main()
    m.total = 0
    m.failed = 0
    m.skippedFold1 = 0

    ' ---- Every reference vector: the key, fold 1, and the key of fold 1's result ----
    vectors = RefStudioFold2Vectors()
    for each v in vectors
        check(v.name + ": key", same(StudioKey2(v.input), v.key))
        ' Fold 1 drops each surrogate half on its own in the interpreter, where a Roku keeps a character beyond U+FFFF whole:
        ' fold 1 is only checked on inputs without one. The key is checked on every input.
        if not hasSurrogate(v.input)
            check(v.name + ": fold 1", same(NameFoldAscii(NameCleanStudio(v.input)), v.fold1))
        else
            m.skippedFold1 = m.skippedFold1 + 1
        end if
        check(v.name + ": the key of fold 1's result", same(StudioKey2(v.fold1), v.key))
        check(v.name + ": idempotent", same(StudioKey2(v.key), v.key))
    end for

    ' ---- The tables, against the reference's sets ----
    sets = RefStudioFold2Sets()
    check("space set S", sameList(StudioFold2SpaceSet(), sets.S))
    check("blank and break set B", sameList(StudioFold2BlankAndBreakSet(), sets.B))
    check("dropped set D, fold 1", sameList(StudioFold2DroppedFold1(), sets.D1))
    check("dropped set D, default ignorable", sameList(StudioFold2DroppedDefaultIgnorable(), sets.D2))
    check("dropped set D, extra", sameList(StudioFold2DroppedExtra(), sets.D3))
    tables = StudioFold2Tables()
    check("the gap set G merges into the tables", sameList(tables.gap, StudioFold2Merged([sets.G])))

    ' ---- Names: cleaned and keyed, an empty key dropped ----
    keys = StudioKeys2(["Walt Disney", " ", "PIXAR"])
    check("keys: two names survive", keys.count() = 2)
    check("keys: cleaned and keyed", keys.count() = 2 and same(keys[0], "waltdisney") and same(keys[1], "pixar"))

    ' ---- Long names: the length guard ----
    check("a name at the length cap is keyed", len(StudioKey2(repeatText(1024, "a"))) = 1024)
    check("a name over the length cap is refused", same(StudioKey2(repeatText(1025, "a")), ""))

    ' ---- Lone surrogates and joiners ----
    check("a lone surrogate half is dropped", same(StudioKey2("a" + Chr(55296) + "b"), "ab"))
    check("ZWJ after a Latin letter is dropped", same(StudioKey2("a" + Chr(8205) + "b"), "ab"))
    check("ZWJ after U+0915 is kept", same(StudioKey2(Chr(2325) + Chr(8205) + Chr(2325)), Chr(2325) + Chr(8205) + Chr(2325)))

    print "SKIPPED fold 1 " + m.skippedFold1.toStr()
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
