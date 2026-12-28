' Headless checks for ui/FamilyPad.bs: the PIN pad's keys, stages and answers (test-runner.js section 4sg).

sub FamilyPadCheck(ok as boolean, what as string)
    if ok
        m.passed = m.passed + 1
    else
        m.failed = m.failed + 1
        print "FAIL " + what
    end if
end sub

' Types `pin` by moving to each digit and pressing OK; the last press's result.
function FamilyPadType(pad as object, pin as string) as object
    result = { pad: pad, submit: invalid }
    for i = 1 to len(pin)
        result.pad.focus = mid(pin, i, 1)
        result = FamilyPadStep(result.pad, "OK")
    end for
    return result
end function

sub main()
    m.passed = 0
    m.failed = 0

    pad = FamilyPadStart("set")
    FamilyPadCheck(pad.stage = "new" and pad.focus = "5" and FamilyPadStart("off").stage = "current", "a first PIN starts at a new one, everything else at the current")
    FamilyPadCheck(FamilyPadStep(pad, "right").pad.focus = "5" and FamilyPadStep(pad, "left").pad.focus = "4" and FamilyPadStep(pad, "down").pad.focus = "0", "the pad moves and stops at its edges")
    FamilyPadCheck(FamilyPadStep(FamilyPadStep(FamilyPadStep(pad, "down").pad, "down").pad, "up").pad.focus = "8", "down reaches Delete and up goes to the middle")
    FamilyPadCheck(FamilyPadStep(pad, "back").pad = invalid and pad.focus = "5", "Back closes, and the caller's pad is not changed")

    first = FamilyPadType(pad, "1234")
    FamilyPadCheck(first.submit = invalid and first.pad.stage = "confirm" and first.pad.digits = "", "four digits of a new PIN ask for them again")
    done = FamilyPadType(first.pad, "1234")
    FamilyPadCheck(done.submit.kind = "setFirst" and done.submit.pin = "1234" and done.pad.busy, "the same again sets the PIN")
    FamilyPadCheck(FamilyPadStep(done.pad, "OK").pad.digits = "1234", "nothing is taken while the answer is awaited")
    other = FamilyPadType(FamilyPadType(pad, "1234").pad, "4321")
    FamilyPadCheck(other.submit = invalid and other.pad.stage = "new" and other.pad.notice.kind = "mismatch", "different digits start over and say so")

    two = FamilyPadType(FamilyPadStart("off"), "12")
    two.pad.focus = "delete"
    FamilyPadCheck(FamilyPadStep(two.pad, "OK").pad.digits = "1", "Delete takes one back")
    off = FamilyPadType(FamilyPadStart("off"), "9999")
    FamilyPadCheck(off.submit.kind = "turnOff", "the current PIN turns it off")
    cap = FamilyPadType(FamilyPadStart("cap", "teens"), "9999")
    FamilyPadCheck(cap.submit.kind = "setCap" and cap.submit.cap = "teens", "or changes the cap")
    FamilyPadCheck(FamilyPadAnswered(off.pad, { result: "ok" }) = invalid, "a right PIN closes the pad")

    wrong = FamilyPadAnswered(off.pad, { result: "wrong", triesLeft: 1 })
    FamilyPadCheck(wrong.digits = "" and not wrong.busy and FamilyPadNoticeText(wrong.notice) = "Wrong PIN. 1 try left.", "a wrong one is said, with the tries left")
    locked = FamilyPadAnswered(off.pad, { result: "locked", waitSeconds: 30 })
    FamilyPadCheck(FamilyPadNoticeText(locked.notice) = "Too many wrong PINs. Try again in 30 seconds." and FamilyPadType(locked, "1").pad.digits = "", "a lockout takes no digit")
    FamilyPadCheck(FamilyPadNoticeText({ kind: "locked", waitSeconds: 61 }) = "Too many wrong PINs. Try again in 2 minutes." and FamilyPadUnlocked(locked).notice = invalid, "minutes round up, and it ends")

    change = FamilyPadType(FamilyPadStart("change"), "1111")
    FamilyPadCheck(change.submit.kind = "checkOld", "a change checks the old PIN first")
    after = FamilyPadAnswered(change.pad, { result: "ok" })
    FamilyPadCheck(after.stage = "new" and after.digits = "" and after.old = "1111", "then asks for the new one")
    changed = FamilyPadType(FamilyPadType(after, "2222").pad, "2222")
    FamilyPadCheck(changed.submit.kind = "changeTo" and changed.submit.old = "1111" and changed.submit.pin = "2222", "and replaces it")
    FamilyPadCheck(FamilyPadAnswered(changed.pad, { result: "failed" }).stage = "current", "a failed change starts over from the old PIN")

    asked = FamilyPadStart("off")
    for each key in ["down", "down", "down"]
        asked = FamilyPadStep(asked, key).pad
    end for
    FamilyPadCheck(asked.focus = "forgot" and FamilyPadStep(asked, "OK").submit.kind = "forgot", "Forgot PIN? is under Delete where the PIN is asked for")
    FamilyPadCheck(FamilyPadStep(asked, "up").pad.focus = "delete", "and Up goes back to Delete")
    stuck = FamilyPadAnswered(off.pad, { result: "locked", waitSeconds: 30 })
    stuck.focus = "forgot"
    FamilyPadCheck(FamilyPadStep(stuck, "OK").submit.kind = "forgot", "open during a lockout too")
    FamilyPadCheck(FamilyPadRows("new").count() = 3, "a new PIN has nothing to forget")

    print "DONE " + str(m.passed + m.failed).trim() + " checks, " + str(m.failed).trim() + " failed"
end sub
