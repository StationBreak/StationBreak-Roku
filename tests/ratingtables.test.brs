' Headless tests of source/core/CountryRatingTables.bs, BoardRatings.bs and RatingTablesData.bs (engine catch-up, slice 1a): the Android TV XML's non-US systems as ladder levels, ported from the
' reference's AndroidTvRatingsTest and BoardRatingsTest at REFERENCE_COMMIT_NEXT, at the level of the tables (the rating map that reads them is slice 1b). Synthetic data only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The ladder rung of an age, written here on its own, not with CountryRatingAgeRung's code (AndroidTvRatingsTest.rungOf).
function rungOf(age as integer) as integer
    if age <= 0
        return 0
    else if age <= 7
        return 1
    else if age <= 10
        return 2
    else if age <= 13
        return 3
    else if age = 14
        return 4
    else if age <= 16
        return 5
    end if
    return 6
end function

function levelsOf(keys as object) as string
    out = []
    for each key in keys
        out.push(CountryRatingLevel(key))
    end for
    return FormatJson(out)
end function

sub Main()
    m.total = 0
    m.failed = 0
    systems = RatingTablesSystems()

    ' ---- the data: the XML's systems, held as the reference holds them ----
    entries = 0
    shape = true
    for each system in systems
        if system.countries.count() = 0 or system.ratings.count() = 0
            shape = false
        end if
        for each rating in system.ratings
            if type(rating[0]) <> "Integer" and type(rating[0]) <> "roInt" and type(rating[0]) <> "roInteger"
                shape = false
            end if
            if rating[0] < 0 or rating[0] > 99 or rating[1].count() = 0
                shape = false
            end if
            entries = entries + rating[1].count() * system.countries.count()
        end for
    end for
    check("fourteen systems of the XML", systems.count() = 14)
    check("the table holds over five hundred (country, spelling) entries, as the reference's test asserts", entries > 500)
    check("every system has countries and ratings with an age hint and spellings", shape)
    check("the US systems are not here (the US ladder reads them)", CountryRatingTables()["US"] = invalid)

    ' ---- every country of the XML has a name to prefix it ----
    named = {}
    named.setModeCaseSensitive()
    prefixes = BoardRatingsPrefixes()
    for i = 0 to prefixes.count() - 1 step 2
        named[prefixes[i + 1]] = true
    end for
    everyNamed = true
    for each system in systems
        for each code in system.countries
            if named[code] = invalid
                everyNamed = false
                print "FAIL no name for " + code
            end if
        end for
    end for
    check("every country of the XML has a name to prefix it (BoardRatingsTest)", everyNamed)

    ' ---- every rating maps at or above its age hint, but for StationBreak's overrides (AndroidTvRatingsTest.everyRatingMapsAtOrAboveItsAgeHint) ----
    overrides = { "AU-PG": 2, "AU-R": 7, "SG-R21": 7, "TH-19": 7, "NZ-PGR": 2, "NZ-AO": 7, "SG-PG": 2, "ES-X": 7, "ES-X-RATED": 7 }
    overrides.setModeCaseSensitive()
    mapsRight = true
    exemptAbsent = true
    checked = 0
    for each system in systems
        for each country in system.countries
            for each rating in system.ratings
                for each name in rating[1]
                    key = country + "-" + name
                    checked = checked + 1
                    got = CountryRatingLevel(key)
                    if name = "E" or name = "EXEMPT"
                        if got <> -1
                            exemptAbsent = false
                        end if
                    else
                        want = rungOf(rating[0])
                        if overrides[key] <> invalid
                            want = overrides[key]
                        end if
                        if got <> want
                            mapsRight = false
                            print "FAIL " + key + " hint " + rating[0].toStr() + " got " + got.toStr() + " want " + want.toStr()
                        end if
                    end if
                end for
            end for
        end for
    end for
    check("every rating reads its age hint rounded up, or its override", mapsRight and checked > 500)
    check("Exempt (Canada's E and EXEMPT) is unknown, not age 0", exemptAbsent and CountryRatingLevel("CA-E") = -1 and CountryRatingLevel("CA-EXEMPT") = -1)
    check("the overrides are as the reference's", levelsOf(["AU-PG", "AU-R", "SG-R21", "TH-19", "NZ-PGR", "NZ-AO", "SG-PG", "ES-X", "ES-X-RATED"]) = "[2,7,7,7,2,7,2,7,7]")
    check("KR 19 and JP 19 and 20 are Adult (6), not Explicit (kid-hold-13)", levelsOf(["KR-19", "JP-19", "JP-20"]) = "[6,6,6]")
    check("a rating the XML does not have is not in the table", CountryRatingLevel("DE-99") = -1 and CountryRatingLevel("ZZ-12") = -1 and CountryRatingLevel("AU-NOPE") = -1)

    ' ---- the spellings: a name with spaces also without them, an age also with a plus ----
    spellingsHold = true
    for each system in systems
        for each country in system.countries
            for each rating in system.ratings
                for each name in rating[1]
                    if name <> "E" and name <> "EXEMPT"
                        want = CountryRatingLevel(country + "-" + name)
                        for each spelling in CountryRatingSpellings(name)
                            if CountryRatingLevel(country + "-" + spelling) <> want
                                spellingsHold = false
                                print "FAIL spelling " + country + "-" + spelling
                            end if
                        end for
                    end if
                end for
            end for
        end for
    end for
    check("every spelling of a rating reads the same (everyCountryPrefixSpellingReadsTheSame)", spellingsHold)
    check("SAM 13 also reads without the space, an age also with a plus", CountryRatingLevel("AR-SAM13") = 3 and CountryRatingLevel("AR-SAM 13") = 3 and CountryRatingLevel("DE-12+") = 3 and CountryRatingLevel("DE-12") = 3)
    check("spellings: itself, without spaces, an age with a plus, none twice", FormatJson(CountryRatingSpellings("SAM 13")) = "[""SAM 13"",""SAM13""]" and FormatJson(CountryRatingSpellings("12")) = "[""12"",""12+""]" and FormatJson(CountryRatingSpellings("12+")) = "[""12+""]" and FormatJson(CountryRatingSpellings("PG")) = "[""PG""]")

    ' ---- a table is exact: no folding of case ----
    au = CountryRatingTables()["AU"]
    check("a table compares exactly: PG is there and pg is not", au["PG"] = 2 and au["pg"] = invalid)
    check("the tables are built once", CountryRatingTables().count() > 20 and FormatJson(CountryRatingTables()["AU"].keys().count()) = FormatJson(au.keys().count()))

    ' ---- two systems of one country that share a spelling take the higher level, whatever the order (CountryRatingTables.TABLES) ----
    low = { countries: ["XX"], ratings: [[7, ["A", "B 9"]]] }
    high = { countries: ["XX", "YY"], ratings: [[13, ["A"]], [0, ["B 9"]]] }
    forward = CountryRatingTablesBuildFrom([low, high], [])
    backward = CountryRatingTablesBuildFrom([high, low], [])
    check("a shared spelling takes the higher level, in either order", forward["XX"]["A"] = 3 and backward["XX"]["A"] = 3 and forward["XX"]["B 9"] = 1 and backward["XX"]["B 9"] = 1 and forward["XX"]["B9"] = 1)
    check("a country with only the higher system reads it", forward["YY"]["A"] = 3 and forward["YY"]["B 9"] = 0)
    check("the exempt names are left out of a table of its own", CountryRatingTablesBuildFrom([{ countries: ["XX"], ratings: [[0, ["E", "EXEMPT", "G"]]] }], [])["XX"]["E"] = invalid)

    ' ---- the kid-end levels, pinned from the reference itself, not from the data file: a wrongly LOW level here would admit a title to a kid channel ----
    ' Each row is a `ratingMap` row of the reference's docs/rules-format/vectors/kid-hold-10.json (an independent reader's computation from the XML), which the reference repeats in
    ' core/engine/src/commonTest/.../KidHold10VectorFile.kt at the line named: BR-L 102, ES-ALL 276, ES-CHILDREN 278, KR-ALL 565, AU-P 58, SG-M18 810, SG-NC16 811, TH-13 851.
    check("the kid-end levels read as the reference reads them", levelsOf(["BR-L", "ES-ALL", "KR-ALL", "AU-P", "ES-CHILDREN", "SG-M18", "SG-NC16", "TH-13"]) = "[0,0,0,1,3,6,5,3]")

    ' ---- a board's table wins over the XML's (BoardRatings.kt: "CountryRatingTables reads this over the XML, so these win") and is never lower ----
    xmlOnly = CountryRatingTablesBuildFrom(systems, [])
    boardNotLower = true
    boardWins = 0
    boardChecked = 0
    for each board in BoardRatingsBySystem()
        pairs = board[1]
        held = xmlOnly[board[0]]
        for i = 0 to pairs.count() - 1 step 2
            ' Every spelling the board is held under (itself, without spaces, an age with a plus), as the table holds it.
            for each key in CountryRatingSpellings(pairs[i])
                if held <> invalid and held[key] <> invalid
                    boardChecked = boardChecked + 1
                    if pairs[i + 1] < held[key]
                        boardNotLower = false
                        print "FAIL board " + board[0] + "-" + key + " is " + pairs[i + 1].toStr() + ", the XML's is " + held[key].toStr()
                    end if
                    if pairs[i + 1] <> held[key]
                        boardWins = boardWins + 1
                    end if
                end if
            end for
        end for
    end for
    print "     board spellings that meet an XML entry: " + boardChecked.toStr()
    check("no board entry is below the XML entry it replaces", boardNotLower)
    print "     board entries that differ from the XML's: " + boardWins.toStr()
    ' Today no board entry differs from the XML's where both have one (0 above): the boards ADD spellings. Where one did differ it would win, as on tables of their own here:
    over = CountryRatingTablesBuildFrom([{ countries: ["XX"], ratings: [[0, ["A"]], [13, ["B"]]] }], [["XX", ["A", 3, "B", 1]]])
    check("a board's level replaces the XML's, higher or lower (the reference overwrites)", over["XX"]["A"] = 3 and over["XX"]["B"] = 1)
    check("a board adds a system the XML does not have", CountryRatingTablesBuildFrom([], [["ZZ", ["U", 0]]])["ZZ"]["U"] = 0)

    ' ---- the built tables are one shared object (read-only to every caller) ----
    first = CountryRatingTables()
    first["__same__"] = 1
    check("the tables are built once: the second call is the same object", CountryRatingTables()["__same__"] = 1)
    first.delete("__same__")
    check("the marker is gone again", CountryRatingTables()["__same__"] = invalid)

    ' ---- the age rungs ----
    rungs = []
    for age = 0 to 20
        rungs.push(CountryRatingAgeRung(age))
    end for
    check("the age rungs: 0, 1 to 7, 8 to 10, 11 to 13, 14, 15 to 16, 17 and up is 6 (kid-hold-14)", FormatJson(rungs) = "[0,1,1,1,1,1,1,1,2,2,2,3,3,3,4,5,5,6,6,6,6]")
    allRungs = true
    for age = 0 to 99
        if CountryRatingAgeRung(age) <> rungOf(age)
            allRungs = false
        end if
    end for
    check("the rung of every age agrees with the independent one", allRungs)
    check("a bare age: one or two digits, with or without a plus", CountryRatingIsAge("12") and CountryRatingIsAge("12+") and CountryRatingIsAge("7") and not CountryRatingIsAge("123") and not CountryRatingIsAge("+") and not CountryRatingIsAge("") and not CountryRatingIsAge("1A") and not CountryRatingIsAge("12++") and not CountryRatingIsAge("PG"))

    ' ---- the prefix rule ----
    check("a code prefix: DE-12, GB: R18, AU/X18+", FormatJson(CountryRatingPrefix("DE-12")) = "[""DE"",""12""]" and FormatJson(CountryRatingPrefix("GB: R18")) = "[""GB"",""R18""]" and FormatJson(CountryRatingPrefix("AU/X18+")) = "[""AU"",""X18+""]")
    check("a country name prefix reads as its code", FormatJson(CountryRatingPrefix("UNITED KINGDOM:R18")) = "[""GB"",""R18""]" and FormatJson(CountryRatingPrefix("UK-15")) = "[""GB"",""15""]" and FormatJson(CountryRatingPrefix("GERMANY-12")) = "[""DE"",""12""]")
    check("FSK is its own system", FormatJson(CountryRatingPrefix("FSK-12")) = "[""FSK"",""12""]")
    check("spaces around the separator are allowed", FormatJson(CountryRatingPrefix(" DE - 12 ")) = "[""DE"",""12""]" and FormatJson(CountryRatingPrefix("NEW ZEALAND : PGR")) = "[""NZ"",""PGR""]")
    check("no separator, a missing side or a prefix that is no system is none", CountryRatingPrefix("12") = invalid and CountryRatingPrefix("-12") = invalid and CountryRatingPrefix("DE-") = invalid and CountryRatingPrefix("DE- ") = invalid and CountryRatingPrefix("D-12") = invalid and CountryRatingPrefix("DEU-12") = invalid and CountryRatingPrefix("de-12") = invalid and CountryRatingPrefix("1A-12") = invalid and CountryRatingPrefix("") = invalid)
    check("the separator is the first of - : /", FormatJson(CountryRatingPrefix("DE-12/13")) = "[""DE"",""12/13""]" and FormatJson(CountryRatingPrefix("DE:12-13")) = "[""DE"",""12-13""]")
    separatorsAgree = true
    for i = 0 to prefixes.count() - 1 step 2
        if prefixes[i + 1] <> "FSK" and prefixes[i + 1] <> "US"
            want = CountryRatingLevel(prefixes[i + 1] + "-12")
            for each separator in ["-", ":", "/", " : "]
                if CountryRatingLevel(prefixes[i] + separator + "12") <> want
                    separatorsAgree = false
                    print "FAIL prefix " + prefixes[i] + separator + "12"
                end if
            end for
        end if
    end for
    check("a country name and a code with any separator read the same (aCountryNamePrefixReadsAsItsCode)", separatorsAgree)
    check("the prefix of a name that is no system is invalid", BoardRatingsPrefixSystem("MARS") = invalid and BoardRatingsPrefixSystem("uk") = invalid and BoardRatingsPrefixSystem("UK") = "GB")

    ' ---- the boards the XML lacks ----
    check("FSK reads its five official values", levelsOf(["FSK-0", "FSK-6", "FSK-12", "FSK-16", "FSK-18"]) = "[0,1,3,5,6]")
    check("FSK reads nothing else", levelsOf(["FSK-7", "FSK-9", "FSK-5", "FSK", "FSK-", "AB", "FSK-12PG"]) = "[-1,-1,-1,-1,-1,-1,-1]")
    check("the German spellings all read sixteen", levelsOf(["DE:FSK 16", "DE:FSK16", "DE:16", "DE:AB 16", "GERMANY:FSK 16"]) = "[5,5,5,5,5]")
    check("the three FSK words read in the German table", levelsOf(["DE:FSK 12", "DE:FSK-12", "DE:AB 12", "DE:FSK-16", "DE:AB16", "DE:FSK 0", "DE:FSK 18"]) = "[3,3,3,5,5,0,6]")
    check("a board rating rounds up, never down", levelsOf(["GB-12A", "GB-12", "GB-15", "AU-M", "AU-MA15+", "AU-PG", "JP-PG12", "DE-FSK 12"]) = "[3,3,5,5,5,2,3,3]")
    check("the adult-only labels are Explicit (7)", levelsOf(["GB-R18", "AU-R18+", "AU-X18+", "AU-R", "JP-R18+", "SG-R21", "TH-19"]) = "[7,7,7,7,7,7,7]")
    check("the German no-youth-release label is 18", CountryRatingLevel("DE-KEINE JUGENDFREIGABE") = 6)
    check("the board tables win over the XML where they meet", CountryRatingLevel("GB-PG") = 2 and CountryRatingLevel("GB-U") = 0 and CountryRatingLevel("JP-G") = 0)
    check("a board rating the board does not define is unknown", levelsOf(["GB-13", "JP-PG13", "AU-MA16"]) = "[-1,-1,-1]")

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
