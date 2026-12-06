' Headless tests of source/ui/ChannelMarks.bs: the channel marks' logic (Roku channel-marks track, slice A), against Fire's own tests (REFERENCE_COMMIT ea9c698b: core/ui MarkBucketTest.kt, MarkFileNameTest.kt;
' feature/guide MarkInitialsTest.kt) and its channel-key rule (LineupViews.kt recipeKey). Synthetic names only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function ch(number as integer, name as string) as object
    return { id: "c" + number.toStr(), number: number, name: name }
end function

function at(result as object, number as integer) as dynamic
    return result.lookup("c" + number.toStr())
end function

function nameOfPick(available as object, density as float) as dynamic
    return MarkPickBucket(available, MarkBoxDp(), density)
end function

' the number of code points of a text, a surrogate pair counting once
function points(text as string) as integer
    return MarkChars(text).count()
end function

sub Main()
    m.total = 0
    m.failed = 0

    ' ---- file names (MarkFileNameTest)
    check("name: the key of a 32 dp name", MarkKeyOfFileName("sl_004_little-farm_32dp.png") = "little-farm")
    for each n in MarkBuckets()
        check("name: bucket " + n.toStr() + " and its key", MarkKeyOfFileName("sl_004_little-farm_" + n.toStr() + "dp.png") = "little-farm" and MarkBucketOfFileName("sl_004_little-farm_" + n.toStr() + "dp.png") = n)
    end for
    check("name: 40 dp is not a bucket", MarkBucketOfFileName("sl_004_little-farm_40dp.png") = invalid and MarkKeyOfFileName("sl_004_little-farm_40dp.png") = invalid)
    check("name: other names have no key", MarkKeyOfFileName("sl_004_little-farm_128dp.png") = invalid and MarkKeyOfFileName("readme.md") = invalid and MarkKeyOfFileName("") = invalid and MarkKeyOfFileName("sl_4_x_32dp.png") = invalid)
    check("name: path characters and upper case have no key", MarkKeyOfFileName("sl_004_../x_32dp.png") = invalid and MarkKeyOfFileName("sl_004_a/b_32dp.png") = invalid and MarkKeyOfFileName("../sl_004_x_32dp.png") = invalid and MarkKeyOfFileName("sl_004_Little_32dp.png") = invalid)
    check("name: a suffix after .png or a line break has no key", MarkKeyOfFileName("sl_004_x_32dp.png.bak") = invalid and MarkKeyOfFileName("sl_004_x_32dp.png" + Chr(10) + "extra") = invalid and MarkKeyOfFileName("sl_004_x_32dp.png" + Chr(10)) = invalid)
    check("name: a mono name has its colour name's key and bucket", MarkKeyOfFileName("sl_004_little-farm_mono_48dp.png") = "little-farm" and MarkBucketOfFileName("sl_004_little-farm_mono_48dp.png") = 48)
    check("name: the variants", MarkVariantOfFileName("sl_004_little-farm_mono_64dp.png") = "mono" and MarkVariantOfFileName("sl_004_little-farm_64dp.png") = "colour")
    check("name: any other suffix is not a variant", MarkVariantOfFileName("sl_004_little-farm_color_48dp.png") = invalid and MarkVariantOfFileName("sl_004_little-farm_mono_40dp.png") = invalid and MarkVariantOfFileName("sl_004_little-farm_mono_mono_48dp.png") = invalid and MarkKeyOfFileName("sl_004_little-farm_mono__48dp.png") = invalid)
    check("name: not text is no name", MarkKeyOfFileName(invalid) = invalid and MarkKeyOfFileName(5) = invalid)
    check("name: the three digits are digits", MarkKeyOfFileName("sl_00a_x_32dp.png") = invalid and MarkKeyOfFileName("sl_0004_x_32dp.png") = invalid)
    check("name: an empty key is no key", MarkKeyOfFileName("sl__32dp.png") = invalid and MarkKeyOfFileName("sl_004__32dp.png") = invalid)

    ' ---- buckets (MarkBucketTest)
    all = [32, 48, 64]
    check("bucket: the smallest that covers the box", nameOfPick(all, 1.0) = 32 and nameOfPick(all, 1.5) = 48 and nameOfPick(all, 2.0) = 64 and nameOfPick(all, 3.0) = 64)
    check("bucket: a key with one size uses it at any density", nameOfPick([32], 1.0) = 32 and nameOfPick([32], 3.0) = 32 and nameOfPick([64], 1.0) = 64 and nameOfPick([64], 2.0) = 64)
    check("bucket: a missing bucket falls back to the next larger, then the largest", nameOfPick([32, 64], 1.5) = 64 and nameOfPick([32, 48], 2.0) = 48)
    check("bucket: a bucket whose pixels equal the box exactly covers it", MarkPickBucket([32, 48], 64.0, 1.0) = 32 and MarkPickBucket([32, 48], 64.5, 1.0) = 48)
    check("bucket: none means no logo", nameOfPick([], 2.0) = invalid)
    check("bucket: the generated 48 and 64 sets follow the density", nameOfPick([48, 64], 1.0) = 48 and nameOfPick([48, 64], 1.5) = 48 and nameOfPick([48, 64], 1.9) = 48 and nameOfPick([48, 64], 2.0) = 64 and nameOfPick([48, 64], 3.0) = 64)
    check("bucket: the order of the list does not matter", nameOfPick([64, 32, 48], 1.5) = 48)

    ' ---- the mark key of a channel (recipeKey)
    check("key: a starter source gives its recipe key", MarkKeyOfChannel({ id: "starter:x", source: { kind: "starter", recipeKey: "x" } }) = "x")
    check("key: a leftovers source gives its recipe key", MarkKeyOfChannel({ id: "leftovers:y", source: { kind: "leftovers", recipeKey: "y" } }) = "y")
    check("key: a custom channel, an unusable one and no channel have none", MarkKeyOfChannel({ id: "c", source: { kind: "custom", rules: {} } }) = invalid and MarkKeyOfChannel({ id: "u", source: { kind: "unusable" } }) = invalid and MarkKeyOfChannel(invalid) = invalid and MarkKeyOfChannel({}) = invalid)
    check("key: a starter source with no usable key has none", MarkKeyOfChannel({ source: { kind: "starter", recipeKey: 3 } }) = invalid and MarkKeyOfChannel({ source: { kind: "starter", recipeKey: "" } }) = invalid)
    check("key: a snapshot-built channel gives its key from id and identity together", MarkKeyOfChannel({ id: "starter:z", identity: { kind: "starter" } }) = "z" and MarkKeyOfChannel({ id: "leftovers:w", identity: { kind: "leftovers" } }) = "w")
    check("key: an id and an identity that disagree, or no identity, give none", MarkKeyOfChannel({ id: "leftovers:w", identity: { kind: "starter" } }) = invalid and MarkKeyOfChannel({ id: "starter:z" }) = invalid and MarkKeyOfChannel({ id: "custom-1", identity: { kind: "custom" } }) = invalid and MarkKeyOfChannel({ id: "starter:", identity: { kind: "starter" } }) = invalid)

    ' ---- the initials: the spec samples, computed in one call over a roster that also holds the clashing channels
    roster = [ch(8, "Sing-Along Station"), ch(16, "Saturday Morning"), ch(56, "Snowglobe"), ch(102, "Laugh Track"), ch(110, "Vertical Hold"), ch(178, "Backstage Pass"), ch(204, "Prestige"), ch(212, "Order in the Court"), ch(316, "The Midnight Projector"), ch(404, "Tokyo After School"), ch(416, "Tea Time"), ch(504, "After Hours")]
    expected = ["SS", "SM", "Sn", "LT", "VH", "BP", "Pr", "OC", "MP", "TS", "TT", "AH"]
    everyone = [ch(76, "Spooky Sleepover"), ch(32, "Hey, Science!")]
    for each r in roster
        everyone.push(r)
    end for
    all2 = MarkAssignInitials(everyone)
    for i = 0 to roster.count() - 1
        check("spec: " + roster[i].name, at(all2, roster[i].number) = expected[i])
    end for
    check("spec: the clashing ones", at(all2, 76) = "Sp" and at(all2, 32) = "HS")
    check("spec: the same in the other order", at(MarkAssignInitials([ch(76, "Spooky Sleepover"), ch(8, "Sing-Along Station")]), 76) = "Sp")

    a = MarkAssignInitials([ch(76, "Spooky Sleepover"), ch(8, "Sing-Along Station")])
    check("clash: the higher number goes to its first word", at(a, 8) = "SS" and at(a, 76) = "Sp")
    b = MarkAssignInitials([ch(8, "Spooky Sleepover"), ch(76, "Sing-Along Station")])
    check("clash: whichever is lower keeps the two-word form", at(b, 8) = "SS" and at(b, 76) = "Si")
    c = MarkAssignInitials([ch(4, "Sing Song"), ch(8, "Sing-Along Station"), ch(12, "Sing Sleep"), ch(16, "Sad Song")])
    check("clash: a third the fallback cannot fix is kept", at(c, 4) = "SS" and at(c, 8) = "Si" and at(c, 12) = "Si" and at(c, 16) = "Sa")
    d = MarkAssignInitials([ch(8, "Sing-Along Station"), ch(108, "Sunday Showcase"), ch(299, "Slow Stories")])
    check("clash: across bands is not a clash", at(d, 8) = "SS" and at(d, 108) = "SS" and at(d, 299) = "SS")
    e = MarkAssignInitials([ch(4, "Sing Song"), ch(8, "SING SONG")])
    check("clash: the fallback lowers the second letter of an upper case word", at(e, 4) = "SS" and at(e, 8) = "Si")

    f = MarkAssignInitials([ch(4, "Snowglobe"), ch(8, "S N")])
    check("clash: Sn and SN are two initials (the comparison is case-sensitive)", at(f, 4) = "Sn" and at(f, 8) = "SN")

    empties = MarkAssignInitials([ch(1, ""), ch(2, "   "), ch(3, "The"), ch(4, "&"), ch(5, "A and The of in an"), ch(6, "!!!")])
    allMarks = true
    for n = 1 to 6
        if at(empties, n) <> "?"
            allMarks = false
        end if
    end for
    check("empty: names with no significant word give ?", allMarks)

    party = Chr(55356) + Chr(57225)
    ' on a device Chr(codePoint) of an astral code point is one character; in the headless interpreter a surrogate pair is two units: MarkChars reads both as one
    ne = MarkAssignInitials([ch(1, party + " Party Night"), ch(2, party), ch(3, MarkRus("Привет Мир")), ch(4, MarkRus("東京 夜")), ch(5, MarkRus("Привет")), ch(6, party + "Fun")])
    check("scripts: an emoji then a word", at(ne, 1) = party + "N")
    check("scripts: an emoji alone", at(ne, 2) = party)
    check("scripts: Cyrillic two words", at(ne, 3) = MarkRus("ПМ"))
    check("scripts: CJK two words", at(ne, 4) = MarkRus("東夜"))
    check("scripts: Cyrillic one word", at(ne, 5) = MarkRus("Пр"))
    check("scripts: every result is one or two code points", points(at(ne, 1)) = 2 and points(at(ne, 2)) = 1 and points(at(ne, 3)) = 2 and points(at(ne, 4)) = 2 and points(at(ne, 5)) = 2 and points(at(ne, 6)) = 2)
    check("scripts: lower case mapping of a Cyrillic second letter", MarkInitialsOf(MarkRus("ПРИВЕТ")) = MarkRus("Пр") and MarkInitialsOf(MarkRus("привет")) = MarkRus("Пр"))
    check("scripts: Greek", MarkInitialsOf(MarkRus("ΑΒΓ Δ")) = MarkRus("ΑΔ") and MarkInitialsOf(MarkRus("αβγ")) = MarkRus("Αβ"))
    check("scripts: Latin-1 and Latin Extended-A", MarkInitialsOf(MarkRus("élan vital")) = MarkRus("ÉV") and MarkInitialsOf(MarkRus("łódź")) = MarkRus("Łó"))
    check("scripts: a sharp s stays (its upper case is two letters)", MarkInitialsOf(MarkRus("ß")) = MarkRus("ß"))

    names = ["", " ", "     ", "!", "?!?!", "---", "...", "The", "A", "A & B", "&", "a", "ab", "1", "24", "24 Hours", String(200, "x"), "word word word word word word word word", party + party + party, "Latin " + MarkRus("Кириллица 日本語"), MarkRus("العربية قناة"), Chr(0) + Chr(1), MarkRus("ß"), MarkRus("ǆ ǅ"), MarkRus("İstanbul"), "O'Neil's Place", "Kids' Odds & Ends", "-a-b-c-", party + " x", MarkRus("á b́"), MarkRus("ΑΒΓ Δ")]
    boundedOk = true
    for each n in names
        got = MarkInitialsOf(n)
        if points(got) < 1 or points(got) > 2
            boundedOk = false
            print "bad: <" + n + "> gave <" + got + ">"
        end if
    end for
    check("bound: every name gives one or two code points, never throws", boundedOk)
    check("bound: not text gives ?", MarkInitialsOf(invalid) = "?" and MarkInitialsOf(5) = "?")
    check("bound: a whole band of duplicates still gives one or two", MarkAssignInitials([ch(100, "Sing Song"), ch(101, "Sing Song"), ch(102, "Sing Song")]).count() = 3)

    ' ---- punctuation, hyphens and stop words
    p = MarkAssignInitials([ch(1, "Hey, Science!"), ch(2, "Sing-Along Station"), ch(3, "Kids' Odds & Ends"), ch(4, "tea time")])
    check("words: punctuation and hyphens split, apostrophes do not, stop words go", at(p, 1) = "HS" and at(p, 2) = "SS" and at(p, 3) = "KE" and at(p, 4) = "TT")
    check("words: a stop word in any case is one", MarkInitialsOf("The OF Moon") = "Mo" and MarkInitialsOf("And In") = "?")
    check("words: the fallback is the first word alone, or none for one word", MarkFallbackInitialsOf("Spooky Sleepover") = "Sp" and MarkFallbackInitialsOf("Snowglobe") = invalid and MarkFallbackInitialsOf(invalid) = invalid)
    check("words: a symbol is part of a word, a no-break space splits", MarkInitialsOf("C++ Lab") = "CL" and MarkInitialsOf("Tea" + Chr(160) + "Time") = "TT" and MarkInitialsOf("$ Cash") = "$C")

    ' ---- the bands
    check("band: the edges", MarkBandOf(0) = "kids" and MarkBandOf(-5) = "kids" and MarkBandOf(1) = "kids" and MarkBandOf(99) = "kids" and MarkBandOf(100) = "general" and MarkBandOf(199) = "general" and MarkBandOf(200) = "drama")
    check("band: the later bands", MarkBandOf(399) = "genre" and MarkBandOf(400) = "world" and MarkBandOf(500) = "premium" and MarkBandOf(599) = "premium" and MarkBandOf(600) = "beyond" and MarkBandOf(1000) = "beyond")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' The text as the interpreter holds it. Test sources are read as UTF-8, so a literal is already right; the function is the one place to change if a literal ever has to be built from code points.
function MarkRus(text as string) as string
    return text
end function
