' #300: what BrandColor gives for a role in each theme, run for real (the 6s section holds the roles to Fire's).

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
    check("dark: a role, and one with an alpha", BrandColor("page", "Dark") = "0x1C1B19FF" and BrandColor("page/F8", "Dark") = "0x1C1B19F8" and BrandColor("focusSecondary", "Dark") = "0x1C1B19E6")
    check("light: the same roles", BrandColor("page", "Light") = "0xF5F1E7FF" and BrandColor("page/F8", "Light") = "0xF5F1E7F8" and BrandColor("focusText", "Light") = "0xF3EEE3FF" and BrandColor("sheet", "Light") = "0xFBF8F1FF")
    check("a sheet's rule: the line in dark, ink at 20% in light (Fire's sheet.line)", BrandColor("sheetLine", "Dark") = "0x3D3832FF" and BrandColor("sheetLine", "Light") = "0x1C1B1933")
    check("anything but Light is Dark", BrandColor("text", "") = BrandColor("text", "Dark"))
    check("marks: ink in Light, their own colours in Dark", BrandMarkTint("Light") = "0x1C1B19FF" and BrandMarkTint("Dark") = "" and BrandMarkTint("") = "")
    print "DONE " + StrI(m.total).trim() + " checks, " + StrI(m.failed).trim() + " failed"
end sub
