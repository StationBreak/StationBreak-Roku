' Headless tests of source/core/Season.bs, the cases of SeasonTest.kt that do not need the catalog. The expected dates and the
' days-from-civil below are the reference test's, so the test does not lean on the code it checks.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

function epochDay(year as integer, month as integer, day as integer) as integer
    y = year
    if month <= 2
        y = year - 1
    end if
    era = y \ 400
    yoe = y - era * 400
    shifted = month + 9
    if month > 2
        shifted = month - 3
    end if
    doy = (153 * shifted + 2) \ 5 + day - 1
    doe = yoe * 365 + yoe \ 4 - yoe \ 100 + doy
    return era * 146097 + doe - 719468
end function

' The broadcast day of the date starts at 06:00 local, at a standard `offset` minutes from UTC.
function isOn(season as string, year as integer, month as integer, day as integer, offset as integer) as boolean
    dayStart# = epochDay(year, month, day) * 86400000# + 21600000# - offset * 60000#
    return SeasonContains(season, dayStart#, offset)
end function

sub dateIs(name as string, days as integer, month as integer, day as integer)
    date = SeasonMonthAndDayOf(days)
    check(name, date.month = month and date.day = day)
end sub

sub main()
    m.total = 0
    m.failed = 0
    dateIs("the epoch", 0, 1, 1)
    dateIs("a leap day", epochDay(2028, 2, 29), 2, 29)
    dateIs("after a leap day", epochDay(2028, 2, 29) + 1, 3, 1)
    dateIs("after February 28 of a common year", epochDay(2027, 2, 28) + 1, 3, 1)
    dateIs("the end of 1999", epochDay(1999, 12, 31), 12, 31)
    dateIs("after the end of 2000", epochDay(2000, 12, 31) + 1, 1, 1)
    dateIs("the leap day of 2000", epochDay(2000, 2, 29), 2, 29)
    dateIs("before the epoch", epochDay(1969, 1, 5), 1, 5)

    check("christmas: not November 21", not isOn("christmas", 2026, 11, 21, 0))
    check("christmas: November 22", isOn("christmas", 2026, 11, 22, 0))
    check("christmas: December 31", isOn("christmas", 2026, 12, 31, 0))
    check("christmas: not January 1", not isOn("christmas", 2027, 1, 1, 0))
    check("christmas: not July", not isOn("christmas", 2027, 7, 15, 0))
    check("halloween: not September 23", not isOn("halloween", 2026, 9, 23, 0))
    check("halloween: September 24", isOn("halloween", 2026, 9, 24, 0))
    check("halloween: October 31", isOn("halloween", 2026, 10, 31, 0))
    check("halloween: not November 1", not isOn("halloween", 2026, 11, 1, 0))
    check("a leap day is in no season", not isOn("christmas", 2028, 2, 29, 0) and not isOn("halloween", 2028, 2, 29, 0))
    check("a name that is not a season is never on", not isOn("easter", 2026, 12, 25, 0))
    for each offset in [-600, -300, 0, 330, 780]
        at = " at " + StrI(offset).trim()
        check("the viewer's calendar: November 21" + at, not isOn("christmas", 2026, 11, 21, offset))
        check("the viewer's calendar: November 22" + at, isOn("christmas", 2026, 11, 22, offset))
        check("the viewer's calendar: December 31" + at, isOn("christmas", 2026, 12, 31, offset))
        check("the viewer's calendar: January 1" + at, not isOn("christmas", 2027, 1, 1, offset))
    end for
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
