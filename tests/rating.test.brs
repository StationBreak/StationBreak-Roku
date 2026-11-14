' Headless test for the rating ladder. scripts/test-runner.js runs this with the compiled Rating.brs and the generated
' rating vectors. Prints one FAIL line per failed check and a DONE line at the end.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok then
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' Exact string equality that does not fold case (BrightScript's `=` does), for a string or invalid.
function same(a as dynamic, b as dynamic) as boolean
    if a = invalid or b = invalid then return a = invalid and b = invalid
    if len(a) <> len(b) then return false
    for i = 1 to len(a)
        if asc(mid(a, i, 1)) <> asc(mid(b, i, 1)) then return false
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

    index = 0
    for each v in RatingNormaliseVectors()
        got = RatingNormalise(v.input)
        check("normalise #" + str(index), same(got, v.normalised))
        check("rank #" + str(index), RatingRank(v.input) = v.rank)
        index = index + 1
    end for

    index = 0
    for each v in RatingEligibilityVectors()
        for each r in v.eligible
            check("eligible #" + str(index) + " " + v.maxRating, RatingMovieEligible(r, v.maxRating))
        end for
        for each r in v.blocked
            check("blocked #" + str(index), not RatingMovieEligible(r, v.maxRating))
        end for
        index = index + 1
    end for

    index = 0
    for each v in RatingInheritanceVectors()
        got = RatingEpisodeEligible(v.own, v.seriesState, v.series, v.maxRating)
        check("inheritance #" + str(index), got = v.eligible)
        index = index + 1
    end for

    ' A case-folding comparison must not match: "tv-pg" is not on the ladder as spelled, but it normalises (upper-case).
    check("normalise folds ASCII case", same(RatingNormalise("tv-pg-v"), "TV-PG"))
    check("a non-string has no rank", RatingRank(5) = -1)
    check("invalid has no rank", RatingRank(invalid) = -1)

    ' A rating comes from the server and may be any length: spaces are trimmed without a per-character walk, and a core longer
    ' than any ladder form has no rank (it fails closed) without being upper-cased.
    check("a very long run of spaces around PG is trimmed", RatingRank(repeatText(200000, " ") + "PG" + repeatText(200000, " ")) = 2)
    check("a leading run of spaces before TV-PG-DLSV", RatingRank(repeatText(1000, " ") + "tv-pg-dlsv") = 2)
    check("an all-space rating has no rank", RatingRank(repeatText(100000, " ")) = -1)
    check("a one-space rating has no rank", RatingRank(" ") = -1)
    check("an empty rating has no rank", RatingRank("") = -1)
    check("a core of 11 characters has no rank", RatingRank("TV-PG-DLSVX") = -1)
    check("a huge core has no rank", RatingRank(repeatText(100000, "a")) = -1 and RatingNormalise(repeatText(100000, "a")) = invalid)
    check("spaces inside are not trimmed", RatingRank("PG 13") = -1)
    check("a tab is not trimmed", RatingRank(Chr(9) + "PG") = -1)

    print "DONE " + str(m.total) + " checks, " + str(m.failed) + " failed"
end sub
