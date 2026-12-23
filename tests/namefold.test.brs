' Headless test for src/source/core/NameFold.bs. The boundary vectors below were generated from the TypeScript
' tables (nameFold.ts) when this file was written, so a mistyped code point in either shows up as a failure.
' The interpreter reads UTF-16 units where a Roku reads whole code points, so only BMP characters are tested here.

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

sub main()
    m.total = 0
    m.failed = 0

    ' ---- The ASCII fold ----
    check("fold capitals", same(NameFoldAscii("ABCxyz XYZ"), "abcxyz xyz"))
    check("fold every capital", same(NameFoldAscii("ABCDEFGHIJKLMNOPQRSTUVWXYZ"), "abcdefghijklmnopqrstuvwxyz"))
    check("fold leaves small letters", same(NameFoldAscii("abc"), "abc"))
    check("fold empty", same(NameFoldAscii(""), ""))
    check("fold digits and punctuation", same(NameFoldAscii("A1-B_2 C.3"), "a1-b_2 c.3"))
    check("fold does not touch the characters around A and Z", same(NameFoldAscii("@[`{"), "@[`{"))
    check("fold leaves a non-ASCII capital", same(NameFoldAscii("A" + Chr(201) + "B"), "a" + Chr(201) + "b"))
    check("fold leaves the Kelvin sign", same(NameFoldAscii("K" + Chr(8490)), "k" + Chr(8490)))
    check("fold leaves the dotted capital I", same(NameFoldAscii("I" + Chr(304)), "i" + Chr(304)))
    check("fold leaves Greek and Cyrillic capitals", same(NameFoldAscii(Chr(913) + Chr(1040)), Chr(913) + Chr(1040)))
    check("fold keeps spaces untouched", same(NameFoldAscii("  A  "), "  a  "))
    check("fold names", same(NameFoldNames(["A", "b", "C d"]).join("|"), "a|b|c d"))
    check("fold names keeps count and order", NameFoldNames(["Z", "A"]).count() = 2 and same(NameFoldNames(["Z", "A"])[0], "z"))
    check("fold names of nothing", NameFoldNames([]).count() = 0)
    folded = NameFoldNames(["Ab"])
    check("fold names does not change its input", same(folded[0], "ab"))

    ' ---- Studio names: the simple cases ----
    check("clean plain", same(NameCleanStudio("Acme Films"), "Acme Films"))
    ' The quick answer for printable ASCII (NameAlreadyClean) must not take a name that changes.
    check("clean trims one space at one end", same(NameCleanStudio("a "), "a") and same(NameCleanStudio(" a"), "a") and same(NameCleanStudio(" "), ""))
    check("clean reads a delete after a printable name", same(NameCleanStudio("a" + Chr(127)), "a") and same(NameCleanStudio("a b" + Chr(10)), "a b"))
    check("clean keeps both ends of the printable range", same(NameCleanStudio("!~"), "!~"))
    check("clean empty", same(NameCleanStudio(""), ""))
    check("clean tab, CR and LF become spaces inside", same(NameCleanStudio("a" + Chr(9) + "b" + Chr(13) + "c" + Chr(10) + "d"), "a b c d"))
    check("clean line and paragraph separators become spaces inside", same(NameCleanStudio("a" + Chr(8232) + "b" + Chr(8233) + "c"), "a b c"))
    check("clean tab at the ends is trimmed", same(NameCleanStudio(Chr(9) + "a" + Chr(10)), "a"))
    check("clean only spaces is empty", same(NameCleanStudio("   " + Chr(160) + Chr(12288)), ""))
    check("clean only controls is empty", same(NameCleanStudio(Chr(1) + Chr(127) + Chr(133)), ""))
    check("clean keeps interior spaces", same(NameCleanStudio("a  b"), "a  b"))
    check("clean does not collapse spaces", same(NameCleanStudio(" a   b "), "a   b"))
    check("clean keeps interior non-breaking spaces", same(NameCleanStudio("a" + Chr(160) + "b"), "a" + Chr(160) + "b"))
    check("clean trims every kind of space at the ends", same(NameCleanStudio(Chr(160) + Chr(8195) + Chr(12288) + "x" + Chr(8239) + Chr(32)), "x"))
    check("clean keeps ZWJ", same(NameCleanStudio("a" + Chr(8205) + "b"), "a" + Chr(8205) + "b"))
    check("clean keeps ZWNJ", same(NameCleanStudio("a" + Chr(8204) + "b"), "a" + Chr(8204) + "b"))
    check("clean removes the zero-width space", same(NameCleanStudio("a" + Chr(8203) + "b"), "ab"))
    check("clean removes the byte order mark", same(NameCleanStudio(Chr(65279) + "ab"), "ab"))
    check("clean removes direction controls", same(NameCleanStudio("a" + Chr(8206) + Chr(8207) + Chr(8234) + Chr(8238) + Chr(8294) + Chr(8297) + "b"), "ab"))
    check("clean removes the soft hyphen", same(NameCleanStudio("a" + Chr(173) + "b"), "ab"))
    check("clean keeps non-ASCII letters", same(NameCleanStudio("Caf" + Chr(233) + " " + Chr(1044)), "Caf" + Chr(233) + " " + Chr(1044)))
    check("clean keeps the case", same(NameCleanStudio("ACME"), "ACME"))
    check("clean keeps the U+2065 hole (unassigned, not Cf)", same(NameCleanStudio("a" + Chr(8293) + "b"), "a" + Chr(8293) + "b"))
    check("clean keeps U+00AC and U+00AE (just around the soft hyphen)", same(NameCleanStudio(Chr(172) + Chr(174)), Chr(172) + Chr(174)))
    check("clean removes a lone surrogate half", same(NameCleanStudio("a" + Chr(55296) + "b"), "ab") and same(NameCleanStudio("a" + Chr(57343) + "b"), "ab"))
    cleaned = NameCleanStudio(" " + Chr(8203) + " a" + Chr(9) + Chr(173) + "b ")
    check("clean is idempotent", same(NameCleanStudio(cleaned), cleaned))
    check("clean result of the mix", same(cleaned, "a b"))

    ' ---- Studio names: the table boundaries ----
    for each p in [0, 31, 127, 159, 173, 1536, 1541, 1564, 1757, 1807, 2192, 2193, 2274, 6158, 8203, 8206, 8207, 8234, 8238, 8288, 8292, 8294, 8303, 65279, 65529, 65531]
        check("stripped " + stri(p), same(NameCleanStudio("a" + Chr(p) + "b"), "ab"))
    end for
    for each p in [126, 172, 174, 1535, 1542, 1563, 1565, 1756, 1758, 1806, 1808, 2191, 2194, 2273, 2275, 6157, 6159, 8204, 8205, 8208, 8293, 8304, 65278, 65280, 65528, 65532]
        check("kept " + stri(p), same(NameCleanStudio("a" + Chr(p) + "b"), "a" + Chr(p) + "b"))
    end for
    for each p in [32, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197, 8198, 8199, 8200, 8201, 8202, 8239, 8287, 12288]
        check("trimmed " + stri(p), same(NameCleanStudio(Chr(p) + "x" + Chr(p)), "x"))
        check("space separator kept inside " + stri(p), same(NameCleanStudio("a" + Chr(p) + "b"), "a" + Chr(p) + "b"))
    end for
    for each p in [33, 161, 5759, 5761, 8191, 8240, 8286, 12287, 12289]
        check("not trimmed " + stri(p), same(NameCleanStudio(Chr(p) + "x" + Chr(p)), Chr(p) + "x" + Chr(p)))
    end for

    ' ---- Long names: pieces, and the length guard ----
    check("fold across piece borders", same(NameFoldAscii(String(700, "Q")), String(700, "q")))
    check("fold of a long name with a capital only at the end", same(NameFoldAscii(String(900, "a") + "Z"), String(900, "a") + "z"))
    for each at in [1, 255, 256, 257, 258, 511, 512, 513, 514]
        text = String(at - 1, "a") + "Q" + String(600 - at, "a")
        want = String(at - 1, "a") + "q" + String(600 - at, "a")
        check("a lone capital at position " + stri(at), same(NameFoldAscii(text), want))
    end for
    check("fold of a long name with no capital is the same text", same(NameFoldAscii(String(900, "a")), String(900, "a")))
    check("clean across piece borders", same(NameCleanStudio(String(255, "a") + Chr(8203) + String(2, "b") + Chr(9) + String(300, "c")), String(255, "a") + "bb c" + String(299, "c")))
    check("clean at the length cap", len(NameCleanStudio(repeatText(1024, "a"))) = 1024)
    check("clean over the length cap is refused", same(NameCleanStudio(repeatText(1025, "a")), ""))
    check("clean of a hostile long name is refused fast", same(NameCleanStudio(repeatText(100000, "a")), ""))
    check("studio fold drops a name over the cap", NameFoldStudioNames([repeatText(1025, "a"), "ok"]).count() = 1)
    check("trimming works across piece borders", same(NameCleanStudio(String(300, " ") + "x" + String(300, " ")), "x"))

    ' ---- Studio names folded ----
    r = NameFoldStudioNames(["  Acme ", Chr(8203), "", "B" + Chr(9) + "C", " ", "Z" + Chr(8205)])
    check("studio fold keeps three", r.count() = 3)
    check("studio fold cleans then folds", r.count() = 3 and same(r[0], "acme") and same(r[1], "b c") and same(r[2], "z" + Chr(8205)))
    check("studio fold of nothing", NameFoldStudioNames([]).count() = 0)

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
