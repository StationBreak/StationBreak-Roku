' Headless tests of source/ui/WelcomeCopy.bs: the welcome screen's words, Fire's own. Synthetic values only.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub Main()
    m.total = 0
    m.failed = 0
    check("welcome: title is Fire's", WelcomeTitle() = "Welcome to StationBreak")
    check("welcome: tagline is Fire's", WelcomeTagline() = "Your library, on the air.")
    check("welcome: the button says Get started", WelcomeGetStarted() = "Get started")
    body = WelcomeBody()
    check("welcome: body names Jellyfin and uses the curly apostrophes", instr(1, body, "your Jellyfin server" + chr(8217) + "s address") > 0 and instr(1, body, "You" + chr(8217) + "ll need") = 1)
    check("welcome: body ends with the ask-whoever line", instr(1, body, "Not sure? Ask whoever runs your server.") > 0)
    check("welcome: 5 is morning, 4 is evening", WelcomeStanLine(5) = "MORNING! LET'S TUNE IN" and WelcomeStanLine(4) = "EVENING! LET'S TUNE IN")
    check("welcome: 11 is morning, 12 is afternoon", WelcomeStanLine(11) = "MORNING! LET'S TUNE IN" and WelcomeStanLine(12) = "AFTERNOON! LET'S TUNE IN")
    check("welcome: 16 is afternoon, 17 is evening", WelcomeStanLine(16) = "AFTERNOON! LET'S TUNE IN" and WelcomeStanLine(17) = "EVENING! LET'S TUNE IN")
    check("welcome: midnight and 23 are evening", WelcomeStanLine(0) = "EVENING! LET'S TUNE IN" and WelcomeStanLine(23) = "EVENING! LET'S TUNE IN")
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
