' What the set's shared components work out, run for real.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub main()
    m.total = 0
    m.failed = 0
    check("night and day slates", SetSlateArt("Dark", false) = "pkg:/images/set/slate-night.jpg" and SetSlateArt("Light", false) = "pkg:/images/set/slate-day.jpg")
    check("the setup wash is night only", SetSlateArt("Light", true) = "pkg:/images/set/slate-setup-night.jpg")
    check("the wordmark follows the appearance", SetWordmarkArt("Light") = "pkg:/images/set/wordmark-day.png" and SetWordmarkArt("") = "pkg:/images/set/wordmark-night.png")
    at = SetKeyHintLayout(30.4, 80)
    check("a hint: 13 px each side of the key, the label 10 px on", at.capWidth = 57 and at.labelX = 67 and at.width = 147)
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
