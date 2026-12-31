' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The Channels screen's own hold subs, cut from the compiled ChannelsOverlay, against a fake timer, screen and task.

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
    m.held.key = "down"
    m.holdTimer = { control: "", duration: 0 }
    m.seq = 0
    m.awaiting = false
    m.focused = true
    m.top = { owner: m, task: {}, isInFocusChain: function() as boolean
            return m.owner.focused
        end function }
    onHeld()
    check("a held key is sent at the list pace", m.top.task.key.key = "down" and m.top.task.key.seq = 1 and Abs(m.holdTimer.duration - 0.15) < 0.001)
    onHeld()
    check("no second one until the view is drawn", m.top.task.key.seq = 1 and m.holdTimer.control = "start")
    m.awaiting = false
    onHeld()
    check("then the next", m.top.task.key.seq = 2)
    m.focused = false
    onHeld()
    check("losing the keys ends the hold", m.held.key = "" and m.holdTimer.control = "stop")
    keys()
    print "DONE " + m.ran.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub

' The screen's own key handler: the press starts the hold, a repeat is swallowed, the release or another press ends it.
sub keys()
    m.focused = true
    m.view = { ready: true }
    m.seq = 0
    m.awaiting = false
    onKeyEvent("down", true)
    check("Down is sent and held", m.seq = 1 and m.held.key = "down" and m.holdTimer.control = "start" and Abs(m.holdTimer.duration - 0.4) < 0.001)
    onKeyEvent("down", true)
    check("a repeat of it sends nothing", m.seq = 1 and m.held.key = "down")
    onKeyEvent("down", false)
    check("its release ends the hold", m.held.key = "" and m.holdTimer.control = "stop" and not m.awaiting)
    onKeyEvent("up", true)
    onKeyEvent("OK", true)
    check("another press ends it and is sent", m.held.key = "" and m.top.task.key.key = "OK")
    onKeyEvent("right", true)
    check("Left and Right do not hold", m.held.key = "")
end sub
