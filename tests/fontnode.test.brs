' Headless tests of source/platform/FontNode.bs over the roles of BrandFonts.bs (#395).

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
    roles = BrandFontRoles()
    wrong = []
    for each role in roles
        font = BrandFontNode(role)
        if font = invalid
            wrong.push(role)
        else if font.uri <> roles[role].uri or font.size <> roles[role].size
            wrong.push(role)
        end if
    end for
    check("every role gives a font with its file and size", roles.count() > 0 and wrong.count() = 0)
    check("a name that is no role gives none", BrandFontNode("noSuchRole") = invalid)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
