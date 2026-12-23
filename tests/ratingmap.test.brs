' Headless tests of source/core/RatingMap.bs, NoiseTidy.bs and ExplicitLabels.bs (engine catch-up, slice 1b): the rating map of kid-hold-15. The rows are the reference's own: every `ratingMap` and `explicitRating`
' row of its vector files kid-hold-6 to 15 at REFERENCE_COMMIT_NEXT (generated at test time by scripts/gen-ratings.js, never committed), with a later file's answer winning over an earlier file's (the earlier row is
' superseded, as the files' descriptions say); then this port's own cases (the noise tidy, the length bound, the exact table keys). Synthetic data only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function labelOf(value as dynamic) as string
    if value = invalid
        return "invalid"
    end if
    return "[" + value + "]"
end function

function repeatText(count as integer, text as string) as string
    out = ""
    for i = 1 to count
        out = out + text
    end for
    return out
end function

' The answer a LATER file's rule gives for a row of an earlier file that the same-key merge does not replace, or -2 when the row stands. Written by hand from the descriptions of the files:
' kid-hold-14 reads a minimum age of 17 or 17+ as level 6 "in every country table of kid-hold-10" (so each `XX-17` and `XX-17+` row of kid-hold-10, level 5 there, is 6); kid-hold-13 adds the
' boards (BBFC `GB:15` and `gb/15` are 5, FSK `DE-FSK 12` is 3 and `Germany: FSK 18` is 6, so the list `DE-6/GB-U` is 1) and the `US` prefix (`US:PG-13` is 3).
function supersededLevel(rating as dynamic) as integer
    if rating = invalid
        return -2
    end if
    if RatingStrEq(rating, "GB:15") or RatingStrEq(rating, "gb/15")
        return 5
    else if RatingStrEq(rating, "DE-FSK 12")
        return 3
    else if RatingStrEq(rating, "Germany: FSK 18")
        return 6
    else if RatingStrEq(rating, "DE-6/GB-U")
        return 1
    else if RatingStrEq(rating, "US:PG-13")
        return 3
    end if
    return -2
end function

' The kid-hold-14 rule (a minimum age of 17 or 17+ is level 6) moves only the `XX-17` and `XX-17+` rows that came from kid-hold-6 or kid-hold-10 (the files that gave them a lower level); a row of any other file already has its answer.
function supersededByAge17(row as object) as integer
    rating = row.rating
    if rating <> invalid and (row.from = 6 or row.from = 10) and len(rating) > 3
        if RatingStrEq(right(rating, 3), "-17") or RatingStrEq(right(rating, 4), "-17+")
            return 6
        end if
    end if
    return -2
end function

' How many rows of the generated list supersededLevel moves (a row that already has the newer answer is not counted): pinned, so a row that starts to differ cannot hide in it.
function SupersededCount() as integer
    return 62
end function

sub Main()
    m.total = 0
    m.failed = 0

    ' ---- the reference's rows ----
    levelRows = RefRatingMapRows()
    levelBad = 0
    superseded = 0
    for each row in levelRows
        got = RatingMapLevelOf(row.rating)
        want = row.level
        newer = supersededLevel(row.rating)
        if newer = -2
            newer = supersededByAge17(row)
        end if
        if newer <> -2
            ' An earlier file's row that a LATER file's rule moves, held to the new answer written below (the files name them in their descriptions).
            if want <> newer
                superseded = superseded + 1
            end if
            want = newer
        end if
        if got <> want
            levelBad = levelBad + 1
            if levelBad <= 400
                print "FAIL level of " + labelOf(row.rating) + " got " + got.toStr() + " want " + want.toStr()
            end if
        end if
    end for
    check("every ratingMap row of kid-hold-6 to 15 reads as the reference reads it (" + levelRows.count().toStr() + " rows)", levelBad = 0 and levelRows.count() > 1200)
    check("the rows held to a newer rule are exactly the ones listed (" + superseded.toStr() + ")", superseded = SupersededCount())
    explicitRows = RefRatingExplicitRows()
    explicitBad = 0
    for each row in explicitRows
        got = RatingMapIsExplicit(row.rating)
        if got <> row.explicit
            explicitBad = explicitBad + 1
            if explicitBad <= 20
                print "FAIL explicit of " + labelOf(row.rating) + " got " + got.toStr() + " want " + row.explicit.toStr()
            end if
        end if
    end for
    check("every explicitRating row of kid-hold-8 to 15 reads as the reference reads it (" + explicitRows.count().toStr() + " rows)", explicitBad = 0 and explicitRows.count() > 150)

    ' ---- the noise tidy ----
    check("runs of spaces are one, the ends lose them", NoiseTidyTidy("  PG   13 ", false) = "PG 13" and NoiseTidyTidy("   ", false) = "" and NoiseTidyTidy("", false) = "")
    check("every dash variant is a hyphen", NoiseTidyTidy("NC" + chr(8209) + "17", false) = "NC-17" and NoiseTidyTidy("A" + chr(8208) + chr(8213) + chr(8722) + chr(65112) + chr(65123) + chr(65293) + "B", false) = "A------B")
    check("a tab and a no-break space are kept without anySpace, and spaces with it", NoiseTidyTidy("PG" + chr(9) + "13", false) = "PG" + chr(9) + "13" and NoiseTidyTidy("PG" + chr(160) + "13", false) = "PG" + chr(160) + "13" and NoiseTidyTidy("PG" + chr(9) + chr(160) + " 13", true) = "PG 13")
    check("case is untouched", NoiseTidyTidy("Pg-13", false) = "Pg-13")
    check("the space separators are the reference's list", NoiseTidyIsSpace(8192) and NoiseTidyIsSpace(8202) and not NoiseTidyIsSpace(8203) and NoiseTidyIsSpace(12288) and NoiseTidyIsSpace(5760) and not NoiseTidyIsSpace(65))
    check("the dashes are the reference's list", NoiseTidyIsDash(8208) and NoiseTidyIsDash(8213) and not NoiseTidyIsDash(8214) and NoiseTidyIsDash(8722) and NoiseTidyIsDash(65293) and not NoiseTidyIsDash(45))

    ' ---- the map: this port's own cases ----
    check("a tab in a rating stays off the ladder for the level, and an en dash reads as a hyphen", RatingMapLevelOf("PG" + chr(9) + "13") = -1 and RatingMapLevelOf("NC" + chr(8211) + "17") = 6 and RatingMapLevelOf("PG  13") = 3)
    check("not text, empty, and the unrated spellings are unknown", RatingMapLevelOf(invalid) = -1 and RatingMapLevelOf(5) = -1 and RatingMapLevelOf("") = -1 and RatingMapLevelOf("  nr ") = -1 and RatingMapLevelOf("Approved") = -1)
    check("an explicit alias is level 7 and NC-17 stays 6", RatingMapLevelOf("X") = 7 and RatingMapLevelOf("ao") = 7 and RatingMapLevelOf("Adults Only") = 7 and RatingMapLevelOf("NC-17") = 6)
    check("a country prefix reads its table: DE-12, Germany: 12, NL/16, GB-R18", RatingMapLevelOf("DE-12") = 3 and RatingMapLevelOf("Germany: 12") = 3 and RatingMapLevelOf("NL/16") = 5 and RatingMapLevelOf("GB-R18") = 7)
    check("a US prefix reads the rest on the US ladder", RatingMapLevelOf("US-PG") = 2 and RatingMapLevelOf("US:TV-14") = 4 and RatingMapLevelOf("US-BOGUS") = -1)
    check("a bare age is Family at least, and 17 is Adult", RatingMapLevelOf("6") = 2 and RatingMapLevelOf("12+") = 3 and RatingMapLevelOf("16") = 5 and RatingMapLevelOf("17") = 6 and RatingMapLevelOf("0") = 2)
    check("a bare all-ages word is Family at most, with a system it keeps its level", RatingMapLevelOf("U") = 2 and RatingMapLevelOf("ALL") = 2 and RatingMapLevelOf("GB-U") = 0)
    check("a list takes its highest part and is unknown if any part is", RatingMapLevelOf("G/PG-13") = 3 and RatingMapLevelOf("G/BOGUS") = -1 and RatingMapLevelOf("G//PG") = -1)
    check("a key named like an object property finds nothing", RatingMapLevelOf("__proto__-12") = -1 and RatingMapLevelOf("constructor-12") = -1 and RatingMapLevelOf("toString-12") = -1 and RatingMapLevelOf("DE-constructor") = -1)
    check("the spaces of a rating with a letter are read out, a bare 0 7 is not", RatingMapLevelOf("PG 13") = 3 and RatingMapLevelOf("0 7") = -1 and RatingMapIsExplicit("R 18+") and RatingMapIsExplicit("NC 17"))
    check("the table is exact, never folded: only the cleaned upper case matches", RatingMapLevelOf("de-12") = 3 and CountryRatingTables()["DE"]["12"] = 3 and CountryRatingTables()["DE"]["x"] = invalid)

    ' ---- the length bound (a deliberate difference from the reference: a server's rating may be any length) ----
    bound = RatingMapMaxChars()
    atBound = repeatText(63, "G/") + "PG"
    pastBound = repeatText(64, "G/") + "G"
    check("the test strings are exactly 128 and 129 characters", bound = 128 and len(atBound) = 128 and len(pastBound) = 129)
    check("level: 128 characters are read (the highest part, PG, is 2), 129 are unknown (read, they would be 0)", RatingMapLevelOf(atBound) = 2 and RatingMapLevelOf(pastBound) = -1)
    check("explicit: 128 characters are read (not Explicit), 129 are Explicit though no part is", not RatingMapIsExplicit(atBound) and RatingMapIsExplicit(pastBound))
    check("explicit: a label inside 128 characters is read", RatingMapIsExplicit(repeatText(62, "G/") + "R18+") and len(repeatText(62, "G/") + "R18+") = 128)
    check("a rating past the bound is Explicit (fail up), one at it is read normally", RatingMapIsExplicit(repeatText(bound + 1, "A")) and not RatingMapIsExplicit(repeatText(bound - 1, "A")))
    check("a list with an empty end part is unknown, not level 0", RatingMapLevelOf("G/") = -1 and RatingMapLevelOf("/G") = -1 and RatingMapLevelOf("/") = -1)
    check("a rating of only spaces past the bound is not Explicit (the ends trim first)", not RatingMapIsExplicit(repeatText(bound + 40, " ")))

    ' ---- the explicit check ----
    check("not text is not Explicit, an unrated one is not", not RatingMapIsExplicit(invalid) and not RatingMapIsExplicit(5) and not RatingMapIsExplicit("") and not RatingMapIsExplicit("NR") and not RatingMapIsExplicit("PG-13"))
    check("a tab or a no-break space before NC-17 counts as a space (fail up)", RatingMapIsExplicit(chr(9) + "NC-17") and RatingMapIsExplicit("NC" + chr(160) + "17") and RatingMapIsExplicit("R" + chr(160) + "18+"))
    check("a combined rating is Explicit when any part is", RatingMapIsExplicit("R/NC-17") and RatingMapIsExplicit("GB-R18/AU-X18+") and not RatingMapIsExplicit("R/PG"))
    check("an adult-only label after a prefix, a country name and a space, or a parenthesis", RatingMapIsExplicit("Japan R18+") and RatingMapIsExplicit("USA:NC-17") and RatingMapIsExplicit("England:R18") and RatingMapIsExplicit("R18 (sex)") and RatingMapIsExplicit("Japan R18+ (sex) (a)"))
    check("a code and a space reads as the hyphen spelling (the level stays unknown)", RatingMapIsExplicit("SG R21") and RatingMapIsExplicit("AU R") and RatingMapLevelOf("AU PG") = -1)
    check("a prefix past the wider reading's bound is not read by it (the labels of the plain rule still are)", not ExplicitLabelsAfter(repeatText(33, "ab") + " R18+") and RatingMapIsExplicit("R18+"))
    check("ExplicitLabels: the parenthesis and the labels", ExplicitLabelsWithoutParenthesis("R18 (sex) (a)") = "R18" and ExplicitLabelsWithoutParenthesis("(R18)") = "(R18)" and ExplicitLabelsAfter("Japan R18+") and not ExplicitLabelsAfter("Japan PG") and not ExplicitLabelsAfter("R18"))

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
