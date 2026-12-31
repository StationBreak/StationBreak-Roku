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
    check("nothing held: every key passes", HeldKeyAction(held, "up", true) = "pass" and HeldKeyAction(held, "up", false) = "pass")
    held.key = "up"
    check("a repeat of the held key is swallowed", HeldKeyAction(held, "up", true) = "swallow")
    check("its release ends the hold", HeldKeyAction(held, "up", false) = "release")
    check("another press ends it, another release does not", HeldKeyAction(held, "OK", true) = "end" and HeldKeyAction(held, "OK", false) = "pass")
    wiring()
    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' The scene's own subs, cut from the compiled LiveScene, against a fake timer and screen.
sub wiring()
    m.held = HeldKeyNew()
    m.holdTimer = { control: "", duration: 0 }
    m.guideOpen = false
    m.channelsOpen = false
    m.infoOpen = false
    m.focused = true
    m.top = { owner: m, isInFocusChain: function() as boolean
            return m.owner.focused
        end function }
    m.flips = 0
    m.tunes = 0
    startHold("up")
    check("a hold waits the delay first", m.holdTimer.control = "start" and Abs(m.holdTimer.duration - 0.4) < 0.001)
    onHeld()
    check("then steps and takes the flip pace", m.flips = 1 and Abs(m.holdTimer.duration - 0.25) < 0.001)
    onSettled()
    check("a settle while held does not tune", m.tunes = 0)
    endHold()
    check("the end tunes once and stops the timer", m.tunes = 1 and m.holdTimer.control = "stop")
    startHold("down")
    m.focused = false
    onHeld()
    check("losing the keys ends the hold without a step", m.flips = 1 and m.held.key = "")
    m.focused = true
    startHold("down")
    m.guideOpen = true
    onHeld()
    check("the guide opening ends the hold", m.flips = 1 and m.held.key = "")
end sub

sub flip(direction as string)
    m.flips = m.flips + 1
end sub

sub emitTuned()
    m.tunes = m.tunes + 1
end sub
