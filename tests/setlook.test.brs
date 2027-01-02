' The set's palette and type roles, run for real.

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
    night = SetPalette("Dark")
    day = SetPalette("Light")
    check("night and day hold the same roles", night.count() = 22 and day.count() = 22 and night.keys().join(",") = day.keys().join(","))
    check("night is Fire's", night.chassis = "0x091411FF" and night.panel = "0x10221DFF" and night.textPrimary = "0xF4EFE4FF" and night.focusAmber = "0xFFB838FF" and night.jadeProgress = "0x2BB592FF")
    check("day is Fire's", day.chassis = "0xD6E5DEFF" and day.panel = "0xEBF4F0FF" and day.textPrimary = "0x0E1F1BFF" and day.focusAmber = "0xB86A00FF" and day.logoBay = "0x0E1D19FF")
    check("alphas: muted 72%, focus fill 18% and 16%, glow 28% and 24%", night.textMuted72 = "0xF4EFE4B8" and night.focusFill = "0xFFB8382E" and day.focusFill = "0xB86A0029" and night.focusGlow = "0xFFB83847" and day.focusGlow = "0xB86A003D")
    check("anything but Light is night", SetPalette("").chassis = night.chassis)
    roles = SetFontRoles()
    floor = true
    for each role in roles
        if roles[role].size < 24 then floor = false
    end for
    check("16 type roles, none under the 24 px floor", roles.count() = 16 and floor)
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
