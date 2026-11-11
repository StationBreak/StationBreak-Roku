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

    print "DONE " + str(m.total) + " checks, " + str(m.failed) + " failed"
end sub
