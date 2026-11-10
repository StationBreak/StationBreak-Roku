' Headless test for src/source/core. scripts/test-runner.js runs this together with
' the compiled Version.brs, so CoreVersion() is available here.
sub main()
    if CoreVersion() = "0.0.0" then
        print "PASS CoreVersion"
    else
        print "FAIL CoreVersion"
    end if
end sub
