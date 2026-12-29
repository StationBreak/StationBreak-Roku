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

    ' ---- the index of the bundled marks and the URI of a key
    listing = ["sl_004_sing-along-station_64dp.png", "sl_004_sing-along-station_48dp.png", "sl_004_sing-along-station_mono_64dp.png", "sl_002_little-farm_64dp.png", "readme.md", "sl_004_../x_64dp.png", "sl_004_Little_64dp.png", "sl_006_little-farm_64dp.png"]
    idx = MarkIndexOfNames(listing)
    check("index: only the colour 64 dp files, by key, the first of a key wins", idx.count() = 2 and idx["sing-along-station"] = "sl_004_sing-along-station_64dp.png" and idx["little-farm"] = "sl_002_little-farm_64dp.png")
    check("index: names that are not accepted are left out", not idx.doesExist("x") and not idx.doesExist("Little"))
    check("index: the keys are case-sensitive", not idx.doesExist("Little-Farm") and not idx.doesExist("LITTLE-FARM"))
    check("index: nothing, or not a list, is empty", MarkIndexOfNames(invalid).count() = 0 and MarkIndexOfNames("x").count() = 0 and MarkIndexOfNames([]).count() = 0)
    asList = CreateObject("roList")
    asList.addTail("sl_010_critter-channel_64dp.png")
    check("index: an roList works as an array", MarkIndexOfNames(asList)["critter-channel"] = "sl_010_critter-channel_64dp.png")
    dupes = ["sl_006_little-farm_64dp.png", "sl_002_little-farm_64dp.png", "sl_004_sing-along-station_64dp.png"]
    dupesReversed = [dupes[2], dupes[1], dupes[0]]
    check("index: the first file of a key is the first in SORTED order, whatever the listing's order", MarkIndexOfNames(dupes)["little-farm"] = "sl_002_little-farm_64dp.png" and MarkIndexOfNames(dupesReversed)["little-farm"] = "sl_002_little-farm_64dp.png")
    check("index: names that are not text are skipped", MarkIndexOfNames([5, invalid, "sl_002_little-farm_64dp.png"]).count() = 1)
    check("uri: a key with an upper case letter or a path character never finds a file, even in an index that lost its case sensitivity", MarkUriOf({ "little-farm": "sl_002_little-farm_64dp.png" }, "Little-Farm") = invalid and MarkUriOf({ "little-farm": "sl_002_little-farm_64dp.png" }, "LITTLE-FARM") = invalid and MarkUriOf({ "little-farm": "sl_002_little-farm_64dp.png" }, "little-farm") <> invalid)
    check("retry: only a non-empty key, an empty index and no retry yet", MarkShouldRetry({}, "little-farm", false) and not MarkShouldRetry({}, "little-farm", true) and not MarkShouldRetry({}, "", false) and not MarkShouldRetry({}, invalid, false) and not MarkShouldRetry(idx, "little-farm", false) and not MarkShouldRetry(invalid, "x", false))
    check("uri: the package folder and the file from the index", MarkUriOf(idx, "little-farm") = "pkg:/images/channelmarks/sl_002_little-farm_64dp.png")
    check("uri: no key, a key not in the index, or not text, is none", MarkUriOf(idx, invalid) = invalid and MarkUriOf(idx, "nope") = invalid and MarkUriOf(idx, 5) = invalid and MarkUriOf(idx, "") = invalid)
    check("uri: a key that looks like a path is never built into one", MarkUriOf(idx, "../x") = invalid and MarkUriOf(idx, "little-farm/../../manifest") = invalid and MarkUriOf(idx, "little-farm_64dp.png") = invalid)
    check("uri: no index is none", MarkUriOf(invalid, "little-farm") = invalid and MarkUriOf({}, "little-farm") = invalid)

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
    check("clash: the fallback is taken whether or not it is free (Fire gives two channels the same fallback)", at(c, 4) = "SS" and at(c, 8) = "Si" and at(c, 12) = "Si" and at(c, 16) = "Sa")
    g = MarkAssignInitials([ch(4, "Snow"), ch(8, "Snow")])
    check("clash: a name with one word has no fallback and keeps what it has", at(g, 4) = "Sn" and at(g, 8) = "Sn")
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
    ne = MarkAssignInitials([ch(1, party + " Party Night"), ch(2, party), ch(3, "Привет Мир"), ch(4, "東京 夜"), ch(5, "Привет"), ch(6, party + "Fun")])
    check("scripts: an emoji then a word", at(ne, 1) = party + "N")
    check("scripts: an emoji alone", at(ne, 2) = party)
    check("scripts: Cyrillic two words", at(ne, 3) = "ПМ")
    check("scripts: CJK two words", at(ne, 4) = "東夜")
    check("scripts: Cyrillic one word", at(ne, 5) = "Пр")
    check("scripts: every result is one or two code points", points(at(ne, 1)) = 2 and points(at(ne, 2)) = 1 and points(at(ne, 3)) = 2 and points(at(ne, 4)) = 2 and points(at(ne, 5)) = 2 and points(at(ne, 6)) = 2)
    check("scripts: lower case mapping of a Cyrillic second letter", MarkInitialsOf("ПРИВЕТ") = "Пр" and MarkInitialsOf("привет") = "Пр")
    check("scripts: Greek", MarkInitialsOf("ΑΒΓ Δ") = "ΑΔ" and MarkInitialsOf("αβγ") = "Αβ")
    check("scripts: Latin-1 and Latin Extended-A", MarkInitialsOf("élan vital") = "ÉV" and MarkInitialsOf("łódź") = "Łó")
    check("scripts: a sharp s stays (its upper case is two letters)", MarkInitialsOf("ß") = "ß")

    names = ["", " ", "     ", "!", "?!?!", "---", "...", "The", "A", "A & B", "&", "a", "ab", "1", "24", "24 Hours", String(200, "x"), "word word word word word word word word", party + party + party, "Latin " + "Кириллица 日本語", "العربية قناة", Chr(0) + Chr(1), "ß", "ǆ ǅ", "İstanbul", "O'Neil's Place", "Kids' Odds & Ends", "-a-b-c-", party + " x", "á b́", "ΑΒΓ Δ"]
    boundedOk = true
    for each n in names
        got = MarkInitialsOf(n)
        if points(got) < 1 or points(got) > 2
            boundedOk = false
            print "bad: <" + n + "> gave <" + got + ">"
        end if
    end for
    check("bound: every name gives one or two code points, never throws", boundedOk)
    check("bound: and the content for the plain ones", MarkInitialsOf("") = "?" and MarkInitialsOf("A & B") = "B" and MarkInitialsOf("24 Hours") = "2H" and MarkInitialsOf("O'Neil's Place") = "OP" and MarkInitialsOf("-a-b-c-") = "BC" and MarkInitialsOf("1") = "1" and MarkInitialsOf("ab") = "Ab" and MarkInitialsOf(String(200, "x")) = "Xx")
    check("bound: not text gives ?", MarkInitialsOf(invalid) = "?" and MarkInitialsOf(5) = "?")
    dups = MarkAssignInitials([ch(100, "Sing Song"), ch(101, "Sing Song"), ch(102, "Sing Song")])
    check("bound: a whole band of duplicates: the first keeps SS, the rest take the fallback Si", dups.count() = 3 and at(dups, 100) = "SS" and at(dups, 101) = "Si" and at(dups, 102) = "Si")

    ' ---- punctuation, hyphens and stop words
    p = MarkAssignInitials([ch(1, "Hey, Science!"), ch(2, "Sing-Along Station"), ch(3, "Kids' Odds & Ends"), ch(4, "tea time")])
    check("words: punctuation and hyphens split, apostrophes do not, stop words go", at(p, 1) = "HS" and at(p, 2) = "SS" and at(p, 3) = "KE" and at(p, 4) = "TT")
    check("words: a stop word in any case is one", MarkInitialsOf("The OF Moon") = "Mo" and MarkInitialsOf("And In") = "?")
    check("words: the fallback is the first word alone, or none for one word", MarkFallbackInitialsOf("Spooky Sleepover") = "Sp" and MarkFallbackInitialsOf("Snowglobe") = invalid and MarkFallbackInitialsOf(invalid) = invalid)
    check("words: a symbol is part of a word, a no-break space splits", MarkInitialsOf("C++ Lab") = "CL" and MarkInitialsOf("Tea" + Chr(160) + "Time") = "TT" and MarkInitialsOf("$ Cash") = "$C")

    ' ---- a name over the 400 character cut never ends inside a surrogate pair
    pair = Chr(55356) + Chr(57225)
    boundary = String(399, " ") + pair
    check("cut: a name over 400 characters is cut at a code point boundary, so no lone surrogate is a word", MarkInitialsOf(boundary) = "?" and points(MarkCut(boundary, 400)) = 399)
    check("cut: a name that fits is whole", MarkCut("abc", 400) = "abc" and MarkCut(String(400, "x"), 400) = String(400, "x"))
    check("cut: a longer name is cut to the limit when the cut is on a character", Len(MarkCut(String(500, "x"), 400)) = 400)
    check("cut: words before the cut still count", MarkInitialsOf("Tea Time" + String(392, " ") + "Late Word") = "TT")

    ' ---- the Cyrillic palochka and its lower case
    check("case: U+04C0 and U+04CF map to each other", MarkUpper(Chr(1231)) = Chr(1216) and MarkLower(Chr(1216)) = Chr(1231) and MarkUpper(Chr(1216)) = Chr(1216) and MarkLower(Chr(1231)) = Chr(1231))
    check("case: U+04C1 and U+04C2 are an upper and lower pair", MarkLower(Chr(1217)) = Chr(1218) and MarkUpper(Chr(1218)) = Chr(1217))

    ' ---- a number that is not an integer cannot abort the guide's initials
    check("number: whole numbers of any type, and nonsense as zero", MarkNumberOf(8) = 8 and MarkNumberOf(8.7) = 8 and MarkNumberOf(150.0#) = 150 and MarkNumberOf(invalid) = 0 and MarkNumberOf("x") = 0 and MarkNumberOf(1000000000000#) = 1000000 and MarkBandOf(1000000000000#) = "beyond" and MarkNumberOf("8") = 0)
    check("number: the band of a number that is not an integer", MarkBandOf(250.5) = "drama" and MarkBandOf(invalid) = "kids" and MarkBandOf("x") = "kids" and MarkBandOf(invalid) = "kids")
    odd = MarkAssignInitials([{ id: "a", number: invalid, name: "Sing Song" }, { id: "b", number: "x", name: "Sing Song" }, { id: "c", number: 8.5, name: "Sing Song" }])
    check("number: rows with no usable number are in the first band and take their initials in order (SS, then the fallback twice)", odd.count() = 3 and odd.lookup("a") = "SS" and odd.lookup("b") = "Si" and odd.lookup("c") = "Si" and MarkBandOf(8.5) = "kids")

    ' ---- a source or an identity with no kind (or one that is not text) has no key
    check("kind: a source or identity with no kind, or a kind that is not text, gives none", MarkKeyOfChannel({ id: "starter:x", source: {} }) = invalid and MarkKeyOfChannel({ id: "starter:x", source: { kind: 3, recipeKey: "x" } }) = invalid and MarkKeyOfChannel({ id: "starter:x", identity: {} }) = invalid and MarkKeyOfChannel({ id: "starter:x", identity: { kind: 3 } }) = invalid and MarkKeyOfChannel({ id: 5, identity: { kind: "starter" } }) = invalid)
    check("kind: the bucket check follows the table", MarkBucketOfFileName("sl_004_x_32dp.png") = 32 and MarkBucketOfFileName("sl_004_x_48dp.png") = 48 and MarkBucketOfFileName("sl_004_x_64dp.png") = 64 and MarkBucketOfFileName("sl_004_x_16dp.png") = invalid and MarkBucketOfFileName("sl_004_x_032dp.png") = invalid)

    ' ---- the bands
    check("band: the edges", MarkBandOf(0) = "kids" and MarkBandOf(-5) = "kids" and MarkBandOf(1) = "kids" and MarkBandOf(99) = "kids" and MarkBandOf(100) = "general" and MarkBandOf(199) = "general" and MarkBandOf(200) = "drama")
    check("band: the later bands", MarkBandOf(399) = "genre" and MarkBandOf(400) = "world" and MarkBandOf(500) = "premium" and MarkBandOf(599) = "premium" and MarkBandOf(600) = "beyond" and MarkBandOf(1000) = "beyond")
    check("name: the mono render beside a colour one", MarkMonoUri("pkg:/images/channelmarks/sl_002_little-farm_64dp.png") = "pkg:/images/channelmarks/sl_002_little-farm_mono_64dp.png")
    check("name: no tint keeps the colour render, a tint takes the mono one", MarkShownUri("pkg:/images/channelmarks/sl_002_little-farm_64dp.png", "") = "pkg:/images/channelmarks/sl_002_little-farm_64dp.png" and MarkShownUri("pkg:/images/channelmarks/sl_002_little-farm_64dp.png", "0x1C1B19FF") = "pkg:/images/channelmarks/sl_002_little-farm_mono_64dp.png")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

