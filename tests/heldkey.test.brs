' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' A held Up or Down (ui/HeldKey.bs).

sub check(name as string, ok as boolean)
    m.ran = m.ran + 1
    if ok
        print "PASS " + name
    else
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

sub Main()
    m.ran = 0
    m.failed = 0
    check("Fire's pace: 400 ms, then every 250 ms", Abs(HeldKeyDelay() - 0.4) < 0.001 and Abs(HeldKeyFlipEvery() - 0.25) < 0.001)
    held = HeldKeyNew()
    check("no key down: a settle tunes", HeldKeySettled(held))
    held.key = "up"
    check("a key down: a settle does not tune", not HeldKeySettled(held))
    check("the release tunes what waited", HeldKeyEnd(held))
    check("and leaves nothing held", held.key = "" and not held.due)
    held.key = "down"
    check("a release before the settle leaves the settle to run", not HeldKeyEnd(held))
    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
