' Headless test for src/source/core/StrictJsonBytes.bs: what only a byte reader can see (raw bytes of the file).
' Expects tests/strictjsonbytes.helpers.brs alongside. The interpreter's roByteArray indexing is O(n) (a Roku's is
' O(1)), so every input here is small; the 256 KiB timing is measured on a device.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The reader's answer for a JSON string value whose body is the given bytes.
function inString(body as object) as object
    all = CreateObject("roByteArray")
    all.push(34)
    for each b in body
        all.push(b)
    end for
    all.push(34)
    return StrictJsonParseBytes(all)
end function

' Anything turned into short printable text for a diagnostic line: never file contents.
function infoText(v as dynamic) as string
    if v = invalid
        return "invalid"
    end if
    t = type(v)
    if t = "String" or t = "roString"
        if len(v) > 80
            return left(v, 80) + "..."
        end if
        return v
    end if
    if t = "Integer" or t = "roInt" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger"
        return v.toStr()
    end if
    return t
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
    notUtf8 = "The file is not valid UTF-8"

    ' Valid multi-byte text decodes to the same characters the text reader sees.
    r = inString([99, 97, 102, 195, 169])
    check("two-byte letter", r.ok and r.value = "caf" + Chr(233))
    r = inString([226, 130, 172])
    check("three-byte euro", r.ok and r.value = Chr(8364))
    r = inString([240, 159, 142, 172])
    check("four-byte code point is one character", r.ok and len(r.value) >= 1 and asc(r.value) <> 63)
    r = inString([97, 195, 169, 98, 92, 110, 226, 130, 172, 99])
    check("plain runs around an escape", r.ok and r.value = "a" + Chr(233) + "b" + Chr(10) + Chr(8364) + "c")

    ' Ill-formed UTF-8 is refused before anything is decoded, for the right reason.
    cases = {}
    cases["lone continuation"] = [128]
    cases["lone continuation after text"] = [97, 191, 98]
    cases["truncated two-byte"] = [97, 195]
    cases["truncated three-byte"] = [226, 130]
    cases["truncated four-byte"] = [240, 159, 142]
    cases["overlong NUL"] = [192, 128]
    cases["overlong slash"] = [193, 175]
    cases["overlong three-byte"] = [224, 128, 175]
    cases["overlong four-byte"] = [240, 128, 128, 175]
    cases["encoded surrogate"] = [237, 160, 128]
    cases["encoded low surrogate"] = [237, 191, 191]
    cases["above U+10FFFF"] = [244, 144, 128, 128]
    cases["F5 lead"] = [245, 128, 128, 128]
    cases["FF byte"] = [255]
    cases["FE byte"] = [254]
    cases["bad second byte"] = [226, 40, 161]
    cases["bad third byte"] = [226, 130, 40]
    for each name in cases
        result = inString(cases[name])
        check("refuses " + name, result.ok = false and result.reason = notUtf8)
    end for
    ' The edges of the valid ranges are accepted.
    for each pair in [[194, 128], [223, 191], [224, 160, 128], [237, 159, 191], [238, 128, 128], [239, 191, 189], [240, 144, 128, 128], [244, 143, 191, 189]]
        check("accepts edge " + stri(pair[0]), inString(pair).ok)
    end for
    ' Bad bytes outside strings are refused too.
    check("bad byte after the value", StrictJsonParseBytes(BytesOf([49, 32, 255])).reason = notUtf8)
    check("bad byte before the value", StrictJsonParseBytes(BytesOf([255, 49])).reason = notUtf8)

    ' NUL never gets through: raw, inside a string or between tokens.
    check("raw NUL in a string", inString([97, 0, 98]).ok = false)
    check("raw NUL between tokens", StrictJsonParseBytes(BytesOf([91, 0, 93])).ok = false)
    check("raw NUL at the end", StrictJsonParseBytes(BytesOf([91, 93, 0])).ok = false)
    check("raw NUL alone", StrictJsonParseBytes(BytesOf([0])).ok = false)

    ' Every raw control byte below a space is refused in a string; a space is not one.
    for c = 1 to 31
        check("raw control byte " + stri(c), inString([97, c, 98]).ok = false)
    end for
    check("a raw space is fine", inString([97, 32, 98]).ok)
    check("DEL is fine", inString([97, 127, 98]).ok)

    ' Noncharacters written as escapes are refused too (the text reader refuses them the same way).
    for each text in ["\uFDD0", "\uFDEF", "\uFFFE", "\uFFFF", "\ud83f\udffe", "\udbff\udfff"]
        b = CreateObject("roByteArray")
        b.FromAsciiString(Chr(34) + text + Chr(34))
        check("escaped noncharacter " + text, StrictJsonParseBytes(b).ok = false)
    end for
    for each text in ["\uFDCF", "\uFFFD", "\ud83d\ude00"]
        b = CreateObject("roByteArray")
        b.FromAsciiString(Chr(34) + text + Chr(34))
        check("escaped character " + text, StrictJsonParseBytes(b).ok)
    end for

    ' Nesting depth applies to objects as it does to arrays.
    for each opener in ["[", "{" + Chr(34) + "a" + Chr(34) + ":"]
        closer = "]"
        if opener <> "["
            closer = "}"
        end if
        d16 = "1"
        for k = 1 to StrictJsonMaxDepth()
            d16 = opener + d16 + closer
        end for
        b = CreateObject("roByteArray")
        b.FromAsciiString(d16)
        check("depth 16 accepted " + opener, StrictJsonParseBytes(b).ok)
        b.FromAsciiString(opener + d16 + closer)
        check("depth 17 refused " + opener, StrictJsonParseBytes(b).reason = "The file is nested too deeply")
    end for

    ' A byte-order mark is refused for its own reason, whatever follows.
    check("BOM then an object", StrictJsonParseBytes(BytesOf([239, 187, 191, 123, 125])).reason = "The file starts with a byte-order mark")
    check("BOM alone", StrictJsonParseBytes(BytesOf([239, 187, 191])).reason = "The file starts with a byte-order mark")
    check("two bytes of a BOM are not one", StrictJsonParseBytes(BytesOf([239, 187])).reason = notUtf8)
    check("a U+FEFF after the start is a character, not a BOM", inString([239, 187, 191]).ok)

    ' Raw noncharacters are refused: U+FDD0, U+FFFE, U+FFFF and U+1FFFE.
    check("raw U+FDD0", inString([239, 183, 144]).ok = false)
    check("raw U+FDEF", inString([239, 183, 175]).ok = false)
    check("raw U+FFFE", inString([239, 191, 190]).ok = false)
    check("raw U+FFFF", inString([239, 191, 191]).ok = false)
    check("raw U+1FFFE", inString([240, 159, 191, 190]).ok = false)
    check("raw U+10FFFF", inString([244, 143, 191, 191]).ok = false)
    check("U+FDCF is fine", inString([239, 183, 143]).ok)
    check("U+FFFD is fine", inString([239, 191, 189]).ok)
    check("reason for a raw noncharacter", inString([239, 191, 191]).reason = "A string holds a character that is not allowed")

    ' A noncharacter as a member name is refused as well.
    named = BytesOf([123, 34, 239, 191, 191, 34, 58, 49, 125])
    check("noncharacter member name", StrictJsonParseBytes(named).ok = false)

    ' Names with multi-byte characters work, and compare by character, not by byte position.
    both = StrictJsonParseBytes(BytesOf([123, 34, 195, 169, 34, 58, 49, 44, 34, 195, 137, 34, 58, 50, 125]))
    check("names differing by case in a non-ASCII letter are distinct", both.ok and both.value.keys.count() = 2)
    dup = StrictJsonParseBytes(BytesOf([123, 34, 195, 169, 34, 58, 49, 44, 34, 195, 169, 34, 58, 50, 125]))
    check("the same multi-byte name twice is a duplicate", dup.ok = false and dup.reason = "The file repeats a member name")

    ' A raw character and the same character written as an escape are the same name, above U+FFFF too.
    pairs = []
    pairs.push({ name: "raw and escaped letter", a: BytesOf([123, 34, 97, 34, 58, 49, 44, 34, 92, 117, 48, 48, 54, 49, 34, 58, 50, 125]), dup: true })
    pairs.push({ name: "raw and escaped e-acute", a: BytesOf([123, 34, 195, 169, 34, 58, 49, 44, 34, 92, 117, 48, 48, 101, 57, 34, 58, 50, 125]), dup: true })
    pairs.push({ name: "raw and escaped euro", a: BytesOf([123, 34, 226, 130, 172, 34, 58, 49, 44, 34, 92, 117, 50, 48, 97, 99, 34, 58, 50, 125]), dup: true })
    pairs.push({ name: "raw and escaped clapper board", a: BytesOf([123, 34, 240, 159, 142, 172, 34, 58, 49, 44, 34, 92, 117, 100, 56, 51, 99, 92, 117, 100, 102, 97, 99, 34, 58, 50, 125]), dup: true })
    pairs.push({ name: "escaped and raw clapper board", a: BytesOf([123, 34, 92, 117, 100, 56, 51, 99, 92, 117, 100, 102, 97, 99, 34, 58, 49, 44, 34, 240, 159, 142, 172, 34, 58, 50, 125]), dup: true })
    pairs.push({ name: "two different supplementary characters", a: BytesOf([123, 34, 240, 159, 142, 172, 34, 58, 49, 44, 34, 240, 159, 142, 173, 34, 58, 50, 125]), dup: false })
    pairs.push({ name: "a name and its prefix", a: BytesOf([123, 34, 97, 98, 34, 58, 49, 44, 34, 97, 34, 58, 50, 125]), dup: false })
    pairs.push({ name: "an escaped quote and an empty name", a: BytesOf([123, 34, 92, 34, 34, 58, 49, 44, 34, 34, 58, 50, 125]), dup: false })
    for each pair in pairs
        result = StrictJsonParseBytes(pair.a)
        if pair.dup
            check("duplicate: " + pair.name, result.ok = false and result.reason = "The file repeats a member name")
        else
            check("distinct: " + pair.name, result.ok)
        end if
    end for

    ' Each simple escape is the same name as its \\u spelling.
    bs = Chr(92)
    for each pair in [[Chr(34), "0022"], [Chr(92), "005c"], ["/", "002f"], ["b", "0008"], ["f", "000c"], ["n", "000a"], ["r", "000d"], ["t", "0009"]]
        text = "{" + Chr(34) + bs + pair[0] + Chr(34) + ":1," + Chr(34) + bs + "u" + pair[1] + Chr(34) + ":2}"
        b = CreateObject("roByteArray")
        b.FromAsciiString(text)
        check("simple escape " + pair[0] + " equals " + pair[1], StrictJsonParseBytes(b).reason = "The file repeats a member name")
    end for

    ' A name written in escapes is found by StrictJsonGet under its decoded spelling.
    esc = StrictJsonParseBytes(BytesOf([123, 34, 92, 117, 48, 48, 54, 49, 98, 34, 58, 55, 125]))
    check("lookup of an escaped name", esc.ok and StrictJsonGet(esc.value, "ab").text = "7")
    check("lookup of a name with a non-ASCII letter", StrictJsonGet(StrictJsonParseBytes(BytesOf([123, 34, 99, 97, 102, 195, 169, 34, 58, 49, 125])).value, "caf" + Chr(233)).text = "1")

    ' Anything but a byte array is refused cleanly.
    check("a string is not a byte array", StrictJsonParseBytes("{}").ok = false)
    check("invalid is not a byte array", StrictJsonParseBytes(invalid).ok = false)

    ' The size limit is checked on the byte count before anything is read.
    big = CreateObject("roByteArray")
    big.FromAsciiString(repeatText(StrictJsonMaxBytes() + 1, " "))
    res = StrictJsonParseBytes(big)
    print "INFO over-limit: count=" + big.Count().toStr() + " max=" + StrictJsonMaxBytes().toStr() + " ok=" + res.ok.toStr() + " reason=" + infoText(res.reason)
    check("over the limit is refused first", res.reason = "The file is over 256 KiB")

    ' Truncated input at every point of a small document never crashes and is refused.
    doc = [123, 34, 97, 34, 58, 91, 49, 44, 34, 120, 92, 117, 48, 48, 52, 49, 34, 44, 116, 114, 117, 101, 93, 125]
    check("the whole document is accepted", StrictJsonParseBytes(BytesOf(doc)).ok)
    for cut = 0 to doc.count() - 1
        part = []
        for k = 0 to cut - 1
            part.push(doc[k])
        end for
        check("truncated at " + stri(cut), StrictJsonParseBytes(BytesOf(part)).ok = false)
    end for

    ' Literals are bounded by the end of the input.
    for each word in ["t", "tr", "tru", "f", "fals", "n", "nul"]
        b = CreateObject("roByteArray")
        b.FromAsciiString(word)
        check("short literal " + word, StrictJsonParseBytes(b).ok = false)
    end for

    ' Escapes that straddle the end.
    for each text in ["\", "\u", "\u00", "\ud83d", "\ud83d\", "\ud83d\u", "\ud83d\ude0"]
        b = CreateObject("roByteArray")
        b.FromAsciiString(Chr(34) + text)
        check("cut escape " + text, StrictJsonParseBytes(b).ok = false)
        b.FromAsciiString(Chr(34) + text + Chr(34))
        check("closed bad escape " + text, StrictJsonParseBytes(b).ok = false)
    end for

    print "DONE " + stri(m.total) + " checks, " + stri(m.failed) + " failed"
end sub
