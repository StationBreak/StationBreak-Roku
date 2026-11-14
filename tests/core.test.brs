' Headless test for src/source/core. scripts/test-runner.js runs this together with
' the compiled Version.brs, so CoreVersion() is available here.
sub main()
    if CoreVersion() = "0.0.0"
        print "PASS CoreVersion"
        print "DONE  1 checks, 0 failed"
    else
        print "FAIL CoreVersion"
        print "DONE  1 checks, 1 failed"
    end if
end sub
