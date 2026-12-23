' Headless tests of source/core/FitScore.bs: the cases of FitScoreTest.kt and FixedPointTest.kt, plus large numbers whose
' expected values are the reference's integer algorithm run with unbounded integers (they exercise the split square).

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' The score of a title on a channel of two candidates, less the specificity.
function plain(genres as integer, tags as integer, studio as boolean, guestOnly as boolean, anchor as boolean, kid as boolean, format as boolean, toneMs as double, candMs as double) as double
    return FitPointsQ16(genres, tags, studio, guestOnly, anchor, kid, format, toneMs, candMs)
end function

sub main()
    m.total = 0
    m.failed = 0
    check("log2 of 1", FitLog2Q16(1#) = 0#)
    check("log2 of 2", FitLog2Q16(2#) = 65536#)
    check("log2 of 4", FitLog2Q16(4#) = 131072#)
    check("log2 of 8", FitLog2Q16(8#) = 196608#)
    check("log2 of 1024", FitLog2Q16(1024#) = 655360#)
    check("log2 of 3", FitLog2Q16(3#) = 103872#)
    check("log2 of 7", FitLog2Q16(7#) = 183982#)
    check("log2 of 1000", FitLog2Q16(1000#) = 653117#)
    check("log2 of 12345", FitLog2Q16(12345#) = 890741#)
    check("log2 just below 2^31", FitLog2Q16(2147483647#) = 2031615#)
    check("log2 of 2^31", FitLog2Q16(2147483648#) = 2031616#)
    check("log2 of 10^12", FitLog2Q16(1000000000000#) = 2612470#)
    check("log2 of 3 * 10^15", FitLog2Q16(3000000000000000#) = 3369460#)
    check("log2 of 2^52 - 1", FitLog2Q16(4503599627370495#) = 3407871#)
    previous# = 0#
    rising = true
    for x = 1 to 2000
        now# = FitLog2Q16(x)
        rising = rising and now# >= previous#
        previous# = now#
    end for
    check("log2 never falls", rising)
    check("log2 refuses 0", FitLog2Q16(0#) = -1#)

    check("specificity of none", FitSpecificityQ16(0) = 6553600#)
    check("specificity of 2", FitSpecificityQ16(2) = 3276800#)
    check("specificity of 6", FitSpecificityQ16(6) = 2184533#)
    check("specificity of 10000", FitSpecificityQ16(10000) = 493197#)
    check("specificity refuses a negative count", FitSpecificityQ16(-1) = -1#)

    check("no terms", plain(0, 0, false, false, false, false, false, 0#, 0#) = 0#)
    check("genres", plain(3, 0, false, false, false, false, false, 0#, 0#) = 120# * 65536#)
    check("one tag", plain(0, 1, false, false, false, false, false, 0#, 0#) = 35# * 65536#)
    check("tags stop at two", plain(0, 5, false, false, false, false, false, 0#, 0#) = 70# * 65536#)
    check("theme studio", plain(0, 0, true, false, false, false, false, 0#, 0#) = 120# * 65536#)
    check("guest only", plain(0, 0, false, true, false, false, false, 0#, 0#) = -150# * 65536#)
    check("anchor", plain(0, 0, false, false, true, false, false, 0#, 0#) = 1000# * 65536#)
    check("kid on kid", plain(0, 0, false, false, false, true, false, 0#, 0#) = 200# * 65536#)
    check("format", plain(0, 0, false, false, false, false, true, 0#, 0#) = 80# * 65536#)
    check("tone", plain(0, 0, false, false, false, false, false, 5#, 10#) = 30# * 65536#)
    check("tone floors", plain(0, 0, false, false, false, false, false, 1#, 7#) = 8# * 65536#)
    check("no candidate time, no tone", plain(0, 0, false, false, false, false, false, 1000#, 0#) = 0#)
    check("tone of hours of film", plain(0, 0, false, false, false, false, false, 1000000000000#, 3000000000000#) = 20# * 65536#)
    check("every term adds", plain(2, 1, false, true, true, false, false, 3#, 9#) = (80# + 35# - 150# + 1000# + 20#) * 65536#)
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
