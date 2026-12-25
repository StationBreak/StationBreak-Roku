' Headless tests of source/ui/SignedInCopy.bs: the Signed-in screen's words, Fire's own (signed_in_plain, signed_in_continue, signed_in_switch_user).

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
    check("title is Fire's plain line", SignedInTitle() = "Signed in")
    check("with the server's name, Fire's named line", SignedInTitle("Den") = "Signed in to Den" and SignedInTitle("") = "Signed in")
    check("sign-in headline names the server", SignInHeadline("Den") = "Sign in to Den")
    check("sign-in labels and hints are Fire's", SignInUsernameLabel() = "Username" and SignInPasswordLabel() = "Password" and SignInUsernameHint() = "Your username" and SignInPasswordHint() = "Your password")
    check("signing in ends in an ellipsis", SignInBusyText() = "Signing in" + chr(8230))
    check("blank username reads as Fire's", SignInBlankUsername().message = "Type your username, then choose Sign in." and SignInBlankUsername().details = "Username is empty")
    check("a sign-in dialog shows the step over the headline", SignInDialogLines(["Sign in to Den", "Help"], "").join("|") = "Step 2 of 3|Sign in to Den|Help")
    check("and says an http connection is not encrypted, under the headline", SignInDialogLines(["Sign in to Den", "Help"], "Not encrypted (http)").join("|") = "Step 2 of 3|Sign in to Den|Not encrypted (http)|Help")
    check("continue is Fire's word", SignedInContinue() = "Continue")
    check("switch user is Fire's words", SignedInSwitchUser() = "Switch user")
    check("the plain line carries no address", Instr(1, SignedInTitle(), "@") = 0 and Instr(1, SignedInTitle(), "http") = 0)
    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
