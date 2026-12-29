' SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-StationBreak-AppStore
' The snow, run: the compiled SnowArt script with its timer and frames stood in for.

sub check(name as string, ok as boolean)
    m.total = m.total + 1
    if not ok
        m.failed = m.failed + 1
        print "FAIL " + name
    end if
end sub

' One 80 ms frame, `count` times.
sub frames(count as integer)
    for i = 1 to count
        onFrame()
    end for
end sub

function lit() as integer
    count = 0
    for each child in m.top.children
        if child.visible then count = count + 1
    end for
    return count
end function

sub show(shown as boolean)
    m.top.visible = shown
    onVisible()
end sub

sub main()
    m.total = 0
    m.failed = 0
    timer = { control: "", observeField: sub(field, handler)
        end sub }
    children = [{ visible: true }, { visible: false }, { visible: false }, { visible: false }]
    m.top = { visible: false, timer: timer, children: children, observeField: sub(field, handler)
        end sub, findNode: function(id)
            return m.timer
        end function, getChild: function(index)
            return m.children[index]
        end function }
    init()

    show(true)
    check("shown: the timer runs", timer.control = "start" and m.top.visible)
    frames(5)
    check("frames: they turn over, one lit at a time", lit() = 1 and children[1].visible)
    onSettle()
    check("settle before 500 ms: the snow stays", m.top.visible)
    frames(1)
    check("six frames are still short of 500 ms", m.top.visible)
    frames(1)
    check("the seventh frame goes away once the picture is ready", not m.top.visible)
    onVisible()
    check("hidden: the timer stops", timer.control = "stop")

    show(true)
    frames(6)
    check("shown again: the count and the settle start over", m.top.visible)
    frames(1)
    check("no settle: the snow outlasts the least time", m.top.visible)
    onSettle()
    check("settle after 500 ms: it goes at once", not m.top.visible)

    print "DONE " + m.total.toStr() + " checks, " + m.failed.toStr() + " failed"
end sub
