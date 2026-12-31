' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The guide's own hold subs, cut from the compiled GuideOverlay, against a fake timer, screen and model.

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
    m.held = HeldKeyNew()
    m.heldAtEnd = false
    m.holdTimer = { control: "", duration: 0 }
    m.pad = invalid
    m.state = { onMenu: false, focus: {} }
    m.focused = true
    m.top = { owner: m, isInFocusChain: function() as boolean
            return m.owner.focused
        end function }
    m.presses = 0
    m.wraps = false
    startHold("down")
    check("a hold waits the delay first", m.holdTimer.control = "start" and Abs(m.holdTimer.duration - 0.4) < 0.001)
    onHeld()
    check("then moves and takes the list pace", m.presses = 1 and Abs(m.holdTimer.duration - 0.15) < 0.001)
    m.wraps = true
    onHeld()
    check("at the last row it waits", m.presses = 1 and Abs(m.holdTimer.duration - 0.4) < 0.001)
    onHeld()
    check("then goes round", m.presses = 2 and Abs(m.holdTimer.duration - 0.15) < 0.001)
    m.wraps = false
    m.state.onMenu = true
    onHeld()
    check("the menu ends the hold without a move", m.presses = 2 and m.held.key = "" and m.holdTimer.control = "stop")
    m.state.onMenu = false
    m.pad = {}
    check("the PIN pad takes no hold", not gridArrow("down"))
    m.pad = invalid
    check("only arrows hold", gridArrow("left") and not gridArrow("OK"))
    startHold("up")
    m.focused = false
    onHeld()
    check("losing the keys ends the hold", m.presses = 2 and m.held.key = "")
    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

function onPress(key as string, press as boolean) as boolean
    m.presses = m.presses + 1
    return true
end function

function shownModel() as object
    return {}
end function

function currentNowMs() as double
    return 0#
end function

function GuideStepWraps(model as object, focus as object, key as string, nowMs as double) as boolean
    return m.wraps
end function

function GuideUserGuideShown(state as object) as boolean
    return false
end function
